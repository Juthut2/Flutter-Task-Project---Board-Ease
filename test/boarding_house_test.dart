import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';

void main() {
  group('HouseRules', () {
    test('defaults match the Phase 0 migration values', () {
      const rules = HouseRules();

      expect(rules.advanceMonths, 1);
      expect(rules.depositMonths, 1);
      expect(rules.dueDay, 5);
      expect(rules.graceDays, 3);
      expect(rules.lateFee, 0);
      expect(rules.policyNote, isEmpty);
      expect(rules.isValid, isTrue);
    });

    test('move-in cost is advance rent plus deposit', () {
      const rules = HouseRules(advanceMonths: 2, depositMonths: 1);

      expect(rules.moveInCost(5000), 15000);
      expect(rules.moveInCost(0), 0);
      expect(
        const HouseRules(advanceMonths: 0, depositMonths: 0).moveInCost(5000),
        0,
      );
    });

    test('missing or malformed stored rules fall back to defaults', () {
      final fromNull = HouseRules.fromMap(null);
      final fromString = HouseRules.fromMap('invalid');

      expect(fromNull.advanceMonths, 1);
      expect(fromString.dueDay, 5);
    });

    test('round trips every policy field', () {
      const rules = HouseRules(
        advanceMonths: 2,
        depositMonths: 3,
        dueDay: 10,
        graceDays: 7,
        lateFee: 250,
        policyNote: 'Rent is due every 10th.',
      );

      final restored = HouseRules.fromMap(rules.toMap());

      expect(restored.advanceMonths, 2);
      expect(restored.depositMonths, 3);
      expect(restored.dueDay, 10);
      expect(restored.graceDays, 7);
      expect(restored.lateFee, 250);
      expect(restored.policyNote, 'Rent is due every 10th.');
      expect(restored.isValid, isTrue);
    });

    test('validation rejects values outside the allowed policy ranges', () {
      expect(const HouseRules(advanceMonths: 4).isValid, isFalse);
      expect(const HouseRules(depositMonths: 4).isValid, isFalse);
      expect(const HouseRules(dueDay: 0).isValid, isFalse);
      expect(const HouseRules(dueDay: 29).isValid, isFalse);
      expect(const HouseRules(graceDays: 16).isValid, isFalse);
      expect(const HouseRules(lateFee: -1).isValid, isFalse);
      expect(HouseRules(policyNote: 'x' * 501).isValid, isFalse);
    });
  });

  group('BoardingHouse', () {
    test('round trips a complete house and address', () {
      final house = BoardingHouse(
        id: 'owner-1',
        ownerId: 'owner-1',
        name: 'Rosalada Boarding House',
        description: 'Quiet rooms near the campus.',
        contactPhone: '09171234567',
        province: 'Laguna',
        city: 'Santa Rosa',
        barangay: 'Balibago',
        street: '12 Mabini Street',
        photoUrl: 'https://res.cloudinary.com/demo/house.jpg',
        rules: const HouseRules(
          advanceMonths: 2,
          depositMonths: 1,
          dueDay: 10,
          graceDays: 5,
          lateFee: 100,
          policyNote: 'No smoking.',
        ),
        createdAt: DateTime(2026, 12, 1),
        setupComplete: true,
      );

      final map = house.toMap();
      final restored = BoardingHouse.fromMap('owner-1', map);

      expect(house.houseId, 'owner-1');
      expect(house.hasRequiredDetails, isTrue);
      expect(house.isValid, isTrue);
      expect(house.fullAddress, contains('Balibago'));
      expect(house.moveInCost(5000), 15000);
      expect(map['rules'], isA<Map<String, dynamic>>());
      expect(map['createdAt'], isA<Object>());
      expect(restored.ownerId, 'owner-1');
      expect(restored.name, house.name);
      expect(restored.rules.depositMonths, 1);
      expect(restored.setupComplete, isTrue);
      expect(restored.photoUrl, house.photoUrl);
    });

    test('a migrated house can be read before onboarding is complete', () {
      final restored = BoardingHouse.fromMap('owner-1', <String, dynamic>{
        'ownerId': 'owner-1',
        'name': '',
        'description': '',
        'contactPhone': '09171234567',
        'province': 'Laguna',
        'city': 'Santa Rosa',
        'barangay': 'Balibago',
        'street': '',
        'photoUrl': null,
        'rules': <String, dynamic>{
          'advanceMonths': 1,
          'depositMonths': 1,
          'dueDay': 5,
          'graceDays': 3,
          'lateFee': 0,
          'policyNote': '',
        },
        'createdAt': DateTime(2026, 12, 1),
        'setupComplete': false,
      });

      expect(restored.ownerId, 'owner-1');
      expect(restored.name, isEmpty);
      expect(restored.setupComplete, isFalse);
      expect(restored.rules.moveInCost(2000), 4000);
    });

    test('a house document ID is separate from its owner', () {
      final house = BoardingHouse(
        id: 'auto-house-1',
        ownerId: 'owner-1',
        name: 'Rosalada Boarding House',
        contactPhone: '09171234567',
        province: 'Laguna',
        city: 'Santa Rosa',
        barangay: 'Balibago',
        street: '12 Mabini Street',
        rules: const HouseRules(advanceMonths: 2, depositMonths: 1),
        createdAt: DateTime(2026, 12, 1),
        setupComplete: true,
      );

      final map = house.toMap();
      final restored = BoardingHouse.fromMap('auto-house-1', map);

      expect(house.houseId, 'auto-house-1');
      expect(house.ownerId, 'owner-1');
      expect(map['houseId'], 'auto-house-1');
      expect(map['ownerId'], 'owner-1');
      expect(map['houseRules'], isA<Map<String, dynamic>>());
      expect(map['rules'], equals(map['houseRules']));
      expect(restored.houseId, 'auto-house-1');
      expect(restored.ownerId, 'owner-1');
      expect(restored.isVisibleToTenants, isTrue);
      expect(house.copyWith(isActive: false).isVisibleToTenants, isFalse);
    });

    test('migration metadata round-trips through a normal house save', () {
      final house = BoardingHouse(
        id: 'auto-house-1',
        ownerId: 'owner-1',
        createdAt: DateTime(2026, 12, 1),
        migration: <String, dynamic>{
          'source': 'phase0',
          'needsReview': true,
          'reviewReasons': <String>['house_name_needs_owner_input'],
        },
        migrationVersion: 1,
        needsReview: true,
        reviewReasons: const <String>['house_name_needs_owner_input'],
      );

      final map = house.toMap();
      final restored = BoardingHouse.fromMap('auto-house-1', map);

      expect(map['migrationVersion'], 1);
      expect(map['needsReview'], isTrue);
      expect(restored.migration?['source'], 'phase0');
      expect(restored.migrationVersion, 1);
      expect(restored.needsReview, isTrue);
      expect(restored.reviewReasons, <String>['house_name_needs_owner_input']);
      expect(
        restored.copyWith(name: 'Updated name').migration?['source'],
        'phase0',
      );
    });

    test('copyWith can clear an optional photo', () {
      final house = BoardingHouse(
        id: 'owner-1',
        ownerId: 'owner-1',
        photoUrl: 'https://res.cloudinary.com/demo/house.jpg',
        createdAt: DateTime(2026, 12, 1),
      );

      expect(house.copyWith(clearPhoto: true).photoUrl, isNull);
      expect(house.copyWith(name: 'New name').name, 'New name');
    });

    test('a house without a name, phone, or address is incomplete', () {
      final house = BoardingHouse(
        id: 'owner-1',
        ownerId: 'owner-1',
        createdAt: DateTime(2026, 12, 1),
      );

      expect(house.hasRequiredDetails, isFalse);
      expect(house.isValid, isFalse);
      expect(house.copyWith(name: '  ').hasRequiredDetails, isFalse);
      expect(
        house
            .copyWith(
              name: 'Rosalada Boarding House',
              contactPhone: '09171234567',
              province: 'Laguna',
              city: 'Santa Rosa',
              barangay: 'Balibago',
              street: '12 Mabini Street',
            )
            .isValid,
        isTrue,
      );
    });
  });
}
