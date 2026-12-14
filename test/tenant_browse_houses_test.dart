import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/reviews_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_houses_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenant_rooms_provider.dart';
import 'package:rosalada_project_board_ease/screens/tenant/browse_houses_screen.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._user);

  final AppUser _user;

  @override
  AppUser? get user => _user;

  @override
  AuthStatus get status => AuthStatus.authenticated;
}

class _FakeHouseService implements BoardingHouseService {
  _FakeHouseService(this.houses);

  final List<BoardingHouse> houses;

  @override
  Stream<List<BoardingHouse>> watchHouses() =>
      Stream<List<BoardingHouse>>.value(houses);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeRoomService implements RoomService {
  _FakeRoomService(this.rooms);

  final List<Room> rooms;

  @override
  Stream<List<Room>> watchAllRooms() => Stream<List<Room>>.value(rooms);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Test Tenant',
    email: 'tenant@example.com',
    phone: '09171234567',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
    gender: 'female',
    birthday: DateTime(1995, 5, 5),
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
    rules: const HouseRules(advanceMonths: 2, depositMonths: 1),
    createdAt: DateTime(2026, 12, 1),
    setupComplete: true,
  );

  final room = Room(
    id: 'room-1',
    ownerId: 'owner-1',
    houseId: 'house-1',
    name: 'Sunny Studio',
    description: 'A bright studio.',
    monthlyRate: 5000,
    deposit: 5000,
    capacity: 1,
    status: RoomStatus.available,
    province: 'Laguna',
    city: 'Santa Rosa',
    barangay: 'Balibago',
    street: '12 Mabini Street',
    createdAt: DateTime(2026, 12, 1),
  );

  Widget harness() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(tenant)),
        ChangeNotifierProvider<ReviewsProvider>(
          create: (_) => ReviewsProvider(),
        ),
        ChangeNotifierProvider<TenantReservationsProvider>(
          create: (_) => TenantReservationsProvider(),
        ),
        ChangeNotifierProvider<TenantHousesProvider>(
          create: (_) =>
              TenantHousesProvider(service: _FakeHouseService([house]))
                ..watchAll(),
        ),
        ChangeNotifierProvider<TenantRoomsProvider>(
          create: (_) =>
              TenantRoomsProvider(service: _FakeRoomService([room]))
                ..watchAll(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: BrowseHousesScreen()),
      ),
    );
  }

  testWidgets('tenants browse houses first, then the rooms inside', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    expect(find.text('Rosalada Boarding House'), findsOneWidget);
    expect(find.text('1 available'), findsOneWidget);
    expect(find.text('Santa Rosa'), findsOneWidget);

    await tester.tap(find.text('Rosalada Boarding House'));
    await tester.pumpAndSettle();

    expect(find.text('House policies'), findsOneWidget);
    expect(find.textContaining('2 advance month(s)'), findsOneWidget);
    expect(find.text('Available rooms'), findsOneWidget);
    expect(find.text('Sunny Studio'), findsOneWidget);
    expect(find.textContaining('Move-in cost is'), findsOneWidget);
  });

  testWidgets('search hides houses that do not match', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Cebu');
    await tester.pumpAndSettle();

    expect(find.text('No houses match your search'), findsOneWidget);
    expect(find.text('Rosalada Boarding House'), findsNothing);
  });
}
