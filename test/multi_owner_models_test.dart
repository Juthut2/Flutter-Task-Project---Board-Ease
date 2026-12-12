import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';

void main() {
  const snapshot = TenantSnapshot(
    name: 'Maria Santos',
    phone: '09171234567',
    photoUrl: 'https://res.cloudinary.com/demo/maria.jpg',
  );

  Room room({
    String houseId = '',
    TenantSnapshot tenantSnapshot = const TenantSnapshot(),
  }) {
    return Room(
      id: 'room-1',
      ownerId: 'owner-1',
      houseId: houseId,
      name: 'Sunny Studio',
      description: 'A bright studio near the campus.',
      monthlyRate: 4500,
      deposit: 4500,
      capacity: 2,
      status: RoomStatus.occupied,
      tenantId: 'tenant-1',
      tenantSnapshot: tenantSnapshot,
      createdAt: DateTime(2026, 11, 21),
    );
  }

  group('TenantSnapshot', () {
    test('writes only populated snapshot fields', () {
      const empty = TenantSnapshot();
      final full = snapshot.toMap();

      expect(empty.toMap(), isEmpty);
      expect(full['tenantName'], 'Maria Santos');
      expect(full['tenantPhone'], '09171234567');
      expect(full['tenantPhotoUrl'], contains('cloudinary'));
    });

    test('reads missing and null values safely', () {
      final restored = TenantSnapshot.fromMap(<String, dynamic>{
        'tenantName': '  Ana Cruz  ',
        'tenantPhone': null,
        'tenantPhotoUrl': '',
      });

      expect(restored.name, 'Ana Cruz');
      expect(restored.phone, isEmpty);
      expect(restored.photoUrl, isNull);
      expect(restored.isEmpty, isFalse);
    });

    test('builds a trimmed public snapshot from a signed-in tenant', () {
      final snapshot = TenantSnapshot.fromUser(
        AppUser(
          uid: 'tenant-1',
          name: '  Maria Santos  ',
          email: 'maria@example.com',
          phone: ' 09171234567 ',
          role: UserRole.tenant,
          createdAt: DateTime(2026),
          photoUrl: 'https://res.cloudinary.com/demo/maria.jpg',
        ),
      );

      expect(snapshot.name, 'Maria Santos');
      expect(snapshot.phone, '09171234567');
      expect(snapshot.photoUrl, contains('cloudinary'));

      final withoutPhoto = TenantSnapshot.fromUser(
        AppUser(
          uid: 'tenant-2',
          name: 'Ana Cruz',
          email: 'ana@example.com',
          role: UserRole.tenant,
          createdAt: DateTime(2026),
          photoUrl: '   ',
        ),
      );

      expect(withoutPhoto.photoUrl, isNull);
    });
  });

  group('Room ownership and snapshots', () {
    test('a legacy room without houseId falls back to its owner', () {
      final restored = Room.fromMap('room-1', <String, dynamic>{
        'ownerId': 'owner-1',
        'name': 'Legacy Room',
        'description': 'Migrated room.',
        'monthlyRate': 2000,
        'deposit': 2000,
        'capacity': 1,
        'status': 'available',
        'province': 'Laguna',
        'city': 'Santa Rosa',
        'barangay': 'Balibago',
        'street': '1 Mabini Street',
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1)),
      });

      expect(restored.houseId, 'owner-1');
      expect(restored.effectiveHouseId, 'owner-1');
    });

    test('new room maps always write the houseId', () {
      final map = room().toMap();

      expect(map['houseId'], 'owner-1');
      expect(map['ownerId'], 'owner-1');
    });

    test('room snapshots round trip without changing tenantId', () {
      final map = room(houseId: 'owner-1', tenantSnapshot: snapshot).toMap();
      final restored = Room.fromMap('room-1', map);

      expect(map['tenantName'], 'Maria Santos');
      expect(map['tenantPhone'], '09171234567');
      expect(restored.tenantId, 'tenant-1');
      expect(restored.tenantName, 'Maria Santos');
      expect(restored.tenantPhotoUrl, contains('cloudinary'));
    });

    test('a room without snapshots does not write empty snapshot keys', () {
      final map = room(houseId: 'owner-1').toMap();

      expect(map.containsKey('tenantName'), isFalse);
      expect(map.containsKey('tenantPhone'), isFalse);
      expect(map.containsKey('tenantPhotoUrl'), isFalse);
    });
  });

  group('Related records', () {
    test('reservation houseId and snapshots round trip', () {
      final reservation = Reservation(
        id: 'reservation-1',
        roomId: 'room-1',
        houseId: 'owner-1',
        tenantId: 'tenant-1',
        tenantSnapshot: snapshot,
        status: ReservationStatus.approved,
        moveInDate: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 11, 1),
      );

      final map = reservation.toMap();
      final restored = Reservation.fromMap('reservation-1', map);

      expect(map['houseId'], 'owner-1');
      expect(map['tenantName'], 'Maria Santos');
      expect(restored.houseId, 'owner-1');
      expect(restored.tenantId, 'tenant-1');
      expect(restored.tenantPhone, '09171234567');
      expect(restored.status, ReservationStatus.approved);
      expect(restored.moveInDate, DateTime(2026, 12, 1));
    });

    test('reservation without a houseId omits it instead of writing empty', () {
      final map = Reservation(
        roomId: 'room-1',
        tenantId: 'tenant-1',
        status: ReservationStatus.pending,
        moveInDate: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 11, 1),
      ).toMap();

      expect(map.containsKey('houseId'), isFalse);
    });

    test('payment houseId and snapshots round trip', () {
      final payment = Payment(
        id: 'payment-1',
        roomId: 'room-1',
        houseId: 'owner-1',
        tenantId: 'tenant-1',
        tenantSnapshot: snapshot,
        amount: 2000,
        month: '2026-12',
        method: PaymentMethod.cash,
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
        verifiedAt: DateTime(2026, 12, 2),
        verifiedBy: 'owner-1',
      );

      final map = payment.toMap();
      final restored = Payment.fromMap('payment-1', map);

      expect(map['houseId'], 'owner-1');
      expect(map['tenantName'], 'Maria Santos');
      expect(restored.houseId, 'owner-1');
      expect(restored.tenantName, 'Maria Santos');
      expect(restored.amount, 2000);
      expect(restored.verifiedBy, 'owner-1');
    });

    test('payment type defaults to monthly for legacy rows', () {
      final legacy = Payment.fromMap('payment-1', <String, dynamic>{
        'roomId': 'room-1',
        'tenantId': 'tenant-1',
        'amount': 2000,
        'month': '2026-12',
        'method': 'cash',
        'status': 'verified',
        'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
      });

      expect(legacy.paymentType, PaymentType.monthly);
      expect(legacy.isMoveIn, isFalse);
      expect(PaymentType.fromValue(null), PaymentType.monthly);
      expect(PaymentType.fromValue('unknown'), PaymentType.monthly);
    });

    test('move-in payments persist their type and survive copyWith', () {
      final moveIn = Payment(
        roomId: 'room-1',
        houseId: 'owner-1',
        tenantId: 'tenant-1',
        tenantSnapshot: snapshot,
        amount: 9000,
        month: '2026-12',
        paymentType: PaymentType.moveIn,
        method: PaymentMethod.cash,
        status: PaymentStatus.pending,
        createdAt: DateTime(2026, 12, 1),
      );

      final map = moveIn.toMap();
      final restored = Payment.fromMap('payment-1', map);

      expect(map['paymentType'], 'move_in');
      expect(restored.paymentType, PaymentType.moveIn);
      expect(restored.isMoveIn, isTrue);
      expect(
        restored.copyWith(paymentType: PaymentType.monthly).isMoveIn,
        isFalse,
      );
      expect(restored.copyWith().paymentType, PaymentType.moveIn);
    });

    test('maintenance houseId and snapshots round trip', () {
      final request = MaintenanceRequest(
        id: 'request-1',
        roomId: 'room-1',
        houseId: 'owner-1',
        tenantId: 'tenant-1',
        tenantSnapshot: snapshot,
        title: 'Leaking faucet',
        description: 'The bathroom sink drips overnight.',
        status: MaintenanceStatus.inProgress,
        createdAt: DateTime(2026, 12, 1),
      );

      final map = request.toMap();
      final restored = MaintenanceRequest.fromMap('request-1', map);

      expect(map['houseId'], 'owner-1');
      expect(map['tenantName'], 'Maria Santos');
      expect(restored.houseId, 'owner-1');
      expect(restored.tenantName, 'Maria Santos');
      expect(restored.status, MaintenanceStatus.inProgress);
    });

    test('copyWith preserves house ownership and snapshots', () {
      final original = room(houseId: 'owner-1', tenantSnapshot: snapshot);

      final updated = original.copyWith(
        tenantSnapshot: snapshot.copyWith(name: 'Maria S.'),
      );

      expect(updated.houseId, 'owner-1');
      expect(updated.tenantSnapshot.name, 'Maria S.');
      expect(updated.copyWith(clearTenant: true).tenantId, isNull);
    });
  });
}
