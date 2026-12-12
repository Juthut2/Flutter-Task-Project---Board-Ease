import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/helpers.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';
import 'package:rosalada_project_board_ease/providers/boarding_house_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/screens/owner/owner_finance_screen.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';
import 'package:rosalada_project_board_ease/widgets/finance_collections_chart.dart';

class _FakeRoomService implements RoomService {
  _FakeRoomService(this.rooms);

  final List<Room> rooms;

  @override
  Stream<List<Room>> watchHouseRooms(String houseId) =>
      Stream<List<Room>>.value(rooms);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakePaymentService implements PaymentService {
  _FakePaymentService(this.payments);

  final List<Payment> payments;

  @override
  Stream<List<Payment>> watchHousePayments(
    String houseId, {
    required String ownerId,
  }) => Stream<List<Payment>>.value(payments);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeBoardingHouseService implements BoardingHouseService {
  _FakeBoardingHouseService(this.house);

  final BoardingHouse house;

  @override
  Stream<List<BoardingHouse>> watchOwnerHouses(String ownerId) =>
      Stream<List<BoardingHouse>>.value(<BoardingHouse>[house]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  final room = Room(
    id: 'room-1',
    ownerId: 'owner-1',
    houseId: 'house-1',
    name: 'Sunny Studio',
    monthlyRate: 12500,
    deposit: 12500,
    capacity: 1,
    status: RoomStatus.occupied,
    tenantId: 'tenant-1',
    tenantSnapshot: const TenantSnapshot(
      name: 'Test Tenant',
      phone: '09171234567',
    ),
    createdAt: DateTime(2026, 1, 1),
  );

  final house = BoardingHouse(
    id: 'house-1',
    ownerId: 'owner-1',
    name: 'Rosalada Boarding House',
    contactPhone: '09171234567',
    province: 'Laguna',
    city: 'Santa Rosa',
    barangay: 'Balibago',
    street: '12 Mabini Street',
    rules: const HouseRules(dueDay: 5, graceDays: 3),
    createdAt: DateTime(2026, 1, 1),
    setupComplete: true,
  );

  Payment payment({
    required String id,
    required String month,
    required PaymentStatus status,
    required PaymentType type,
    double amount = 12500,
  }) {
    return Payment(
      id: id,
      roomId: 'room-1',
      houseId: 'house-1',
      tenantId: 'tenant-1',
      tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
      amount: amount,
      month: month,
      paymentType: type,
      method: PaymentMethod.cash,
      status: status,
      createdAt: DateTime(2026, 12, 5),
    );
  }

  Widget harness(
    List<Payment> payments, {
    String? initialMonth,
    double textScale = 1.0,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) =>
              RoomsProvider(service: _FakeRoomService(<Room>[room]))
                ..watchHouse('house-1'),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) =>
              PaymentsProvider(service: _FakePaymentService(payments))
                ..watchHouse('house-1', ownerId: 'owner-1'),
        ),
        ChangeNotifierProvider<TenantsProvider>(
          create: (_) => TenantsProvider()..syncFromRooms(<Room>[room]),
        ),
        ChangeNotifierProvider<BoardingHouseProvider>(
          create: (_) =>
              BoardingHouseProvider(service: _FakeBoardingHouseService(house))
                ..watchOwner('owner-1'),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: OwnerFinanceScreen(initialMonth: initialMonth),
      ),
    );
  }

  testWidgets('shows monthly totals and a six-month chart', (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final current = AppHelpers.currentMonth();
    await tester.pumpWidget(
      harness(<Payment>[
        payment(
          id: 'rent',
          month: current,
          status: PaymentStatus.verified,
          type: PaymentType.monthly,
        ),
        payment(
          id: 'pending',
          month: current,
          status: PaymentStatus.pending,
          type: PaymentType.monthly,
        ),
        payment(
          id: 'move-in',
          month: current,
          status: PaymentStatus.verified,
          type: PaymentType.moveIn,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppHelpers.formatMonth(current)), findsOneWidget);
    expect(find.byType(FinanceCollectionsChart), findsOneWidget);
    expect(find.text('Collected'), findsOneWidget);
    expect(find.text('Expected'), findsOneWidget);
    expect(find.text('Outstanding'), findsOneWidget);
    expect(find.text('Collection rate'), findsOneWidget);
    expect(find.text('Occupancy'), findsOneWidget);
    expect(find.text('Overdue tenants'), findsOneWidget);
    expect(find.text('\u20B112.5k'), findsWidgets);
  });

  testWidgets('month selector steps back and forward', (tester) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final current = AppHelpers.currentMonth();
    final previous = AppHelpers.shiftMonth(current, -1);
    await tester.pumpWidget(harness(const <Payment>[]));
    await tester.pumpAndSettle();

    expect(find.text(AppHelpers.formatMonth(current)), findsOneWidget);
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text(AppHelpers.formatMonth(previous)), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text(AppHelpers.formatMonth(current)), findsOneWidget);
  });

  testWidgets('empty months explain that nothing was collected', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness(const <Payment>[]));
    await tester.pumpAndSettle();

    expect(find.byType(FinanceCollectionsChart), findsNothing);
    expect(find.text('No verified rent in the last 6 months'), findsOneWidget);
    expect(find.text('Nothing collected yet'), findsOneWidget);
  });

  testWidgets('finance screen fits a 320 width phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final current = AppHelpers.currentMonth();
    await tester.pumpWidget(
      harness(<Payment>[
        payment(
          id: 'rent',
          month: current,
          status: PaymentStatus.verified,
          type: PaymentType.monthly,
        ),
      ], textScale: 1.3),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Collected'), findsOneWidget);
    expect(find.byType(FinanceCollectionsChart), findsOneWidget);
  });
}
