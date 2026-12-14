import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';

void main() {
  Payment payment({
    String id = 'payment-1',
    String month = '2026-12',
    PaymentType type = PaymentType.monthly,
    PaymentStatus status = PaymentStatus.pending,
    double amount = 5000,
    double? rentAmount,
    double? depositAmount,
    int rentMonths = 0,
    String? reservationId,
  }) => Payment(
    id: id,
    roomId: 'room-1',
    houseId: 'house-1',
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    amount: amount,
    month: month,
    paymentType: type,
    rentAmount: rentAmount,
    depositAmount: depositAmount,
    rentMonths: rentMonths,
    reservationId: reservationId,
    method: PaymentMethod.cash,
    status: status,
    createdAt: DateTime(2026, 12, 1),
  );

  Payment moveIn({
    String id = 'move-in',
    PaymentStatus status = PaymentStatus.pending,
    String reservationId = 'reservation-1',
  }) => payment(
    id: id,
    type: PaymentType.moveIn,
    amount: 20000,
    rentAmount: 15000,
    depositAmount: 5000,
    rentMonths: 3,
    reservationId: reservationId,
    status: status,
  );

  group('move-in payment validation', () {
    test('valid rent and deposit split must equal the submitted total', () {
      expect(() => PaymentService.validateSplit(moveIn()), returnsNormally);
      expect(
        () => PaymentService.validateSplit(moveIn().copyWith(amount: 19999)),
        throwsA(isA<PaymentFailure>()),
      );
      expect(
        () => PaymentService.validateSplit(moveIn().copyWith(rentMonths: 4)),
        throwsA(isA<PaymentFailure>()),
      );
      expect(
        () => PaymentService.validateSplit(moveIn().copyWith(rentAmount: 0)),
        throwsA(isA<PaymentFailure>()),
      );
      expect(
        () =>
            PaymentService.validateSplit(moveIn().copyWith(reservationId: '')),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('monthly payments cannot carry a deposit', () {
      expect(
        () => PaymentService.validateSplit(payment(depositAmount: 500)),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('move-in split must match saved room rent and house policy', () {
      final room = Room(
        id: 'room-1',
        ownerId: 'owner-1',
        houseId: 'house-1',
        name: 'Room One',
        monthlyRate: 5000,
        deposit: 5000,
        capacity: 1,
        status: RoomStatus.occupied,
        tenantId: 'tenant-1',
        createdAt: DateTime(2026, 1, 1),
      );
      final house = BoardingHouse(
        id: 'house-1',
        ownerId: 'owner-1',
        rules: const HouseRules(advanceMonths: 3, depositMonths: 1),
        createdAt: DateTime(2026, 1, 1),
      );

      expect(
        () => PaymentService.validateMoveInPolicy(
          payment: moveIn(),
          room: room,
          house: house,
        ),
        returnsNormally,
      );
      expect(
        () => PaymentService.validateMoveInPolicy(
          payment: moveIn().copyWith(amount: 19000, depositAmount: 4000),
          room: room,
          house: house,
        ),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('monthly payment must identify an unpaid month on this rental', () {
      final room = Room(
        id: 'room-1',
        ownerId: 'owner-1',
        houseId: 'house-1',
        name: 'Room One',
        monthlyRate: 5000,
        deposit: 5000,
        capacity: 1,
        status: RoomStatus.occupied,
        tenantId: 'tenant-1',
        createdAt: DateTime(2026, 1, 1),
      );
      final reservation = Reservation(
        id: 'reservation-1',
        roomId: room.id,
        houseId: room.houseId,
        ownerId: room.ownerId,
        tenantId: 'tenant-1',
        status: ReservationStatus.approved,
        moveInDate: DateTime(2026, 12, 1),
        createdAt: DateTime(2026, 11, 1),
      );
      final rental = TenantRental(
        reservation: reservation,
        room: room,
        dueMonth: '2026-12',
      );

      expect(
        () => PaymentService.validateObligationMonth(
          payment: payment(month: '2026-12'),
          rental: rental,
          existingPayments: const <Payment>[],
          now: DateTime(2026, 12, 10),
        ),
        returnsNormally,
      );
      expect(
        () => PaymentService.validateObligationMonth(
          payment: payment(month: '2026-11'),
          rental: rental,
          existingPayments: const <Payment>[],
          now: DateTime(2026, 12, 10),
        ),
        throwsA(isA<PaymentFailure>()),
      );
    });
  });

  group('duplicate obligation validation', () {
    test('pending and verified monthly duplicates are blocked', () {
      final submitted = payment();
      for (final status in <PaymentStatus>[
        PaymentStatus.pending,
        PaymentStatus.verified,
      ]) {
        expect(
          () => PaymentService.ensureNoDuplicate(submitted, <Payment>[
            payment(id: 'existing', status: status),
          ]),
          throwsA(isA<PaymentFailure>()),
        );
      }
    });

    test(
      'verified or pending move-in coverage blocks duplicate monthly rent',
      () {
        final submitted = payment(month: '2027-01');
        for (final status in <PaymentStatus>[
          PaymentStatus.pending,
          PaymentStatus.verified,
        ]) {
          expect(
            () => PaymentService.ensureNoDuplicate(submitted, <Payment>[
              moveIn(status: status),
            ]),
            throwsA(isA<PaymentFailure>()),
          );
        }
      },
    );

    test('pending monthly coverage blocks a move-in payment', () {
      expect(
        () => PaymentService.ensureNoDuplicate(moveIn(), <Payment>[
          payment(month: '2027-01'),
        ]),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('rejected move-in can be resubmitted for the same reservation', () {
      expect(
        () => PaymentService.ensureNoDuplicate(
          moveIn(id: 'resubmission'),
          <Payment>[moveIn(status: PaymentStatus.rejected)],
        ),
        returnsNormally,
      );
    });

    test('a second active move-in for the same rental is blocked', () {
      for (final status in <PaymentStatus>[
        PaymentStatus.pending,
        PaymentStatus.verified,
      ]) {
        expect(
          () => PaymentService.ensureNoDuplicate(
            moveIn(id: 'second'),
            <Payment>[moveIn(status: status)],
          ),
          throwsA(isA<PaymentFailure>()),
        );
      }
    });

    test('non-overlapping move-in history belongs to a different rental', () {
      final nextRental = moveIn(
        id: 'next-rental',
        reservationId: 'reservation-2',
      ).copyWith(month: '2027-03');
      final priorRental = moveIn(status: PaymentStatus.verified);

      expect(
        () => PaymentService.ensureNoDuplicate(nextRental, <Payment>[
          priorRental,
        ]),
        returnsNormally,
      );
    });

    test(
      'rejected monthly rows stay in history but do not block resubmission',
      () {
        expect(
          () => PaymentService.ensureNoDuplicate(
            payment(id: 'corrected'),
            <Payment>[payment(id: 'rejected', status: PaymentStatus.rejected)],
          ),
          returnsNormally,
        );
      },
    );

    test('owner cannot verify an obligation already covered by rent', () {
      expect(
        () => PaymentService.ensureNotAlreadyCovered(
          payment(month: '2027-01'),
          <Payment>[moveIn(status: PaymentStatus.verified)],
        ),
        throwsA(isA<PaymentFailure>()),
      );
      expect(
        () => PaymentService.ensureNotAlreadyCovered(
          moveIn(id: 'candidate'),
          <Payment>[
            payment(
              id: 'verified-month',
              month: '2027-01',
              status: PaymentStatus.verified,
            ),
          ],
        ),
        throwsA(isA<PaymentFailure>()),
      );
    });

    test('move-in verification allows a separate non-overlapping rental', () {
      final nextRental = moveIn(
        id: 'candidate',
        reservationId: 'reservation-2',
      ).copyWith(month: '2027-03');

      expect(
        () => PaymentService.ensureNotAlreadyCovered(nextRental, <Payment>[
          moveIn(status: PaymentStatus.verified),
        ]),
        returnsNormally,
      );
    });
  });
}
