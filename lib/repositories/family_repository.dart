import 'dart:io';

import 'package:sqflite/sqflite.dart';

import '../database/database_constants.dart';
import '../database/database_helper.dart';
import '../models/family_stats.dart';
import '../models/member.dart';
import '../models/relationship.dart';
import '../services/photo_storage_service.dart';
import '../utils/generation_calculator.dart';
import '../utils/relationship_validator.dart';

/// Thrown when saving a member would create invalid or circular relationships.
class FamilyValidationException implements Exception {
  FamilyValidationException(this.errors);

  final List<String> errors;

  String get message => errors.join('\n');

  @override
  String toString() => 'FamilyValidationException: $message';
}

/// Coordinates transactional SQLite persistence, relationship integrity,
/// and photo lifecycle cleanup for family members.
class FamilyRepository {
  FamilyRepository({
    DatabaseHelper? databaseHelper,
    PhotoStorageService? photoStorageService,
  })  : _dbHelper = databaseHelper ?? DatabaseHelper.instance,
        _photoStorage = photoStorageService ?? PhotoStorageService();

  final DatabaseHelper _dbHelper;
  final PhotoStorageService _photoStorage;

  Future<List<Member>> getAllMembers() async {
    final db = await _dbHelper.database;
    final memberRows = await db.query(
      DatabaseConstants.tableMembers,
      orderBy: '${DatabaseConstants.colFullName} COLLATE NOCASE ASC',
    );
    final spouseRows = await db.query(DatabaseConstants.tableSpouseLinks);

    final spousesByMember = <String, List<String>>{};
    for (final row in spouseRows) {
      final memberId = row[DatabaseConstants.colMemberId] as String;
      final spouseId = row[DatabaseConstants.colSpouseId] as String;
      spousesByMember.putIfAbsent(memberId, () => <String>[]).add(spouseId);
    }

    return memberRows
        .map(
          (row) => Member.fromDbMap(
            row,
            spouseIds:
                spousesByMember[row[DatabaseConstants.colId] as String] ??
                    const [],
          ),
        )
        .toList();
  }

  Future<Member?> getMemberById(String id) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      DatabaseConstants.tableMembers,
      where: '${DatabaseConstants.colId} = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;

    final spouseRows = await db.query(
      DatabaseConstants.tableSpouseLinks,
      columns: [DatabaseConstants.colSpouseId],
      where: '${DatabaseConstants.colMemberId} = ?',
      whereArgs: [id],
    );
    final spouseIds = spouseRows
        .map((row) => row[DatabaseConstants.colSpouseId] as String)
        .toList();

    return Member.fromDbMap(rows.first, spouseIds: spouseIds);
  }

  Future<FamilyStats> getFamilyStats() async {
    final members = await getAllMembers();
    if (members.isEmpty) {
      return const FamilyStats.empty();
    }

    final living = members.where((m) => m.isLiving).length;
    final photos = members.where((m) => m.hasPhoto).length;
    final generations = GenerationCalculator.calculateTotalGenerations(members);

    return FamilyStats(
      totalMembers: members.length,
      totalGenerations: generations,
      livingMembers: living,
      photosCount: photos,
    );
  }

  /// Inserts or updates [member] and optionally synchronizes its [childIds]
  /// inside a single atomic SQLite transaction.
  Future<void> saveMember(
    Member member, {
    List<String>? childIds,
  }) async {
    final existingMembers = await getAllMembers();
    final validation = RelationshipValidator.validateMember(
      member: member,
      existingMembers: existingMembers,
      childIds: childIds ?? const [],
    );

    if (!validation.isValid) {
      throw FamilyValidationException(validation.errors);
    }

    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.transaction((txn) async {
      final existing = await txn.query(
        DatabaseConstants.tableMembers,
        columns: [DatabaseConstants.colId],
        where: '${DatabaseConstants.colId} = ?',
        whereArgs: [member.id],
        limit: 1,
      );

      // Avoid ConflictAlgorithm.replace because SQLite's DELETE+INSERT semantics
      // would trigger ON DELETE CASCADE / SET NULL on existing links.
      if (existing.isEmpty) {
        await txn.insert(
          DatabaseConstants.tableMembers,
          member.toDbMap(),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      } else {
        final updateMap = member.toDbMap()
          ..remove(DatabaseConstants.colId)
          ..remove(DatabaseConstants.colCreatedAt)
          ..[DatabaseConstants.colUpdatedAt] = nowIso;
        await txn.update(
          DatabaseConstants.tableMembers,
          updateMap,
          where: '${DatabaseConstants.colId} = ?',
          whereArgs: [member.id],
        );
      }

      // Synchronize symmetric spouse links.
      await txn.delete(
        DatabaseConstants.tableSpouseLinks,
        where:
            '${DatabaseConstants.colMemberId} = ? OR ${DatabaseConstants.colSpouseId} = ?',
        whereArgs: [member.id, member.id],
      );

      final uniqueSpouses = member.spouseIds.toSet();
      for (final spouseId in uniqueSpouses) {
        await txn.insert(
          DatabaseConstants.tableSpouseLinks,
          {
            DatabaseConstants.colMemberId: member.id,
            DatabaseConstants.colSpouseId: spouseId,
            DatabaseConstants.colCreatedAt: nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
        await txn.insert(
          DatabaseConstants.tableSpouseLinks,
          {
            DatabaseConstants.colMemberId: spouseId,
            DatabaseConstants.colSpouseId: member.id,
            DatabaseConstants.colCreatedAt: nowIso,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      // Synchronize child links if provided.
      if (childIds != null) {
        await _syncChildrenInTransaction(
          txn: txn,
          parent: member,
          targetChildIds: childIds.toSet(),
          nowIso: nowIso,
        );
      }
    });
  }

  Future<void> _syncChildrenInTransaction({
    required Transaction txn,
    required Member parent,
    required Set<String> targetChildIds,
    required String nowIso,
  }) async {
    final currentChildren = await txn.query(
      DatabaseConstants.tableMembers,
      columns: [
        DatabaseConstants.colId,
        DatabaseConstants.colFatherId,
        DatabaseConstants.colMotherId,
      ],
      where:
          '${DatabaseConstants.colFatherId} = ? OR ${DatabaseConstants.colMotherId} = ?',
      whereArgs: [parent.id, parent.id],
    );

    // Detach children no longer selected.
    for (final row in currentChildren) {
      final childId = row[DatabaseConstants.colId] as String;
      if (!targetChildIds.contains(childId)) {
        final updates = <String, Object?>{
          DatabaseConstants.colUpdatedAt: nowIso,
        };
        if (row[DatabaseConstants.colFatherId] == parent.id) {
          updates[DatabaseConstants.colFatherId] = null;
        }
        if (row[DatabaseConstants.colMotherId] == parent.id) {
          updates[DatabaseConstants.colMotherId] = null;
        }
        await txn.update(
          DatabaseConstants.tableMembers,
          updates,
          where: '${DatabaseConstants.colId} = ?',
          whereArgs: [childId],
        );
      }
    }

    // Attach newly selected children using the appropriate parent slot.
    final isMotherSlot = parent.gender == Gender.female;
    for (final childId in targetChildIds) {
      final rows = await txn.query(
        DatabaseConstants.tableMembers,
        columns: [
          DatabaseConstants.colFatherId,
          DatabaseConstants.colMotherId,
        ],
        where: '${DatabaseConstants.colId} = ?',
        whereArgs: [childId],
        limit: 1,
      );
      if (rows.isEmpty) continue;

      final updates = <String, Object?>{
        DatabaseConstants.colUpdatedAt: nowIso,
      };
      if (isMotherSlot) {
        updates[DatabaseConstants.colMotherId] = parent.id;
        if (rows.first[DatabaseConstants.colFatherId] == parent.id) {
          updates[DatabaseConstants.colFatherId] = null;
        }
      } else {
        updates[DatabaseConstants.colFatherId] = parent.id;
        if (rows.first[DatabaseConstants.colMotherId] == parent.id) {
          updates[DatabaseConstants.colMotherId] = null;
        }
      }
      await txn.update(
        DatabaseConstants.tableMembers,
        updates,
        where: '${DatabaseConstants.colId} = ?',
        whereArgs: [childId],
      );
    }
  }

  /// Resolves immediate family members (parents, spouses, children, siblings).
  Future<MemberRelationships> getRelationshipsFor(String memberId) async {
    final all = await getAllMembers();
    final byId = <String, Member>{for (final m in all) m.id: m};
    final target = byId[memberId];
    if (target == null) return const MemberRelationships();

    final father = target.fatherId != null ? byId[target.fatherId] : null;
    final mother = target.motherId != null ? byId[target.motherId] : null;
    final spouses = target.spouseIds
        .map((id) => byId[id])
        .whereType<Member>()
        .toList();

    final children = all
        .where((m) => m.fatherId == memberId || m.motherId == memberId)
        .toList();

    final siblings = all.where((m) {
      if (m.id == memberId) return false;
      final sharesFather =
          target.fatherId != null && m.fatherId == target.fatherId;
      final sharesMother =
          target.motherId != null && m.motherId == target.motherId;
      return sharesFather || sharesMother;
    }).toList();

    return MemberRelationships(
      father: father,
      mother: mother,
      spouses: spouses,
      children: children,
      siblings: siblings,
    );
  }

  /// Deletes a member and cleans up its locally stored photo file.
  Future<void> deleteMember(String memberId) async {
    final existing = await getMemberById(memberId);
    final db = await _dbHelper.database;

    await db.transaction((txn) async {
      await txn.delete(
        DatabaseConstants.tableMembers,
        where: '${DatabaseConstants.colId} = ?',
        whereArgs: [memberId],
      );
    });

    if (existing?.photoPath != null) {
      await _photoStorage.deletePhotoAtPath(existing!.photoPath);
    }
  }

  /// Deletes all family records and locally stored photos.
  Future<void> clearAllData() async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await txn.delete(DatabaseConstants.tableSpouseLinks);
      await txn.delete(DatabaseConstants.tableMembers);
    });
    await _photoStorage.clearAllPhotos();
  }

  /// Replaces all existing SQLite records and local photos atomically with
  /// a validated backup set.
  Future<void> replaceAllWithBackup({
    required List<Member> members,
    required Map<String, List<int>> photoBytesByMemberId,
    Map<String, String> photoExtensionsByMemberId = const {},
  }) async {
    final db = await _dbHelper.database;
    await _photoStorage.clearAllPhotos();

    final savedPhotoPaths = <String, String>{};
    for (final entry in photoBytesByMemberId.entries) {
      if (entry.value.isEmpty) continue;
      final savedPath = await _photoStorage.savePhotoBytes(
        memberId: entry.key,
        bytes: entry.value,
        extension: photoExtensionsByMemberId[entry.key] ?? '.jpg',
      );
      savedPhotoPaths[entry.key] = savedPath;
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    try {
      await db.transaction((txn) async {
        await txn.delete(DatabaseConstants.tableSpouseLinks);
        await txn.delete(DatabaseConstants.tableMembers);

        // Two-pass insert avoids foreign-key ordering issues regardless of member order.
        for (final member in members) {
          final updated = savedPhotoPaths.containsKey(member.id)
              ? member.copyWith(photoPath: savedPhotoPaths[member.id])
              : member.copyWith(clearPhotoPath: true);
          final baseRow = updated
              .copyWith(clearFatherId: true, clearMotherId: true)
              .toDbMap();
          await txn.insert(
            DatabaseConstants.tableMembers,
            baseRow,
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
        }

        final validIds = {for (final m in members) m.id};
        for (final member in members) {
          final safeFather =
              member.fatherId != null && validIds.contains(member.fatherId)
                  ? member.fatherId
                  : null;
          final safeMother =
              member.motherId != null && validIds.contains(member.motherId)
                  ? member.motherId
                  : null;
          if (safeFather != null || safeMother != null) {
            await txn.update(
              DatabaseConstants.tableMembers,
              {
                DatabaseConstants.colFatherId: safeFather,
                DatabaseConstants.colMotherId: safeMother,
              },
              where: '${DatabaseConstants.colId} = ?',
              whereArgs: [member.id],
            );
          }

          for (final spouseId in member.spouseIds.toSet()) {
            if (!validIds.contains(spouseId) || spouseId == member.id) {
              continue;
            }
            await txn.insert(
              DatabaseConstants.tableSpouseLinks,
              {
                DatabaseConstants.colMemberId: member.id,
                DatabaseConstants.colSpouseId: spouseId,
                DatabaseConstants.colCreatedAt: nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            await txn.insert(
              DatabaseConstants.tableSpouseLinks,
              {
                DatabaseConstants.colMemberId: spouseId,
                DatabaseConstants.colSpouseId: member.id,
                DatabaseConstants.colCreatedAt: nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
      });
    } catch (e) {
      await _photoStorage.clearAllPhotos();
      rethrow;
    }
  }

  /// Inserts non-duplicate [newMembers] into the existing local database inside
  /// a single SQLite transaction, preserving existing local records.
  Future<void> mergeBackupMembers({
    required List<Member> newMembers,
    required Map<String, List<int>> photoBytesByMemberId,
    Map<String, String> photoExtensionsByMemberId = const {},
  }) async {
    if (newMembers.isEmpty) return;

    final savedPhotoPaths = <String, String>{};
    for (final member in newMembers) {
      final bytes = photoBytesByMemberId[member.id];
      if (bytes != null && bytes.isNotEmpty) {
        savedPhotoPaths[member.id] = await _photoStorage.savePhotoBytes(
          memberId: member.id,
          bytes: bytes,
          extension: photoExtensionsByMemberId[member.id] ?? '.jpg',
        );
      }
    }

    final db = await _dbHelper.database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    try {
      await db.transaction((txn) async {
        final existingRows = await txn.query(
          DatabaseConstants.tableMembers,
          columns: [DatabaseConstants.colId],
        );
        final allKnownIds = {
          for (final row in existingRows) row[DatabaseConstants.colId] as String,
          for (final member in newMembers) member.id,
        };

        for (final member in newMembers) {
          final updated = savedPhotoPaths.containsKey(member.id)
              ? member.copyWith(photoPath: savedPhotoPaths[member.id])
              : member.copyWith(clearPhotoPath: true);
          final baseRow = updated
              .copyWith(clearFatherId: true, clearMotherId: true)
              .toDbMap();
          await txn.insert(
            DatabaseConstants.tableMembers,
            baseRow,
            conflictAlgorithm: ConflictAlgorithm.abort,
          );
        }

        for (final member in newMembers) {
          final safeFather =
              member.fatherId != null && allKnownIds.contains(member.fatherId)
                  ? member.fatherId
                  : null;
          final safeMother =
              member.motherId != null && allKnownIds.contains(member.motherId)
                  ? member.motherId
                  : null;
          if (safeFather != null || safeMother != null) {
            await txn.update(
              DatabaseConstants.tableMembers,
              {
                DatabaseConstants.colFatherId: safeFather,
                DatabaseConstants.colMotherId: safeMother,
              },
              where: '${DatabaseConstants.colId} = ?',
              whereArgs: [member.id],
            );
          }

          for (final spouseId in member.spouseIds.toSet()) {
            if (!allKnownIds.contains(spouseId) || spouseId == member.id) {
              continue;
            }
            await txn.insert(
              DatabaseConstants.tableSpouseLinks,
              {
                DatabaseConstants.colMemberId: member.id,
                DatabaseConstants.colSpouseId: spouseId,
                DatabaseConstants.colCreatedAt: nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            await txn.insert(
              DatabaseConstants.tableSpouseLinks,
              {
                DatabaseConstants.colMemberId: spouseId,
                DatabaseConstants.colSpouseId: member.id,
                DatabaseConstants.colCreatedAt: nowIso,
              },
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
          }
        }
      });
    } catch (e) {
      for (final path in savedPhotoPaths.values) {
        await _photoStorage.deletePhotoAtPath(path);
      }
      rethrow;
    }
  }

  /// Copies [sourceFile] into app-managed local photo storage for [memberId].
  Future<String> saveMemberPhoto({
    required String memberId,
    required File sourceFile,
  }) {
    return _photoStorage.saveMemberPhoto(
      memberId: memberId,
      sourceFile: sourceFile,
    );
  }

  /// Deletes a local member photo file if present.
  Future<void> deletePhotoAtPath(String? photoPath) {
    return _photoStorage.deletePhotoAtPath(photoPath);
  }
}
