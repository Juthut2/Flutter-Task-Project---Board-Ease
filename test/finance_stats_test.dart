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
      houseId: 'owner-1',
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
  }) {
    return Payment(
      id: id,
      roomId: roomId,
      houseId: 'owner-1',
      tenantId: 'tenant-$roomId',
      amount: amount,
      month: month,
      paymentType: type,
      method: PaymentMethod.cash,
      status: status,
      createdAt: DateTime(2026, 12, 5),
    );
  }

  test('collects verified rent and ignores move-in and pending payments', () {
    final stats = FinanceStats.compute(
      now: now,
      rooms: <Room>[
        room(id: 'a', rate: 10000),
        room(id: 'b', rate: 5000),
        room(id: 'c', rate: 7000, status: RoomStatus.available),
      ],
      payments: <Payment>[
        payment(id: 'a-rent', roomId: 'a', amount: 10000),
        payment(
          id: 'a-move-in',
          roomId: 'a',
          amount: 20000,
          type: PaymentType.moveIn,
        ),
        payment(
          id: 'b-pending',
          roomId: 'b',
          amount: 5000,
          status: PaymentStatus.pending,
        ),
        payment(id: 'b-old', roomId: 'b', amount: 5000, month: '2026-11'),
      ],
    );

    expect(stats.month, '2026-12');
    expect(stats.collected, 10000);
    expect(stats.expected, 15000);
    expect(stats.outstanding, 5000);
    expect(stats.collectionRate, closeTo(66.67, 0.01));
    expect(stats.occupancyRate, closeTo(66.67, 0.01));
    expect(stats.verifiedPayments, hasLength(1));
    expect(stats.verifiedPayments.single.roomId, 'a');
  });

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

  test('reports the selected month instead of today', () {
    final stats = FinanceStats.compute(
      now: now,
      month: '2026-10',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[
        payment(id: 'october', roomId: 'a', amount: 10000, month: '2026-10'),
        payment(id: 'november', roomId: 'a', amount: 10000, month: '2026-11'),
      ],
    );

    expect(stats.month, '2026-10');
    expect(stats.collected, 10000);
    expect(stats.verifiedPayments.single.id, 'october');
  });

  test('builds a six-month verified collection history', () {
    final stats = FinanceStats.compute(
      now: now,
      month: '2026-12',
      rooms: <Room>[room(id: 'a', rate: 10000)],
      payments: <Payment>[
        payment(id: 'oct', roomId: 'a', amount: 5000, month: '2026-10'),
        payment(id: 'nov', roomId: 'a', amount: 6000, month: '2026-11'),
        payment(id: 'dec', roomId: 'a', amount: 10000, month: '2026-12'),
        payment(
          id: 'move-in',
          roomId: 'a',
          amount: 20000,
          month: '2026-12',
          type: PaymentType.moveIn,
        ),
        payment(
          id: 'pending',
          roomId: 'a',
          amount: 4000,
          month: '2026-12',
          status: PaymentStatus.pending,
        ),
      ],
    );

    expect(stats.history, hasLength(6));
    expect(stats.history.first.month, '2026-07');
    expect(stats.history.last.month, '2026-12');
    expect(stats.history[3].collected, 5000);
    expect(stats.history[4].collected, 6000);
    expect(stats.history.last.collected, 10000);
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
}
