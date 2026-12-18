import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/database/database_helper.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/services/photo_storage_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late DatabaseHelper dbHelper;
  late PhotoStorageService photoService;
  late FamilyRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('my_family_repo_test_');
    dbHelper = DatabaseHelper(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: p.join(tempDir.path, 'test_family.db'),
    );
    photoService = PhotoStorageService(rootDirectoryOverride: tempDir);
    repository = FamilyRepository(
      databaseHelper: dbHelper,
      photoStorageService: photoService,
    );
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('saves members, preserves spouse/child links on update, and clears data',
      () async {
    final now = DateTime.utc(2026, 1, 10);

    final father = Member(
      id: 'father-1',
      fullName: 'Omar Hassan',
      gender: Gender.male,
      createdAt: now,
      updatedAt: now,
    );
    await repository.saveMember(father);

    final mother = Member(
      id: 'mother-1',
      fullName: 'Nadia Hassan',
      gender: Gender.female,
      spouseIds: const ['father-1'],
      createdAt: now,
      updatedAt: now,
    );
    await repository.saveMember(mother);

    final child = Member(
      id: 'child-1',
      fullName: 'Zain Hassan',
      gender: Gender.male,
      fatherId: 'father-1',
      motherId: 'mother-1',
      createdAt: now,
      updatedAt: now,
    );
    await repository.saveMember(child);

    // Updating father should NOT wipe out spouse_links or child.fatherId.
    await repository.saveMember(
      father.copyWith(
        currentLocation: 'Islamabad',
        spouseIds: const ['mother-1'],
      ),
    );

    final refreshedChild = await repository.getMemberById('child-1');
    final refreshedMother = await repository.getMemberById('mother-1');
    final stats = await repository.getFamilyStats();

    expect(refreshedChild?.fatherId, 'father-1');
    expect(refreshedMother?.spouseIds, contains('father-1'));
    expect(stats.totalMembers, 3);
    expect(stats.totalGenerations, 2);

    await repository.clearAllData();
    final emptyStats = await repository.getFamilyStats();
    expect(emptyStats.totalMembers, 0);
    expect(emptyStats.totalGenerations, 0);
  });

  test('syncs children across gender changes, resolves relationships, and unlinks on delete',
      () async {
    final now = DateTime.utc(2026, 2, 1);
    final parent = Member(
      id: 'p-1',
      fullName: 'Farah Malik',
      gender: Gender.unknown,
      createdAt: now,
      updatedAt: now,
    );
    final child1 = Member(
      id: 'c-1',
      fullName: 'Bilal Malik',
      gender: Gender.male,
      createdAt: now,
      updatedAt: now,
    );
    final child2 = Member(
      id: 'c-2',
      fullName: 'Hina Malik',
      gender: Gender.female,
      createdAt: now,
      updatedAt: now,
    );

    await repository.saveMember(parent);
    await repository.saveMember(child1);
    await repository.saveMember(child2);

    // Assign both children with gender unknown (assigns father_id).
    await repository.saveMember(parent, childIds: const ['c-1', 'c-2']);
    var c1 = await repository.getMemberById('c-1');
    expect(c1?.fatherId, 'p-1');
    expect(c1?.motherId, isNull);

    // Change parent gender to female and remove c-2; c-1 should move to mother_id.
    await repository.saveMember(
      parent.copyWith(gender: Gender.female),
      childIds: const ['c-1'],
    );
    c1 = await repository.getMemberById('c-1');
    final c2 = await repository.getMemberById('c-2');
    expect(c1?.fatherId, isNull);
    expect(c1?.motherId, 'p-1');
    expect(c2?.fatherId, isNull);
    expect(c2?.motherId, isNull);

    // Re-attach c-2 and verify sibling resolution.
    await repository.saveMember(
      parent.copyWith(gender: Gender.female),
      childIds: const ['c-1', 'c-2'],
    );
    final c1Relations = await repository.getRelationshipsFor('c-1');
    expect(c1Relations.mother?.id, 'p-1');
    expect(c1Relations.siblings.map((m) => m.id), ['c-2']);

    // Deleting parent leaves children intact with motherId cleared.
    await repository.deleteMember('p-1');
    final c1AfterDelete = await repository.getMemberById('c-1');
    expect(c1AfterDelete, isNotNull);
    expect(c1AfterDelete?.motherId, isNull);
  });
}
