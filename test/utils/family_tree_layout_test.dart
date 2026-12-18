import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/utils/family_tree_layout.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);

  Member makeMember(
    String id, {
    String? name,
    Gender gender = Gender.unknown,
    String? fatherId,
    String? motherId,
    List<String> spouseIds = const [],
  }) {
    return Member(
      id: id,
      fullName: name ?? 'Member $id',
      gender: gender,
      fatherId: fatherId,
      motherId: motherId,
      spouseIds: spouseIds,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('FamilyTreeLayoutEngine', () {
    test('returns empty layout when no members exist', () {
      final layout = FamilyTreeLayoutEngine.computeTraditionalLayout(const []);
      expect(layout.nodes, isEmpty);
      expect(layout.totalGenerations, 0);
    });

    test('aligns parentless spouse with partner generation and computes edges',
        () {
      final grandpa = makeMember('gp', name: 'Grandpa', gender: Gender.male);
      final father = makeMember(
        'f',
        name: 'Father',
        gender: Gender.male,
        fatherId: 'gp',
        spouseIds: const ['m'],
      );
      // Mother has no recorded parents, but is married to Father (Gen 1).
      final mother = makeMember(
        'm',
        name: 'Mother',
        gender: Gender.female,
        spouseIds: const ['f'],
      );
      final child1 = makeMember(
        'c1',
        name: 'Child One',
        fatherId: 'f',
        motherId: 'm',
      );
      final child2 = makeMember(
        'c2',
        name: 'Child Two',
        fatherId: 'f',
        motherId: 'm',
      );

      final levels = FamilyTreeLayoutEngine.computeAlignedGenerations(
        [grandpa, father, mother, child1, child2],
      );

      expect(levels['gp'], 0);
      expect(levels['f'], 1);
      expect(levels['m'], 1);
      expect(levels['c1'], 2);
      expect(levels['c2'], 2);

      final layout = FamilyTreeLayoutEngine.computeTraditionalLayout(
        [grandpa, father, mother, child1, child2],
      );

      expect(layout.totalGenerations, 3);
      expect(layout.nodes.length, 5);
      expect(layout.spouseEdges.length, 1);
      expect(layout.parentChildEdges.length, 2);

      // Verify no member cards overlap each other.
      for (var i = 0; i < layout.nodes.length; i++) {
        for (var j = i + 1; j < layout.nodes.length; j++) {
          expect(
            layout.nodes[i].rect.overlaps(layout.nodes[j].rect),
            isFalse,
          );
        }
      }
    });
  });
}
