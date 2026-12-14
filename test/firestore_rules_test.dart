import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the multi-house ownership, payment integrity, and tenant-isolation
/// rules. The assertions are intentionally simple so a weakened rule fails the
/// test.
void main() {
  late String rules;

  setUpAll(() {
    rules = File('firestore.rules').readAsStringSync();
  });

  group('boarding house rules', () {
    test('owners write their own auto-id houses', () {
      expect(rules, contains('match /boardingHouses/{houseId}'));
      expect(rules, contains('allow read: if signedIn();'));
      expect(rules, contains('request.resource.data.ownerId == currentUid()'));
      expect(rules, contains('request.resource.data.houseId == houseId'));
      expect(rules, contains('houseId != currentUid()'));
      expect(
        rules,
        contains("resource.data.get('ownerId', '') == currentUid()"),
      );
    });

    test('house rules enforce the agreed policy ranges', () {
      expect(rules, contains('value >= 0 && value <= 3'));
      expect(rules, contains('rules.dueDay >= 1'));
      expect(rules, contains('rules.dueDay <= 28'));
      expect(rules, contains('rules.graceDays >= 0'));
      expect(rules, contains('rules.graceDays <= 15'));
      expect(rules, contains('rules.lateFee >= 0'));
      expect(rules, contains('rules.policyNote.size() <= 500'));
    });

    test('an onboarded house must have the required details', () {
      expect(rules, contains('isNonEmptyString(data.name)'));
      expect(rules, contains('isNonEmptyString(data.contactPhone)'));
      expect(rules, contains('isNonEmptyString(data.province)'));
      expect(rules, contains('isNonEmptyString(data.city)'));
      expect(rules, contains('isNonEmptyString(data.barangay)'));
      expect(rules, contains('isNonEmptyString(data.street)'));
      expect(rules, contains('data.setupComplete == true'));
    });

    test('house documents cannot be deleted', () {
      expect(rules, contains('match /boardingHouses/{houseId}'));
      final section = rules.substring(
        rules.indexOf('match /boardingHouses/{houseId}'),
      );
      expect(section, contains('allow delete: if false;'));
    });
  });

  group('tenant account privacy', () {
    test('users can only read their own account or an admin reads all', () {
      expect(rules, contains('allow read: if isSelf(userId) || isAdmin();'));
      expect(rules, contains('allow update: if isSelf(userId)'));
      expect(
        rules,
        isNot(contains("isOwner() && resource.data.role == 'tenant'")),
      );
    });

    test('self-registration allows owner or tenant but never admin', () {
      expect(
        rules,
        contains("request.resource.data.role in ['tenant', 'owner']"),
      );
      expect(rules, isNot(contains("request.resource.data.role == 'admin'")));
    });

    test('administrators are read-only platform monitors', () {
      expect(rules, contains("userRole() == 'admin'"));
      expect(rules, contains('|| isAdmin();'));
      expect(rules, isNot(contains('allow write: if isAdmin()')));
      final reviewSection = rules.substring(
        rules.indexOf('match /reviews/{reviewId}'),
      );
      expect(reviewSection, contains('allow delete: if false;'));
    });

    test('role and email are immutable after account creation', () {
      expect(
        rules,
        contains('request.resource.data.role == resource.data.role'),
      );
      expect(
        rules,
        contains('request.resource.data.email == resource.data.email'),
      );
    });

    test('owners use snapshots instead of tenant profile reads', () {
      expect(rules, contains("'tenantName'"));
      expect(rules, contains("'tenantPhone'"));
      expect(rules, contains("'tenantPhotoUrl'"));
    });
  });

  group('room ownership', () {
    test('rooms always reference a separate house document', () {
      expect(rules, contains('data.houseId != data.ownerId'));
      expect(
        rules,
        contains(
          'request.resource.data.houseId != request.resource.data.ownerId',
        ),
      );
      expect(rules, contains('isOwnedHouse(request.resource.data.houseId)'));
    });

    test('rooms can only be written by their owning owner', () {
      expect(
        rules,
        contains("resource.data.get('ownerId', '') == currentUid()"),
      );
      expect(
        rules,
        contains('request.resource.data.ownerId == resource.data.ownerId'),
      );
    });

    test('room reads never expose another tenant snapshot', () {
      expect(rules, contains("resource.data.get('status', '') == 'available'"));
      expect(
        rules,
        contains("resource.data.get('tenantId', '') == currentUid()"),
      );
      expect(
        rules,
        contains(
          "(isOwner() && resource.data.get('ownerId', '') == currentUid())",
        ),
      );
    });
  });

  group('payment create rules', () {
    test('tenants can only submit a pending payment', () {
      expect(rules, contains("request.resource.data.status == 'pending'"));
    });

    test('tenants cannot write verification fields on create', () {
      expect(
        rules,
        contains(
          "!request.resource.data.keys().hasAny(['verifiedAt', 'verifiedBy'])",
        ),
      );
    });

    test('submissions are limited to the tenant assigned to the room', () {
      expect(
        rules,
        contains(
          'roomData(request.resource.data.roomId).get(\'tenantId\', \'\')',
        ),
      );
    });

    test('payments inherit the room houseId and ownerId', () {
      expect(rules, contains('request.resource.data.houseId =='));
      expect(rules, contains('roomData(request.resource.data.roomId).houseId'));
      expect(rules, contains('request.resource.data.ownerId =='));
      expect(rules, contains('roomData(request.resource.data.roomId).ownerId'));
    });

    test(
      'cash may have no proof while online methods need a Cloudinary URL',
      () {
        expect(rules, contains("request.resource.data.method == 'cash'"));
        expect(rules, contains('request.resource.data.proofUrl == null'));
        expect(
          rules,
          contains(
            "request.resource.data.method in ['gcash', 'bank', 'online']",
          ),
        );
        expect(rules, contains(r"'^https://res\\.cloudinary\\.com/.+'"));
      },
    );

    test('created payment keys are restricted', () {
      expect(
        rules,
        contains("'roomId', 'houseId', 'ownerId', 'tenantId', 'tenantName',"),
      );
      expect(rules, contains("'amount', 'month', 'paymentType',"));
      expect(
        rules,
        contains("request.resource.data.paymentType in ['monthly', 'move_in']"),
      );
      expect(rules, contains("'rentAmount', 'depositAmount', 'rentMonths',"));
      expect(rules, contains("'reservationId',"));
    });

    test('move-in payments must match an approved reservation', () {
      expect(rules, contains('approvedRentalValid('));
      expect(rules, contains('moveInPaymentMatchesHousePolicy('));
      expect(rules, contains("get('status', '') == 'approved'"));
      expect(rules, contains('request.resource.data.rentMonths >= 1'));
      expect(rules, contains('request.resource.data.rentMonths <= 3'));
      expect(rules, contains('== request.resource.data.rentAmount'));
      expect(rules, contains('+ request.resource.data.depositAmount'));
    });

    test('monthly payments never carry a move-in split', () {
      expect(rules, contains("!request.resource.data.keys().hasAny(["));
      expect(
        rules,
        contains(
          "'rentAmount', 'depositAmount', 'rentMonths', 'reservationId'",
        ),
      );
    });
  });

  group('payment review rules', () {
    test('only the owner of the payment house can verify or reject', () {
      expect(rules, contains('ownerOwnsReservation(resource.data)'));
      expect(
        rules,
        contains('roomData(resource.data.roomId).get(\'houseId\', \'\')'),
      );
      expect(
        rules,
        contains('request.resource.data.verifiedBy == currentUid()'),
      );
    });

    test('verification records a timestamp and the reviewer', () {
      expect(rules, contains('request.resource.data.verifiedAt is timestamp'));
    });

    test('only review and verification fields may change', () {
      expect(
        rules,
        contains("'status', 'verifiedAt', 'verifiedBy', 'reviewedAt',"),
      );
      expect(rules, contains("'rejectionReason'"));
    });

    test('rejections require a reason and never write verification fields', () {
      expect(
        rules,
        contains("request.resource.data.get('rejectionReason', '')"),
      );
      expect(
        rules,
        contains('request.resource.data.rejectionReason.size() <= 200'),
      );
      expect(rules, contains(".hasAny(['verifiedAt', 'verifiedBy'])"));
      expect(rules, contains("request.resource.data.reviewedAt is timestamp"));
    });

    test('a payment can only be reviewed while pending', () {
      expect(rules, contains("resource.data.status == 'pending'"));
      expect(
        rules,
        contains("request.resource.data.status in ['verified', 'rejected']"),
      );
    });
  });

  group('reservation and maintenance rules', () {
    test('owner reads and writes are scoped to their house', () {
      expect(
        rules,
        contains('isOwner() && ownerOwnsReservation(resource.data)'),
      );
      expect(rules, contains('isOwnedHouse('));
    });

    test('tenant-created records inherit the room houseId', () {
      expect(rules, contains('request.resource.data.houseId =='));
      expect(rules, contains('roomData(request.resource.data.roomId).houseId'));
    });

    test('reservation and maintenance updates are status-only', () {
      expect(rules, contains(".hasOnly(['status'])"));
    });
  });

  group('review rules', () {
    test('only eligible tenants create their own deterministic review', () {
      expect(rules, contains('match /reviews/{reviewId}'));
      expect(
        rules,
        contains("request.resource.data.targetType in ['house', 'room']"),
      );
      expect(rules, contains("+ '__house__'"));
      expect(rules, contains("+ '__room__'"));
      expect(rules, contains('approvedRentalValid('));
      expect(rules, contains('approvedHouseRentalValid('));
      expect(rules, contains("get('status', '') == 'approved'"));
    });

    test('reviews validate stars, comment length, and ownership', () {
      expect(rules, contains('request.resource.data.stars is int'));
      expect(rules, contains('request.resource.data.stars >= 1'));
      expect(rules, contains('request.resource.data.stars <= 5'));
      expect(rules, contains('request.resource.data.comment.size() <= 500'));
      expect(rules, contains('request.resource.data.ownerId'));
      expect(rules, contains(".get('ownerId', '')"));
    });

    test('owners and admins cannot edit tenant reviews', () {
      final reviewSection = rules.substring(
        rules.indexOf('match /reviews/{reviewId}'),
      );
      expect(reviewSection, isNot(contains('allow update: if isOwner()')));
      expect(reviewSection, isNot(contains('allow update: if isAdmin()')));
      expect(
        reviewSection,
        contains(".hasOnly(['stars', 'comment', 'updatedAt'])"),
      );
      expect(reviewSection, contains('allow delete: if false;'));
    });
  });

  group('admin monitoring rules', () {
    test('admins can read every monitored collection', () {
      expect(rules, contains('function isAdmin()'));
      expect(rules, contains('|| isAdmin();'));
      expect(rules, contains('allow read: if isSelf(userId) || isAdmin();'));
    });

    test('admin accounts cannot be self-created', () {
      expect(
        rules,
        contains("request.resource.data.role in ['tenant', 'owner']"),
      );
      expect(rules, isNot(contains("request.resource.data.role == 'admin'")));
    });

    test('admin writes are denied by the default rule', () {
      expect(rules, contains('allow read, write: if false;'));
      expect(rules, isNot(contains('allow write: if isAdmin()')));
    });
  });

  group('deny-by-default', () {
    test('unknown documents are denied', () {
      expect(rules, contains('match /{document=**}'));
      expect(rules, contains('allow read, write: if false;'));
    });
  });
}
