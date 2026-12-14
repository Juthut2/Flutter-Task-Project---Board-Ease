import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/core/review_eligibility.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/review.dart';

void main() {
  group('Review model', () {
    test('house and room reviews use deterministic document IDs', () {
      expect(
        Review.documentId(
          targetType: ReviewTarget.house,
          tenantId: 'tenant-1',
          houseId: 'house-1',
        ),
        'tenant-1__house__house-1',
      );
      expect(
        Review.documentId(
          targetType: ReviewTarget.room,
          tenantId: 'tenant-1',
          houseId: 'house-1',
          roomId: 'room-1',
        ),
        'tenant-1__room__room-1',
      );
    });

    test('only 1 to 5 stars are accepted', () {
      for (final stars in <int>[1, 2, 3, 4, 5]) {
        expect(Review.isValidStars(stars), isTrue);
      }
      expect(Review.isValidStars(0), isFalse);
      expect(Review.isValidStars(6), isFalse);
    });

    test('comments respect the configured length limit', () {
      final withinLimit = Review(
        targetType: ReviewTarget.house,
        houseId: 'house-1',
        ownerId: 'owner-1',
        tenantId: 'tenant-1',
        reservationId: 'reservation-1',
        stars: 5,
        comment: List<String>.filled(500, 'x').join(),
        createdAt: DateTime(2026, 1, 1),
      );
      final tooLong = withinLimit.copyWith(
        comment: List<String>.filled(501, 'x').join(),
      );

      expect(withinLimit.isWithinCommentLimit, isTrue);
      expect(tooLong.isWithinCommentLimit, isFalse);
    });

    test('round trips review fields and keeps identity out of updates', () {
      final review = Review(
        id: 'tenant-1__house__house-1',
        targetType: ReviewTarget.house,
        houseId: 'house-1',
        ownerId: 'owner-1',
        tenantId: 'tenant-1',
        tenantName: 'Tenant One',
        reservationId: 'reservation-1',
        stars: 4,
        comment: '  Quiet and clean.  ',
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 2),
      );

      final map = review.toMap();
      final parsed = Review.fromMap(review.id, map);
      expect(parsed.targetType, ReviewTarget.house);
      expect(parsed.houseId, 'house-1');
      expect(parsed.stars, 4);
      expect(parsed.comment, 'Quiet and clean.');
      expect(parsed.reservationId, 'reservation-1');

      final update = review.toUpdateMap(editedAt: DateTime(2026, 2, 1));
      expect(update.keys, unorderedEquals(['stars', 'comment', 'updatedAt']));
    });

    test('house reviews omit an empty roomId from the payload', () {
      final review = Review(
        targetType: ReviewTarget.house,
        houseId: 'house-1',
        ownerId: 'owner-1',
        tenantId: 'tenant-1',
        reservationId: 'reservation-1',
        stars: 5,
        createdAt: DateTime(2026, 1, 1),
      );
      expect(review.toMap().containsKey('roomId'), isFalse);
      expect(review.isHouseReview, isTrue);
      expect(review.hasComment, isFalse);
    });
  });

  group('Review eligibility', () {
    Reservation reservation({
      required String id,
      required String roomId,
      String houseId = 'house-1',
      String tenantId = 'tenant-1',
      ReservationStatus status = ReservationStatus.approved,
      DateTime? createdAt,
    }) {
      return Reservation(
        id: id,
        roomId: roomId,
        houseId: houseId,
        tenantId: tenantId,
        status: status,
        moveInDate: DateTime(2026, 1, 1),
        createdAt: createdAt ?? DateTime(2026, 1, 1),
      );
    }

    test('approved reservations grant house and room review rights', () {
      final reservations = <Reservation>[
        reservation(id: 'approved', roomId: 'room-1'),
        reservation(
          id: 'pending',
          roomId: 'room-2',
          status: ReservationStatus.pending,
        ),
      ];

      expect(
        ReviewEligibility.canReviewHouse(
          tenantId: 'tenant-1',
          houseId: 'house-1',
          reservations: reservations,
        ),
        isTrue,
      );
      expect(
        ReviewEligibility.canReviewRoom(
          tenantId: 'tenant-1',
          roomId: 'room-1',
          reservations: reservations,
        ),
        isTrue,
      );
      expect(
        ReviewEligibility.canReviewRoom(
          tenantId: 'tenant-1',
          roomId: 'room-2',
          reservations: reservations,
        ),
        isFalse,
      );
    });

    test('other tenants and unapproved requests are not eligible', () {
      final reservations = <Reservation>[
        reservation(
          id: 'declined',
          roomId: 'room-1',
          status: ReservationStatus.declined,
        ),
        reservation(
          id: 'cancelled',
          roomId: 'room-1',
          status: ReservationStatus.cancelled,
        ),
        reservation(id: 'other', roomId: 'room-1', tenantId: 'tenant-2'),
      ];

      expect(
        ReviewEligibility.canReviewHouse(
          tenantId: 'tenant-1',
          houseId: 'house-1',
          reservations: reservations,
        ),
        isFalse,
      );
      expect(
        ReviewEligibility.approvedReservationForRoom(
          tenantId: 'tenant-1',
          roomId: 'room-1',
          reservations: reservations,
        ),
        isNull,
      );
    });

    test('the newest approved reservation is used for the review link', () {
      final reservations = <Reservation>[
        reservation(
          id: 'old',
          roomId: 'room-1',
          createdAt: DateTime(2026, 1, 1),
        ),
        reservation(
          id: 'new',
          roomId: 'room-1',
          createdAt: DateTime(2026, 3, 1),
        ),
      ];
      expect(
        ReviewEligibility.approvedReservationForRoom(
          tenantId: 'tenant-1',
          roomId: 'room-1',
          reservations: reservations,
        )?.id,
        'new',
      );
    });
  });

  group('Rating summary', () {
    test('computes average, count, and star distribution', () {
      final summary = RatingSummary.fromStars(<int>[5, 4, 5, 1]);

      expect(summary.count, 4);
      expect(summary.average, 3.75);
      expect(summary.distribution[5], 2);
      expect(summary.distribution[4], 1);
      expect(summary.distribution[1], 1);
      expect(summary.hasReviews, isTrue);
    });

    test('an empty summary has no reviews and zero averages', () {
      final summary = RatingSummary.empty();
      expect(summary.hasReviews, isFalse);
      expect(summary.count, 0);
      expect(summary.average, 0);
    });

    test('out-of-range values are clamped before averaging', () {
      final summary = RatingSummary.fromStars(<int>[0, 9]);
      expect(summary.distribution[1], 1);
      expect(summary.distribution[5], 1);
      expect(summary.average, 3);
    });
  });
}
