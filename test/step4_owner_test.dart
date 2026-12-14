import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/core/theme_preferences.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/boarding_house_provider.dart';
import 'package:rosalada_project_board_ease/providers/maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/screens/owner/owner_shell.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/reservation_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';
import 'package:rosalada_project_board_ease/widgets/complete_profile_banner.dart';
import 'package:rosalada_project_board_ease/widgets/dashboard_greeting_card.dart';

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._fakeUser);

  final AppUser _fakeUser;

  @override
  AppUser? get user => _fakeUser;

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
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  _FakeReservationService(this.reservations);

  final List<Reservation> reservations;

  @override
  Stream<List<Reservation>> watchHouseReservations(
    String houseId, {
    required String ownerId,
  }) => Stream<List<Reservation>>.value(reservations);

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

class _FakeMaintenanceService implements MaintenanceService {
  _FakeMaintenanceService(this.requests);

  final List<MaintenanceRequest> requests;

  @override
  Stream<List<MaintenanceRequest>> watchHouseRequests(
    String houseId, {
    required String ownerId,
  }) => Stream<List<MaintenanceRequest>>.value(requests);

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
  final owner = AppUser(
    uid: 'owner-1',
    name: 'Test Owner',
    email: 'owner@example.com',
    role: UserRole.owner,
    createdAt: DateTime(2026),
    gender: 'male',
    birthday: DateTime(1990, 1, 1),
  );

  final room = Room(
    id: 'room-1',
    name: 'Sunny Studio Near Campus',
    description: 'A bright studio.',
    monthlyRate: 12500,
    deposit: 12500,
    capacity: 2,
    status: RoomStatus.occupied,
    ownerId: 'owner-1',
    houseId: 'house-1',
    tenantId: 'tenant-1',
    tenantSnapshot: const TenantSnapshot(
      name: 'Test Tenant',
      phone: '09171234567',
    ),
    createdAt: DateTime(2026),
  );

  final house = BoardingHouse(
    id: 'house-1',
    ownerId: 'owner-1',
    name: 'Rosalada Boarding House',
    description: 'Quiet rooms near the campus.',
    contactPhone: '09171234567',
    province: 'Laguna',
    city: 'Santa Rosa',
    barangay: 'Balibago',
    street: '12 Mabini Street',
    createdAt: DateTime(2026),
    setupComplete: true,
  );

  final reservation = Reservation(
    id: 'res-1',
    roomId: 'room-1',
    houseId: 'house-1',
    tenantId: 'tenant-1',
    tenantSnapshot: const TenantSnapshot(
      name: 'Test Tenant',
      phone: '09171234567',
    ),
    status: ReservationStatus.pending,
    moveInDate: DateTime(2026, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );

  Widget harness() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemePreferences>(
          create: (_) => ThemePreferences(),
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(owner)),
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) => RoomsProvider(service: _FakeRoomService([room])),
        ),
        ChangeNotifierProvider<ReservationsProvider>(
          create: (_) => ReservationsProvider(
            service: _FakeReservationService([reservation]),
          ),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) =>
              PaymentsProvider(service: _FakePaymentService(const [])),
        ),
        ChangeNotifierProxyProvider<RoomsProvider, TenantsProvider>(
          create: (_) => TenantsProvider(),
          update: (_, rooms, tenants) {
            final directory = tenants ?? TenantsProvider();
            directory.syncFromRooms(rooms.rooms);
            return directory;
          },
        ),
        ChangeNotifierProvider<MaintenanceProvider>(
          create: (_) =>
              MaintenanceProvider(service: _FakeMaintenanceService(const [])),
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
              .copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        home: const OwnerShell(),
      ),
    );
  }

  testWidgets('owner dashboard fits a 320 width phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Pending requests'), findsOneWidget);
    expect(find.text('Monthly collections'), findsOneWidget);

    final addRoom = find.widgetWithText(FilledButton, 'Add room');
    final reservations = find.widgetWithText(
      OutlinedButton,
      'Reservations (1)',
    );
    expect(addRoom, findsOneWidget);
    expect(reservations, findsOneWidget);
    // Narrow layouts stack the actions instead of squeezing them side by side.
    expect(tester.getSize(addRoom).width, greaterThan(200));
    expect(tester.getSize(reservations).width, greaterThan(200));
  });

  testWidgets('owner request hub tabs scroll without overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Requests'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Reservations'), findsOneWidget);
    expect(find.text('Maintenance'), findsOneWidget);
    expect(find.text('Payments'), findsOneWidget);

    await tester.ensureVisible(find.text('Maintenance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maintenance'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Payments'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payments'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Tenants'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard cards open rooms, tenants, requests, and finance', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Monthly collections'));
    await tester.tap(find.text('Monthly collections'));
    await tester.pumpAndSettle();
    expect(find.text('Finance'), findsOneWidget);
    expect(find.text('Collected'), findsOneWidget);
    expect(find.text('Expected'), findsOneWidget);
    expect(find.text('Outstanding'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Overdue tenants'));
    await tester.tap(find.text('Overdue tenants'));
    await tester.pumpAndSettle();
    expect(find.text('1 overdue tenant'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Available'));
    await tester.tap(find.text('Available'));
    await tester.pumpAndSettle();
    expect(find.text('No matching rooms'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Verify payments (0)'));
    await tester.tap(find.text('Verify payments (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No payments to review'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reservations (1)'));
    await tester.tap(find.text('Reservations (1)'));
    await tester.pumpAndSettle();
    expect(find.text('1 pending request'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Maintenance (0)'));
    await tester.tap(find.text('Maintenance (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No open requests'), findsOneWidget);
  });

  testWidgets('profile banner opens the form and can be dismissed', (
    tester,
  ) async {
    final incomplete = AppUser(
      uid: 'owner-2',
      name: 'Incomplete Owner',
      email: 'owner2@example.com',
      role: UserRole.owner,
      createdAt: DateTime(2026),
    );
    var completed = false;

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: _FakeAuth(incomplete),
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CompleteProfileBanner(onComplete: () => completed = true),
          ),
        ),
      ),
    );

    expect(find.text('Complete your profile'), findsOneWidget);
    await tester.tap(find.text('Complete your profile'));
    expect(completed, isTrue);

    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();
    expect(find.text('Complete your profile'), findsNothing);
  });

  testWidgets('greeting card reports taps', (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DashboardGreetingCard(
            name: 'Test Owner',
            roomCount: 3,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Hello, Test'));
    expect(tapped, isTrue);
  });
}
