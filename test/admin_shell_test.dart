import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/review.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/models/tenant_snapshot.dart';
import 'package:rosalada_project_board_ease/providers/admin_provider.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/screens/auth/auth_gate.dart';
import 'package:rosalada_project_board_ease/screens/admin/admin_shell.dart';
import 'package:rosalada_project_board_ease/services/admin_service.dart';

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._user);

  final AppUser _user;

  @override
  AppUser? get user => _user;

  @override
  AuthStatus get status => AuthStatus.authenticated;
}

class _EmptyAdminService implements AdminService {
  _EmptyAdminService({
    this.users = const <AppUser>[],
    this.houses = const <BoardingHouse>[],
    this.rooms = const <Room>[],
    this.payments = const <Payment>[],
    this.reviews = const <Review>[],
  });

  final List<AppUser> users;
  final List<BoardingHouse> houses;
  final List<Room> rooms;
  final List<Payment> payments;
  final List<Review> reviews;

  @override
  Stream<List<AppUser>> watchUsers() => Stream<List<AppUser>>.value(users);

  @override
  Stream<List<BoardingHouse>> watchHouses() =>
      Stream<List<BoardingHouse>>.value(houses);

  @override
  Stream<List<Room>> watchRooms() => Stream<List<Room>>.value(rooms);

  @override
  Stream<List<Reservation>> watchReservations() =>
      Stream<List<Reservation>>.value(const <Reservation>[]);

  @override
  Stream<List<Payment>> watchPayments() =>
      Stream<List<Payment>>.value(payments);

  @override
  Stream<List<MaintenanceRequest>> watchMaintenance() =>
      Stream<List<MaintenanceRequest>>.value(const <MaintenanceRequest>[]);

  @override
  Stream<List<Review>> watchReviews() => Stream<List<Review>>.value(reviews);
}

void main() {
  testWidgets('administrators get their own monitoring shell', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final admin = AppUser(
      uid: 'admin-1',
      name: 'Platform Admin',
      email: 'admin@example.com',
      role: UserRole.admin,
      createdAt: DateTime(2026, 1, 1),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(admin)),
          ChangeNotifierProvider<AdminProvider>(
            create: (_) => AdminProvider(service: _EmptyAdminService()),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Administration'), findsOneWidget);
    expect(find.byType(AdminShell), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('Places'), findsOneWidget);
    expect(find.text('Money'), findsOneWidget);
    expect(find.text('Reviews'), findsOneWidget);
    // Admin navigation never exposes owner/tenant management screens.
    expect(find.text('Manage'), findsNothing);

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Tenant'), findsOneWidget);
    expect(find.text('Administrator'), findsOneWidget);

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Admin navigation and long records fit a 320dp large-text screen',
    (tester) async {
      tester.view.physicalSize = const Size(640, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final admin = AppUser(
        uid: 'admin-1',
        name: 'Platform Admin',
        email: 'admin@example.com',
        role: UserRole.admin,
        createdAt: DateTime(2026, 1, 1),
      );
      final longName = List<String>.filled(10, 'Rosalada').join(' ');
      final owner = AppUser(
        uid: 'owner-1',
        name: longName,
        email: 'very.long.owner.address@example.com',
        role: UserRole.owner,
        createdAt: DateTime(2026, 1, 2),
      );
      final tenant = AppUser(
        uid: 'tenant-1',
        name: 'Tenant with a very long display name that should wrap safely',
        email: 'tenant@example.com',
        role: UserRole.tenant,
        createdAt: DateTime(2026, 1, 3),
      );
      final house = BoardingHouse(
        id: 'house-1',
        ownerId: owner.uid,
        name: longName,
        province: 'Long Province Name',
        city: 'Long City Name',
        barangay: 'Long Barangay Name',
        street: '123 Very Long Street Address, Building 45, Floor 8',
        contactPhone: '09171234567',
        createdAt: DateTime(2026, 1, 1),
        setupComplete: true,
      );
      final room = Room(
        id: 'room-1',
        ownerId: owner.uid,
        houseId: house.id,
        name: 'Room with a long descriptive name that should remain readable',
        monthlyRate: 12500,
        deposit: 12500,
        capacity: 1,
        status: RoomStatus.occupied,
        tenantId: tenant.uid,
        tenantSnapshot: TenantSnapshot(name: tenant.name),
        createdAt: DateTime(2026, 1, 1),
      );
      final payment = Payment(
        id: 'payment-1',
        roomId: room.id,
        houseId: house.id,
        ownerId: owner.uid,
        tenantId: tenant.uid,
        tenantSnapshot: TenantSnapshot(name: tenant.name),
        amount: 12500,
        month: '2026-12',
        method: PaymentMethod.cash,
        status: PaymentStatus.verified,
        createdAt: DateTime(2026, 12, 1),
        verifiedAt: DateTime(2026, 12, 2),
      );
      final review = Review(
        id: 'tenant-1__house__house-1',
        targetType: ReviewTarget.house,
        houseId: house.id,
        ownerId: owner.uid,
        tenantId: tenant.uid,
        tenantName: tenant.name,
        reservationId: 'reservation-1',
        stars: 5,
        comment: List<String>.filled(80, 'Positive').join(' '),
        createdAt: DateTime(2026, 1, 1),
      );
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(admin)),
            ChangeNotifierProvider<AdminProvider>(
              create: (_) => AdminProvider(
                service: _EmptyAdminService(
                  users: <AppUser>[owner, tenant, admin],
                  houses: <BoardingHouse>[house],
                  rooms: <Room>[room],
                  payments: <Payment>[payment],
                  reviews: <Review>[review],
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: const AuthGate(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (final destination in <String>[
        'People',
        'Places',
        'Money',
        'Reviews',
      ]) {
        await tester.tap(find.text(destination));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Tab: $destination');
        if (destination == 'People') {
          expect(find.text(longName), findsOneWidget);
          expect(tester.widget<Text>(find.text(longName)).maxLines, isNull);
        } else if (destination == 'Places') {
          expect(find.text(longName), findsOneWidget);
          expect(find.text(house.fullAddress), findsOneWidget);
          await tester.tap(find.text('Rooms (1)'));
          await tester.pumpAndSettle();
          expect(find.text(room.name), findsOneWidget);
        } else if (destination == 'Money') {
          expect(find.text(tenant.name), findsOneWidget);
          expect(find.textContaining(house.name), findsOneWidget);
        } else if (destination == 'Reviews') {
          expect(find.text(tenant.name), findsOneWidget);
          expect(find.text(review.comment), findsOneWidget);
        }
      }
    },
  );
}
