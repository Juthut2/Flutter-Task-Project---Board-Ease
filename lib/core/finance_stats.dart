import 'dart:math' as math;

import '../models/boarding_house.dart';
import '../models/payment.dart';
import '../models/room.dart';
import 'helpers.dart';

/// One month of money used by the finance charts.
///
/// [amount] is interpreted by the chart that owns the list: either cash
/// collected in that month or rent coverage for that rental month.
class FinanceMonthTotal {
  const FinanceMonthTotal({required this.month, required this.amount});

  final String month;
  final double amount;
}

/// Money totals for one boarding house and one month, plus all-time totals.
///
/// Two different dates matter and must never be mixed:
///
/// * **Collection date** - when a verified payment actually reached the owner
///   (`verifiedAt`, or `createdAt` for older verified rows). Cash collections,
///   [collected] and [cashHistory] use this date.
/// * **Rental month** - the month the payment covers (`Payment.month`).
///   [expected], [covered], [outstanding], and [coverageHistory] use this date.
///
/// A January 2027 payment received in December 2026 therefore increases
/// December's cash collection and January's rent coverage, without being
/// counted twice.
class FinanceStats {
  const FinanceStats({
    required this.month,
    required this.collected,
    required this.expected,
    required this.covered,
    required this.outstanding,
    required this.collectionRate,
    required this.occupancyRate,
    required this.occupiedRooms,
    required this.availableRooms,
    required this.totalRooms,
    required this.overdueTenants,
    required this.verifiedPayments,
    required this.coveringPayments,
    required this.cashHistory,
    required this.coverageHistory,
    this.moveInHistory = const <FinanceMonthTotal>[],
    required this.overallCollected,
    required this.overallExpected,
    required this.overallCovered,
    required this.overallOutstanding,
    required this.overallCollectionRate,
    required this.overallVerifiedPayments,
    required this.overallOccupiedRooms,
    required this.overallAvailableRooms,
    required this.overallTotalRooms,
    required this.overallOccupancyRate,
    required this.overallOverdueTenants,
    this.moveInTotal = 0,
    this.overallMoveInTotal = 0,
    this.depositsHeld = 0,
    this.overallDepositsHeld = 0,
    this.rejectedCount = 0,
    this.overallRejectedCount = 0,
  });

  /// The selected rental month (`yyyy-MM`).
  final String month;

  /// Rent money actually received/verified during [month].
  final double collected;

  /// Rental obligations for [month] from currently occupied rooms.
  final double expected;

  /// Part of [expected] already covered by verified payments for [month].
  final double covered;

  /// Part of [expected] still unpaid after verified coverage.
  final double outstanding;

  /// Percentage 0-100 of [expected] covered by verified rent payments.
  final double collectionRate;

  /// Occupied rooms divided by all rentable rooms, as a percentage.
  final double occupancyRate;
  final int occupiedRooms;
  final int availableRooms;
  final int totalRooms;

  /// Occupied rooms past the due date and grace period whose rent for [month]
  /// is not fully covered by verified payments.
  final int overdueTenants;

  /// Verified rent payments received during [month], newest first.
  final List<Payment> verifiedPayments;

  /// Verified rent payments that cover the rental month [month].
  final List<Payment> coveringPayments;

  /// Six months of cash received, oldest first, ending at [month].
  final List<FinanceMonthTotal> cashHistory;

  /// Six months of rent coverage by rental month, oldest first, ending at
  /// [month].
  final List<FinanceMonthTotal> coverageHistory;

  /// Six months of move-in cash (advance rent + deposit), kept separate from
  /// monthly rent so the chart can distinguish deposits and move-in money.
  final List<FinanceMonthTotal> moveInHistory;

  /// All verified rent ever received for the rooms in this scope.
  final double overallCollected;

  /// Obligations for every rental month that has a payment record, plus the
  /// current month. This makes all-time figures independent of the month
  /// selector while keeping the calculation tied to real records.
  final double overallExpected;

  /// Covered part of [overallExpected].
  final double overallCovered;

  /// Unpaid part of [overallExpected].
  final double overallOutstanding;

  /// Percentage 0-100 of [overallExpected] covered by verified payments.
  final double overallCollectionRate;

  /// Number of verified rent payments ever received.
  final int overallVerifiedPayments;

  final int overallOccupiedRooms;
  final int overallAvailableRooms;
  final int overallTotalRooms;
  final double overallOccupancyRate;

  /// Rooms with at least one unpaid rental month that is already past due.
  final int overallOverdueTenants;

  /// Move-in cash received during [month] (advance rent + deposit).
  final double moveInTotal;

  /// All verified move-in cash ever received.
  final double overallMoveInTotal;

  /// Refundable deposits held from verified move-in payments.
  final double depositsHeld;

  /// Alias kept explicit for the overall view.
  final double overallDepositsHeld;

  /// Rejected submissions created during [month].
  final int rejectedCount;

  /// All rejected submissions kept in the review history.
  final int overallRejectedCount;

  factory FinanceStats.compute({
    required List<Room> rooms,
    required List<Payment> payments,
    String? month,
    DateTime? now,
    HouseRules rules = const HouseRules(),
  }) {
    final clock = now ?? DateTime.now();
    final currentMonth = AppHelpers.monthKey(clock);
    final selectedMonth = month ?? currentMonth;
    final roomIds = rooms.map((room) => room.id).toSet();
    final scopedPayments = payments
        .where((payment) => roomIds.contains(payment.roomId))
        .toList();
    final rentPayments = scopedPayments.where(_isVerifiedRent).toList();

    final receivedThisMonth = <Payment>[];
    final coveringThisMonth = <Payment>[];
    for (final payment in scopedPayments) {
      if (payment.status != PaymentStatus.verified) continue;
      if (payment.isMoveIn && payment.hasRentSplit) {
        if (payment.rentCoverage().containsKey(selectedMonth)) {
          coveringThisMonth.add(payment);
        }
      } else if (_isVerifiedRent(payment)) {
        if (AppHelpers.monthKey(collectionDate(payment)) == selectedMonth) {
          receivedThisMonth.add(payment);
        }
        if (payment.month == selectedMonth) {
          coveringThisMonth.add(payment);
        }
      }
    }

    final paidPerRoom = <String, double>{};
    for (final payment in coveringThisMonth) {
      final amounts = payment.isMoveIn
          ? <String, double>{
              payment.roomId: payment.rentCoverage()[selectedMonth] ?? 0,
            }
          : <String, double>{payment.roomId: payment.amount};
      amounts.forEach((roomId, amount) {
        if (amount <= 0) return;
        paidPerRoom.update(
          roomId,
          (value) => value + amount,
          ifAbsent: () => amount,
        );
      });
    }

    var moveInTotal = 0.0;
    var overallMoveInTotal = 0.0;
    var overallDepositsHeld = 0.0;
    var rejectedCount = 0;
    var overallRejectedCount = 0;
    for (final payment in scopedPayments) {
      if (payment.status == PaymentStatus.rejected) {
        overallRejectedCount += 1;
        if (AppHelpers.monthKey(payment.createdAt) == selectedMonth) {
          rejectedCount += 1;
        }
      }
      if (payment.status != PaymentStatus.verified || !payment.isMoveIn) {
        continue;
      }
      overallMoveInTotal += payment.amount;
      overallDepositsHeld += payment.effectiveDepositAmount;
      if (AppHelpers.monthKey(collectionDate(payment)) == selectedMonth) {
        moveInTotal += payment.amount;
      }
    }

    var collected = 0.0;
    for (final payment in receivedThisMonth) {
      collected += payment.amount;
    }

    var expected = 0.0;
    var covered = 0.0;
    var outstanding = 0.0;
    var occupied = 0;
    var available = 0;
    var overdue = 0;
    final pastMonth = selectedMonth.compareTo(currentMonth) < 0;
    final futureMonth = selectedMonth.compareTo(currentMonth) > 0;
    final due = DateTime(clock.year, clock.month, rules.dueDay);
    final graceEnd = due.add(Duration(days: rules.graceDays + 1));
    final currentMonthPastGrace = !clock.isBefore(graceEnd);

    for (final room in rooms) {
      if (room.status == RoomStatus.available) available += 1;
      if (room.status != RoomStatus.occupied) continue;
      occupied += 1;
      expected += room.monthlyRate;
      final paid = paidPerRoom[room.id] ?? 0;
      final coveredAmount = math.min(room.monthlyRate, paid);
      covered += coveredAmount;
      final remaining = math.max(0.0, room.monthlyRate - paid);
      outstanding += remaining;

      final fullyPaid = paid >= room.monthlyRate - 0.01;
      final dueNow = pastMonth || (!futureMonth && currentMonthPastGrace);
      if (!fullyPaid && dueNow && room.tenantId != null) overdue += 1;
    }

    final overall = _overallTotals(
      rooms: rooms,
      rentPayments: rentPayments,
      allPayments: scopedPayments,
      currentMonth: currentMonth,
      clock: clock,
      rules: rules,
    );

    return FinanceStats(
      month: selectedMonth,
      collected: collected,
      expected: expected,
      covered: covered,
      outstanding: outstanding,
      collectionRate: _percentage(covered, expected),
      occupancyRate: rooms.isEmpty ? 0 : occupied / rooms.length * 100,
      occupiedRooms: occupied,
      availableRooms: available,
      totalRooms: rooms.length,
      overdueTenants: overdue,
      verifiedPayments: _newestFirst(receivedThisMonth),
      coveringPayments: _newestFirst(coveringThisMonth),
      cashHistory: monthlyCashHistory(
        rooms: rooms,
        payments: rentPayments,
        throughMonth: selectedMonth,
      ),
      coverageHistory: monthlyCoverageHistory(
        rooms: rooms,
        payments: scopedPayments,
        throughMonth: selectedMonth,
      ),
      moveInHistory: monthlyMoveInHistory(
        rooms: rooms,
        payments: scopedPayments,
        throughMonth: selectedMonth,
      ),
      overallCollected: overall.collected,
      overallExpected: overall.expected,
      overallCovered: overall.covered,
      overallOutstanding: overall.outstanding,
      overallCollectionRate: _percentage(overall.covered, overall.expected),
      overallVerifiedPayments: rentPayments.length,
      overallOccupiedRooms: occupied,
      overallAvailableRooms: available,
      overallTotalRooms: rooms.length,
      overallOccupancyRate: rooms.isEmpty ? 0 : occupied / rooms.length * 100,
      overallOverdueTenants: overall.overdueRooms.length,
      moveInTotal: moveInTotal,
      overallMoveInTotal: overallMoveInTotal,
      depositsHeld: overallDepositsHeld,
      overallDepositsHeld: overallDepositsHeld,
      rejectedCount: rejectedCount,
      overallRejectedCount: overallRejectedCount,
    );
  }

  /// Combines per-house statistics for the owner's "All houses" view.
  ///
  /// Every house is computed with its own rules first, then the amounts are
  /// summed. Rates are recalculated from the combined totals so the result is
  /// not an average of averages.
  factory FinanceStats.combine(List<FinanceStats> parts) {
    if (parts.isEmpty) {
      return FinanceStats.empty(month: AppHelpers.currentMonth());
    }
    final first = parts.first;
    var collected = 0.0;
    var expected = 0.0;
    var covered = 0.0;
    var outstanding = 0.0;
    var occupied = 0;
    var available = 0;
    var total = 0;
    var overdue = 0;
    var overallCollected = 0.0;
    var overallExpected = 0.0;
    var overallCovered = 0.0;
    var overallOutstanding = 0.0;
    var overallPayments = 0;
    var overallOccupied = 0;
    var overallAvailable = 0;
    var overallTotal = 0;
    var overallOverdue = 0;
    var moveInTotal = 0.0;
    var overallMoveInTotal = 0.0;
    var depositsHeld = 0.0;
    var rejected = 0;
    var overallRejected = 0;
    final verified = <Payment>[];
    final covering = <Payment>[];

    for (final part in parts) {
      collected += part.collected;
      expected += part.expected;
      covered += part.covered;
      outstanding += part.outstanding;
      occupied += part.occupiedRooms;
      available += part.availableRooms;
      total += part.totalRooms;
      overdue += part.overdueTenants;
      overallCollected += part.overallCollected;
      overallExpected += part.overallExpected;
      overallCovered += part.overallCovered;
      overallOutstanding += part.overallOutstanding;
      overallPayments += part.overallVerifiedPayments;
      overallOccupied += part.overallOccupiedRooms;
      overallAvailable += part.overallAvailableRooms;
      overallTotal += part.overallTotalRooms;
      overallOverdue += part.overallOverdueTenants;
      moveInTotal += part.moveInTotal;
      overallMoveInTotal += part.overallMoveInTotal;
      depositsHeld += part.overallDepositsHeld;
      rejected += part.rejectedCount;
      overallRejected += part.overallRejectedCount;
      verified.addAll(part.verifiedPayments);
      covering.addAll(part.coveringPayments);
    }

    final cashHistory = <FinanceMonthTotal>[];
    final coverageHistory = <FinanceMonthTotal>[];
    final moveInHistory = <FinanceMonthTotal>[];
    for (var index = 0; index < first.cashHistory.length; index++) {
      var cash = 0.0;
      var coverage = 0.0;
      var moveIn = 0.0;
      for (final part in parts) {
        if (index < part.cashHistory.length) {
          cash += part.cashHistory[index].amount;
        }
        if (index < part.coverageHistory.length) {
          coverage += part.coverageHistory[index].amount;
        }
        if (index < part.moveInHistory.length) {
          moveIn += part.moveInHistory[index].amount;
        }
      }
      cashHistory.add(
        FinanceMonthTotal(month: first.cashHistory[index].month, amount: cash),
      );
      coverageHistory.add(
        FinanceMonthTotal(
          month: first.coverageHistory[index].month,
          amount: coverage,
        ),
      );
      moveInHistory.add(
        FinanceMonthTotal(
          month: first.cashHistory[index].month,
          amount: moveIn,
        ),
      );
    }

    return FinanceStats(
      month: first.month,
      collected: collected,
      expected: expected,
      covered: covered,
      outstanding: outstanding,
      collectionRate: _percentage(covered, expected),
      occupancyRate: total == 0 ? 0 : occupied / total * 100,
      occupiedRooms: occupied,
      availableRooms: available,
      totalRooms: total,
      overdueTenants: overdue,
      verifiedPayments: _newestFirst(verified),
      coveringPayments: _newestFirst(covering),
      cashHistory: cashHistory,
      coverageHistory: coverageHistory,
      moveInHistory: moveInHistory,
      overallCollected: overallCollected,
      overallExpected: overallExpected,
      overallCovered: overallCovered,
      overallOutstanding: overallOutstanding,
      overallCollectionRate: _percentage(overallCovered, overallExpected),
      overallVerifiedPayments: overallPayments,
      overallOccupiedRooms: overallOccupied,
      overallAvailableRooms: overallAvailable,
      overallTotalRooms: overallTotal,
      overallOccupancyRate: overallTotal == 0
          ? 0
          : overallOccupied / overallTotal * 100,
      overallOverdueTenants: overallOverdue,
      moveInTotal: moveInTotal,
      overallMoveInTotal: overallMoveInTotal,
      depositsHeld: depositsHeld,
      overallDepositsHeld: depositsHeld,
      rejectedCount: rejected,
      overallRejectedCount: overallRejected,
    );
  }

  /// Empty totals used before a live portfolio stream has data.
  factory FinanceStats.empty({required String month}) {
    return FinanceStats(
      month: month,
      collected: 0,
      expected: 0,
      covered: 0,
      outstanding: 0,
      collectionRate: 0,
      occupancyRate: 0,
      occupiedRooms: 0,
      availableRooms: 0,
      totalRooms: 0,
      overdueTenants: 0,
      verifiedPayments: const <Payment>[],
      coveringPayments: const <Payment>[],
      cashHistory: _emptyHistory(month),
      coverageHistory: _emptyHistory(month),
      moveInHistory: _emptyHistory(month),
      overallCollected: 0,
      overallExpected: 0,
      overallCovered: 0,
      overallOutstanding: 0,
      overallCollectionRate: 0,
      overallVerifiedPayments: 0,
      overallOccupiedRooms: 0,
      overallAvailableRooms: 0,
      overallTotalRooms: 0,
      overallOccupancyRate: 0,
      overallOverdueTenants: 0,
    );
  }

  /// The date a payment is treated as money received.
  ///
  /// Verified rows written by the current app always store `verifiedAt`.
  /// Legacy verified rows are matched to their creation date instead of being
  /// dropped from historical totals.
  static DateTime collectionDate(Payment payment) {
    return payment.verifiedAt ?? payment.createdAt;
  }

  /// Six months of verified cash receipts ending at [throughMonth].
  static List<FinanceMonthTotal> monthlyCashHistory({
    required List<Room> rooms,
    required List<Payment> payments,
    required String throughMonth,
    int months = 6,
  }) {
    final roomIds = rooms.map((room) => room.id).toSet();
    final totals = <String, double>{};
    for (final payment in payments) {
      if (!roomIds.contains(payment.roomId) || !_isVerifiedRent(payment)) {
        continue;
      }
      final month = AppHelpers.monthKey(collectionDate(payment));
      totals.update(
        month,
        (value) => value + payment.amount,
        ifAbsent: () => payment.amount,
      );
    }
    return _history(throughMonth: throughMonth, months: months, totals: totals);
  }

  /// Six months of rent coverage, attributed to the covered rental month.
  static List<FinanceMonthTotal> monthlyCoverageHistory({
    required List<Room> rooms,
    required List<Payment> payments,
    required String throughMonth,
    int months = 6,
  }) {
    final roomIds = rooms.map((room) => room.id).toSet();
    final paidPerMonth = <String, Map<String, double>>{};
    for (final payment in payments) {
      if (!roomIds.contains(payment.roomId) ||
          payment.status != PaymentStatus.verified) {
        continue;
      }
      if (payment.isMoveIn) {
        if (!payment.hasRentSplit) continue;
        payment.rentCoverage().forEach((month, amount) {
          paidPerMonth
              .putIfAbsent(month, () => <String, double>{})
              .update(
                payment.roomId,
                (value) => value + amount,
                ifAbsent: () => amount,
              );
        });
        continue;
      }
      if (!_isVerifiedRent(payment)) continue;
      paidPerMonth
          .putIfAbsent(payment.month, () => <String, double>{})
          .update(
            payment.roomId,
            (value) => value + payment.amount,
            ifAbsent: () => payment.amount,
          );
    }

    final totals = <String, double>{};
    for (var offset = months - 1; offset >= 0; offset--) {
      final month = AppHelpers.shiftMonth(throughMonth, -offset);
      final paidRooms = paidPerMonth[month] ?? const <String, double>{};
      var coverage = 0.0;
      for (final room in rooms) {
        if (room.status != RoomStatus.occupied) continue;
        coverage += math.min(room.monthlyRate, paidRooms[room.id] ?? 0);
      }
      totals[month] = coverage;
    }
    return _history(throughMonth: throughMonth, months: months, totals: totals);
  }

  /// Six months of move-in cash (advance rent + deposit) by receipt date.
  static List<FinanceMonthTotal> monthlyMoveInHistory({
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
          !payment.isMoveIn) {
        continue;
      }
      final month = AppHelpers.monthKey(collectionDate(payment));
      totals.update(
        month,
        (value) => value + payment.amount,
        ifAbsent: () => payment.amount,
      );
    }
    return _history(throughMonth: throughMonth, months: months, totals: totals);
  }

  static _OverallTotals _overallTotals({
    required List<Room> rooms,
    required List<Payment> rentPayments,
    required List<Payment> allPayments,
    required String currentMonth,
    required DateTime clock,
    required HouseRules rules,
  }) {
    final paidPerMonth = <String, Map<String, double>>{};
    for (final payment in allPayments) {
      if (payment.status != PaymentStatus.verified) continue;
      if (payment.isMoveIn) {
        if (!payment.hasRentSplit) continue;
        payment.rentCoverage().forEach((month, amount) {
          paidPerMonth
              .putIfAbsent(month, () => <String, double>{})
              .update(
                payment.roomId,
                (value) => value + amount,
                ifAbsent: () => amount,
              );
        });
        continue;
      }
      if (!_isVerifiedRent(payment)) continue;
      paidPerMonth
          .putIfAbsent(payment.month, () => <String, double>{})
          .update(
            payment.roomId,
            (value) => value + payment.amount,
            ifAbsent: () => payment.amount,
          );
    }

    // Include the current month even when nothing was ever paid, so the
    // current obligations always appear in the overall view.
    final months = <String>{currentMonth, ...paidPerMonth.keys};
    final currentDue = DateTime(clock.year, clock.month, rules.dueDay);
    final currentGraceEnd = currentDue.add(Duration(days: rules.graceDays + 1));
    final currentPastGrace = !clock.isBefore(currentGraceEnd);

    var expected = 0.0;
    var covered = 0.0;
    var outstanding = 0.0;
    final overdueRooms = <String>{};
    for (final month in months) {
      final paidRooms = paidPerMonth[month] ?? const <String, double>{};
      final isPast = month.compareTo(currentMonth) < 0;
      final isCurrent = month == currentMonth;
      final isDue = isPast || (isCurrent && currentPastGrace);
      for (final room in rooms) {
        if (room.status != RoomStatus.occupied) continue;
        expected += room.monthlyRate;
        final paid = paidRooms[room.id] ?? 0;
        covered += math.min(room.monthlyRate, paid);
        if (paid < room.monthlyRate - 0.01) {
          outstanding += room.monthlyRate - paid;
          if (isDue && room.tenantId != null) overdueRooms.add(room.id);
        }
      }
    }

    var collected = 0.0;
    for (final payment in rentPayments) {
      collected += payment.amount;
    }

    return _OverallTotals(
      collected: collected,
      expected: expected,
      covered: covered,
      outstanding: outstanding,
      overdueRooms: overdueRooms,
    );
  }

  static List<FinanceMonthTotal> _history({
    required String throughMonth,
    required int months,
    required Map<String, double> totals,
  }) {
    final history = <FinanceMonthTotal>[];
    for (var offset = months - 1; offset >= 0; offset--) {
      final month = AppHelpers.shiftMonth(throughMonth, -offset);
      history.add(FinanceMonthTotal(month: month, amount: totals[month] ?? 0));
    }
    return history;
  }

  static List<FinanceMonthTotal> _emptyHistory(String throughMonth) {
    return <FinanceMonthTotal>[
      for (var offset = 5; offset >= 0; offset--)
        FinanceMonthTotal(
          month: AppHelpers.shiftMonth(throughMonth, -offset),
          amount: 0,
        ),
    ];
  }

  static List<Payment> _newestFirst(List<Payment> payments) {
    final sorted = List<Payment>.of(payments)
      ..sort((a, b) => collectionDate(b).compareTo(collectionDate(a)));
    return sorted;
  }

  static double _percentage(double numerator, double denominator) {
    if (denominator <= 0) return 0;
    return (numerator / denominator * 100).clamp(0, 100).toDouble();
  }

  static bool _isVerifiedRent(Payment payment) {
    return payment.status == PaymentStatus.verified &&
        !payment.isMoveIn &&
        !payment.paymentTypeNeedsReview &&
        payment.month.isNotEmpty;
  }
}

class _OverallTotals {
  const _OverallTotals({
    required this.collected,
    required this.expected,
    required this.covered,
    required this.outstanding,
    required this.overdueRooms,
  });

  final double collected;
  final double expected;
  final double covered;
  final double outstanding;
  final Set<String> overdueRooms;
}
