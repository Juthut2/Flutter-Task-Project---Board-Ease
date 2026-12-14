import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/maintenance_request.dart';
import 'package:rosalada_project_board_ease/models/payment.dart';
import 'package:rosalada_project_board_ease/models/reservation.dart';
import 'package:rosalada_project_board_ease/models/review.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/providers/admin_provider.dart';
import 'package:rosalada_project_board_ease/services/admin_service.dart';

class _FakeAdminService implements AdminService {
  _FakeAdminService({
    this.users = const <AppUser>[],
    this.houses = const <BoardingHouse>[],
    this.rooms = const <Room>[],
    this.reservations = const <Reservation>[],
    this.payments = const <Payment>[],
    this.maintenance = const <MaintenanceRequest>[],
    this.reviews = const <Review>[],
    this.failPayments = false,
  });

  final List<AppUser> users;
  final List<BoardingHouse> houses;
  final List<Room> rooms;
  final List<Reservation> reservations;
  final List<Payment> payments;
  final List<MaintenanceRequest> maintenance;
  final List<Review> reviews;
  final bool failPayments;
  int usersWatchCount = 0;

  @override
  Stream<List<AppUser>> watchUsers() {
    usersWatchCount++;
    return Stream<List<AppUser>>.value(users);
  }

  @override
  Stream<List<BoardingHouse>> watchHouses() =>
      Stream<List<BoardingHouse>>.value(houses);

  @override
  Stream<List<Room>> watchRooms() => Stream<List<Room>>.value(rooms);

  @override
  Stream<List<Reservation>> watchReservations() =>
      Stream<List<Reservation>>.value(reservations);

  @override
  Stream<List<Payment>> watchPayments() => failPayments
      ? Stream<List<Payment>>.error(Exception('payments unavailable'))
      : Stream<List<Payment>>.value(payments);

  @override
  Stream<List<MaintenanceRequest>> watchMaintenance() =>
      Stream<List<MaintenanceRequest>>.value(maintenance);

  @override
  Stream<List<Review>> watchReviews() => Stream<List<Review>>.value(reviews);
}

void main() {
  final owner = AppUser(
    uid: 'owner-1',
    name: 'Owner One',
    email: 'owner@example.com',
    role: UserRole.owner,
    createdAt: DateTime(2026, 1, 1),
  );
  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Tenant One',
    email: 'tenant@example.com',
    role: UserRole.tenant,
    createdAt: DateTime(2026, 1, 2),
  );
  final admin = AppUser(
    uid: 'admin-1',
    name: 'Admin One',
    email: 'admin@example.com',
    role: UserRole.admin,
    createdAt: DateTime(2026, 1, 3),
  );
  final house = BoardingHouse(
    id: 'house-1',
    ownerId: owner.uid,
    name: 'Sunrise House',
    createdAt: DateTime(2026, 1, 1),
    setupComplete: true,
  );
  final archivedHouse = BoardingHouse(
    id: 'house-old',
    ownerId: owner.uid,
    name: 'Old House',
    createdAt: DateTime(2026, 1, 1),
    archived: true,
  );
  final occupiedRoom = Room(
    id: 'room-1',
    ownerId: owner.uid,
    houseId: house.id,
    name: 'Room 1',
    monthlyRate: 5000,
    deposit: 5000,
    capacity: 1,
    status: RoomStatus.occupied,
    tenantId: tenant.uid,
    createdAt: DateTime(2026, 1, 1),
  );
  final availableRoom = Room(
    id: 'room-2',
    ownerId: owner.uid,
    houseId: house.id,
    name: 'Room 2',
    monthlyRate: 5000,
    deposit: 5000,
    capacity: 1,
    status: RoomStatus.available,
    createdAt: DateTime(2026, 1, 2),
  );
  final reservation = Reservation(
    id: 'reservation-1',
    roomId: occupiedRoom.id,
    houseId: house.id,
    ownerId: owner.uid,
    tenantId: tenant.uid,
    status: ReservationStatus.pending,
    moveInDate: DateTime(2026, 2, 1),
    createdAt: DateTime(2026, 1, 5),
  );
  final pendingPayment = Payment(
    id: 'payment-1',
    roomId: occupiedRoom.id,
    houseId: house.id,
    ownerId: owner.uid,
    tenantId: tenant.uid,
    amount: 5000,
    month: '2026-12',
    status: PaymentStatus.pending,
    createdAt: DateTime(2026, 12, 1),
  );
  final verifiedPayment = Payment(
    id: 'payment-2',
    roomId: occupiedRoom.id,
    houseId: house.id,
    ownerId: owner.uid,
    tenantId: tenant.uid,
    amount: 5000,
    month: '2026-11',
    status: PaymentStatus.verified,
    createdAt: DateTime(2026, 11, 1),
    verifiedAt: DateTime(2026, 11, 2),
  );
  final maintenance = MaintenanceRequest(
    id: 'maintenance-1',
    roomId: occupiedRoom.id,
    houseId: house.id,
    ownerId: owner.uid,
    tenantId: tenant.uid,
    title: 'Leaking faucet',
    description: 'The kitchen faucet drips.',
    status: MaintenanceStatus.pending,
    createdAt: DateTime(2026, 12, 2),
  );
  final review = Review(
    id: 'tenant-1__house__house-1',
    targetType: ReviewTarget.house,
    houseId: house.id,
    ownerId: owner.uid,
    tenantId: tenant.uid,
    tenantName: tenant.name,
    reservationId: reservation.id,
    stars: 5,
    comment: 'Great place.',
    createdAt: DateTime(2026, 12, 3),
  );

  test('aggregates platform records and role counts', () async {
    final provider = AdminProvider(
      service: _FakeAdminService(
        users: <AppUser>[owner, tenant, admin],
        houses: <BoardingHouse>[house, archivedHouse],
        rooms: <Room>[occupiedRoom, availableRoom],
        reservations: <Reservation>[reservation],
        payments: <Payment>[pendingPayment, verifiedPayment],
        maintenance: <MaintenanceRequest>[maintenance],
        reviews: <Review>[review],
      ),
    );

    provider.start();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(provider.owners.length, 1);
    expect(provider.tenants.length, 1);
    expect(provider.admins.length, 1);
    expect(provider.activeHouses.length, 1);
    expect(provider.houses.length, 2);
    expect(provider.occupiedRooms, 1);
    expect(provider.availableRooms, 1);
    expect(provider.pendingReservations, 1);
    expect(provider.pendingPayments, 1);
    expect(provider.pendingMaintenance, 1);
    expect(provider.reviewAverage, 5);
    expect(provider.houseById(house.id)?.name, 'Sunrise House');
    expect(provider.roomById(occupiedRoom.id)?.name, 'Room 1');
    expect(provider.userById(admin.uid)?.isAdmin, isTrue);
    expect(provider.hasLoadedOnce, isTrue);
    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNull);

    provider.dispose();
  });

  test('surfaces read failures without locking the dashboard', () async {
    final provider = AdminProvider(
      service: _FakeAdminService(users: <AppUser>[owner], failPayments: true),
    );

    provider.start();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(provider.errorMessage, isNotNull);
    expect(provider.hasLoadedOnce, isTrue);
    expect(provider.owners.single.uid, owner.uid);

    provider.dispose();
  });

  test('admin role never reaches owner or tenant shells', () {
    expect(admin.isAdmin, isTrue);
    expect(admin.isOwner, isFalse);
    expect(admin.isTenant, isFalse);
    expect(admin.roleLabel, 'Administrator');
  });

  test(
    'stopping clears admin data and a later shell restarts every stream',
    () async {
      final service = _FakeAdminService(users: <AppUser>[owner, tenant, admin]);
      final provider = AdminProvider(service: service);

      provider.start();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(provider.users, hasLength(3));
      expect(service.usersWatchCount, 1);

      provider.stop();
      expect(provider.users, isEmpty);
      expect(provider.reviews, isEmpty);
      expect(provider.hasLoadedOnce, isFalse);

      provider.start();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(service.usersWatchCount, 2);
      expect(provider.users, hasLength(3));
      expect(provider.hasLoadedOnce, isTrue);

      provider.dispose();
    },
  );
}
