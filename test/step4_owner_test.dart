import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/screens/owner/owner_shell.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/reservation_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';
import 'package:rosalada_project_board_ease/services/tenant_service.dart';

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
  Stream<List<Room>> watchOwnerRooms(String ownerId) =>
      Stream<List<Room>>.value(rooms);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  _FakeReservationService(this.reservations);

  final List<Reservation> reservations;

  @override
  Stream<List<Reservation>> watchAll() =>
      Stream<List<Reservation>>.value(reservations);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakePaymentService implements PaymentService {
  _FakePaymentService(this.payments);

  final List<Payment> payments;

  @override
  Stream<List<Payment>> watchAll() => Stream<List<Payment>>.value(payments);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeMaintenanceService implements MaintenanceService {
  _FakeMaintenanceService(this.requests);

  final List<MaintenanceRequest> requests;

  @override
  Stream<List<MaintenanceRequest>> watchAll() =>
      Stream<List<MaintenanceRequest>>.value(requests);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeTenantService implements TenantService {
  _FakeTenantService(this.tenants);

  final List<AppUser> tenants;

  @override
  Stream<List<AppUser>> watchTenants() => Stream<List<AppUser>>.value(tenants);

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
    tenantId: 'tenant-1',
    createdAt: DateTime(2026),
  );

  final reservation = Reservation(
    id: 'res-1',
    roomId: 'room-1',
    tenantId: 'tenant-1',
    status: ReservationStatus.pending,
    moveInDate: DateTime(2026, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );

  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Test Tenant',
    email: 'tenant@example.com',
    phone: '09171234567',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
  );

  Widget harness() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(owner)),
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) => RoomsProvider(service: _FakeRoomService([room])),
        ),
        ChangeNotifierProvider<ReservationsProvider>(
          create: (_) =>
              ReservationsProvider(service: _FakeReservationService([reservation])),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) => PaymentsProvider(service: _FakePaymentService(const [])),
        ),
        ChangeNotifierProvider<TenantsProvider>(
          create: (_) => TenantsProvider(service: _FakeTenantService([tenant])),
        ),
        ChangeNotifierProvider<MaintenanceProvider>(
          create: (_) =>
              MaintenanceProvider(service: _FakeMaintenanceService(const [])),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
          ),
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
    final requests = find.widgetWithText(OutlinedButton, 'Requests (1)');
    expect(addRoom, findsOneWidget);
    expect(requests, findsOneWidget);
    // Narrow layouts stack the actions instead of squeezing them side by side.
    expect(tester.getSize(addRoom).width, greaterThan(200));
    expect(tester.getSize(requests).width, greaterThan(200));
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
}
