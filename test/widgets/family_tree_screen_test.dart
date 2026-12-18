import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/main.dart';
import 'package:my_family/models/family_stats.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/models/relationship.dart';
import 'package:my_family/providers/family_provider.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/utils/generation_calculator.dart';
import 'package:my_family/widgets/quick_action_card.dart';
import 'package:my_family/widgets/tree_member_card.dart';

class _TreeTestRepository extends FamilyRepository {
  _TreeTestRepository(this._items);

  final List<Member> _items;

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

  @override
  Future<MemberRelationships> getRelationshipsFor(String memberId) async {
    final byId = <String, Member>{for (final m in _items) m.id: m};
    final target = byId[memberId];
    if (target == null) return const MemberRelationships();
    return MemberRelationships(
      father: target.fatherId != null ? byId[target.fatherId] : null,
      mother: target.motherId != null ? byId[target.motherId] : null,
      spouses: target.spouseIds
          .map((id) => byId[id])
          .whereType<Member>()
          .toList(),
      children: _items
          .where((m) => m.fatherId == memberId || m.motherId == memberId)
          .toList(),
    );
  }
}

void main() {
  final now = DateTime.utc(2026, 1, 1);

  testWidgets('Tree tab renders empty state when no members exist',
      (tester) async {
    final provider = FamilyProvider(repository: _TreeTestRepository(const []));
    await provider.loadFamilyData();

    await tester.pumpWidget(MyFamilyApp(providerOverride: provider));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Tree'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No Family Tree Yet'), findsOneWidget);
    expect(find.text('Add First Member'), findsOneWidget);
  });

  testWidgets('Traditional and Interactive tree modes display lineage and navigate',
      (tester) async {
    final members = [
      Member(
        id: 'gp-1',
        fullName: 'Yusuf Khan',
        gender: Gender.male,
        dateOfBirth: DateTime(1940, 1, 1),
        createdAt: now,
        updatedAt: now,
      ),
      Member(
        id: 'f-1',
        fullName: 'Tariq Khan',
        gender: Gender.male,
        fatherId: 'gp-1',
        spouseIds: const ['m-1'],
        dateOfBirth: DateTime(1970, 5, 10),
        createdAt: now,
        updatedAt: now,
      ),
      Member(
        id: 'm-1',
        fullName: 'Sadia Khan',
        gender: Gender.female,
        spouseIds: const ['f-1'],
        dateOfBirth: DateTime(1972, 8, 20),
        createdAt: now,
        updatedAt: now,
      ),
      Member(
        id: 'c-1',
        fullName: 'Zara Khan',
        gender: Gender.female,
        fatherId: 'f-1',
        motherId: 'm-1',
        dateOfBirth: DateTime(2000, 3, 15),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final provider = FamilyProvider(repository: _TreeTestRepository(members));
    await provider.loadFamilyData();

    await tester.pumpWidget(MyFamilyApp(providerOverride: provider));
    await tester.pumpAndSettle();

    // Open Tree tab via Home quick action "View Family Tree".
    final treeQuickAction =
        find.widgetWithText(QuickActionCard, 'View Family Tree');
    await tester.scrollUntilVisible(
      treeQuickAction,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(treeQuickAction);
    await tester.pumpAndSettle();
    await tester.tap(treeQuickAction);
    await tester.pumpAndSettle();

    // Traditional mode is active by default.
    expect(find.text('Traditional'), findsOneWidget);
    expect(find.text('Interactive'), findsOneWidget);
    expect(find.text('Yusuf Khan'), findsOneWidget);
    expect(find.text('Tariq Khan'), findsOneWidget);
    expect(find.text('Sadia Khan'), findsOneWidget);
    expect(find.text('Zara Khan'), findsOneWidget);

    // Switch to Interactive mode.
    await tester.tap(find.text('Interactive'));
    await tester.pumpAndSettle();

    expect(find.text('Focus: Yusuf Khan'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Gen 2'), findsOneWidget);

    // Navigate to Generation 2.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Gen 2'));
    await tester.pumpAndSettle();

    expect(find.text('Focus: Tariq Khan'), findsOneWidget);
    expect(find.text('Sadia Khan'), findsOneWidget);
    expect(find.text('Zara Khan'), findsOneWidget);

    // Tapping a card opens the Member Profile screen.
    await tester.tap(find.widgetWithText(TreeMemberCard, 'Tariq Khan'));
    await tester.pumpAndSettle();
    expect(find.text('Member Profile'), findsOneWidget);
  });
}
