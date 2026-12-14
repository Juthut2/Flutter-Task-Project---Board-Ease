import 'dart:math' as math;

import '../models/payment.dart';
import '../models/reservation.dart';
import '../models/room.dart';
import 'helpers.dart';

/// The tenant's rental of one room plus this month's payment state.
class TenantRental {
  const TenantRental({
    required this.reservation,
    required this.room,
    required this.dueMonth,
    this.verifiedPayment,
    this.pendingPayment,
    this.verifiedMoveInPayment,
    this.pendingMoveInPayment,
  });

  final Reservation reservation;
  final Room room;
  final String dueMonth;
  final Payment? verifiedPayment;
  final Payment? pendingPayment;

  /// A verified move-in payment for this room, if one exists.
  final Payment? verifiedMoveInPayment;

  /// A move-in payment still waiting for owner review, if one exists.
  final Payment? pendingMoveInPayment;

  bool get isPaid => verifiedPayment != null;

  bool get hasPendingPayment =>
      pendingPayment != null || pendingMoveInPayment != null;

  bool get isDue => !isPaid && !hasPendingPayment;

  /// The pending item shown in rental/payment status UI, including move-in.
  Payment? get pendingForDisplay => pendingPayment ?? pendingMoveInPayment;

  bool get hasVerifiedMoveIn => verifiedMoveInPayment != null;

  bool get hasPendingMoveIn => pendingMoveInPayment != null;

  /// Move-in payments are only offered once, during the reservation/renting
  /// flow. A verified or pending move-in submission blocks a repeat.
  bool get canPayMoveIn => !hasVerifiedMoveIn && !hasPendingMoveIn;
}

/// Resolves a tenant's rentals from live rooms, reservations, and payments.
///
/// A tenant may rent more than one room, including rooms in different houses.
/// Each room keeps its own reservation, due month, and payment history.
class TenantRentalSummary {
  const TenantRentalSummary._();

  /// The first active rental, preserved for single-room screens.
  static TenantRental? active({
    required String tenantId,
    required List<Reservation> reservations,
    required List<Room> rooms,
    required List<Payment> payments,
    DateTime? now,
  }) {
    final all = activeAll(
      tenantId: tenantId,
      reservations: reservations,
      rooms: rooms,
      payments: payments,
      now: now,
    );
    return all.isEmpty ? null : all.first;
  }

  /// Every active rental owned by [tenantId], in room order.
  static List<TenantRental> activeAll({
    required String tenantId,
    required List<Reservation> reservations,
    required List<Room> rooms,
    required List<Payment> payments,
    DateTime? now,
  }) {
    if (tenantId.isEmpty) return const <TenantRental>[];
    final current = now ?? DateTime.now();
    final month = AppHelpers.monthKey(current);
    final rentals = <TenantRental>[];

    for (final room in rooms) {
      if (room.tenantId != tenantId) continue;
      if (room.status == RoomStatus.available) continue;

      final approved = reservations
          .where(
            (item) =>
                item.status == ReservationStatus.approved &&
                item.roomId == room.id &&
                item.tenantId == tenantId,
          )
          .toList();
      final activeReservation = _latest(approved);
      if (activeReservation == null) continue;

      Payment? verified;
      Payment? pending;
      Payment? verifiedMoveIn;
      Payment? pendingMoveIn;
      final verifiedCoverage = <String, double>{};
      for (final payment in payments) {
        if (payment.tenantId != tenantId) continue;
        if (payment.roomId != room.id) continue;
        if (payment.isMoveIn) {
          if (payment.status == PaymentStatus.verified) {
            verifiedMoveIn = _latestPayment(verifiedMoveIn, payment);
            payment.rentCoverage().forEach((coveredMonth, amount) {
              verifiedCoverage.update(
                coveredMonth,
                (value) => value + amount,
                ifAbsent: () => amount,
              );
            });
          } else if (payment.status == PaymentStatus.pending) {
            pendingMoveIn = _latestPayment(pendingMoveIn, payment);
          }
          continue;
        }
        if (payment.status == PaymentStatus.verified) {
          verifiedCoverage.update(
            payment.month,
            (value) => value + payment.amount,
            ifAbsent: () => payment.amount,
          );
          if (payment.month == month) {
            verified = _latestPayment(verified, payment);
          }
        } else if (payment.status == PaymentStatus.pending &&
            payment.month == month) {
          pending = _latestPayment(pending, payment);
        }
      }

      if ((verifiedCoverage[month] ?? 0) < room.monthlyRate - 0.01) {
        verified = null;
      } else {
        verified ??= verifiedMoveIn;
      }

      final moveInMonth = _parseMonth(
        AppHelpers.monthKey(activeReservation.moveInDate),
      );
      var firstDueMonth = _parseMonth(month)!;
      if (moveInMonth != null && moveInMonth.isAfter(firstDueMonth)) {
        firstDueMonth = moveInMonth;
      }
      var due = firstDueMonth;
      for (var index = 0; index <= verifiedCoverage.length; index++) {
        if ((verifiedCoverage[AppHelpers.monthKey(due)] ?? 0) <
            room.monthlyRate - 0.01) {
          break;
        }
        due = DateTime(due.year, due.month + 1, 1);
      }
      final dueMonth = AppHelpers.monthKey(due);

      rentals.add(
        TenantRental(
          reservation: activeReservation,
          room: room,
          dueMonth: dueMonth,
          verifiedPayment: verified,
          pendingPayment: pending,
          verifiedMoveInPayment: verifiedMoveIn,
          pendingMoveInPayment: pendingMoveIn,
        ),
      );
    }
    return rentals;
  }

  /// Months that still need a monthly rent payment for [rental].
  ///
  /// The list always starts at the reservation's move-in month. Verified
  /// monthly payments and the advance-rent portion of a verified move-in
  /// payment reduce the obligation, so already-covered months are not offered
  /// again. When everything is covered, the next two months are offered so a
  /// tenant can still legitimately pay rent in advance.
  static List<String> payableMonths({
    required TenantRental rental,
    required List<Payment> payments,
    DateTime? now,
    int futureMonths = 2,
  }) {
    final current = now ?? DateTime.now();
    final horizon = math.max(0, futureMonths);
    final moveInMonth = AppHelpers.monthKey(rental.reservation.moveInDate);
    final lastMonthDate = DateTime(current.year, current.month + horizon, 1);
    final moveInDate = _parseMonth(moveInMonth)!;
    final lastMonth = AppHelpers.monthKey(
      moveInDate.isAfter(lastMonthDate) ? moveInDate : lastMonthDate,
    );

    final paid = <String, double>{};
    final pending = <String, double>{};
    for (final payment in payments) {
      if (payment.tenantId != rental.reservation.tenantId &&
          payment.tenantId.isNotEmpty) {
        continue;
      }
      if (payment.roomId != rental.room.id) continue;
      if (payment.status == PaymentStatus.rejected) continue;
      if (payment.isMoveIn) {
        if (!payment.hasRentSplit) continue;
        final coverage = payment.rentCoverage();
        final target = payment.status == PaymentStatus.verified
            ? paid
            : pending;
        coverage.forEach((month, amount) {
          target.update(
            month,
            (value) => value + amount,
            ifAbsent: () => amount,
          );
        });
        continue;
      }
      if (payment.month.isEmpty) continue;
      final target = payment.status == PaymentStatus.verified ? paid : pending;
      target.update(
        payment.month,
        (value) => value + payment.amount,
        ifAbsent: () => payment.amount,
      );
    }

    final months = <String>[];
    var cursor = _parseMonth(moveInMonth);
    final end = _parseMonth(lastMonth);
    while (cursor != null && end != null && !cursor.isAfter(end)) {
      final month = AppHelpers.monthKey(cursor);
      final covered = paid[month] ?? 0;
      final pendingAmount = pending[month] ?? 0;
      if (covered < rental.room.monthlyRate - 0.01 &&
          pendingAmount < rental.room.monthlyRate - 0.01) {
        months.add(month);
      }
      cursor = DateTime(cursor.year, cursor.month + 1, 1);
    }

    if (months.isNotEmpty) return months;

    // The full obligation window is already verified or pending. Offer only
    // new months beyond that window; never re-offer a month covered by advance
    // rent just because the current window had no unpaid months.
    var futureCursor = _parseMonth(lastMonth)!;
    var added = 0;
    while (added <= horizon) {
      futureCursor = DateTime(futureCursor.year, futureCursor.month + 1, 1);
      final month = AppHelpers.monthKey(futureCursor);
      if ((paid[month] ?? 0) >= rental.room.monthlyRate - 0.01 ||
          (pending[month] ?? 0) >= rental.room.monthlyRate - 0.01) {
        continue;
      }
      months.add(month);
      added++;
    }
    return months;
  }

  /// Rent already held for [month] from verified monthly and advance payments.
  static double coveredAmount({
    required String roomId,
    required String month,
    required List<Payment> payments,
  }) {
    var covered = 0.0;
    for (final payment in payments) {
      if (payment.roomId != roomId) continue;
      if (payment.status != PaymentStatus.verified) continue;
      if (payment.isMoveIn) {
        covered += payment.rentCoverage()[month] ?? 0;
      } else if (payment.month == month) {
        covered += payment.amount;
      }
    }
    return covered;
  }

  /// The pending reservation that blocks a new request for [roomId].
  static Reservation? blockingReservation(
    List<Reservation> reservations,
    String roomId,
  ) {
    for (final reservation in reservations) {
      if (reservation.roomId != roomId) continue;
      if (reservation.status == ReservationStatus.pending) {
        return reservation;
      }
    }
    return null;
  }

  static Payment? paymentForMonth({
    required List<Payment> payments,
    required String roomId,
    required String month,
  }) {
    Payment? latest;
    for (final payment in payments) {
      if (payment.roomId != roomId || payment.month != month) continue;
      latest = _latestPayment(latest, payment);
    }
    return latest;
  }

  static DateTime? _parseMonth(String month) {
    final parsed = DateTime.tryParse('$month-01');
    return parsed == null ? null : DateTime(parsed.year, parsed.month, 1);
  }

  static Reservation? _latest(List<Reservation> reservations) {
    Reservation? latest;
    for (final reservation in reservations) {
      latest = _latestReservation(latest, reservation);
    }
    return latest;
  }

  static Reservation? _latestReservation(
    Reservation? current,
    Reservation candidate,
  ) {
    if (current == null) return candidate;
    return candidate.createdAt.isAfter(current.createdAt) ? candidate : current;
  }

  static Payment? _latestPayment(Payment? current, Payment candidate) {
    if (current == null) return candidate;
    return candidate.createdAt.isAfter(current.createdAt) ? candidate : current;
  }
}

/// A simple rating aggregate used by house and room review displays.
class RatingSummary {
  const RatingSummary({
    required this.average,
    required this.count,
    required this.distribution,
  });

  final double average;
  final int count;

  /// Star value (1-5) to number of reviews.
  final Map<int, int> distribution;

  bool get hasReviews => count > 0;

  static RatingSummary empty() {
    return const RatingSummary(
      average: 0,
      count: 0,
      distribution: <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0},
    );
  }

  factory RatingSummary.fromStars(Iterable<int> stars) {
    final distribution = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
    var total = 0;
    var count = 0;
    for (final value in stars) {
      final star = math.min(5, math.max(1, value));
      distribution[star] = (distribution[star] ?? 0) + 1;
      total += star;
      count += 1;
    }
    return RatingSummary(
      average: count == 0 ? 0 : total / count,
      count: count,
      distribution: distribution,
    );
  }
}
