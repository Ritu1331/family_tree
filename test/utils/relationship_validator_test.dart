import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/utils/relationship_validator.dart';

void main() {
  final now = DateTime.utc(2026, 1, 1);

  Member makeMember(
    String id, {
    String name = 'Test Person',
    String? fatherId,
    String? motherId,
    List<String> spouseIds = const [],
    DateTime? dob,
    DateTime? dod,
  }) {
    return Member(
      id: id,
      fullName: name,
      fatherId: fatherId,
      motherId: motherId,
      spouseIds: spouseIds,
      dateOfBirth: dob,
      dateOfDeath: dod,
      createdAt: now,
      updatedAt: now,
    );
  }

  group('RelationshipValidator', () {
    test('rejects blank name and death before birth', () {
      final invalid = makeMember(
        '1',
        name: '   ',
        dob: DateTime(2000, 5, 1),
        dod: DateTime(1999, 5, 1),
      );

      final result = RelationshipValidator.validateMember(
        member: invalid,
        existingMembers: const [],
      );

      expect(result.isValid, isFalse);
      expect(result.errors.length, 2);
    });

    test('rejects self-parenting and identical father/mother', () {
      final parent = makeMember('p1', name: 'Parent');
      final candidate = makeMember(
        'c1',
        name: 'Child',
        fatherId: 'p1',
        motherId: 'p1',
      );

      final result = RelationshipValidator.validateMember(
        member: candidate,
        existingMembers: [parent],
      );

      expect(result.isValid, isFalse);
      expect(
        result.firstError,
        contains('Father and mother cannot be the same person'),
      );
    });

    test('rejects circular parent-descendant relationships', () {
      final grandparent = makeMember('gp', name: 'Grandparent');
      final parent = makeMember('p', name: 'Parent', fatherId: 'gp');
      final child = makeMember('c', name: 'Child', fatherId: 'p');

      // Attempt to make Grandparent's father be Child (creates cycle gp -> p -> c -> gp).
      final editedGrandparent = grandparent.copyWith(fatherId: 'c');

      final result = RelationshipValidator.validateMember(
        member: editedGrandparent,
        existingMembers: [grandparent, parent, child],
      );

      expect(result.isValid, isFalse);
      expect(result.firstError, contains('Circular relationship'));
    });

    test('accepts valid multi-generation member update', () {
      final father = makeMember('f', name: 'Father');
      final mother = makeMember('m', name: 'Mother', spouseIds: const ['f']);
      final child = makeMember(
        'c',
        name: 'Child',
        fatherId: 'f',
        motherId: 'm',
      );

      final result = RelationshipValidator.validateMember(
        member: child,
        existingMembers: [father, mother],
      );

      expect(result.isValid, isTrue);
    });
  });
}
