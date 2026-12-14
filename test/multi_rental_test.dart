import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';

void main() {
  Room room({
    required String id,
    required String houseId,
    required String tenantId,
    RoomStatus status = RoomStatus.occupied,
  }) {
    return Room(
      id: id,
      ownerId: 'owner-1',
      houseId: houseId,
      name: 'Room $id',
      monthlyRate: 5000,
      deposit: 5000,
      capacity: 1,
      status: status,
      tenantId: tenantId,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  Reservation reservation({
    required String id,
    required String roomId,
    required String houseId,
    required String tenantId,
    DateTime? createdAt,
  }) {
    return Reservation(
      id: id,
      roomId: roomId,
      houseId: houseId,
      ownerId: 'owner-1',
      tenantId: tenantId,
      status: ReservationStatus.approved,
      moveInDate: DateTime(2026, 1, 1),
      createdAt: createdAt ?? DateTime(2026, 1, 1),
    );
  }

  group('multi-room rentals', () {
    test('a tenant can hold independent rentals across houses', () {
      final rooms = <Room>[
        room(id: 'room-a', houseId: 'house-1', tenantId: 'tenant-1'),
        room(id: 'room-b', houseId: 'house-2', tenantId: 'tenant-1'),
        room(id: 'room-c', houseId: 'house-2', tenantId: 'tenant-2'),
      ];
      final reservations = <Reservation>[
        reservation(
          id: 'res-a',
          roomId: 'room-a',
          houseId: 'house-1',
          tenantId: 'tenant-1',
        ),
        reservation(
          id: 'res-b',
          roomId: 'room-b',
          houseId: 'house-2',
          tenantId: 'tenant-1',
        ),
        reservation(
          id: 'res-c',
          roomId: 'room-c',
          houseId: 'house-2',
          tenantId: 'tenant-2',
        ),
      ];

      final rentals = TenantRentalSummary.activeAll(
        tenantId: 'tenant-1',
        reservations: reservations,
        rooms: rooms,
        payments: const <Payment>[],
        now: DateTime(2026, 12, 10),
      );

      expect(rentals.length, 2);
      expect(
        rentals.map((rental) => rental.room.id),
        containsAll(<String>['room-a', 'room-b']),
      );
      expect(
        rentals.every((rental) => rental.room.tenantId == 'tenant-1'),
        isTrue,
      );
      expect(rentals.first.reservation.tenantId, 'tenant-1');

      // The legacy single-rental helper still returns one active rental.
      expect(
        TenantRentalSummary.active(
          tenantId: 'tenant-1',
          reservations: reservations,
          rooms: rooms,
          payments: const <Payment>[],
          now: DateTime(2026, 12, 10),
        )?.room.id,
        rentals.first.room.id,
      );
    });

    test('payments stay attached to their own room', () {
      final rooms = <Room>[
        room(id: 'room-a', houseId: 'house-1', tenantId: 'tenant-1'),
        room(id: 'room-b', houseId: 'house-1', tenantId: 'tenant-1'),
      ];
      final reservations = <Reservation>[
        reservation(
          id: 'res-a',
          roomId: 'room-a',
          houseId: 'house-1',
          tenantId: 'tenant-1',
        ),
        reservation(
          id: 'res-b',
          roomId: 'room-b',
          houseId: 'house-1',
          tenantId: 'tenant-1',
        ),
      ];
      final payments = <Payment>[
        Payment(
          id: 'pay-a',
          roomId: 'room-a',
          tenantId: 'tenant-1',
          amount: 5000,
          month: '2026-12',
          status: PaymentStatus.verified,
          createdAt: DateTime(2026, 12, 1),
          verifiedAt: DateTime(2026, 12, 2),
        ),
      ];

      final rentals = TenantRentalSummary.activeAll(
        tenantId: 'tenant-1',
        reservations: reservations,
        rooms: rooms,
        payments: payments,
        now: DateTime(2026, 12, 10),
      );

      final rentalA = rentals.firstWhere(
        (rental) => rental.room.id == 'room-a',
      );
      final rentalB = rentals.firstWhere(
        (rental) => rental.room.id == 'room-b',
      );
      expect(rentalA.isPaid, isTrue);
      expect(rentalA.dueMonth, '2027-01');
      expect(rentalB.isPaid, isFalse);
      expect(rentalB.dueMonth, '2026-12');
    });
  });

  group('move-in split', () {
    test('advance rent is allocated across covered months exactly', () {
      final payment = Payment(
        id: 'move-in',
        roomId: 'room-1',
        tenantId: 'tenant-1',
        amount: 14000,
        month: '2026-12',
        paymentType: PaymentType.moveIn,
        rentAmount: 10000,
        depositAmount: 4000,
        rentMonths: 3,
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
      );

      final coverage = payment.rentCoverage();
      expect(coverage.keys, <String>['2026-12', '2027-01', '2027-02']);
      expect(coverage.values.reduce((a, b) => a + b), closeTo(10000, 0.01));
      expect(coverage['2026-12'], closeTo(3333.33, 0.01));
      expect(coverage['2027-02'], closeTo(3333.34, 0.01));
      expect(payment.effectiveDepositAmount, 4000);
      expect(payment.effectiveRentAmount, 10000);
    });

    test('monthly payments have no split and no coverage map', () {
      final payment = Payment(
        id: 'monthly',
        roomId: 'room-1',
        tenantId: 'tenant-1',
        amount: 5000,
        month: '2026-12',
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
      );
      expect(payment.rentCoverage(), isEmpty);
      expect(payment.effectiveRentAmount, 5000);
      expect(payment.effectiveDepositAmount, 0);
    });

    test('verified move-in rent covers each due month before monthly rent', () {
      final room = thisRoomForRental();
      final reservation = thisReservationForRental();
      final moveIn = Payment(
        id: 'move-in',
        roomId: room.id,
        tenantId: 'tenant-1',
        amount: 20000,
        month: '2026-12',
        paymentType: PaymentType.moveIn,
        rentAmount: 15000,
        depositAmount: 5000,
        rentMonths: 3,
        reservationId: reservation.id,
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
      );

      final rental = TenantRentalSummary.active(
        tenantId: 'tenant-1',
        reservations: <Reservation>[reservation],
        rooms: <Room>[room],
        payments: <Payment>[moveIn],
        now: DateTime(2026, 12, 10),
      )!;

      expect(rental.isPaid, isTrue);
      expect(rental.dueMonth, '2027-03');
      expect(
        TenantRentalSummary.payableMonths(
          rental: rental,
          payments: <Payment>[moveIn],
          now: DateTime(2026, 12, 10),
        ),
        <String>['2027-03', '2027-04', '2027-05'],
      );
    });

    test('pending move-in reserves its covered months and can be resubmitted '
        'after rejection', () {
      final room = thisRoomForRental();
      final reservation = thisReservationForRental();
      final pendingMoveIn = Payment(
        id: 'move-in-pending',
        roomId: room.id,
        tenantId: 'tenant-1',
        amount: 20000,
        month: '2026-12',
        paymentType: PaymentType.moveIn,
        rentAmount: 15000,
        depositAmount: 5000,
        rentMonths: 3,
        reservationId: reservation.id,
        status: PaymentStatus.pending,
        createdAt: DateTime(2026, 12, 1),
      );
      final rental = TenantRentalSummary.active(
        tenantId: 'tenant-1',
        reservations: <Reservation>[reservation],
        rooms: <Room>[room],
        payments: <Payment>[pendingMoveIn],
        now: DateTime(2026, 12, 10),
      )!;

      expect(rental.hasPendingPayment, isTrue);
      expect(rental.pendingForDisplay?.id, pendingMoveIn.id);
      expect(rental.canPayMoveIn, isFalse);
      expect(
        TenantRentalSummary.payableMonths(
          rental: rental,
          payments: <Payment>[pendingMoveIn],
          now: DateTime(2026, 12, 10),
        ).first,
        '2027-03',
      );

      final rejected = pendingMoveIn.copyWith(
        status: PaymentStatus.rejected,
        rejectionReason: 'Please upload a clearer receipt.',
      );
      final rejectedRental = TenantRentalSummary.active(
        tenantId: 'tenant-1',
        reservations: <Reservation>[reservation],
        rooms: <Room>[room],
        payments: <Payment>[rejected],
        now: DateTime(2026, 12, 10),
      )!;
      expect(rejectedRental.canPayMoveIn, isTrue);
      expect(
        TenantRentalSummary.payableMonths(
          rental: rejectedRental,
          payments: <Payment>[rejected],
          now: DateTime(2026, 12, 10),
        ).first,
        '2026-12',
      );
    });
  });
}

Room thisRoomForRental() => Room(
  id: 'rental-room',
  ownerId: 'owner-1',
  houseId: 'house-1',
  name: 'Rental room',
  monthlyRate: 5000,
  deposit: 5000,
  capacity: 1,
  status: RoomStatus.occupied,
  tenantId: 'tenant-1',
  createdAt: DateTime(2026, 1, 1),
);

Reservation thisReservationForRental() => Reservation(
  id: 'rental-reservation',
  roomId: 'rental-room',
  houseId: 'house-1',
  ownerId: 'owner-1',
  tenantId: 'tenant-1',
  status: ReservationStatus.approved,
  moveInDate: DateTime(2026, 12, 1),
  createdAt: DateTime(2026, 11, 1),
);
