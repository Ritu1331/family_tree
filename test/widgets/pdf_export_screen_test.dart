import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/family_stats.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/providers/family_provider.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/screens/pdf_export_screen.dart';
import 'package:my_family/utils/app_theme.dart';
import 'package:my_family/utils/generation_calculator.dart';
import 'package:provider/provider.dart';

class _PdfTestRepository extends FamilyRepository {
  _PdfTestRepository(this._items);

  final List<Member> _items;

  @override
  Future<List<Member>> getAllMembers() async => _items;

  @override
  Future<FamilyStats> getFamilyStats() async {
    return FamilyStats(
      totalMembers: _items.length,
      totalGenerations: GenerationCalculator.calculateTotalGenerations(_items),
      livingMembers: _items.where((m) => m.isLiving).length,
      photosCount: _items.where((m) => m.hasPhoto).length,
    );
  }
}

void main() {
  final now = DateTime.utc(2026, 1, 1);

  testWidgets('PdfExportScreen shows empty guidance when no members exist',
      (tester) async {
    final provider = FamilyProvider(repository: _PdfTestRepository(const []));
    await provider.loadFamilyData();

    await tester.pumpWidget(
      ChangeNotifierProvider<FamilyProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PdfExportScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Family Data to Export'), findsOneWidget);
  });

  testWidgets('PdfExportScreen generates PDF and shows save/share actions',
      (tester) async {
    final members = [
      Member(
        id: 'f-1',
        fullName: 'Tariq Khan',
        gender: Gender.male,
        createdAt: now,
        updatedAt: now,
      ),
      Member(
        id: 'c-1',
        fullName: 'Zara Khan',
        gender: Gender.female,
        fatherId: 'f-1',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final provider = FamilyProvider(repository: _PdfTestRepository(members));
    await provider.loadFamilyData();

    await tester.pumpWidget(
      ChangeNotifierProvider<FamilyProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: PdfExportScreen(
            previewBuilder: (_, bytes) => Center(
              child: Text('Preview ready (${bytes.length} bytes)'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 members • 2 generations • 0 photos included'),
        findsOneWidget);
    expect(find.textContaining('Preview ready ('), findsOneWidget);
    expect(find.text('Save / Print'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
  });
}
