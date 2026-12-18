import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/database/database_helper.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/services/backup_service.dart';
import 'package:my_family/services/photo_storage_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late DatabaseHelper dbHelper;
  late PhotoStorageService photoService;
  late FamilyRepository repository;
  late BackupService backupService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('my_family_backup_test_');
    dbHelper = DatabaseHelper(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: p.join(tempDir.path, 'backup_test.db'),
    );
    photoService = PhotoStorageService(rootDirectoryOverride: tempDir);
    repository = FamilyRepository(
      databaseHelper: dbHelper,
      photoStorageService: photoService,
    );
    backupService = BackupService(
      repository: repository,
      exportDirectoryOverride: tempDir,
    );
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('exports ZIP with JSON + photos and restores full family tree',
      () async {
    const pngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ];
    final sourcePhoto = File(p.join(tempDir.path, 'source.png'));
    await sourcePhoto.writeAsBytes(pngBytes);

    final storedPhotoPath = await repository.saveMemberPhoto(
      memberId: 'f-1',
      sourceFile: sourcePhoto,
    );

    final now = DateTime.utc(2026, 2, 1);
    final father = Member(
      id: 'f-1',
      fullName: 'Omar Hassan',
      gender: Gender.male,
      dateOfBirth: DateTime(1968, 3, 14),
      photoPath: storedPhotoPath,
      spouseIds: const ['m-1'],
      createdAt: now,
      updatedAt: now,
    );
    final mother = Member(
      id: 'm-1',
      fullName: 'Nadia Hassan',
      gender: Gender.female,
      spouseIds: const ['f-1'],
      createdAt: now,
      updatedAt: now,
    );
    final child = Member(
      id: 'c-1',
      fullName: 'Zain Hassan',
      gender: Gender.male,
      fatherId: 'f-1',
      motherId: 'm-1',
      createdAt: now,
      updatedAt: now,
    );

    await repository.saveMember(father);
    await repository.saveMember(mother);
    await repository.saveMember(child);

    final exported = await backupService.exportBackupZip(
      fileName: 'test_export.zip',
    );
    expect(exported.memberCount, 3);
    expect(exported.photoCount, 1);
    expect(await exported.zipFile.exists(), isTrue);

    // Wipe local data completely before restoring.
    await repository.clearAllData();
    expect((await repository.getAllMembers()), isEmpty);

    final inspection = await backupService.inspectBackupZip(exported.zipFile);
    expect(inspection.totalImportedMembers, 3);
    expect(inspection.totalPhotosInBackup, 1);
    expect(inspection.existingLocalCount, 0);

    final restoreResult = await backupService.restoreBackup(
      inspection: inspection,
      mode: RestoreMode.replaceExisting,
    );
    expect(restoreResult.restoredCount, 3);
    expect(restoreResult.photosRestored, 1);

    final restoredFather = await repository.getMemberById('f-1');
    final restoredChild = await repository.getMemberById('c-1');
    expect(restoredFather?.photoPath, isNotNull);
    expect(await File(restoredFather!.photoPath!).exists(), isTrue);
    expect(restoredFather.spouseIds, ['m-1']);
    expect(restoredChild?.fatherId, 'f-1');
    expect(restoredChild?.motherId, 'm-1');
  });

  test('validates corrupted archives and circular relationships', () async {
    final badZip = File(p.join(tempDir.path, 'corrupt.zip'));
    await badZip.writeAsBytes(const [1, 2, 3, 4, 5]);
    await expectLater(
      backupService.inspectBackupZip(badZip),
      throwsA(isA<BackupValidationException>()),
    );

    // Valid ZIP with circular ancestry inside family_data.json.
    final cyclicPayload = jsonEncode({
      'formatVersion': 1,
      'members': [
        {
          'id': 'a',
          'fullName': 'Person A',
          'gender': 'male',
          'fatherId': 'b',
          'spouseIds': <String>[],
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
        {
          'id': 'b',
          'fullName': 'Person B',
          'gender': 'male',
          'fatherId': 'a',
          'spouseIds': <String>[],
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
      ],
    });
    final jsonBytes = utf8.encode(cyclicPayload);
    final archive = Archive()
      ..addFile(ArchiveFile('family_data.json', jsonBytes.length, jsonBytes));
    final cyclicZip = File(p.join(tempDir.path, 'cyclic.zip'));
    await cyclicZip.writeAsBytes(ZipEncoder().encode(archive)!);

    await expectLater(
      backupService.inspectBackupZip(cyclicZip),
      throwsA(isA<BackupValidationException>()),
    );
  });

  test('prevents duplicate members and remaps links when merging', () async {
    final now = DateTime.utc(2026, 2, 1);
    await repository.saveMember(
      Member(
        id: 'local-omar',
        fullName: 'Omar Hassan',
        gender: Gender.male,
        dateOfBirth: DateTime(1968, 3, 14),
        createdAt: now,
        updatedAt: now,
      ),
    );

    // Backup has Omar with a different UUID plus a new child referencing him.
    final backupPayload = jsonEncode({
      'formatVersion': 1,
      'members': [
        {
          'id': 'backup-omar',
          'fullName': 'Omar Hassan',
          'gender': 'male',
          'dateOfBirth': '1968-03-14',
          'spouseIds': <String>[],
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
        {
          'id': 'backup-child',
          'fullName': 'Zain Hassan',
          'gender': 'male',
          'fatherId': 'backup-omar',
          'spouseIds': <String>[],
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
        },
      ],
    });
    final jsonBytes = utf8.encode(backupPayload);
    final archive = Archive()
      ..addFile(ArchiveFile('family_data.json', jsonBytes.length, jsonBytes));
    final mergeZip = File(p.join(tempDir.path, 'merge.zip'));
    await mergeZip.writeAsBytes(ZipEncoder().encode(archive)!);

    final inspection = await backupService.inspectBackupZip(mergeZip);
    expect(inspection.existingLocalCount, 1);
    expect(inspection.duplicateCount, 1);
    expect(inspection.nonDuplicateMembers.length, 1);

    final restore = await backupService.restoreBackup(
      inspection: inspection,
      mode: RestoreMode.mergeSkipDuplicates,
    );
    expect(restore.restoredCount, 1);
    expect(restore.skippedDuplicates, 1);

    final all = await repository.getAllMembers();
    expect(all.length, 2);
    final zain = await repository.getMemberById('backup-child');
    expect(zain?.fatherId, 'local-omar');
  });
}
