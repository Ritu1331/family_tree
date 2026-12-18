import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/member.dart';
import '../repositories/family_repository.dart';
import '../utils/app_constants.dart';
import '../utils/relationship_validator.dart';

enum RestoreMode {
  mergeSkipDuplicates,
  replaceExisting,
}

class BackupValidationException implements Exception {
  BackupValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class BackupExportResult {
  const BackupExportResult({
    required this.zipFile,
    required this.zipBytes,
    required this.memberCount,
    required this.photoCount,
  });

  final File zipFile;
  final Uint8List zipBytes;
  final int memberCount;
  final int photoCount;
}

class BackupInspection {
  const BackupInspection({
    required this.importedMembers,
    required this.nonDuplicateMembers,
    required this.photoBytesByMemberId,
    required this.photoExtensionsByMemberId,
    required this.duplicateIdRemap,
    required this.duplicateCount,
    required this.existingLocalCount,
    required this.exportedAt,
  });

  final List<Member> importedMembers;
  final List<Member> nonDuplicateMembers;
  final Map<String, List<int>> photoBytesByMemberId;
  final Map<String, String> photoExtensionsByMemberId;
  final Map<String, String> duplicateIdRemap;
  final int duplicateCount;
  final int existingLocalCount;
  final DateTime? exportedAt;

  int get totalImportedMembers => importedMembers.length;
  int get totalPhotosInBackup => photoBytesByMemberId.length;
}

class BackupRestoreResult {
  const BackupRestoreResult({
    required this.restoredCount,
    required this.skippedDuplicates,
    required this.photosRestored,
  });

  final int restoredCount;
  final int skippedDuplicates;
  final int photosRestored;
}

/// Offline ZIP + JSON backup and restore coordinator for family records and photos.
class BackupService {
  BackupService({
    FamilyRepository? repository,
    Directory? exportDirectoryOverride,
  })  : _repository = repository ?? FamilyRepository(),
        _exportDirectoryOverride = exportDirectoryOverride;

  static const String _manifestFileName = 'family_data.json';
  static const String _photosFolderName = 'photos';

  final FamilyRepository _repository;
  final Directory? _exportDirectoryOverride;

  /// Packages all local family members (JSON) and existing local photos into a
  /// single offline `.zip` archive.
  Future<BackupExportResult> exportBackupZip({String? fileName}) async {
    final members = await _repository.getAllMembers();
    final archive = Archive();
    final exportedMembers = <Map<String, dynamic>>[];
    var photoCount = 0;

    for (final member in members) {
      final memberJson = member.toJson();
      String? archivePhotoRef;

      final localPhotoPath = member.photoPath;
      if (localPhotoPath != null && localPhotoPath.trim().isNotEmpty) {
        final photoFile = File(localPhotoPath);
        if (await photoFile.exists()) {
          final bytes = await photoFile.readAsBytes();
          if (bytes.isNotEmpty) {
            final ext = p.extension(localPhotoPath).toLowerCase();
            final safeExt = (ext == '.png' ||
                    ext == '.webp' ||
                    ext == '.jpeg' ||
                    ext == '.jpg')
                ? ext
                : '.jpg';
            archivePhotoRef = '$_photosFolderName/${member.id}$safeExt';
            archive.addFile(
              ArchiveFile(archivePhotoRef, bytes.length, bytes),
            );
            photoCount += 1;
          }
        }
      }

      memberJson['photoPath'] = null;
      memberJson['photoFile'] = archivePhotoRef;
      exportedMembers.add(memberJson);
    }

    final payload = <String, dynamic>{
      'formatVersion': AppConstants.backupFormatVersion,
      'app': AppConstants.appName,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'memberCount': exportedMembers.length,
      'members': exportedMembers,
    };

    final jsonBytes = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(payload),
    );
    archive.addFile(
      ArchiveFile(_manifestFileName, jsonBytes.length, jsonBytes),
    );

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null || encoded.isEmpty) {
      throw BackupValidationException('Failed to encode backup ZIP archive.');
    }

    final zipBytes = Uint8List.fromList(encoded);
    final dir = _exportDirectoryOverride ?? await getTemporaryDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final resolvedName = fileName ?? _defaultBackupFileName();
    final outFile = File(p.join(dir.path, resolvedName));
    await outFile.writeAsBytes(zipBytes, flush: true);

    return BackupExportResult(
      zipFile: outFile,
      zipBytes: zipBytes,
      memberCount: members.length,
      photoCount: photoCount,
    );
  }

  /// Reads, parses, and validates a user-selected backup ZIP file, detecting
  /// duplicate members against the existing local SQLite database.
  Future<BackupInspection> inspectBackupZip(File zipFile) async {
    if (!await zipFile.exists()) {
      throw BackupValidationException('Selected backup file does not exist.');
    }

    final rawBytes = await zipFile.readAsBytes();
    if (rawBytes.isEmpty) {
      throw BackupValidationException('Selected backup file is empty.');
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(rawBytes);
    } catch (_) {
      throw BackupValidationException(
        'Invalid or corrupted ZIP archive. Please choose a valid MyFamily backup.',
      );
    }

    ArchiveFile? manifestFile;
    final archiveFilesByPath = <String, ArchiveFile>{};
    for (final file in archive) {
      if (!file.isFile) continue;
      final normalized = p.posix.normalize(file.name.replaceAll('\\', '/'));
      if (normalized.startsWith('../') || normalized.contains('/../')) {
        continue;
      }
      archiveFilesByPath[normalized] = file;
      if (normalized == _manifestFileName ||
          p.posix.basename(normalized) == _manifestFileName) {
        manifestFile ??= file;
      }
    }

    if (manifestFile == null) {
      throw BackupValidationException(
        'Backup archive is missing $_manifestFileName.',
      );
    }

    final Map<String, dynamic> decodedJson;
    try {
      final rawText = utf8.decode(manifestFile.content as List<int>);
      final parsed = jsonDecode(rawText);
      if (parsed is! Map<String, dynamic>) {
        throw const FormatException('Root JSON is not an object');
      }
      decodedJson = parsed;
    } catch (_) {
      throw BackupValidationException(
        'Backup JSON data is malformed or unreadable.',
      );
    }

    final formatVersion = decodedJson['formatVersion'];
    if (formatVersion is! int ||
        formatVersion < 1 ||
        formatVersion > AppConstants.backupFormatVersion) {
      throw BackupValidationException(
        'Unsupported backup format version ($formatVersion).',
      );
    }

    final rawMembers = decodedJson['members'];
    if (rawMembers is! List) {
      throw BackupValidationException('Backup JSON does not contain a members list.');
    }

    final importedMembers = <Member>[];
    final seenIds = <String>{};
    final photoBytesByMemberId = <String, List<int>>{};
    final photoExtensionsByMemberId = <String, String>{};

    for (var i = 0; i < rawMembers.length; i++) {
      final entry = rawMembers[i];
      if (entry is! Map<String, dynamic>) {
        throw BackupValidationException(
          'Invalid member record at index $i.',
        );
      }

      final id = entry['id'];
      final fullName = entry['fullName'];
      if (id is! String || id.trim().isEmpty) {
        throw BackupValidationException(
          'Member at index $i is missing a valid unique ID.',
        );
      }
      if (!seenIds.add(id)) {
        throw BackupValidationException(
          'Duplicate member ID "$id" found inside backup.',
        );
      }
      if (fullName is! String || fullName.trim().isEmpty) {
        throw BackupValidationException(
          'Member "$id" is missing a full name.',
        );
      }

      final member = Member.fromJson(entry).copyWith(clearPhotoPath: true);
      importedMembers.add(member);

      final rawPhotoFile = entry['photoFile'];
      if (rawPhotoFile is String && rawPhotoFile.trim().isNotEmpty) {
        final normalizedPhotoPath = p.posix.normalize(
          rawPhotoFile.trim().replaceAll('\\', '/'),
        );
        if (!normalizedPhotoPath.startsWith('../') &&
            !normalizedPhotoPath.contains('/../')) {
          final archivedPhoto = archiveFilesByPath[normalizedPhotoPath];
          if (archivedPhoto != null) {
            final bytes = archivedPhoto.content as List<int>;
            if (bytes.isNotEmpty) {
              photoBytesByMemberId[member.id] = bytes;
              final ext = p.posix.extension(normalizedPhotoPath).toLowerCase();
              photoExtensionsByMemberId[member.id] = ext.isNotEmpty ? ext : '.jpg';
            }
          }
        }
      }
    }

    // Validate full relationship graph within the backup (no cycles or missing IDs).
    for (final member in importedMembers) {
      final validation = RelationshipValidator.validateMember(
        member: member,
        existingMembers: importedMembers,
      );
      if (!validation.isValid) {
        throw BackupValidationException(
          'Invalid data for "${member.fullName}": ${validation.firstError}',
        );
      }
    }

    final existingMembers = await _repository.getAllMembers();
    final existingById = <String, Member>{
      for (final m in existingMembers) m.id: m,
    };
    final existingByIdentity = <String, Member>{
      for (final m in existingMembers) _identityKey(m): m,
    };

    final nonDuplicateMembers = <Member>[];
    final duplicateIdRemap = <String, String>{};
    var duplicateCount = 0;

    for (final imported in importedMembers) {
      final idMatch = existingById[imported.id];
      final identityMatch = existingByIdentity[_identityKey(imported)];
      final matched = idMatch ?? identityMatch;
      if (matched != null) {
        duplicateCount += 1;
        duplicateIdRemap[imported.id] = matched.id;
      } else {
        nonDuplicateMembers.add(imported);
      }
    }

    final exportedAtRaw = decodedJson['exportedAt'];
    final exportedAt = exportedAtRaw is String
        ? DateTime.tryParse(exportedAtRaw)?.toUtc()
        : null;

    return BackupInspection(
      importedMembers: List<Member>.unmodifiable(importedMembers),
      nonDuplicateMembers: List<Member>.unmodifiable(nonDuplicateMembers),
      photoBytesByMemberId: Map<String, List<int>>.unmodifiable(
        photoBytesByMemberId,
      ),
      photoExtensionsByMemberId: Map<String, String>.unmodifiable(
        photoExtensionsByMemberId,
      ),
      duplicateIdRemap: Map<String, String>.unmodifiable(duplicateIdRemap),
      duplicateCount: duplicateCount,
      existingLocalCount: existingMembers.length,
      exportedAt: exportedAt,
    );
  }

  /// Restores a previously inspected backup using [mode].
  Future<BackupRestoreResult> restoreBackup({
    required BackupInspection inspection,
    required RestoreMode mode,
  }) async {
    if (mode == RestoreMode.replaceExisting) {
      await _repository.replaceAllWithBackup(
        members: inspection.importedMembers,
        photoBytesByMemberId: inspection.photoBytesByMemberId,
        photoExtensionsByMemberId: inspection.photoExtensionsByMemberId,
      );
      return BackupRestoreResult(
        restoredCount: inspection.importedMembers.length,
        skippedDuplicates: 0,
        photosRestored: inspection.photoBytesByMemberId.length,
      );
    }

    // Merge mode: skip duplicates and remap references pointing to skipped duplicates.
    final remap = inspection.duplicateIdRemap;
    final remappedNewMembers = inspection.nonDuplicateMembers.map((member) {
      final remappedFather = member.fatherId != null
          ? (remap[member.fatherId!] ?? member.fatherId!)
          : null;
      final remappedMother = member.motherId != null
          ? (remap[member.motherId!] ?? member.motherId!)
          : null;
      final remappedSpouses = member.spouseIds
          .map((id) => remap[id] ?? id)
          .where((id) => id != member.id)
          .toSet()
          .toList();

      return member.copyWith(
        fatherId: remappedFather,
        clearFatherId: remappedFather == null,
        motherId: remappedMother,
        clearMotherId: remappedMother == null,
        spouseIds: remappedSpouses,
      );
    }).toList();

    final mergedPhotos = <String, List<int>>{};
    final mergedExtensions = <String, String>{};
    for (final member in remappedNewMembers) {
      final bytes = inspection.photoBytesByMemberId[member.id];
      if (bytes != null && bytes.isNotEmpty) {
        mergedPhotos[member.id] = bytes;
        mergedExtensions[member.id] =
            inspection.photoExtensionsByMemberId[member.id] ?? '.jpg';
      }
    }

    await _repository.mergeBackupMembers(
      newMembers: remappedNewMembers,
      photoBytesByMemberId: mergedPhotos,
      photoExtensionsByMemberId: mergedExtensions,
    );

    return BackupRestoreResult(
      restoredCount: remappedNewMembers.length,
      skippedDuplicates: inspection.duplicateCount,
      photosRestored: mergedPhotos.length,
    );
  }

  String _identityKey(Member member) {
    final normalizedName = member.fullName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    final dob = member.dateOfBirth;
    final dobKey = dob == null
        ? 'no-dob'
        : '${dob.year}-${dob.month.toString().padLeft(2, '0')}-${dob.day.toString().padLeft(2, '0')}';
    return '$normalizedName|$dobKey';
  }

  String _defaultBackupFileName() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final h = now.hour.toString().padLeft(2, '0');
    final min = now.minute.toString().padLeft(2, '0');
    return 'myfamily_backup_$y$m${d}_$h$min.zip';
  }
}
