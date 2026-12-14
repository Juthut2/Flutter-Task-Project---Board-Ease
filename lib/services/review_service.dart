import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../core/helpers.dart';
import '../models/review.dart';
import 'data_errors.dart';

/// A safe, user-facing review data failure.
class ReviewFailure implements Exception {
  const ReviewFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReviewService {
  ReviewService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _reviews =>
      _firestore.collection(AppConstants.reviewsCollection);

  /// All reviews, newest first.
  ///
  /// Reviews are public to signed-in users; screens filter them by house,
  /// room, owner, or tenant as needed.
  Stream<List<Review>> watchAllReviews() {
    return _reviews.snapshots().map((snapshot) {
      final reviews = snapshot.docs
          .map((doc) => Review.fromMap(doc.id, doc.data()))
          .toList();
      reviews.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return reviews;
    });
  }

  /// Creates a review, or updates the tenant's existing review for the same
  /// target. The deterministic document ID makes duplicate reviews impossible
  /// even if two screens submit at the same time.
  Future<Review> submitReview({
    required ReviewTarget targetType,
    required String houseId,
    String? roomId,
    required String ownerId,
    required String tenantId,
    required String tenantName,
    required String reservationId,
    required int stars,
    required String comment,
  }) async {
    final targetRoomId = targetType == ReviewTarget.room
        ? (roomId ?? '').trim()
        : '';
    if (houseId.trim().isEmpty || tenantId.trim().isEmpty) {
      throw const ReviewFailure('This review could not be prepared.');
    }
    if (reservationId.trim().isEmpty) {
      throw const ReviewFailure(
        'Only tenants with an approved rental can review this.',
      );
    }
    if (targetType == ReviewTarget.room && targetRoomId.isEmpty) {
      throw const ReviewFailure('This room could not be identified.');
    }
    if (!Review.isValidStars(stars)) {
      throw const ReviewFailure('Choose a star rating from 1 to 5.');
    }
    final cleanComment = comment.trim();
    if (cleanComment.length > AppConstants.maxReviewCommentLength) {
      throw const ReviewFailure(
        'Keep your review under '
        '${AppConstants.maxReviewCommentLength} characters.',
      );
    }

    final id = Review.documentId(
      targetType: targetType,
      tenantId: tenantId,
      houseId: houseId,
      roomId: targetRoomId,
    );
    final reference = _reviews.doc(id);
    final now = DateTime.now();

    try {
      final existing = await reference.get();
      if (existing.exists) {
        final current = Review.fromMap(existing.id, existing.data()!);
        if (current.tenantId != tenantId) {
          throw const ReviewFailure('You can only update your own review.');
        }
        final updated = current.copyWith(
          stars: stars,
          comment: cleanComment,
          updatedAt: now,
        );
        await reference.update(updated.toUpdateMap(editedAt: now));
        return updated;
      }

      final review = Review(
        id: id,
        targetType: targetType,
        houseId: houseId.trim(),
        roomId: targetRoomId,
        ownerId: ownerId.trim(),
        tenantId: tenantId.trim(),
        tenantName: tenantName.trim(),
        reservationId: reservationId.trim(),
        stars: stars,
        comment: cleanComment,
        createdAt: now,
        updatedAt: now,
      );
      await reference.set(review.toMap());
      return review;
    } on ReviewFailure {
      rethrow;
    } catch (error) {
      throw ReviewFailure(friendlyDataMessage(error));
    }
  }

  static String formatStars(int stars) =>
      '$stars ${stars == 1 ? 'star' : 'stars'}';

  static String formatAverage(double average, int count) {
    if (count == 0) return 'No ratings yet';
    return '${average.toStringAsFixed(1)} · $count '
        '${count == 1 ? 'review' : 'reviews'}';
  }

  static String updatedLabel(Review review) =>
      AppHelpers.formatDate(review.updatedAt);
}
