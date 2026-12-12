import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/constants.dart';
import '../models/payment.dart';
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

  /// Submits a pending payment for owner review.
  ///
  /// Cash needs no proof image and is always created as pending so it can
  /// never be auto-verified. Online methods still require a Cloudinary proof.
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
      await _firestore
          .collection(AppConstants.paymentsCollection)
          .add(payment.toMap());
    } catch (error) {
      throw PaymentFailure(friendlyDataMessage(error));
    }
  }

  /// Verifies or rejects a pending payment in a transaction.
  ///
  /// The verifier UID is read from the signed-in session, and confirmation
  /// records both `verifiedAt` and `verifiedBy`.
  Future<void> decide({
    required String paymentId,
    required bool approve,
  }) async {
    if (paymentId.isEmpty) {
      throw const PaymentFailure('This payment could not be identified.');
    }
    final ownerId = FirebaseAuth.instance.currentUser?.uid;
    if (ownerId == null || ownerId.isEmpty) {
      throw const PaymentFailure('Sign in again to review payments.');
    }
    try {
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
        }
        transaction.update(reference, update);
      });
    } on PaymentFailure {
      rethrow;
    } catch (error) {
      throw PaymentFailure(friendlyDataMessage(error));
    }
  }
}
