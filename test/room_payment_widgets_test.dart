import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/room_payment_methods.dart';
import 'package:rosalada_project_board_ease/screens/tenant/submit_payment_screen.dart';
import 'package:rosalada_project_board_ease/widgets/room_payment_fields.dart';
import 'package:rosalada_project_board_ease/widgets/room_payment_instructions.dart';

void main() {
  group('RoomPaymentFields', () {
    testWidgets('validates only the enabled payment methods', (tester) async {
      final formKey = GlobalKey<FormState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Form(
                key: formKey,
                child: Column(
                  children: <Widget>[
                    FilledButton(
                      onPressed: () => formKey.currentState!.validate(),
                      child: const Text('Validate'),
                    ),
                    RoomPaymentFields(
                      initial: const RoomPaymentMethods(),
                      onChanged: (_) {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Payment information'), findsOneWidget);
      expect(find.text('Account name'), findsNothing);
      expect(find.text('Bank name'), findsNothing);

      await tester.tap(find.widgetWithText(SwitchListTile, 'GCash'));
      await tester.pumpAndSettle();

      expect(find.text('Account name'), findsOneWidget);
      expect(find.text('GCash mobile number'), findsOneWidget);

      await tester.tap(find.text('Validate'));
      await tester.pumpAndSettle();

      expect(find.text('GCash account name is required'), findsOneWidget);
      expect(find.text('Phone number is required'), findsOneWidget);
      // Disabled methods are hidden and therefore never validated.
      expect(find.text('Bank name is required'), findsNothing);
    });

    testWidgets('reports changes for enabled methods', (tester) async {
      RoomPaymentMethods? latest;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RoomPaymentFields(
                initial: const RoomPaymentMethods(),
                onChanged: (value) => latest = value,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.widgetWithText(SwitchListTile, 'Cash'));
      await tester.pumpAndSettle();

      expect(latest, isNotNull);
      expect(latest!.cash.enabled, isTrue);
      expect(latest!.gcash.enabled, isFalse);
    });
  });

  group('RoomPaymentInstructions', () {
    testWidgets('shows every configured method and copies details', (
      tester,
    ) async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const methods = RoomPaymentMethods(
        gcash: GcashPaymentInfo(
          enabled: true,
          accountName: 'Maria Santos',
          mobileNumber: '09171234567',
        ),
        bank: BankPaymentInfo(
          enabled: true,
          bankName: 'BPI',
          accountName: 'Maria Santos',
          accountNumber: '1234 5678 90',
          instructions: 'Send a screenshot after the transfer.',
        ),
        cash: CashPaymentInfo(
          enabled: true,
          instructions: 'Hand cash to the owner every 5th of the month.',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: RoomPaymentInstructions(methods: methods),
            ),
          ),
        ),
      );

      expect(find.text('Payment instructions'), findsOneWidget);
      expect(find.text('GCash'), findsOneWidget);
      expect(find.text('Bank transfer'), findsOneWidget);
      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('09171234567'), findsOneWidget);
      expect(find.text('1234 5678 90'), findsOneWidget);
      expect(find.textContaining('5th of the month'), findsOneWidget);
      expect(find.byTooltip('Copy Mobile number'), findsOneWidget);
      expect(find.byTooltip('Copy Account number'), findsOneWidget);

      await tester.tap(find.byTooltip('Copy Mobile number'));
      await tester.pumpAndSettle();

      expect(find.text('Copied to clipboard'), findsOneWidget);
    });

    testWidgets('shows a friendly fallback when nothing is configured', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: RoomPaymentInstructions(methods: RoomPaymentMethods()),
            ),
          ),
        ),
      );

      expect(
        find.textContaining('has not added payment instructions'),
        findsOneWidget,
      );
    });
  });

  testWidgets('submit payment screen shows the room payment instructions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const methods = RoomPaymentMethods(
      gcash: GcashPaymentInfo(
        enabled: true,
        accountName: 'Maria Santos',
        mobileNumber: '09171234567',
      ),
      cash: CashPaymentInfo(enabled: true, instructions: 'Pay on the 5th.'),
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
    final rental = TenantRental(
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

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: SubmitPaymentScreen(rental: rental),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment instructions'), findsOneWidget);
    expect(find.text('09171234567'), findsOneWidget);
    expect(find.text('Pay on the 5th.'), findsOneWidget);
    expect(find.text('Proof of payment'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Submit payment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
