import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the payment integrity rules that protect verification, ownership,
/// and immutable payment fields. These assertions are intentionally simple so
/// the test fails if a rule is weakened or removed.
void main() {
  late String rules;

  setUpAll(() {
    rules = File('firestore.rules').readAsStringSync();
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
          'roomData(request.resource.data.roomId).tenantId == currentUid()',
        ),
      );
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
        contains(
          "'roomId', 'tenantId', 'amount', 'month', 'method', 'proofUrl',",
        ),
      );
    });
  });

  group('payment review rules', () {
    test('only the owner of the payment room can verify or reject', () {
      expect(
        rules,
        contains('roomData(resource.data.roomId).ownerId == currentUid()'),
      );
      expect(
        rules,
        contains('request.resource.data.verifiedBy == currentUid()'),
      );
    });

    test('verification records a timestamp and the reviewer', () {
      expect(rules, contains('request.resource.data.verifiedAt is timestamp'));
    });

    test('only status and verification fields may change', () {
      expect(
        rules,
        contains(".hasOnly(['status', 'verifiedAt', 'verifiedBy'])"),
      );
    });

    test('rejections never write verification fields', () {
      expect(rules, contains(".hasAny(['verifiedAt', 'verifiedBy'])"));
    });

    test('a payment can only be reviewed while pending', () {
      expect(rules, contains("resource.data.status == 'pending'"));
      expect(
        rules,
        contains("request.resource.data.status in ['verified', 'rejected']"),
      );
    });
  });

  group('other role guards stay intact', () {
    test('rooms can only be written by their owning owner', () {
      expect(rules, contains('resource.data.ownerId == currentUid()'));
      expect(
        rules,
        contains('request.resource.data.ownerId == resource.data.ownerId'),
      );
    });

    test('reservations and maintenance updates are status-only', () {
      expect(rules, contains(".hasOnly(['status'])"));
    });
  });
}
