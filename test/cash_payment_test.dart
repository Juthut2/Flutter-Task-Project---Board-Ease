import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/room_payment_methods.dart';
import 'package:rosalada_project_board_ease/screens/tenant/submit_payment_screen.dart';
import 'package:rosalada_project_board_ease/widgets/owner_payment_card.dart';
import 'package:rosalada_project_board_ease/widgets/payment_card.dart';

void main() {
  group('Payment model', () {
    test('cash payment round trips without a proof image', () {
      final payment = Payment(
        id: 'payment-cash',
        roomId: 'room-1',
        tenantId: 'tenant-1',
        amount: 4500,
        month: '2026-12',
        method: PaymentMethod.cash,
        proofUrl: null,
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
        verifiedAt: DateTime(2026, 12, 2),
        verifiedBy: 'owner-1',
      );

      final map = payment.toMap();
      final restored = Payment.fromMap('payment-cash', map);

      expect(map['method'], 'cash');
      expect(map['proofUrl'], isNull);
      expect(map['verifiedAt'], isA<Object>());
      expect(restored.isCash, isTrue);
      expect(restored.hasProof, isFalse);
      expect(restored.status, PaymentStatus.verified);
      expect(restored.verifiedAt, DateTime(2026, 12, 2));
      expect(restored.verifiedBy, 'owner-1');
    });

    test('pending cash submissions carry no verification fields', () {
      final payment = Payment(
        roomId: 'room-1',
        tenantId: 'tenant-1',
        amount: 4500,
        month: '2026-12',
        method: PaymentMethod.cash,
        status: PaymentStatus.pending,
        createdAt: DateTime(2026, 12, 1),
      );

      final map = payment.toMap();
      expect(map.containsKey('verifiedAt'), isFalse);
      expect(map.containsKey('verifiedBy'), isFalse);
      expect(map['status'], 'pending');
    });

    test('legacy payments without a method fall back to online transfer', () {
      final restored = Payment.fromMap('payment-1', <String, dynamic>{
        'roomId': 'room-1',
        'tenantId': 'tenant-1',
        'amount': 4500,
        'month': '2026-11',
        'proofUrl': 'https://res.cloudinary.com/demo/proof.jpg',
        'status': 'verified',
        'createdAt': DateTime(2026, 11, 24),
      });

      expect(restored.method, PaymentMethod.online);
      expect(restored.hasProof, isTrue);
      expect(restored.isCash, isFalse);
    });
  });

  group('Submit payment cash flow', () {
    testWidgets('cash-only rooms skip the proof upload', (tester) async {
      tester.view.physicalSize = const Size(800, 2200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: SubmitPaymentScreen(
            rental: _rental(
              methods: const RoomPaymentMethods(
                cash: CashPaymentInfo(
                  enabled: true,
                  instructions: 'Pay on the 5th.',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Submit cash payment'), findsOneWidget);
      expect(find.text('Proof of payment'), findsNothing);
      expect(
        find.textContaining('No proof is needed for cash'),
        findsOneWidget,
      );
      expect(find.textContaining('only be marked as paid'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'switching from an online method to cash hides the proof field',
      (tester) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: SubmitPaymentScreen(
              rental: _rental(
                methods: const RoomPaymentMethods(
                  gcash: GcashPaymentInfo(
                    enabled: true,
                    accountName: 'Maria Santos',
                    mobileNumber: '09171234567',
                  ),
                  cash: CashPaymentInfo(enabled: true),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Proof of payment'), findsOneWidget);
        expect(
          find.widgetWithText(FilledButton, 'Submit payment'),
          findsOneWidget,
        );

        await tester.tap(find.byType(DropdownButtonFormField<PaymentMethod>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cash').last);
        await tester.pumpAndSettle();

        expect(find.text('Proof of payment'), findsNothing);
        expect(find.text('Submit cash payment'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Cash payment cards', () {
    testWidgets('owner sees cash details and confirmation actions', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: OwnerPaymentCard(
                payment: Payment(
                  id: 'payment-cash',
                  roomId: 'room-1',
                  tenantId: 'tenant-1',
                  amount: 4500,
                  month: '2026-12',
                  method: PaymentMethod.cash,
                  status: PaymentStatus.pending,
                  createdAt: DateTime(2026, 12, 1),
                ),
                tenantName: 'Maria Santos',
                roomName: 'Sunny Studio',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Confirm cash received'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('Sunny Studio'), findsOneWidget);
      expect(find.textContaining('Confirm once you receive'), findsOneWidget);
      expect(find.text('View proof'), findsNothing);
    });

    testWidgets('owner still sees proof actions for online payments', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: OwnerPaymentCard(
                payment: Payment(
                  id: 'payment-online',
                  roomId: 'room-1',
                  tenantId: 'tenant-1',
                  amount: 4500,
                  month: '2026-12',
                  method: PaymentMethod.gcash,
                  proofUrl: 'https://res.cloudinary.com/demo/proof.jpg',
                  status: PaymentStatus.pending,
                  createdAt: DateTime(2026, 12, 1),
                ),
                tenantName: 'Maria Santos',
                roomName: 'Sunny Studio',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Verify'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
      expect(find.text('View proof'), findsOneWidget);
      expect(find.text('GCash'), findsOneWidget);
      expect(find.text('Confirm cash received'), findsNothing);
    });

    testWidgets('tenant history shows the cash method and confirmation date', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PaymentCard(
                payment: Payment(
                  id: 'payment-cash',
                  roomId: 'room-1',
                  tenantId: 'tenant-1',
                  amount: 4500,
                  month: '2026-12',
                  method: PaymentMethod.cash,
                  status: PaymentStatus.verified,
                  createdAt: DateTime(2026, 12, 1),
                  verifiedAt: DateTime(2026, 12, 2),
                  verifiedBy: 'owner-1',
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Cash'), findsOneWidget);
      expect(find.textContaining('Rent for December 2026'), findsOneWidget);
      expect(find.textContaining('Submitted Dec 1, 2026'), findsOneWidget);
      expect(find.textContaining('Cash confirmed Dec 2, 2026'), findsOneWidget);
      expect(find.text('Verified'), findsOneWidget);
    });
  });
}

TenantRental _rental({required RoomPaymentMethods methods}) {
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
  return TenantRental(
    reservation: Reservation(
      id: 'reservation-1',
      roomId: room.id,
      tenantId: 'tenant-1',
      status: ReservationStatus.approved,
      moveInDate: DateTime(2026, 11, 1),
      createdAt: DateTime(2026, 10, 20),
    ),
    room: room,
    dueMonth: '2026-12',
  );
}
