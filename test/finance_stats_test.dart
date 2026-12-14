import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/core/finance_stats.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/room.dart';

void main() {
  final now = DateTime(2026, 12, 10);

  Room room({
    required String id,
    required double rate,
    RoomStatus status = RoomStatus.occupied,
  }) {
    return Room(
      id: id,
      ownerId: 'owner-1',
      houseId: 'house-1',
      name: 'Room $id',
      monthlyRate: rate,
      deposit: rate,
      capacity: 1,
      status: status,
      tenantId: status == RoomStatus.occupied ? 'tenant-$id' : null,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  Payment payment({
    required String id,
    required String roomId,
    required double amount,
    PaymentStatus status = PaymentStatus.verified,
    PaymentType type = PaymentType.monthly,
    String month = '2026-12',
    DateTime? verifiedAt,
    DateTime? createdAt,
  }) {
    return Payment(
      id: id,
      roomId: roomId,
      houseId: 'house-1',
      ownerId: 'owner-1',
      tenantId: 'tenant-$roomId',
      amount: amount,
      month: month,
      paymentType: type,
      method: PaymentMethod.cash,
      status: status,
      createdAt: createdAt ?? DateTime(2026, 12, 5),
      verifiedAt: status == PaymentStatus.verified
          ? verifiedAt ?? DateTime(2026, 12, 5)
          : null,
    );
  }

  test(
    'collects verified rent by receipt date and covers the rental month',
    () {
      final stats = FinanceStats.compute(
        now: now,
        rooms: <Room>[
          room(id: 'a', rate: 10000),
          room(id: 'b', rate: 5000),
          room(id: 'c', rate: 7000, status: RoomStatus.available),
        ],
        payments: <Payment>[
          payment(
            id: 'a-rent',
            roomId: 'a',
            amount: 10000,
            verifiedAt: DateTime(2026, 12, 5),
          ),
          payment(
            id: 'a-move-in',
            roomId: 'a',
            amount: 20000,
            type: PaymentType.moveIn,
            verifiedAt: DateTime(2026, 12, 5),
          ),
          payment(
            id: 'b-pending',
            roomId: 'b',
            amount: 5000,
            status: PaymentStatus.pending,
          ),
          payment(
            id: 'b-old',
            roomId: 'b',
            amount: 5000,
            month: '2026-11',
            verifiedAt: DateTime(2026, 11, 5),
          ),
        ],
      );

      expect(stats.month, '2026-12');
      expect(stats.collected, 10000);
      expect(stats.expected, 15000);
      expect(stats.covered, 10000);
      expect(stats.outstanding, 5000);
      expect(stats.collectionRate, closeTo(66.67, 0.01));
      expect(stats.occupancyRate, closeTo(66.67, 0.01));
      expect(stats.verifiedPayments, hasLength(1));
      expect(stats.verifiedPayments.single.roomId, 'a');
      expect(stats.coveringPayments, hasLength(1));
      expect(stats.cashHistory.last.amount, 10000);
      expect(stats.cashHistory[4].amount, 5000);
      expect(stats.coverageHistory.last.amount, 10000);
      expect(stats.coverageHistory[4].amount, 5000);

      expect(stats.overallCollected, 15000);
      expect(stats.overallExpected, 30000);
      expect(stats.overallCovered, 15000);
      expect(stats.overallOutstanding, 15000);
      expect(stats.overallCollectionRate, 50);
      expect(stats.overallVerifiedPayments, 2);
    },
  );

  test('partial rent is counted and the remainder stays outstanding', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[
        room(id: 'a', rate: 10000),
        room(id: 'b', rate: 5000),
      ],
      payments: <Payment>[
        payment(id: 'a', roomId: 'a', amount: 10000),
        payment(id: 'b', roomId: 'b', amount: 2000),
      ],
    );

    expect(stats.collected, 12000);
    expect(stats.expected, 15000);
    expect(stats.covered, 12000);
    expect(stats.outstanding, 3000);
    expect(stats.collectionRate, 80);
  });

  test('overpayment never creates a negative balance or a rate over 100', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[payment(id: 'a', roomId: 'a', amount: 12000)],
    );

    expect(stats.collected, 12000);
    expect(stats.covered, 10000);
    expect(stats.outstanding, 0);
    expect(stats.collectionRate, 100);
  });

  test('a house with no occupied rooms reports zero safely', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[
        room(id: 'a', rate: 10000, status: RoomStatus.available),
        room(id: 'b', rate: 5000, status: RoomStatus.reserved),
      ],
      payments: const <Payment>[],
    );

    expect(stats.expected, 0);
    expect(stats.outstanding, 0);
    expect(stats.collectionRate, 0);
    expect(stats.occupancyRate, 0);
    expect(stats.availableRooms, 1);
    expect(stats.verifiedPayments, isEmpty);
  });

  test('payments for rooms outside the house are ignored', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[
        payment(id: 'a', roomId: 'a', amount: 10000),
        payment(id: 'other', roomId: 'other-house-room', amount: 8000),
      ],
    );

    expect(stats.collected, 10000);
    expect(stats.verifiedPayments, hasLength(1));
  });

  test('reports the selected rental month and its coverage', () {
    final stats = FinanceStats.compute(
      now: now,
      month: '2026-10',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[
        payment(
          id: 'october',
          roomId: 'a',
          amount: 10000,
          month: '2026-10',
          verifiedAt: DateTime(2026, 10, 5),
        ),
        payment(
          id: 'november',
          roomId: 'a',
          amount: 10000,
          month: '2026-11',
          verifiedAt: DateTime(2026, 11, 5),
        ),
      ],
    );

    expect(stats.month, '2026-10');
    expect(stats.collected, 10000);
    expect(stats.covered, 10000);
    expect(stats.collectionRate, 100);
    expect(stats.verifiedPayments.single.id, 'october');
    expect(stats.coveringPayments.single.id, 'october');
  });

  test('an advance payment is December cash and January coverage', () {
    final payments = <Payment>[
      payment(
        id: 'january-advance',
        roomId: 'a',
        amount: 2000,
        month: '2027-01',
        verifiedAt: DateTime(2026, 12, 12),
        createdAt: DateTime(2026, 12, 1),
      ),
    ];
    final rooms = <Room>[room(id: 'a', rate: 5000)];

    final december = FinanceStats.compute(
      now: DateTime(2026, 12, 12),
      month: '2026-12',
      rooms: rooms,
      payments: payments,
    );
    expect(december.collected, 2000);
    expect(december.expected, 5000);
    expect(december.covered, 0);
    expect(december.outstanding, 5000);
    expect(december.collectionRate, 0);
    expect(december.verifiedPayments.single.id, 'january-advance');
    expect(december.coveringPayments, isEmpty);
    expect(december.cashHistory.last.amount, 2000);

    final january = FinanceStats.compute(
      now: DateTime(2026, 12, 12),
      month: '2027-01',
      rooms: rooms,
      payments: payments,
    );
    expect(january.collected, 0);
    expect(january.expected, 5000);
    expect(january.covered, 2000);
    expect(january.outstanding, 3000);
    expect(january.collectionRate, 40);
    expect(january.verifiedPayments, isEmpty);
    expect(january.coveringPayments.single.id, 'january-advance');
    expect(january.coverageHistory.last.amount, 2000);

    // The same money appears once as cash and once as coverage, never twice
    // inside the same total.
    expect(january.overallCollected, 2000);
    expect(january.overallCovered, 2000);
    expect(january.overallVerifiedPayments, 1);
    expect(january.overallExpected, 10000);
    expect(january.overallOutstanding, 8000);
  });

  test('cash history uses receipt dates while coverage uses rental months', () {
    final payments = <Payment>[
      payment(
        id: 'oct',
        roomId: 'a',
        amount: 5000,
        month: '2026-10',
        verifiedAt: DateTime(2026, 10, 5),
      ),
      payment(
        id: 'nov',
        roomId: 'a',
        amount: 6000,
        month: '2026-11',
        verifiedAt: DateTime(2026, 11, 5),
      ),
      payment(
        id: 'dec',
        roomId: 'a',
        amount: 10000,
        month: '2026-12',
        verifiedAt: DateTime(2026, 12, 5),
      ),
      payment(
        id: 'jan-advance',
        roomId: 'a',
        amount: 2000,
        month: '2027-01',
        verifiedAt: DateTime(2026, 12, 8),
      ),
      payment(
        id: 'move-in',
        roomId: 'a',
        amount: 20000,
        month: '2026-12',
        type: PaymentType.moveIn,
        verifiedAt: DateTime(2026, 12, 5),
      ),
      payment(
        id: 'pending',
        roomId: 'a',
        amount: 4000,
        month: '2026-12',
        status: PaymentStatus.pending,
      ),
    ];

    final december = FinanceStats.compute(
      now: now,
      month: '2026-12',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: payments,
    );
    expect(december.cashHistory, hasLength(6));
    expect(december.cashHistory.first.month, '2026-07');
    expect(december.cashHistory.last.month, '2026-12');
    expect(december.cashHistory[3].amount, 5000);
    expect(december.cashHistory[4].amount, 6000);
    expect(december.cashHistory.last.amount, 12000);
    expect(december.coverageHistory[3].amount, 5000);
    expect(december.coverageHistory[4].amount, 6000);
    expect(december.coverageHistory.last.amount, 10000);

    final january = FinanceStats.compute(
      now: now,
      month: '2027-01',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: payments,
    );
    expect(january.cashHistory.last.month, '2027-01');
    expect(january.cashHistory.last.amount, 0);
    expect(january.cashHistory[4].amount, 12000);
    expect(january.coverageHistory.last.amount, 2000);
  });

  test('a legacy verified payment without a verifiedAt uses createdAt', () {
    final stats = FinanceStats.compute(
      now: now,
      month: '2026-12',
      rooms: <Room>[room(id: 'a', rate: 5000)],
      payments: <Payment>[
        payment(
          id: 'legacy',
          roomId: 'a',
          amount: 2000,
          month: '2027-01',
          verifiedAt: DateTime(2026, 12, 4),
          createdAt: DateTime(2026, 12, 4),
        ).copyWith(verifiedAt: null),
      ],
    );

    expect(stats.collected, 2000);
    expect(stats.verifiedPayments.single.id, 'legacy');
    expect(stats.cashHistory.last.amount, 2000);
    expect(stats.coverageHistory.last.amount, 0);
  });

  test('marks rent overdue only after the due day and grace period', () {
    final before = FinanceStats.compute(
      now: DateTime(2026, 12, 6, 10),
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: const <Payment>[],
      rules: const HouseRules(dueDay: 5, graceDays: 3),
    );
    final after = FinanceStats.compute(
      now: DateTime(2026, 12, 10, 10),
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: const <Payment>[],
      rules: const HouseRules(dueDay: 5, graceDays: 3),
    );

    expect(before.overdueTenants, 0);
    expect(after.overdueTenants, 1);
    expect(after.overallOverdueTenants, 1);
  });

  test('a partial verified payment is still outstanding and overdue', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[payment(id: 'partial', roomId: 'a', amount: 2000)],
    );

    expect(stats.collected, 2000);
    expect(stats.outstanding, 8000);
    expect(stats.overdueTenants, 1);
  });

  test('past months are always due once selected', () {
    final stats = FinanceStats.compute(
      now: DateTime(2026, 12, 2, 10),
      month: '2026-11',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: const <Payment>[],
      rules: const HouseRules(dueDay: 5, graceDays: 3),
    );

    expect(stats.month, '2026-11');
    expect(stats.overdueTenants, 1);
  });

  test('combines houses without averaging their rates', () {
    final houseA = FinanceStats.compute(
      now: now,
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[payment(id: 'a-paid', roomId: 'a', amount: 10000)],
    );
    final houseB = FinanceStats.compute(
      now: now,
      rooms: <Room>[
        Room(
          id: 'b',
          ownerId: 'owner-1',
          houseId: 'house-2',
          name: 'Room b',
          monthlyRate: 5000,
          deposit: 5000,
          capacity: 1,
          status: RoomStatus.occupied,
          tenantId: 'tenant-b',
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
      payments: <Payment>[payment(id: 'b-partial', roomId: 'b', amount: 1000)],
    );

    final combined = FinanceStats.combine(<FinanceStats>[houseA, houseB]);
    expect(combined.expected, 15000);
    expect(combined.collected, 11000);
    expect(combined.covered, 11000);
    expect(combined.outstanding, 4000);
    expect(combined.collectionRate, closeTo(73.33, 0.01));
    expect(combined.totalRooms, 2);
    expect(combined.occupiedRooms, 2);
    expect(combined.verifiedPayments, hasLength(2));
    expect(combined.overallCollected, 11000);
  });
}
