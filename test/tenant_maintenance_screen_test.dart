import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_rooms_provider.dart';
import 'package:rosalada_project_board_ease/screens/tenant/tenant_maintenance_screen.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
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
  @override
  Stream<List<Room>> watchAllRooms() => const Stream<List<Room>>.empty();

  @override
  Stream<List<Room>> watchAvailableRooms() => const Stream<List<Room>>.empty();

  @override
  Stream<List<Room>> watchTenantRooms(String tenantId) =>
      const Stream<List<Room>>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  @override
  Stream<List<Reservation>> watchTenantReservations(String tenantId) =>
      const Stream<List<Reservation>>.empty();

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

void main() {
  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Test Tenant',
    email: 'tenant@example.com',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
  );

  Widget harness({List<MaintenanceRequest> requests = const []}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(tenant)),
        ChangeNotifierProvider<TenantRoomsProvider>(
          create: (_) => TenantRoomsProvider(service: _FakeRoomService()),
        ),
        ChangeNotifierProvider<TenantReservationsProvider>(
          create: (_) =>
              TenantReservationsProvider(service: _FakeReservationService()),
        ),
        ChangeNotifierProvider<TenantPaymentsProvider>(
          create: (_) => TenantPaymentsProvider(),
        ),
        ChangeNotifierProvider<TenantMaintenanceProvider>(
          create: (_) => TenantMaintenanceProvider(
            service: _FakeMaintenanceService(requests),
          ),
        ),
      ],
      child: const MaterialApp(
        home: Scaffold(body: TenantMaintenanceScreen(onBrowse: _noop)),
      ),
    );
  }

  testWidgets('tenant maintenance renders header and empty state', (
    tester,
  ) async {
    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    expect(find.text('Report an issue with your room.'), findsOneWidget);
    expect(find.text('New request'), findsWidgets);
    expect(find.text('No active rental'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tenant maintenance renders inside an IndexedStack', (
    tester,
  ) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(tenant)),
          ChangeNotifierProvider<TenantRoomsProvider>(
            create: (_) => TenantRoomsProvider(service: _FakeRoomService()),
          ),
          ChangeNotifierProvider<TenantReservationsProvider>(
            create: (_) =>
                TenantReservationsProvider(service: _FakeReservationService()),
          ),
          ChangeNotifierProvider<TenantPaymentsProvider>(
            create: (_) => TenantPaymentsProvider(),
          ),
          ChangeNotifierProvider<TenantMaintenanceProvider>(
            create: (_) => TenantMaintenanceProvider(
              service: _FakeMaintenanceService(const []),
            ),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: IndexedStack(
              index: 1,
              children: const <Widget>[
                SizedBox.expand(),
                TenantMaintenanceScreen(onBrowse: _noop),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Report an issue with your room.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tenant maintenance shows request cards', (tester) async {
    final request = MaintenanceRequest(
      id: 'm1',
      roomId: 'room-1',
      tenantId: 'tenant-1',
      title: 'Leaking faucet',
      description: 'The kitchen faucet drips all night.',
      status: MaintenanceStatus.pending,
      createdAt: DateTime(2026, 12, 1),
    );
    await tester.pumpWidget(harness(requests: <MaintenanceRequest>[request]));
    await tester.pumpAndSettle();

    expect(find.text('Leaking faucet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _noop() {}
