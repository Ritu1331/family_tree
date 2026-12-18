import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/database/database_helper.dart';
import 'package:my_family/main.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/providers/family_provider.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/services/photo_storage_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late DatabaseHelper dbHelper;
  late FamilyRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('my_family_widget_test_');
    dbHelper = DatabaseHelper(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: p.join(tempDir.path, 'widget_test.db'),
    );
    repository = FamilyRepository(
      databaseHelper: dbHelper,
      photoStorageService: PhotoStorageService(rootDirectoryOverride: tempDir),
    );
  });

  tearDown(() async {
    await dbHelper.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('Home dashboard displays live SQLite counts and quick actions',
      (tester) async {
    final provider = FamilyProvider(repository: repository);

    // sqflite_common_ffi communicates with a real worker isolate, so database
    // calls must run in tester.runAsync rather than FakeAsync.
    await tester.runAsync(() async {
      final now = DateTime.utc(2026, 2, 1);
      await repository.saveMember(
        Member(
          id: 'root-1',
          fullName: 'Ibrahim Khan',
          gender: Gender.male,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await provider.loadFamilyData();
    });

    await tester.pumpWidget(MyFamilyApp(providerOverride: provider));
    await tester.pumpAndSettle();

    expect(find.text('MyFamily'), findsOneWidget);
    expect(find.text('Total Family Members'), findsOneWidget);
    expect(find.text('Total Generations'), findsOneWidget);
    expect(find.text('Add Member'), findsOneWidget);
    expect(find.text('View Family Tree'), findsOneWidget);
    expect(find.text('Members'), findsWidgets);
    expect(find.text('Export'), findsOneWidget);
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('PDF'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Ibrahim Khan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ibrahim Khan'), findsOneWidget);

    // Tap Settings in bottom navigation bar.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Settings'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Local Storage Summary'), findsOneWidget);
  });
}
