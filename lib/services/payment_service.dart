import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/constants.dart';
import '../core/helpers.dart';
import '../core/tenant_rental.dart';
import '../models/boarding_house.dart';
import '../models/payment.dart';
import '../models/reservation.dart';
import '../models/room.dart';
import 'data_errors.dart';

/// A safe, user-facing payment data failure.
class PaymentFailure implements Exception {
  const PaymentFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class PaymentService {
  PaymentService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Live payments for one boarding house, newest first.
  ///
  /// Both `ownerId` and `houseId` are filters so the query matches the
  /// security rules. The pair needs a composite index (see
  /// `firestore.indexes.json`).
  Stream<List<Payment>> watchHousePayments(
    String houseId, {
    required String ownerId,
  }) {
    if (ownerId.trim().isEmpty || houseId.trim().isEmpty) {
      return Stream<List<Payment>>.value(const <Payment>[]);
    }
    return _firestore
        .collection(AppConstants.paymentsCollection)
        .where('ownerId', isEqualTo: ownerId)
        .where('houseId', isEqualTo: houseId)
        .snapshots()
        .map((snapshot) {
          final payments = snapshot.docs
              .map((doc) => Payment.fromMap(doc.id, doc.data()))
              .toList();
          payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return payments;
        });
  }

  /// Live payment history for one tenant, newest first.
  Stream<List<Payment>> watchTenantPayments(String tenantId) {
    return _firestore
        .collection(AppConstants.paymentsCollection)
        .where('tenantId', isEqualTo: tenantId)
        .snapshots()
        .map((snapshot) {
          final payments = snapshot.docs
              .map((doc) => Payment.fromMap(doc.id, doc.data()))
              .toList();
          payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return payments;
        });
  }

  /// Live payments for every house owned by [ownerId], newest first.
  ///
  /// Used by the finance "All houses" view. A single equality filter on
  /// `ownerId` matches the owner read rule and needs no composite index.
  Stream<List<Payment>> watchOwnerPayments(String ownerId) {
    if (ownerId.trim().isEmpty) {
      return Stream<List<Payment>>.value(const <Payment>[]);
    }
    return _firestore
        .collection(AppConstants.paymentsCollection)
        .where('ownerId', isEqualTo: ownerId)
        .snapshots()
        .map((snapshot) {
          final payments = snapshot.docs
              .map((doc) => Payment.fromMap(doc.id, doc.data()))
              .toList();
          payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return payments;
        });
  }

  /// Submits a pending payment for owner review.
  ///
  /// Cash needs no proof image and is always created as pending so it can
  /// never be auto-verified. Online methods still require a Cloudinary proof.
  ///
  /// Duplicate and invalid obligations are rejected before writing:
  /// * one pending payment per room/month/type,
  /// * no second verified payment for a month that is already covered,
  /// * exactly one move-in payment per rental.
  Future<void> submitPayment(Payment payment) async {
    if (payment.roomId.isEmpty ||
        payment.houseId.isEmpty ||
        payment.ownerId.isEmpty ||
        payment.tenantId.isEmpty) {
      throw const PaymentFailure('This payment could not be prepared.');
    }
    if (payment.amount <= 0) {
      throw const PaymentFailure('Enter an amount greater than zero.');
    }
    if (!RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(payment.month)) {
      throw const PaymentFailure('Choose a valid payment month.');
    }
    if (payment.status != PaymentStatus.pending ||
        payment.verifiedAt != null ||
        (payment.verifiedBy?.isNotEmpty ?? false)) {
      throw const PaymentFailure('This payment could not be prepared.');
    }
    validateSplit(payment);
    if (payment.method.requiresProof) {
      final proofUrl = payment.proofUrl;
      if (proofUrl == null ||
          !proofUrl.startsWith('https://res.cloudinary.com/')) {
        throw const PaymentFailure('Upload a proof of payment image first.');
      }
    } else if (payment.proofUrl != null) {
      // Cash must never carry a proof image; the rules enforce this as well.
      throw const PaymentFailure('Cash payments do not need a proof image.');
    }

    try {
      final snapshot = await _firestore
          .collection(AppConstants.paymentsCollection)
          .where('tenantId', isEqualTo: payment.tenantId)
          .get();
      final tenantPayments = snapshot.docs
          .map((doc) => Payment.fromMap(doc.id, doc.data()))
          .toList();
      final existing = tenantPayments
          .where((item) => item.roomId == payment.roomId)
          .toList();

      final roomSnapshot = await _firestore
          .collection(AppConstants.roomsCollection)
          .doc(payment.roomId)
          .get();
      if (!roomSnapshot.exists) {
        throw const PaymentFailure('This room is no longer available.');
      }
      final room = Room.fromMap(roomSnapshot.id, roomSnapshot.data()!);
      if (room.tenantId != payment.tenantId ||
          room.ownerId != payment.ownerId ||
          room.effectiveHouseId != payment.houseId) {
        throw const PaymentFailure(
          'This payment is no longer linked to your active rental.',
        );
      }

      final reservationSnapshot = await _firestore
          .collection(AppConstants.reservationsCollection)
          .where('tenantId', isEqualTo: payment.tenantId)
          .get();
      final reservations = reservationSnapshot.docs
          .map((doc) => Reservation.fromMap(doc.id, doc.data()))
          .toList();
      final rental = TenantRentalSummary.active(
        tenantId: payment.tenantId,
        reservations: reservations,
        rooms: <Room>[room],
        payments: tenantPayments,
      );
      if (rental == null) {
        throw const PaymentFailure(
          'An approved active rental is required to submit this payment.',
        );
      }
      validateObligationMonth(
        payment: payment,
        rental: rental,
        existingPayments: tenantPayments,
      );
      if (payment.isMoveIn) {
        final houseSnapshot = await _firestore
            .collection(AppConstants.boardingHousesCollection)
            .doc(room.effectiveHouseId)
            .get();
        if (!houseSnapshot.exists) {
          throw const PaymentFailure(
            'The boarding house policy could not be verified.',
          );
        }
        final house = BoardingHouse.fromMap(
          houseSnapshot.id,
          houseSnapshot.data()!,
        );
        validateMoveInPolicy(payment: payment, room: room, house: house);
      }
      ensureNoDuplicate(payment, existing);
      await _firestore
          .collection(AppConstants.paymentsCollection)
          .add(payment.toMap());
    } on PaymentFailure {
      rethrow;
    } catch (error) {
      throw PaymentFailure(friendlyDataMessage(error));
    }
  }

  /// Verifies or rejects a pending payment in a transaction.
  ///
  /// The verifier UID is read from the signed-in session, and confirmation
  /// records both `verifiedAt` and `verifiedBy`. Rejections require a reason
  /// and keep the original row so history is never destroyed.
  Future<void> decide({
    required String paymentId,
    required bool approve,
    String? rejectionReason,
  }) async {
    if (paymentId.isEmpty) {
      throw const PaymentFailure('This payment could not be identified.');
    }
    final cleanReason = (rejectionReason ?? '').trim();
    if (!approve && cleanReason.isEmpty) {
      throw const PaymentFailure('Enter a short reason for the rejection.');
    }
    if (cleanReason.length > AppConstants.maxRejectionReasonLength) {
      throw const PaymentFailure(
        'Keep the rejection reason under '
        '${AppConstants.maxRejectionReasonLength} characters.',
      );
    }
    final ownerId = FirebaseAuth.instance.currentUser?.uid;
    if (ownerId == null || ownerId.isEmpty) {
      throw const PaymentFailure('Sign in again to review payments.');
    }
    try {
      final preview = await _firestore
          .collection(AppConstants.paymentsCollection)
          .doc(paymentId)
          .get();
      if (!preview.exists) {
        throw const PaymentFailure(
          'This payment no longer exists. Refresh the list.',
        );
      }
      final previewPayment = Payment.fromMap(preview.id, preview.data()!);
      if (previewPayment.status != PaymentStatus.pending) {
        throw const PaymentFailure(
          'This payment was already reviewed. Refresh the list.',
        );
      }
      final roomPreview = await _firestore
          .collection(AppConstants.roomsCollection)
          .doc(previewPayment.roomId)
          .get();
      final roomOwnerId =
          (roomPreview.data()?['ownerId'] as String?)?.trim() ?? '';
      if (roomOwnerId != ownerId) {
        throw const PaymentFailure(
          'Only the owner of this room can review this payment.',
        );
      }
      if (approve) {
        // A rejected row is kept forever, so this check must ignore other
        // pending/rejected submissions and only look at verified coverage.
        final tenantPayments = await _firestore
            .collection(AppConstants.paymentsCollection)
            .where('tenantId', isEqualTo: previewPayment.tenantId)
            .get();
        final siblings = tenantPayments.docs
            .map((doc) => Payment.fromMap(doc.id, doc.data()))
            .where((item) => item.roomId == previewPayment.roomId)
            .toList();
        ensureNotAlreadyCovered(previewPayment, siblings);
      }

      await _firestore.runTransaction((transaction) async {
        final reference = _firestore
            .collection(AppConstants.paymentsCollection)
            .doc(paymentId);
        final snapshot = await transaction.get(reference);
        if (!snapshot.exists) {
          throw const PaymentFailure(
            'This payment no longer exists. Refresh the list.',
          );
        }
        final payment = Payment.fromMap(snapshot.id, snapshot.data()!);
        if (payment.status != PaymentStatus.pending) {
          throw const PaymentFailure(
            'This payment was already reviewed. Refresh the list.',
          );
        }
        if (payment.roomId.isEmpty) {
          throw const PaymentFailure(
            'This payment is not linked to a room. Refresh the list.',
          );
        }
        // The rules enforce this too, but checking here keeps the message
        // friendly if another owner's payment is somehow opened.
        final roomReference = _firestore
            .collection(AppConstants.roomsCollection)
            .doc(payment.roomId);
        final roomSnapshot = await transaction.get(roomReference);
        if (!roomSnapshot.exists) {
          throw const PaymentFailure(
            'The room for this payment no longer exists. Refresh the list.',
          );
        }
        final roomOwnerId =
            (roomSnapshot.data()?['ownerId'] as String?)?.trim() ?? '';
        if (roomOwnerId != ownerId) {
          throw const PaymentFailure(
            'Only the owner of this room can review this payment.',
          );
        }
        final update = <String, dynamic>{
          'status': approve
              ? PaymentStatus.verified.value
              : PaymentStatus.rejected.value,
        };
        if (approve) {
          update['verifiedAt'] = FieldValue.serverTimestamp();
          update['verifiedBy'] = ownerId;
        } else {
          update['reviewedAt'] = FieldValue.serverTimestamp();
          update['rejectionReason'] = cleanReason;
        }
        transaction.update(reference, update);
      });
    } on PaymentFailure {
      rethrow;
    } catch (error) {
      throw PaymentFailure(friendlyDataMessage(error));
    }
  }

  static void validateSplit(Payment payment) {
    if (payment.isMoveIn) {
      final rent = payment.effectiveRentAmount;
      final deposit = payment.effectiveDepositAmount;
      if (rent <= 0 || payment.rentMonths <= 0) {
        throw const PaymentFailure(
          'A move-in payment needs advance rent and a covered month.',
        );
      }
      if ((rent + deposit - payment.amount).abs() > 0.01) {
        throw const PaymentFailure(
          'The move-in amount must equal advance rent plus deposit.',
        );
      }
      if (payment.rentMonths > AppConstants.maxPolicyMonths) {
        throw const PaymentFailure('This advance rent period is too long.');
      }
      if ((payment.reservationId ?? '').trim().isEmpty) {
        throw const PaymentFailure(
          'Move-in payments must be linked to your approved reservation.',
        );
      }
      return;
    }
    if ((payment.depositAmount ?? 0) > 0) {
      throw const PaymentFailure(
        'Deposits are only collected with a move-in payment.',
      );
    }
  }

  /// Confirms a submission belongs to an approved rental obligation and month.
  static void validateObligationMonth({
    required Payment payment,
    required TenantRental rental,
    required List<Payment> existingPayments,
    DateTime? now,
  }) {
    if (payment.roomId != rental.room.id ||
        payment.tenantId != rental.reservation.tenantId) {
      throw const PaymentFailure(
        'This payment does not match your active rental.',
      );
    }
    if (payment.isMoveIn) {
      final moveInMonth = AppHelpers.monthKey(
        DateTime(
          rental.reservation.moveInDate.year,
          rental.reservation.moveInDate.month,
          1,
        ),
      );
      if (payment.reservationId != rental.reservation.id ||
          payment.month != moveInMonth) {
        throw const PaymentFailure(
          'Move-in payment must use this reservation and its move-in month.',
        );
      }
      return;
    }
    final payable = TenantRentalSummary.payableMonths(
      rental: rental,
      payments: existingPayments,
      now: now,
    );
    if (!payable.contains(payment.month)) {
      throw const PaymentFailure(
        'Choose an unpaid rental month for this room.',
      );
    }
  }

  /// Verifies the submitted move-in split against saved room and house policy
  /// instead of trusting values supplied by the tenant client.
  static void validateMoveInPolicy({
    required Payment payment,
    required Room room,
    required BoardingHouse house,
  }) {
    final expectedRent = house.rules.advanceMonths * room.monthlyRate;
    final expectedDeposit = house.rules.depositMonths * room.monthlyRate;
    if ((payment.effectiveRentAmount - expectedRent).abs() > 0.01 ||
        (payment.effectiveDepositAmount - expectedDeposit).abs() > 0.01 ||
        payment.rentMonths != house.rules.advanceMonths) {
      throw const PaymentFailure(
        'The move-in payment no longer matches this house policy. Refresh '
        'the rental details and try again.',
      );
    }
  }

  static void ensureNoDuplicate(Payment payment, List<Payment> existing) {
    if (payment.isMoveIn) {
      if (existing.any(
        (item) =>
            item.isMoveIn &&
            _sameMoveInRental(item, payment) &&
            (item.status == PaymentStatus.verified ||
                item.status == PaymentStatus.pending),
      )) {
        throw const PaymentFailure(
          'A move-in payment already exists for this rental.',
        );
      }
      final coveredMonths = payment.rentCoverage().keys.toSet();
      if (existing.any(
        (item) =>
            !item.isMoveIn &&
            coveredMonths.contains(item.month) &&
            (item.status == PaymentStatus.verified ||
                item.status == PaymentStatus.pending),
      )) {
        throw const PaymentFailure(
          'A monthly payment is already recorded or under review for a month '
          'covered by this move-in payment.',
        );
      }
      if (existing.any(
        (item) =>
            item.isMoveIn &&
            (item.status == PaymentStatus.verified ||
                item.status == PaymentStatus.pending) &&
            payment.rentCoverage().keys.any(item.rentCoverage().containsKey),
      )) {
        throw const PaymentFailure(
          'Another move-in payment already covers or reserves a month in this '
          'rental.',
        );
      }
      return;
    }

    if (existing.any(
      (item) =>
          !item.isMoveIn &&
          item.month == payment.month &&
          item.status == PaymentStatus.pending,
    )) {
      throw const PaymentFailure(
        'A payment for this month is already under review.',
      );
    }
    if (existing.any(
      (item) =>
          !item.isMoveIn &&
          item.month == payment.month &&
          item.status == PaymentStatus.verified,
    )) {
      throw const PaymentFailure('This month is already marked as paid.');
    }
    if (existing.any(
      (item) =>
          item.isMoveIn &&
          (item.status == PaymentStatus.verified ||
              item.status == PaymentStatus.pending) &&
          item.rentCoverage().containsKey(payment.month),
    )) {
      throw const PaymentFailure(
        'A move-in payment already covers or reserves this month.',
      );
    }
  }

  static void ensureNotAlreadyCovered(Payment payment, List<Payment> siblings) {
    for (final other in siblings) {
      if (other.id == payment.id) continue;
      if (other.status != PaymentStatus.verified) continue;
      if (payment.isMoveIn) {
        if (other.isMoveIn && _sameMoveInRental(other, payment)) {
          throw const PaymentFailure(
            'This rental already has a verified move-in payment.',
          );
        }
        if (other.isMoveIn &&
            payment.rentCoverage().keys.any(other.rentCoverage().containsKey)) {
          throw const PaymentFailure(
            'A verified move-in payment already covers a month in this '
            'move-in payment.',
          );
        }
        if (!other.isMoveIn &&
            payment.rentCoverage().containsKey(other.month)) {
          throw const PaymentFailure(
            'A verified monthly payment already covers a month in this '
            'move-in payment.',
          );
        }
        continue;
      }
      if (other.isMoveIn && other.rentCoverage().containsKey(payment.month)) {
        throw const PaymentFailure(
          'Advance rent from a move-in payment already covers this month.',
        );
      }
      if (!other.isMoveIn && other.month == payment.month) {
        throw const PaymentFailure(
          'This month already has a verified payment.',
        );
      }
    }
  }

  static bool _sameMoveInRental(Payment first, Payment second) {
    final firstReservation = (first.reservationId ?? '').trim();
    final secondReservation = (second.reservationId ?? '').trim();
    // Missing IDs are legacy/ambiguous rows. Fail closed rather than allow a
    // second move-in payment that might duplicate their obligation.
    return firstReservation.isEmpty ||
        secondReservation.isEmpty ||
        firstReservation == secondReservation;
  }
}
