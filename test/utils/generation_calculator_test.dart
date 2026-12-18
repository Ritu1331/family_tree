import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/utils/generation_calculator.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);

  Member makeMember(String id, {String? fatherId, String? motherId}) {
    return Member(
      id: id,
      fullName: 'Member $id',
      fatherId: fatherId,
      motherId: motherId,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('GenerationCalculator', () {
    test('returns 0 for empty list and 1 for single member', () {
      expect(GenerationCalculator.calculateTotalGenerations(const []), 0);
      expect(
        GenerationCalculator.calculateTotalGenerations([makeMember('1')]),
        1,
      );
    });

    test('counts multi-generation lineages accurately', () {
      final members = [
        makeMember('gp1'),
        makeMember('gp2'),
        makeMember('p1', fatherId: 'gp1', motherId: 'gp2'),
        makeMember('c1', fatherId: 'p1'),
        makeMember('gc1', motherId: 'c1'),
      ];

      expect(GenerationCalculator.calculateTotalGenerations(members), 4);
      final levels = GenerationCalculator.assignGenerationLevels(members);
      expect(levels['gp1'], 0);
      expect(levels['p1'], 1);
      expect(levels['c1'], 2);
      expect(levels['gc1'], 3);
    });

    test('handles cyclic references without infinite recursion', () {
      final members = [
        makeMember('a', fatherId: 'b'),
        makeMember('b', fatherId: 'a'),
      ];

      expect(
        GenerationCalculator.calculateTotalGenerations(members),
        greaterThan(0),
      );
    });
  });
}
