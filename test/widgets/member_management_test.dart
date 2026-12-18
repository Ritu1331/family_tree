import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/main.dart';
import 'package:my_family/models/family_stats.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/models/relationship.dart';
import 'package:my_family/providers/family_provider.dart';
import 'package:my_family/repositories/family_repository.dart';
import 'package:my_family/utils/generation_calculator.dart';
import 'package:my_family/utils/relationship_validator.dart';

/// Fast in-memory repository for deterministic widget tests without FFI isolates.
class _InMemoryFamilyRepository extends FamilyRepository {
  final Map<String, Member> _members = {};

  void seed(List<Member> initial) {
    for (final member in initial) {
      _members[member.id] = member;
    }
  }

  @override
  Future<List<Member>> getAllMembers() async {
    final list = _members.values.toList()
      ..sort(
        (a, b) => a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
      );
    return list;
  }

  @override
  Future<Member?> getMemberById(String id) async => _members[id];

  @override
  Future<FamilyStats> getFamilyStats() async {
    final all = await getAllMembers();
    if (all.isEmpty) return const FamilyStats.empty();
    return FamilyStats(
      totalMembers: all.length,
      totalGenerations: GenerationCalculator.calculateTotalGenerations(all),
      livingMembers: all.where((m) => m.isLiving).length,
      photosCount: all.where((m) => m.hasPhoto).length,
    );
  }

  @override
  Future<void> saveMember(
    Member member, {
    List<String>? childIds,
  }) async {
    final existing = await getAllMembers();
    final validation = RelationshipValidator.validateMember(
      member: member,
      existingMembers: existing,
      childIds: childIds ?? const [],
    );
    if (!validation.isValid) {
      throw FamilyValidationException(validation.errors);
    }

    _members[member.id] = member;

    // Keep symmetric spouse links in sync.
    for (final entry in _members.entries.toList()) {
      if (entry.key == member.id) continue;
      final other = entry.value;
      final shouldLink = member.spouseIds.contains(other.id);
      final hasLink = other.spouseIds.contains(member.id);
      if (shouldLink && !hasLink) {
        _members[other.id] = other.copyWith(
          spouseIds: [...other.spouseIds, member.id],
        );
      } else if (!shouldLink && hasLink) {
        _members[other.id] = other.copyWith(
          spouseIds: other.spouseIds.where((id) => id != member.id).toList(),
        );
      }
    }

    if (childIds != null) {
      final targetIds = childIds.toSet();
      final isMother = member.gender == Gender.female;
      for (final entry in _members.entries.toList()) {
        final item = entry.value;
        if (targetIds.contains(item.id)) {
          _members[item.id] = item.copyWith(
            fatherId: isMother
                ? (item.fatherId == member.id ? null : item.fatherId)
                : member.id,
            clearFatherId: isMother && item.fatherId == member.id,
            motherId: isMother
                ? member.id
                : (item.motherId == member.id ? null : item.motherId),
            clearMotherId: !isMother && item.motherId == member.id,
          );
        } else if (item.fatherId == member.id || item.motherId == member.id) {
          _members[item.id] = item.copyWith(
            clearFatherId: item.fatherId == member.id,
            clearMotherId: item.motherId == member.id,
          );
        }
      }
    }
  }

  @override
  Future<MemberRelationships> getRelationshipsFor(String memberId) async {
    final target = _members[memberId];
    if (target == null) return const MemberRelationships();
    final all = _members.values.toList();

    return MemberRelationships(
      father: target.fatherId != null ? _members[target.fatherId] : null,
      mother: target.motherId != null ? _members[target.motherId] : null,
      spouses: target.spouseIds
          .map((id) => _members[id])
          .whereType<Member>()
          .toList(),
      children: all
          .where((m) => m.fatherId == memberId || m.motherId == memberId)
          .toList(),
      siblings: all.where((m) {
        if (m.id == memberId) return false;
        return (target.fatherId != null && m.fatherId == target.fatherId) ||
            (target.motherId != null && m.motherId == target.motherId);
      }).toList(),
    );
  }

  @override
  Future<void> deleteMember(String memberId) async {
    _members.remove(memberId);
    for (final entry in _members.entries.toList()) {
      final m = entry.value;
      _members[entry.key] = m.copyWith(
        clearFatherId: m.fatherId == memberId,
        clearMotherId: m.motherId == memberId,
        spouseIds: m.spouseIds.where((id) => id != memberId).toList(),
      );
    }
  }
}

void main() {
  testWidgets('supports adding, searching, viewing, editing, and deleting members',
      (tester) async {
    final now = DateTime.utc(2026, 1, 1);
    final repo = _InMemoryFamilyRepository()
      ..seed([
        Member(
          id: 'p-1',
          fullName: 'Amina Rahman',
          gender: Gender.female,
          birthplace: 'Lahore',
          createdAt: now,
          updatedAt: now,
        ),
        Member(
          id: 'p-2',
          fullName: 'Tariq Rahman',
          gender: Gender.male,
          dateOfDeath: DateTime(2019, 8, 10),
          createdAt: now,
          updatedAt: now,
        ),
      ]);

    final provider = FamilyProvider(repository: repo);
    await provider.loadFamilyData();

    await tester.pumpWidget(MyFamilyApp(providerOverride: provider));
    await tester.pumpAndSettle();

    // Navigate to Members tab.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Members'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Amina Rahman'), findsOneWidget);
    expect(find.text('Tariq Rahman'), findsOneWidget);

    // Search filters list.
    await tester.enterText(find.byType(TextField), 'Amina');
    await tester.pumpAndSettle();
    expect(find.text('Amina Rahman'), findsOneWidget);
    expect(find.text('Tariq Rahman'), findsNothing);

    // Clear search and tap Add Member FAB.
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Add Family Member'), findsOneWidget);

    // Validate empty name is rejected.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(
      find.text("Please enter the member's full name."),
      findsOneWidget,
    );

    // Fill name and save new member.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name *'),
      'Zara Rahman',
    );
    await tester.tap(find.text('Female'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Zara Rahman'), findsOneWidget);

    // Open Zara's profile, edit location, and then delete.
    await tester.tap(find.text('Zara Rahman'));
    await tester.pumpAndSettle();
    expect(find.text('Member Profile'), findsOneWidget);
    expect(find.text('Unknown'), findsWidgets);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Edit Member'), findsOneWidget);
    final locationField =
        find.widgetWithText(TextFormField, 'Current Location');
    await tester.scrollUntilVisible(
      locationField,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(locationField, 'Karachi');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Karachi'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Karachi'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Delete Member?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Zara Rahman'), findsNothing);
    expect(find.text('Amina Rahman'), findsOneWidget);
  });
}
