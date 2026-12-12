import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';
import 'package:rosalada_project_board_ease/providers/maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/reservation_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';

class _ScopedRoomService implements RoomService {
  final List<String> calls = <String>[];
  final List<Room> rooms;

  _ScopedRoomService(this.rooms);

  @override
  Stream<List<Room>> watchHouseRooms(String houseId) {
    calls.add(houseId);
    return Stream<List<Room>>.value(rooms);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _ScopedReservationService implements ReservationService {
  final List<String> calls = <String>[];
  final List<Reservation> reservations;

  _ScopedReservationService(this.reservations);

  @override
  Stream<List<Reservation>> watchHouseReservations(
    String houseId, {
    required String ownerId,
  }) {
    calls.add('$houseId/$ownerId');
    return Stream<List<Reservation>>.value(reservations);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _ScopedPaymentService implements PaymentService {
  final List<String> calls = <String>[];
  final List<Payment> payments;

  _ScopedPaymentService(this.payments);

  @override
  Stream<List<Payment>> watchHousePayments(
    String houseId, {
    required String ownerId,
  }) {
    calls.add('$houseId/$ownerId');
    return Stream<List<Payment>>.value(payments);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _ScopedMaintenanceService implements MaintenanceService {
  final List<String> calls = <String>[];
  final List<MaintenanceRequest> requests;

  _ScopedMaintenanceService(this.requests);

  @override
  Stream<List<MaintenanceRequest>> watchHouseRequests(
    String houseId, {
    required String ownerId,
  }) {
    calls.add('$houseId/$ownerId');
    return Stream<List<MaintenanceRequest>>.value(requests);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  const snapshot = TenantSnapshot(
    name: 'Maria Santos',
    phone: '09171234567',
    photoUrl: 'https://res.cloudinary.com/demo/maria.jpg',
  );

  Room room({
    required String id,
    String? tenantId,
    TenantSnapshot tenantSnapshot = const TenantSnapshot(),
  }) {
    return Room(
      id: id,
      ownerId: 'owner-1',
      houseId: 'house-1',
      name: 'Room $id',
      description: 'A room.',
      monthlyRate: 5000,
      deposit: 5000,
      capacity: 1,
      status: tenantId == null ? RoomStatus.available : RoomStatus.occupied,
      tenantId: tenantId,
      tenantSnapshot: tenantSnapshot,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  group('owner streams are scoped to one house', () {
    test('rooms watch the owner house id', () async {
      final service = _ScopedRoomService(<Room>[room(id: 'room-1')]);
      final provider = RoomsProvider(service: service)..watchHouse('house-1');

      await Future<void>.delayed(Duration.zero);

      expect(service.calls, <String>['house-1']);
      expect(provider.rooms.single.id, 'room-1');
    });

    test(
      'reservations watch the selected house for the signed-in owner',
      () async {
        final service = _ScopedReservationService(<Reservation>[
          Reservation(
            id: 'reservation-1',
            roomId: 'room-1',
            houseId: 'house-1',
            ownerId: 'owner-1',
            tenantId: 'tenant-1',
            status: ReservationStatus.pending,
            moveInDate: DateTime(2026, 2, 1),
            createdAt: DateTime(2026, 1, 1),
          ),
        ]);
        final provider = ReservationsProvider(service: service)
          ..watchHouse('house-1', ownerId: 'owner-1');

        await Future<void>.delayed(Duration.zero);

        expect(service.calls, <String>['house-1/owner-1']);
        expect(provider.reservations.single.id, 'reservation-1');
      },
    );

    test('payments watch the selected house for the signed-in owner', () async {
      final service = _ScopedPaymentService(<Payment>[
        Payment(
          id: 'payment-1',
          roomId: 'room-1',
          houseId: 'house-1',
          ownerId: 'owner-1',
          tenantId: 'tenant-1',
          amount: 5000,
          month: '2026-01',
          status: PaymentStatus.verified,
          createdAt: DateTime(2026, 1, 2),
        ),
      ]);
      final provider = PaymentsProvider(service: service)
        ..watchHouse('house-1', ownerId: 'owner-1');

      await Future<void>.delayed(Duration.zero);

      expect(service.calls, <String>['house-1/owner-1']);
      expect(provider.payments.single.id, 'payment-1');
    });

    test(
      'maintenance requests watch the selected house for the owner',
      () async {
        final service = _ScopedMaintenanceService(<MaintenanceRequest>[
          MaintenanceRequest(
            id: 'request-1',
            roomId: 'room-1',
            houseId: 'house-1',
            ownerId: 'owner-1',
            tenantId: 'tenant-1',
            title: 'Leak',
            description: 'The sink leaks.',
            status: MaintenanceStatus.pending,
            createdAt: DateTime(2026, 1, 3),
          ),
        ]);
        final provider = MaintenanceProvider(service: service)
          ..watchHouse('house-1', ownerId: 'owner-1');

        await Future<void>.delayed(Duration.zero);

        expect(service.calls, <String>['house-1/owner-1']);
        expect(provider.requests.single.id, 'request-1');
      },
    );

    test('retry keeps the same house and owner scope', () async {
      final service = _ScopedReservationService(const <Reservation>[]);
      final provider = ReservationsProvider(service: service)
        ..watchHouse('house-1', ownerId: 'owner-1');
      provider.retry();

      await Future<void>.delayed(Duration.zero);

      expect(service.calls, <String>['house-1/owner-1', 'house-1/owner-1']);
    });

    test('an empty house id never opens an unscoped stream', () async {
      final service = _ScopedRoomService(const <Room>[]);
      RoomsProvider(service: service).watchHouse('');

      await Future<void>.delayed(Duration.zero);

      expect(service.calls, isEmpty);
    });

    test('an empty owner id never opens an unscoped owner stream', () async {
      final service = _ScopedReservationService(const <Reservation>[]);
      ReservationsProvider(service: service).watchHouse('house-1', ownerId: '');

      await Future<void>.delayed(Duration.zero);

      expect(service.calls, isEmpty);
    });
  });

  group('owner tenant directory uses room snapshots', () {
    test('derives current tenants and de-duplicates rooms', () {
      final provider = TenantsProvider()
        ..syncFromRooms(<Room>[
          room(id: 'room-1', tenantId: 'tenant-1', tenantSnapshot: snapshot),
          room(id: 'room-2'),
          room(
            id: 'room-3',
            tenantId: 'tenant-1',
            tenantSnapshot: snapshot.copyWith(phone: '09990000000'),
          ),
        ]);

      expect(provider.tenants, hasLength(1));
      expect(provider.tenants.single.uid, 'tenant-1');
      expect(provider.tenants.single.name, 'Maria Santos');
      expect(provider.tenants.single.phone, '09171234567');
      expect(provider.tenants.single.photoUrl, contains('cloudinary'));
      expect(provider.tenants.single.email, isEmpty);
    });

    test('falls back to a record snapshot for a former tenant', () {
      final provider = TenantsProvider();

      final display = provider.tenantFor('tenant-2', snapshot);

      expect(display, isNotNull);
      expect(display!.name, 'Maria Santos');
      expect(display.phone, '09171234567');
      expect(provider.tenantFor('tenant-3'), isNull);
    });

    test('notifies only when the directory actually changes', () {
      var notifications = 0;
      final provider = TenantsProvider()..addListener(() => notifications++);
      final rooms = <Room>[
        room(id: 'room-1', tenantId: 'tenant-1', tenantSnapshot: snapshot),
      ];

      provider.syncFromRooms(rooms);
      provider.syncFromRooms(rooms);

      expect(notifications, 1);
    });
  });
}
