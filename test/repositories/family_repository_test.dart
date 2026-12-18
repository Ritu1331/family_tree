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
}
