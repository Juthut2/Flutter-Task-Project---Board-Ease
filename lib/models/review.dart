import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';
import '../core/helpers.dart';

/// A review is either about a boarding house or about one room.
enum ReviewTarget {
  house('house', 'Boarding house'),
  room('room', 'Room');

  const ReviewTarget(this.value, this.label);

  final String value;
  final String label;

  static ReviewTarget fromValue(String? value) {
    for (final target in values) {
      if (target.value == value) return target;
    }
    return ReviewTarget.house;
  }
}

/// One tenant rating of a boarding house or a room.
///
/// Reviews are derived from real rentals: the document stores the approved
/// reservation that made the tenant eligible. Owners and admins can read them
/// but only the tenant who wrote a review can update it.
class Review {
  const Review({
    this.id = '',
    required this.targetType,
    required this.houseId,
    this.roomId = '',
    required this.ownerId,
    required this.tenantId,
    this.tenantName = '',
    required this.reservationId,
    required this.stars,
    this.comment = '',
    required this.createdAt,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  final String id;
  final ReviewTarget targetType;
  final String houseId;

  /// Empty for a boarding-house review.
  final String roomId;
  final String ownerId;
  final String tenantId;
  final String tenantName;
  final String reservationId;
  final int stars;
  final String comment;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isHouseReview => targetType == ReviewTarget.house;

  bool get isRoomReview => targetType == ReviewTarget.room;

  bool get hasComment => comment.trim().isNotEmpty;

  /// Deterministic document ID, used both to prevent duplicate reviews and to
  /// let the security rules prove the document belongs to this target.
  static String documentId({
    required ReviewTarget targetType,
    required String tenantId,
    required String houseId,
    String? roomId,
  }) {
    if (targetType == ReviewTarget.room) {
      return '${tenantId.trim()}__room__${roomId?.trim() ?? ''}';
    }
    return '${tenantId.trim()}__house__${houseId.trim()}';
  }

  static bool isValidStars(int value) => value >= 1 && value <= 5;

  factory Review.fromMap(String id, Map<String, dynamic> map) {
    final createdAt = AppHelpers.parseDate(map['createdAt']) ?? DateTime.now();
    return Review(
      id: id,
      targetType: ReviewTarget.fromValue(map['targetType'] as String?),
      houseId: (map['houseId'] as String?)?.trim() ?? '',
      roomId: (map['roomId'] as String?)?.trim() ?? '',
      ownerId: (map['ownerId'] as String?)?.trim() ?? '',
      tenantId: (map['tenantId'] as String?)?.trim() ?? '',
      tenantName: (map['tenantName'] as String?)?.trim() ?? '',
      reservationId: (map['reservationId'] as String?)?.trim() ?? '',
      stars: (map['stars'] as num?)?.toInt() ?? 0,
      comment: (map['comment'] as String?)?.trim() ?? '',
      createdAt: createdAt,
      updatedAt: AppHelpers.parseDate(map['updatedAt']) ?? createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'targetType': targetType.value,
      'houseId': houseId.trim(),
      if (roomId.trim().isNotEmpty) 'roomId': roomId.trim(),
      'ownerId': ownerId.trim(),
      'tenantId': tenantId.trim(),
      'tenantName': tenantName.trim(),
      'reservationId': reservationId.trim(),
      'stars': stars,
      'comment': comment.trim(),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  /// The update payload. Immutable identity fields and `createdAt` are kept
  /// out so the security rules can reject any attempt to rewrite them.
  Map<String, dynamic> toUpdateMap({required DateTime editedAt}) {
    return <String, dynamic>{
      'stars': stars,
      'comment': comment.trim(),
      'updatedAt': Timestamp.fromDate(editedAt),
    };
  }

  bool get isWithinCommentLimit =>
      comment.trim().length <= AppConstants.maxReviewCommentLength;

  Review copyWith({int? stars, String? comment, DateTime? updatedAt}) {
    return Review(
      id: id,
      targetType: targetType,
      houseId: houseId,
      roomId: roomId,
      ownerId: ownerId,
      tenantId: tenantId,
      tenantName: tenantName,
      reservationId: reservationId,
      stars: stars ?? this.stars,
      comment: comment ?? this.comment,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
