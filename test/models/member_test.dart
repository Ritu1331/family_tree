import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/member.dart';

void main() {
  group('Member', () {
    final now = DateTime.utc(2026, 1, 15, 10, 30);

    test('serializes and deserializes DB map and JSON accurately', () {
      final member = Member(
        id: 'm-1',
        fullName: 'Amina Rahman',
        gender: Gender.female,
        dateOfBirth: DateTime(1965, 4, 12),
        dateOfDeath: DateTime(2020, 11, 3),
        birthplace: 'Lahore',
        currentLocation: 'Karachi',
        biography: 'Beloved grandmother and educator.',
        photoPath: '/data/user/0/com.myfamily.app/app_flutter/member_photos/m-1.jpg',
        fatherId: 'm-0',
        motherId: 'm-00',
        spouseIds: const ['m-2'],
        createdAt: now,
        updatedAt: now,
      );

      final dbMap = member.toDbMap();
      expect(dbMap['id'], 'm-1');
      expect(dbMap['full_name'], 'Amina Rahman');
      expect(dbMap['gender'], 'female');
      expect(dbMap['date_of_birth'], '1965-04-12');
      expect(dbMap['date_of_death'], '2020-11-03');
      expect(dbMap.containsKey('spouse_ids'), isFalse);

      final fromDb = Member.fromDbMap(dbMap, spouseIds: const ['m-2']);
      expect(fromDb, equals(member));

      final fromJson = Member.fromJson(member.toJson());
      expect(fromJson, equals(member));
    });

    test('computes initials and age properly', () {
      final living = Member(
        id: 'm-2',
        fullName: 'Tariq Ali Khan',
        gender: Gender.male,
        dateOfBirth: DateTime(1990, 6, 10),
        createdAt: now,
        updatedAt: now,
      );

      expect(living.initials, 'TK');
      expect(living.isLiving, isTrue);
      expect(
        living.calculateAge(referenceDate: DateTime(2026, 6, 9)),
        35,
      );
      expect(
        living.calculateAge(referenceDate: DateTime(2026, 6, 10)),
        36,
      );
    });

    test('copyWith clears nullable fields when clear flags are set', () {
      final original = Member(
        id: 'm-3',
        fullName: 'Sara',
        fatherId: 'f-1',
        photoPath: '/tmp/photo.jpg',
        createdAt: now,
        updatedAt: now,
      );

      final updated = original.copyWith(
        clearFatherId: true,
        clearPhotoPath: true,
      );

      expect(updated.fatherId, isNull);
      expect(updated.photoPath, isNull);
      expect(updated.fullName, 'Sara');
    });
  });
}
