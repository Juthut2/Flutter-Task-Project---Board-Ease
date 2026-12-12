import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/owner_stats.dart';
import 'package:rosalada_project_board_ease/core/tenant_rental.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/widgets/dashboard_stats_grid.dart';
import 'package:rosalada_project_board_ease/widgets/maintenance_request_card.dart';
import 'package:rosalada_project_board_ease/widgets/owner_quick_actions.dart';
import 'package:rosalada_project_board_ease/widgets/rental_summary_card.dart';
import 'package:rosalada_project_board_ease/widgets/status_chip.dart';

Widget _frame(Widget child, {double width = 280, double textScale = 1.3}) {
  return MaterialApp(
    theme: AppTheme.light,
    builder: (context, appChild) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: appChild!,
    ),
    home: Scaffold(
      body: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: Padding(padding: const EdgeInsets.all(12), child: child),
        ),
      ),
    ),
  );
}

double _linearChannel(double value) {
  return value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
}

double _luminance(Color color) {
  return 0.2126 * _linearChannel(color.r) +
      0.7152 * _linearChannel(color.g) +
      0.0722 * _linearChannel(color.b);
}

double _contrast(Color first, Color second) {
  final a = _luminance(first);
  final b = _luminance(second);
  final lighter = math.max(a, b);
  final darker = math.min(a, b);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  final stats = OwnerStats(
    totalRooms: 12,
    availableRooms: 4,
    reservedRooms: 2,
    occupiedRooms: 6,
    pendingReservations: 12,
    overdueTenants: 3,
    monthlyCollections: 128400,
    overdueRooms: const <Room>[],
  );

  testWidgets('dashboard stats stay readable on a narrow, large-text phone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _frame(
        DashboardStatsGrid(
          stats: stats,
          onOpenRooms: () {},
          onOpenAvailable: () {},
          onOpenOccupied: () {},
          onOpenPending: () {},
          onOpenFinance: () {},
          onOpenOverdue: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Pending requests'), findsOneWidget);
    expect(find.text('Overdue tenants'), findsOneWidget);
  });

  testWidgets('dashboard quick actions stack instead of overflowing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _frame(
        OwnerQuickActions(
          pendingReservations: 12,
          pendingPayments: 3,
          pendingMaintenance: 2,
          onAddRoom: () {},
          onReviewReservations: () {},
          onVerifyPayments: () {},
          onMaintenance: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final addRoom = find.widgetWithText(FilledButton, 'Add room');
    final reservations = find.widgetWithText(
      OutlinedButton,
      'Reservations (12)',
    );
    expect(addRoom, findsOneWidget);
    expect(reservations, findsOneWidget);
    // Side-by-side buttons would be about half this width.
    expect(tester.getSize(addRoom).width, greaterThan(200));
    expect(tester.getSize(reservations).width, greaterThan(200));
    expect(find.text('Verify payments (3)'), findsOneWidget);
    expect(find.text('Maintenance (2)'), findsOneWidget);
  });

  testWidgets('rental summary actions stack on a narrow phone', (tester) async {
    final rental = TenantRental(
      reservation: Reservation(
        id: 'res-1',
        roomId: 'room-1',
        tenantId: 'tenant-1',
        status: ReservationStatus.approved,
        moveInDate: DateTime(2026, 1, 1),
        createdAt: DateTime(2026, 1, 1),
      ),
      room: Room(
        id: 'room-1',
        name: 'Sunny Studio Near Campus',
        description: 'A bright studio.',
        monthlyRate: 12500,
        deposit: 12500,
        capacity: 2,
        status: RoomStatus.occupied,
        ownerId: 'owner-1',
        tenantId: 'tenant-1',
        createdAt: DateTime(2026, 1, 1),
      ),
      dueMonth: '2026-12',
    );

    await tester.pumpWidget(
      _frame(
        RentalSummaryCard(
          rental: rental,
          onSubmitPayment: () {},
          onViewRoom: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final pay = find.widgetWithText(FilledButton, 'Submit payment');
    expect(pay, findsOneWidget);
    expect(tester.getSize(pay).width, greaterThan(180));
  });

  testWidgets('maintenance card header wraps without overflowing', (
    tester,
  ) async {
    final request = MaintenanceRequest(
      id: 'm1',
      roomId: 'room-1',
      tenantId: 'tenant-1',
      title: 'Leaking bathroom faucet',
      description: 'The faucet drips all night and the floor gets wet.',
      status: MaintenanceStatus.inProgress,
      createdAt: DateTime(2026, 12, 1),
    );

    await tester.pumpWidget(
      _frame(
        MaintenanceRequestCard(
          request: request,
          roomName: 'Sunny Studio Near Campus',
          tenantName: 'Test Tenant',
          onStatusChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Leaking bathroom faucet'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
  });

  test('status chip text passes WCAG AA on its tinted background', () {
    const colors = <Color>[
      Color(0xFFB26A00),
      Color(0xFF137A5B),
      Color(0xFF2563EB),
      Color(0xFFB3261E),
      Color(0xFF6B7280),
      Color(0xFF0F766E),
    ];

    for (final color in colors) {
      final background = Color.alphaBlend(
        color.withValues(alpha: 0.12),
        Colors.white,
      );
      final foreground = StatusChip.foregroundFor(color, Brightness.light);
      final ratio = _contrast(foreground, background);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason:
            'Chip color ${color.toARGB32().toRadixString(16)} has contrast '
            '${ratio.toStringAsFixed(2)}',
      );
    }
  });
}
