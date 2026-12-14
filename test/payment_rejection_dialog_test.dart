import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/widgets/payment_rejection_dialog.dart';
import 'package:rosalada_project_board_ease/widgets/payment_card.dart';

void main() {
  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => FilledButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) => const PaymentRejectionDialog(),
                ),
                child: const Text('Open rejection dialog'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open rejection dialog'));
    await tester.pumpAndSettle();
  }

  void setSmallViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
  }

  testWidgets('reason dialog fits a small screen with the keyboard closed', (
    tester,
  ) async {
    setSmallViewport(tester);
    await openDialog(tester);

    expect(find.text('Reason for rejection'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Reject payment'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reason dialog scrolls with the keyboard open and keeps actions usable',
    (tester) async {
      setSmallViewport(tester);
      await openDialog(tester);

      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        List<String>.filled(240, 'r').join(),
      );
      await tester.pumpAndSettle();

      expect(find.text('200/200'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Reject payment'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Reason for rejection'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Reject action remains tappable with the keyboard open', (
    tester,
  ) async {
    setSmallViewport(tester);
    await openDialog(tester);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Receipt is unreadable.');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Reject payment'));
    await tester.pumpAndSettle();

    expect(find.text('Reason for rejection'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty reason shows validation and does not close the dialog', (
    tester,
  ) async {
    setSmallViewport(tester);
    await openDialog(tester);

    await tester.tap(find.text('Reject payment'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a reason to continue.'), findsOneWidget);
    expect(find.text('Reason for rejection'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tenant payment history shows the saved rejection reason', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: PaymentCard(
            payment: Payment(
              id: 'rejected-payment',
              roomId: 'room-1',
              tenantId: 'tenant-1',
              amount: 5000,
              month: '2026-12',
              status: PaymentStatus.rejected,
              createdAt: DateTime(2026, 12, 1),
              reviewedAt: DateTime(2026, 12, 2),
              rejectionReason: 'Receipt was not readable.',
            ),
          ),
        ),
      ),
    );

    expect(find.text('Rejected: Receipt was not readable.'), findsOneWidget);
    expect(
      find.text('You can correct and resubmit this payment.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
