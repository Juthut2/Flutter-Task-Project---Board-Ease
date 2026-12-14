import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/helpers.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/boarding_house_provider.dart';
import 'package:rosalada_project_board_ease/providers/owner_finance_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/screens/owner/owner_finance_screen.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';
import 'package:rosalada_project_board_ease/widgets/finance_collections_chart.dart';

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._user);

  final AppUser? _user;

  @override
  AppUser? get user => _user;

  @override
  AuthStatus get status => AuthStatus.authenticated;
}

class _FakeRoomService implements RoomService {
  _FakeRoomService(this.rooms);

  final List<Room> rooms;

  @override
  Stream<List<Room>> watchHouseRooms(String houseId) =>
      Stream<List<Room>>.value(rooms);

  @override
  Stream<List<Room>> watchOwnerRooms(String ownerId) =>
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
  Stream<List<Payment>> watchOwnerPayments(String ownerId) =>
      Stream<List<Payment>>.value(payments);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeBoardingHouseService implements BoardingHouseService {
  _FakeBoardingHouseService(this.houses);

  final List<BoardingHouse> houses;

  @override
  Stream<List<BoardingHouse>> watchOwnerHouses(String ownerId) =>
      Stream<List<BoardingHouse>>.value(houses);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  final owner = AppUser(
    uid: 'owner-1',
    name: 'Test Owner',
    email: 'owner@example.com',
    role: UserRole.owner,
    createdAt: DateTime(2026),
  );

  Room room({
    String id = 'room-1',
    String houseId = 'house-1',
    double rate = 12500,
    RoomStatus status = RoomStatus.occupied,
    String? tenantId = 'tenant-1',
    String tenantName = 'Test Tenant',
  }) {
    return Room(
      id: id,
      ownerId: 'owner-1',
      houseId: houseId,
      name: 'Room $id',
      monthlyRate: rate,
      deposit: rate,
      capacity: 1,
      status: status,
      tenantId: status == RoomStatus.occupied ? tenantId : null,
      tenantSnapshot: TenantSnapshot(name: tenantName),
      createdAt: DateTime(2026, 1, 1),
    );
  }

  BoardingHouse house({String id = 'house-1', String name = 'Rosalada'}) {
    return BoardingHouse(
      id: id,
      ownerId: 'owner-1',
      name: name,
      contactPhone: '09171234567',
      province: 'Laguna',
      city: 'Santa Rosa',
      barangay: 'Balibago',
      street: '12 Mabini Street',
      rules: const HouseRules(dueDay: 5, graceDays: 3),
      createdAt: DateTime(2026, 1, 1),
      setupComplete: true,
    );
  }

  Payment payment({
    required String id,
    required String month,
    required PaymentStatus status,
    required PaymentType type,
    String roomId = 'room-1',
    String houseId = 'house-1',
    double amount = 12500,
    String tenantId = 'tenant-1',
    DateTime? verifiedAt,
  }) {
    final receivedAt = verifiedAt ?? DateTime.now();
    return Payment(
      id: id,
      roomId: roomId,
      houseId: houseId,
      ownerId: 'owner-1',
      tenantId: tenantId,
      tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
      amount: amount,
      month: month,
      paymentType: type,
      method: PaymentMethod.cash,
      status: status,
      createdAt: receivedAt,
      verifiedAt: status == PaymentStatus.verified ? receivedAt : null,
    );
  }

  Widget harness(
    List<Payment> payments, {
    String? initialMonth,
    double textScale = 1.0,
    List<Room>? rooms,
    List<BoardingHouse>? houses,
    OwnerFinanceProvider? financeProvider,
  }) {
    final roomList = rooms ?? <Room>[room()];
    final houseList = houses ?? <BoardingHouse>[house()];
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(owner)),
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) =>
              RoomsProvider(service: _FakeRoomService(roomList))
                ..watchHouse(houseList.first.id),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) =>
              PaymentsProvider(service: _FakePaymentService(payments))
                ..watchHouse(houseList.first.id, ownerId: 'owner-1'),
        ),
        ChangeNotifierProvider<TenantsProvider>(
          create: (_) => TenantsProvider()..syncFromRooms(roomList),
        ),
        ChangeNotifierProvider<BoardingHouseProvider>(
          create: (_) => BoardingHouseProvider(
            service: _FakeBoardingHouseService(houseList),
          )..watchOwner('owner-1'),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: OwnerFinanceScreen(
          initialMonth: initialMonth,
          financeProvider: financeProvider,
        ),
      ),
    );
  }

  testWidgets('shows monthly totals, coverage, and a six-month chart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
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
    expect(find.text('Outstanding'), findsWidgets);
    expect(find.text('Collection rate'), findsOneWidget);
    expect(find.text('Occupancy'), findsOneWidget);
    expect(find.text('Overdue tenants'), findsWidgets);
    expect(
      find.text('Rent coverage for ${AppHelpers.formatMonth(current)}'),
      findsOneWidget,
    );
    expect(find.text('Overall statistics'), findsOneWidget);
    expect(find.text('All-time collected'), findsOneWidget);
    expect(find.text('All-time expected'), findsOneWidget);
    expect(find.text('\u20B112.5k'), findsWidgets);
  });

  testWidgets(
    'cash trend labels and tooltips distinguish receipt and coverage',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final current = AppHelpers.currentMonth();
      await tester.pumpWidget(
        harness(<Payment>[
          payment(
            id: 'monthly-rent',
            month: current,
            status: PaymentStatus.verified,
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

      final primaryLegend = find.byKey(
        const Key('finance-chart-legend-primary'),
      );
      final secondaryLegend = find.byKey(
        const Key('finance-chart-legend-secondary'),
      );
      expect(
        find.descendant(
          of: primaryLegend,
          matching: find.text('Cash received'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: secondaryLegend,
          matching: find.text('Rent coverage'),
        ),
        findsOneWidget,
      );

      final chart = tester.widget<BarChart>(find.byType(BarChart)).data;
      final currentGroup = chart.barGroups.last;
      expect(currentGroup.barRods, hasLength(2));
      expect(currentGroup.barRods[0].color, const Color(0xFF0E7C66));
      expect(currentGroup.barRods[1].color, const Color(0xFF51585A));

      final cashTooltip = chart.barTouchData.touchTooltipData.getTooltipItem(
        currentGroup,
        chart.barGroups.length - 1,
        currentGroup.barRods[0],
        0,
      );
      final coverageTooltip = chart.barTouchData.touchTooltipData
          .getTooltipItem(
            currentGroup,
            chart.barGroups.length - 1,
            currentGroup.barRods[1],
            1,
          );
      expect(cashTooltip?.text, contains('Cash received:'));
      expect(
        cashTooltip?.text,
        contains(AppHelpers.formatCurrency(currentGroup.barRods[0].toY)),
      );
      expect(coverageTooltip?.text, contains('Rent coverage:'));
      expect(
        coverageTooltip?.text,
        contains(AppHelpers.formatCurrency(currentGroup.barRods[1].toY)),
      );

      await tester.tap(find.widgetWithText(ChoiceChip, 'Move-in cash'));
      await tester.pumpAndSettle();
      expect(find.text('Move-in cash trend'), findsOneWidget);
      final moveInChart = tester.widget<BarChart>(find.byType(BarChart)).data;
      expect(moveInChart.barGroups.last.barRods, hasLength(1));
      expect(
        find.byKey(const Key('finance-chart-legend-primary')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('finance-chart-legend-secondary')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('month selector steps back and forward', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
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

  testWidgets('empty months distinguish cash from coverage', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness(const <Payment>[]));
    await tester.pumpAndSettle();

    expect(find.byType(FinanceCollectionsChart), findsNothing);
    expect(find.text('No verified rent in the last 6 months'), findsOneWidget);
    expect(find.text('No rent received this month'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Rent coverage'));
    await tester.pumpAndSettle();
    expect(find.text('No rent coverage in the last 6 months'), findsOneWidget);
    expect(find.text('Rent coverage by rental month'), findsOneWidget);
  });

  testWidgets('an advance payment is current cash and next-month coverage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final current = AppHelpers.currentMonth();
    final next = AppHelpers.shiftMonth(current, 1);
    await tester.pumpWidget(
      harness(<Payment>[
        payment(
          id: 'advance',
          month: next,
          status: PaymentStatus.verified,
          type: PaymentType.monthly,
          amount: 2000,
        ),
      ]),
    );
    await tester.pumpAndSettle();

    // December cash includes the advance, but December rent coverage does not.
    expect(find.text('\u20B12.0k'), findsWidgets);
    expect(find.textContaining('\u20B10.00 of'), findsOneWidget);
    expect(
      find.text('Rent coverage for ${AppHelpers.formatMonth(current)}'),
      findsOneWidget,
    );

    // The next month is reachable because a verified payment covers it.
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();

    expect(find.text(AppHelpers.formatMonth(next)), findsOneWidget);
    expect(find.text('Advance coverage'), findsOneWidget);
    expect(
      find.text('\u20B12,000.00 of \u20B112,500.00 covered'),
      findsOneWidget,
    );
    expect(
      find.textContaining('\u20B110,500.00 still outstanding'),
      findsOneWidget,
    );
    expect(find.text('No rent received this month'), findsOneWidget);
  });

  testWidgets('switching to all houses combines every boarding house', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final current = AppHelpers.currentMonth();
    final houses = <BoardingHouse>[
      house(name: 'Rosalada'),
      house(id: 'house-2', name: 'Second House'),
    ];
    final rooms = <Room>[
      room(),
      room(id: 'room-2', houseId: 'house-2', rate: 5000, tenantId: 'tenant-2'),
    ];
    final payments = <Payment>[
      payment(
        id: 'first',
        month: current,
        status: PaymentStatus.verified,
        type: PaymentType.monthly,
      ),
      payment(
        id: 'second',
        roomId: 'room-2',
        houseId: 'house-2',
        tenantId: 'tenant-2',
        amount: 5000,
        month: current,
        status: PaymentStatus.verified,
        type: PaymentType.monthly,
      ),
    ];
    final portfolio = OwnerFinanceProvider(
      roomService: _FakeRoomService(rooms),
      paymentService: _FakePaymentService(payments),
    )..watchOwner('owner-1');
    addTearDown(portfolio.dispose);

    await tester.pumpWidget(
      harness(
        <Payment>[payments.first],
        rooms: <Room>[rooms.first],
        houses: houses,
        financeProvider: portfolio,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Financial scope'), findsOneWidget);
    await tester.tap(find.text('Rosalada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All my boarding houses'));
    await tester.pumpAndSettle();

    expect(find.text('\u20B117.5k'), findsWidgets);
    expect(find.text('2 of 2 rooms'), findsWidgets);
    expect(find.textContaining('All-time verified rent'), findsOneWidget);
  });

  testWidgets('finance screen fits a 320 width phone with large text', (
    tester,
  ) async {
    // Tall enough that the lazily built six-month chart is on screen while the
    // width stays at a 320dp phone with enlarged text.
    tester.view.physicalSize = const Size(640, 5200);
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
