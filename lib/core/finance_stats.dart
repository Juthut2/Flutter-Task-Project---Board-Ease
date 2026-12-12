import '../models/boarding_house.dart';
import '../models/payment.dart';
import '../models/room.dart';
import 'helpers.dart';

/// One month of verified rent used by the finance chart.
class FinanceMonthTotal {
  const FinanceMonthTotal({required this.month, required this.collected});

  final String month;
  final double collected;
}

/// Money totals for one boarding house and one month.
///
/// "Collected" excludes move-in payments because those cover advance rent and
/// deposit, not the month's rent. "Expected" uses the monthly rate of every
/// occupied room, so an unoccupied room never creates a receivable.
class FinanceStats {
  const FinanceStats({
    required this.month,
    required this.collected,
    required this.expected,
    required this.outstanding,
    required this.collectionRate,
    required this.occupancyRate,
    required this.occupiedRooms,
    required this.totalRooms,
    required this.overdueTenants,
    required this.verifiedPayments,
    required this.history,
  });

  final String month;
  final double collected;
  final double expected;
  final double outstanding;

  /// Percentage in the 0-100 range; zero when there is nothing expected.
  final double collectionRate;

  /// Occupied rooms divided by all rentable rooms, as a percentage.
  final double occupancyRate;
  final int occupiedRooms;
  final int totalRooms;

  /// Occupied rooms past the house due date and grace period whose rent for
  /// [month] is not fully covered by verified monthly payments.
  final int overdueTenants;

  /// Verified monthly payments for this month, newest first.
  final List<Payment> verifiedPayments;

  /// Six months of verified monthly collections, oldest first, ending at
  /// [month].
  final List<FinanceMonthTotal> history;

  factory FinanceStats.compute({
    required List<Room> rooms,
    required List<Payment> payments,
    String? month,
    DateTime? now,
    HouseRules rules = const HouseRules(),
  }) {
    final clock = now ?? DateTime.now();
    final selectedMonth = month ?? AppHelpers.monthKey(clock);
    final roomIds = rooms.map((room) => room.id).toSet();
    final monthlyPayments = payments
        .where(
          (payment) =>
              roomIds.contains(payment.roomId) &&
              payment.status == PaymentStatus.verified &&
              payment.month == selectedMonth &&
              !payment.isMoveIn &&
              !payment.paymentTypeNeedsReview,
        )
        .toList();

    var collected = 0.0;
    final perRoom = <String, double>{};
    for (final payment in monthlyPayments) {
      collected += payment.amount;
      perRoom.update(
        payment.roomId,
        (value) => value + payment.amount,
        ifAbsent: () => payment.amount,
      );
    }

    var expected = 0.0;
    var outstanding = 0.0;
    var occupied = 0;
    var overdue = 0;
    final currentMonth = AppHelpers.monthKey(clock);
    final pastMonth = selectedMonth.compareTo(currentMonth) < 0;
    final futureMonth = selectedMonth.compareTo(currentMonth) > 0;
    final due = DateTime(clock.year, clock.month, rules.dueDay);
    final graceEnd = due.add(Duration(days: rules.graceDays + 1));
    final currentMonthPastGrace = !clock.isBefore(graceEnd);

    for (final room in rooms) {
      if (room.status != RoomStatus.occupied) continue;
      occupied += 1;
      expected += room.monthlyRate;
      final paid = perRoom[room.id] ?? 0;
      final remaining = room.monthlyRate - paid;
      if (remaining > 0) outstanding += remaining;

      final fullyPaid = paid >= room.monthlyRate - 0.01;
      final dueNow = pastMonth || (!futureMonth && currentMonthPastGrace);
      if (!fullyPaid && dueNow && room.tenantId != null) overdue += 1;
    }

    return FinanceStats(
      month: selectedMonth,
      collected: collected,
      expected: expected,
      outstanding: outstanding,
      collectionRate: expected <= 0
          ? 0
          : (collected / expected * 100).clamp(0, 100).toDouble(),
      occupancyRate: rooms.isEmpty ? 0 : occupied / rooms.length * 100,
      occupiedRooms: occupied,
      totalRooms: rooms.length,
      overdueTenants: overdue,
      verifiedPayments: monthlyPayments
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)),
      history: monthlyHistory(
        rooms: rooms,
        payments: payments,
        throughMonth: selectedMonth,
      ),
    );
  }

  /// Six months of verified monthly collections ending at [throughMonth].
  ///
  /// Only rent payments count: move-in payments and pending rows are excluded
  /// so the chart always matches the Collected total for the same month.
  static List<FinanceMonthTotal> monthlyHistory({
    required List<Room> rooms,
    required List<Payment> payments,
    required String throughMonth,
    int months = 6,
  }) {
    final roomIds = rooms.map((room) => room.id).toSet();
    final totals = <String, double>{};
    for (final payment in payments) {
      if (!roomIds.contains(payment.roomId) ||
          payment.status != PaymentStatus.verified ||
          payment.isMoveIn ||
          payment.paymentTypeNeedsReview ||
          payment.month.isEmpty) {
        continue;
      }
      totals.update(
        payment.month,
        (value) => value + payment.amount,
        ifAbsent: () => payment.amount,
      );
    }

    final history = <FinanceMonthTotal>[];
    for (var offset = months - 1; offset >= 0; offset--) {
      final month = AppHelpers.shiftMonth(throughMonth, -offset);
      history.add(
        FinanceMonthTotal(month: month, collected: totals[month] ?? 0),
      );
    }
    return history;
  }
}
