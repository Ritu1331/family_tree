import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/family_stats.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/providers/family_provider.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/screens/backup_restore_screen.dart';
import 'package:my_family/services/backup_service.dart';
import 'package:my_family/utils/app_theme.dart';
import 'package:my_family/utils/generation_calculator.dart';
import 'package:provider/provider.dart';

class _InMemoryRepo extends FamilyRepository {
  _InMemoryRepo(this._items);

  List<Member> _items;

  @override
  Future<List<Member>> getAllMembers() async => _items;

  @override
  Future<FamilyStats> getFamilyStats() async {
    return FamilyStats(
      totalMembers: _items.length,
      totalGenerations: GenerationCalculator.calculateTotalGenerations(_items),
      livingMembers: _items.where((m) => m.isLiving).length,
      photosCount: 0,
    );
  }
}

class _FakeBackupService extends BackupService {
  _FakeBackupService(this._repo, this._inspection);

  final _InMemoryRepo _repo;
  final BackupInspection _inspection;
  RestoreMode? lastChosenMode;

  @override
  Future<BackupInspection> inspectBackupZip(File zipFile) async {
    return _inspection;
  }

  @override
  Future<BackupRestoreResult> restoreBackup({
    required BackupInspection inspection,
    required RestoreMode mode,
  }) async {
    lastChosenMode = mode;
    if (mode == RestoreMode.replaceExisting) {
      _repo._items = inspection.importedMembers;
      return BackupRestoreResult(
        restoredCount: inspection.importedMembers.length,
        skippedDuplicates: 0,
        photosRestored: 0,
      );
    }
    _repo._items = [..._repo._items, ...inspection.nonDuplicateMembers];
    return BackupRestoreResult(
      restoredCount: inspection.nonDuplicateMembers.length,
      skippedDuplicates: inspection.duplicateCount,
      photosRestored: 0,
    );
  }
}

void main() {
  final now = DateTime.utc(2026, 2, 1);

  testWidgets('BackupRestoreScreen asks before replacing existing data',
      (tester) async {
    final existingMember = Member(
      id: 'local-1',
      fullName: 'Amina Rahman',
      gender: Gender.female,
      createdAt: now,
      updatedAt: now,
    );
    final incomingDuplicate = existingMember;
    final incomingNew = Member(
      id: 'new-2',
      fullName: 'Zara Rahman',
      gender: Gender.female,
      motherId: 'local-1',
      createdAt: now,
      updatedAt: now,
    );

    final repo = _InMemoryRepo([existingMember]);
    final provider = FamilyProvider(repository: repo);
    await provider.loadFamilyData();

    final fakeBackupService = _FakeBackupService(
      repo,
      BackupInspection(
        importedMembers: [incomingDuplicate, incomingNew],
        nonDuplicateMembers: [incomingNew],
        photoBytesByMemberId: const {},
        photoExtensionsByMemberId: const {},
        duplicateIdRemap: const {'local-1': 'local-1'},
        duplicateCount: 1,
        existingLocalCount: 1,
        exportedAt: now,
      ),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<FamilyProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: BackupRestoreScreen(
            backupService: fakeBackupService,
            pickZipFileOverride: () async => File('mock_backup.zip'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 member • 0 photos ready'), findsOneWidget);

    final selectZipButton = find.text('Select Backup ZIP');
    await tester.ensureVisible(selectZipButton);
    await tester.pumpAndSettle();
    await tester.tap(selectZipButton);
    await tester.pumpAndSettle();

    // First confirmation explains existing data and duplicate count.
    expect(find.text('Restore Backup?'), findsOneWidget);
    expect(
      find.textContaining('This device already has 1 saved member'),
      findsOneWidget,
    );
    expect(find.text('Merge (Skip Duplicates)'), findsOneWidget);

    // Choose Replace Existing -> second confirmation dialog must appear.
    await tester.tap(find.text('Replace Existing'));
    await tester.pumpAndSettle();

    expect(find.text('Replace Existing Family Data?'), findsOneWidget);
    await tester.tap(find.text('Yes, Replace All'));
    await tester.pumpAndSettle();

    expect(fakeBackupService.lastChosenMode, RestoreMode.replaceExisting);
    expect(find.text('Restored 2 members and 0 photos.'), findsOneWidget);
    expect(find.text('2 members • 0 photos ready'), findsOneWidget);
  });
}
