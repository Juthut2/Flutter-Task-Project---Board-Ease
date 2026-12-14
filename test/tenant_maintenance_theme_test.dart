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
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/reviews_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_houses_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_rooms_provider.dart';
import 'package:rosalada_project_board_ease/screens/tenant/tenant_shell.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/reservation_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';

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
  Stream<List<Room>> watchAllRooms() => Stream<List<Room>>.value(rooms);

  @override
  Stream<List<Room>> watchAvailableRooms() => Stream<List<Room>>.value(
    rooms.where((room) => room.isAvailable).toList(),
  );

  @override
  Stream<List<Room>> watchTenantRooms(String tenantId) =>
      Stream<List<Room>>.value(
        rooms.where((room) => room.tenantId == tenantId).toList(),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  _FakeReservationService(this.reservations);

  final List<Reservation> reservations;

  @override
  Stream<List<Reservation>> watchTenantReservations(String tenantId) =>
      Stream<List<Reservation>>.value(reservations);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakePaymentService implements PaymentService {
  _FakePaymentService(this.payments);

  final List<Payment> payments;

  @override
  Stream<List<Payment>> watchTenantPayments(String tenantId) =>
      Stream<List<Payment>>.value(payments);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeMaintenanceService implements MaintenanceService {
  _FakeMaintenanceService(this.requests);

  final List<MaintenanceRequest> requests;

  @override
  Stream<List<MaintenanceRequest>> watchTenantRequests(String tenantId) =>
      Stream<List<MaintenanceRequest>>.value(requests);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeHouseService implements BoardingHouseService {
  @override
  Stream<List<BoardingHouse>> watchHouses() =>
      const Stream<List<BoardingHouse>>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Test Tenant',
    email: 'tenant@example.com',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
  );

  final room = Room(
    id: 'room-1',
    name: 'Room 10',
    description: 'Single room',
    monthlyRate: 2000,
    deposit: 2000,
    capacity: 1,
    status: RoomStatus.occupied,
    ownerId: 'owner-1',
    tenantId: 'tenant-1',
    createdAt: DateTime(2026),
  );

  final reservation = Reservation(
    id: 'res-1',
    roomId: 'room-1',
    tenantId: 'tenant-1',
    status: ReservationStatus.approved,
    moveInDate: DateTime(2026, 1, 1),
    createdAt: DateTime(2026),
  );

  Widget harness({
    List<MaintenanceRequest> requests = const [],
    double textScale = 1,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemePreferences>(
          create: (_) => ThemePreferences(),
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(tenant)),
        ChangeNotifierProvider<ReviewsProvider>(
          create: (_) => ReviewsProvider(),
        ),
        ChangeNotifierProvider<TenantRoomsProvider>(
          create: (_) => TenantRoomsProvider(service: _FakeRoomService([room])),
        ),
        ChangeNotifierProvider<TenantHousesProvider>(
          create: (_) => TenantHousesProvider(service: _FakeHouseService()),
        ),
        ChangeNotifierProvider<TenantReservationsProvider>(
          create: (_) => TenantReservationsProvider(
            service: _FakeReservationService([reservation]),
          ),
        ),
        ChangeNotifierProvider<TenantPaymentsProvider>(
          create: (_) =>
              TenantPaymentsProvider(service: _FakePaymentService(const [])),
        ),
        ChangeNotifierProvider<TenantMaintenanceProvider>(
          create: (_) => TenantMaintenanceProvider(
            service: _FakeMaintenanceService(requests),
          ),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const TenantShell(),
      ),
    );
  }

  testWidgets('maintenance tab renders with the real app theme', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byIcon(Icons.build_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.text('Report an issue with your room.'), findsOneWidget);
    expect(find.text('New request'), findsWidgets);
    expect(find.text('No requests here'), findsOneWidget);
  });

  testWidgets('maintenance request card renders with the real app theme', (
    tester,
  ) async {
    final request = MaintenanceRequest(
      id: 'm1',
      roomId: 'room-1',
      tenantId: 'tenant-1',
      title: 'Leaking faucet',
      description: 'The kitchen faucet drips all night.',
      status: MaintenanceStatus.pending,
      createdAt: DateTime(2026, 12, 1),
    );
    await tester.pumpWidget(harness(requests: [request]));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byIcon(Icons.build_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.text('Leaking faucet'), findsOneWidget);
    expect(find.text('Pending'), findsWidgets);
  });

  testWidgets('payments primary action still spans the content width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.receipt_long_outlined));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final button = find.widgetWithText(FilledButton, 'Submit payment');
    expect(button, findsOneWidget);
    // 360 logical width minus the screen's 20px horizontal padding each side.
    expect(tester.getSize(button).width, greaterThan(300));
  });

  testWidgets('tenant navigation works at 320 width with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness(textScale: 1.3));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    for (final label in <String>[
      'Browse',
      'Rental',
      'Payments',
      'Repairs',
      'Account',
    ]) {
      expect(find.text(label), findsOneWidget, reason: '$label tab is missing');
    }

    await tester.tap(find.text('Repairs'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // The short tab label still opens the full Maintenance screen.
    expect(find.text('Maintenance'), findsOneWidget);
  });
}
