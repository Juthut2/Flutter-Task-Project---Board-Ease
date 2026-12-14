import '../models/reservation.dart';

/// Decides whether a tenant may review a boarding house or room.
///
/// Eligibility comes from a real approved reservation. Pending, declined, and
/// cancelled requests never grant review rights.
class ReviewEligibility {
  const ReviewEligibility._();

  static Reservation? approvedReservationForHouse({
    required String tenantId,
    required String houseId,
    required List<Reservation> reservations,
  }) {
    return _latest(
      reservations.where(
        (item) =>
            item.tenantId == tenantId &&
            item.houseId == houseId &&
            item.status == ReservationStatus.approved,
      ),
    );
  }

  static Reservation? approvedReservationForRoom({
    required String tenantId,
    required String roomId,
    required List<Reservation> reservations,
  }) {
    return _latest(
      reservations.where(
        (item) =>
            item.tenantId == tenantId &&
            item.roomId == roomId &&
            item.status == ReservationStatus.approved,
      ),
    );
  }

  static bool canReviewHouse({
    required String tenantId,
    required String houseId,
    required List<Reservation> reservations,
  }) {
    return approvedReservationForHouse(
          tenantId: tenantId,
          houseId: houseId,
          reservations: reservations,
        ) !=
        null;
  }

  static bool canReviewRoom({
    required String tenantId,
    required String roomId,
    required List<Reservation> reservations,
  }) {
    return approvedReservationForRoom(
          tenantId: tenantId,
          roomId: roomId,
          reservations: reservations,
        ) !=
        null;
  }

  static Reservation? _latest(Iterable<Reservation> reservations) {
    Reservation? latest;
    for (final item in reservations) {
      if (latest == null || item.createdAt.isAfter(latest.createdAt)) {
        latest = item;
      }
    }
    return latest;
  }
}
