import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/room_payment_methods.dart';

void main() {
  test('legacy rooms without payment information stay compatible', () {
    final room = Room.fromMap('room-1', <String, dynamic>{
      'ownerId': 'owner-1',
      'name': 'Legacy room',
      'description': 'No payment information was ever saved.',
      'monthlyRate': 4500,
      'deposit': 4500,
      'capacity': 2,
      'status': 'available',
      'province': 'Laguna',
      'city': 'Santa Rosa',
      'barangay': 'Balibago',
      'street': '12 Mabini Street',
      'createdAt': DateTime(2026, 11, 21),
    });

    expect(room.paymentMethods.hasAny, isFalse);
    expect(room.paymentMethods.enabledCount, 0);
    expect(room.paymentMethods.gcash.enabled, isFalse);
    expect(room.paymentMethods.bank.enabled, isFalse);
    expect(room.paymentMethods.cash.enabled, isFalse);
  });

  test('room payment methods round trip through the room map', () {
    final methods = RoomPaymentMethods(
      gcash: const GcashPaymentInfo(
        enabled: true,
        accountName: 'Maria Santos',
        mobileNumber: '09171234567',
        qrUrl: 'https://res.cloudinary.com/demo/qr.png',
      ),
      bank: const BankPaymentInfo(
        enabled: true,
        bankName: 'BPI',
        accountName: 'Maria Santos',
        accountNumber: '1234 5678 90',
        instructions: 'Send a screenshot after the transfer.',
      ),
      cash: const CashPaymentInfo(
        enabled: true,
        instructions: 'Hand cash to the owner every 5th of the month.',
      ),
    );
    final room = Room(
      id: 'room-1',
      ownerId: 'owner-1',
      name: 'Sunny Studio',
      description: 'A bright studio near the campus.',
      monthlyRate: 4500,
      deposit: 4500,
      capacity: 2,
      status: RoomStatus.occupied,
      tenantId: 'tenant-1',
      paymentMethods: methods,
      province: 'Laguna',
      city: 'Santa Rosa',
      barangay: 'Balibago',
      street: '12 Mabini Street',
      createdAt: DateTime(2026, 11, 21),
    );

    final map = room.toMap();
    expect(map['paymentMethods'], isA<Map<String, dynamic>>());

    final restored = Room.fromMap('room-1', map);
    expect(restored.paymentMethods.hasAny, isTrue);
    expect(restored.paymentMethods.enabledCount, 3);
    expect(restored.paymentMethods.gcash.accountName, 'Maria Santos');
    expect(restored.paymentMethods.gcash.mobileNumber, '09171234567');
    expect(restored.paymentMethods.gcash.qrUrl, contains('cloudinary'));
    expect(restored.paymentMethods.bank.bankName, 'BPI');
    expect(restored.paymentMethods.bank.accountNumber, '1234 5678 90');
    expect(restored.paymentMethods.cash.instructions, contains('5th'));
  });

  test('disabled methods keep their details but are not counted', () {
    const methods = RoomPaymentMethods(
      gcash: GcashPaymentInfo(
        enabled: false,
        accountName: 'Maria Santos',
        mobileNumber: '09171234567',
      ),
      cash: CashPaymentInfo(enabled: true),
    );

    final restored = RoomPaymentMethods.fromMap(methods.toMap());
    expect(restored.hasAny, isTrue);
    expect(restored.enabledCount, 1);
    expect(restored.gcash.enabled, isFalse);
    expect(restored.gcash.accountName, 'Maria Santos');
    expect(restored.enabledLabels, <String>['Cash']);
  });

  test('malformed payment information parses safely', () {
    final restored = RoomPaymentMethods.fromMap(<String, dynamic>{
      'gcash': 'not a map',
      'bank': <String, dynamic>{'enabled': 'yes', 'bankName': 42},
      'cash': <String, dynamic>{'enabled': true, 'instructions': null},
    });

    expect(restored.gcash.enabled, isFalse);
    expect(restored.bank.enabled, isFalse);
    expect(restored.bank.bankName, isEmpty);
    expect(restored.cash.enabled, isTrue);
    expect(restored.cash.instructions, isEmpty);
  });
}
