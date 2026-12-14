import 'dart:async';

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

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._user);

  final AppUser _user;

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
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  _FakeReservationService({this.reservations = const []});

  final List<Reservation> reservations;

  @override
  Stream<List<Reservation>> watchHouseReservations(
    String houseId, {
    required String ownerId,
  }) {
    return Stream<List<Reservation>>.value(reservations);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeMaintenanceService implements MaintenanceService {
  _FakeMaintenanceService({this.requests = const [], this.fail = false});

  final List<MaintenanceRequest> requests;
  final bool fail;

  @override
  Stream<List<MaintenanceRequest>> watchHouseRequests(
    String houseId, {
    required String ownerId,
  }) {
    if (fail) {
      return Stream<List<MaintenanceRequest>>.error(Exception('denied'));
    }
    return Stream<List<MaintenanceRequest>>.value(requests);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakePaymentService implements PaymentService {
  _FakePaymentService({
    List<Payment> payments = const [],
    this.live = false,
    this.decisionGate,
    this.failDecision = false,
  }) : payments = List<Payment>.of(payments);

  final List<Payment> payments;
  final bool live;
  final Completer<void>? decisionGate;
  final bool failDecision;
  final StreamController<List<Payment>> _updates =
      StreamController<List<Payment>>.broadcast(sync: true);

  int decisionCount = 0;
  bool? lastApproval;
  String? lastRejectionReason;

  @override
  Stream<List<Payment>> watchHousePayments(
    String houseId, {
    required String ownerId,
  }) => live
      ? Stream<List<Payment>>.multi((controller) {
          controller.add(List<Payment>.of(payments));
          final subscription = _updates.stream.listen(
            controller.add,
            onError: controller.addError,
          );
          controller.onCancel = subscription.cancel;
        })
      : Stream<List<Payment>>.value(List<Payment>.of(payments));

  @override
  Future<void> decide({
    required String paymentId,
    required bool approve,
    String? rejectionReason,
  }) async {
    decisionCount++;
    lastApproval = approve;
    lastRejectionReason = rejectionReason;
    await decisionGate?.future;
    if (failDecision) throw const PaymentFailure('test failure');

    final index = payments.indexWhere((item) => item.id == paymentId);
    if (index < 0) throw const PaymentFailure('payment missing');
    payments[index] = payments[index].copyWith(
      status: approve ? PaymentStatus.verified : PaymentStatus.rejected,
      verifiedAt: approve ? DateTime.now() : null,
      verifiedBy: approve ? 'owner-1' : null,
      reviewedAt: approve ? null : DateTime.now(),
      rejectionReason: rejectionReason,
    );
    if (live) _updates.add(List<Payment>.of(payments));
  }

  Future<void> close() => _updates.close();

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
    name: 'Sunny Studio',
    monthlyRate: 12500,
    deposit: 12500,
    capacity: 1,
    status: RoomStatus.occupied,
    ownerId: 'owner-1',
    houseId: 'house-1',
    tenantId: 'tenant-1',
    tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
    createdAt: DateTime(2026),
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
    createdAt: DateTime(2026),
    setupComplete: true,
  );

  Reservation reservation(String id, ReservationStatus status) {
    return Reservation(
      id: id,
      roomId: room.id,
      houseId: house.id,
      ownerId: owner.uid,
      tenantId: 'tenant-1',
      tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
      status: status,
      moveInDate: DateTime(2026, 1, 1),
      createdAt: DateTime(2026, 1, 1),
    );
  }

  MaintenanceRequest maintenance(String id, MaintenanceStatus status) {
    return MaintenanceRequest(
      id: id,
      roomId: room.id,
      houseId: house.id,
      ownerId: owner.uid,
      tenantId: 'tenant-1',
      tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
      title: 'Leaky faucet',
      description: 'Dripping',
      status: status,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  Payment payment(String id, PaymentStatus status) {
    return Payment(
      id: id,
      roomId: room.id,
      houseId: house.id,
      ownerId: owner.uid,
      tenantId: 'tenant-1',
      tenantSnapshot: const TenantSnapshot(name: 'Test Tenant'),
      amount: 1000,
      month: '2026-01',
      paymentType: PaymentType.monthly,
      method: PaymentMethod.cash,
      status: status,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  Payment onlinePayment(String id) =>
      payment(id, PaymentStatus.pending).copyWith(
        method: PaymentMethod.gcash,
        proofUrl: 'https://res.cloudinary.com/demo/proof.jpg',
      );

  Widget shellHarness({
    ReservationService? reservationService,
    MaintenanceService? maintenanceService,
    PaymentService? paymentService,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemePreferences>(
          create: (_) => ThemePreferences(),
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(owner)),
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) => RoomsProvider(service: _FakeRoomService(<Room>[room])),
        ),
        ChangeNotifierProvider<ReservationsProvider>(
          create: (_) => ReservationsProvider(
            service: reservationService ?? _FakeReservationService(),
          ),
        ),
        ChangeNotifierProvider<MaintenanceProvider>(
          create: (_) => MaintenanceProvider(
            service: maintenanceService ?? _FakeMaintenanceService(),
          ),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) => PaymentsProvider(
            service: paymentService ?? _FakePaymentService(),
          ),
        ),
        ChangeNotifierProxyProvider<RoomsProvider, TenantsProvider>(
          create: (_) => TenantsProvider(),
          update: (_, rooms, tenants) {
            final directory = tenants ?? TenantsProvider();
            directory.syncFromRooms(rooms.rooms);
            return directory;
          },
        ),
        ChangeNotifierProvider<BoardingHouseProvider>(
          create: (_) =>
              BoardingHouseProvider(service: _FakeBoardingHouseService(house))
                ..watchOwner(owner.uid),
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const OwnerShell()),
    );
  }

  testWidgets('each Manage tab shows its own pending count', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      shellHarness(
        reservationService: _FakeReservationService(
          reservations: <Reservation>[
            reservation('r1', ReservationStatus.pending),
            reservation('r2', ReservationStatus.pending),
            reservation('r3', ReservationStatus.approved),
            reservation('r4', ReservationStatus.declined),
            reservation('r5', ReservationStatus.cancelled),
          ],
        ),
        maintenanceService: _FakeMaintenanceService(
          requests: <MaintenanceRequest>[
            maintenance('m1', MaintenanceStatus.pending),
            maintenance('m2', MaintenanceStatus.inProgress),
            maintenance('m3', MaintenanceStatus.resolved),
          ],
        ),
        paymentService: _FakePaymentService(
          payments: <Payment>[
            payment('p1', PaymentStatus.pending),
            payment('p2', PaymentStatus.pending),
            payment('p3', PaymentStatus.pending),
            payment('p4', PaymentStatus.verified),
            payment('p5', PaymentStatus.rejected),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();

    final reservationBadge = find.byKey(const Key('manage-badge-reservations'));
    final maintenanceBadge = find.byKey(const Key('manage-badge-maintenance'));
    final paymentBadge = find.byKey(const Key('manage-badge-payments'));
    expect(reservationBadge, findsOneWidget);
    expect(maintenanceBadge, findsOneWidget);
    expect(paymentBadge, findsOneWidget);
    expect(
      find.descendant(of: reservationBadge, matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: maintenanceBadge, matching: find.text('1')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: paymentBadge, matching: find.text('3')),
      findsOneWidget,
    );
  });

  testWidgets('the Manage navigation badge equals the sum of the tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      shellHarness(
        reservationService: _FakeReservationService(
          reservations: <Reservation>[
            reservation('r1', ReservationStatus.pending),
          ],
        ),
        maintenanceService: _FakeMaintenanceService(
          requests: <MaintenanceRequest>[
            maintenance('m1', MaintenanceStatus.pending),
            maintenance('m2', MaintenanceStatus.pending),
          ],
        ),
        paymentService: _FakePaymentService(
          payments: <Payment>[
            payment('p1', PaymentStatus.pending),
            payment('p2', PaymentStatus.pending),
            payment('p3', PaymentStatus.pending),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final totalBadge = find.byKey(const Key('manage-badge-total'));
    expect(totalBadge, findsOneWidget);
    expect(
      find.descendant(of: totalBadge, matching: find.text('6')),
      findsOneWidget,
    );
  });

  testWidgets('a failed stream never shows a misleading zero badge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      shellHarness(maintenanceService: _FakeMaintenanceService(fail: true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('Request counts may be incomplete'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('manage-badge-maintenance')),
        matching: find.text('!'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('badges are absent when a queue is empty', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(shellHarness());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('manage-badge-reservations')), findsNothing);
    expect(find.byKey(const Key('manage-badge-maintenance')), findsNothing);
    expect(find.byKey(const Key('manage-badge-payments')), findsNothing);
  });

  Future<void> openPaymentQueue(
    WidgetTester tester,
    _FakePaymentService service,
  ) async {
    await tester.pumpWidget(shellHarness(paymentService: service));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payments').last);
    await tester.pumpAndSettle();
  }

  Future<void> startRejection(WidgetTester tester) async {
    await tester.tap(find.text('Reject').last);
    await tester.pumpAndSettle();
    expect(find.text('Reason for rejection'), findsOneWidget);
    expect(find.text('Reject payment?'), findsNothing);
  }

  testWidgets('Manage payment rejection saves reason and refreshes the queue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakePaymentService(
      live: true,
      payments: <Payment>[onlinePayment('reject-1')],
    );
    addTearDown(service.close);
    await openPaymentQueue(tester, service);
    await startRejection(tester);

    const reason = 'The uploaded receipt is unreadable.';
    await tester.enterText(find.byType(TextField), reason);
    await tester.tap(find.widgetWithText(FilledButton, 'Reject payment'));
    await tester.pumpAndSettle();

    expect(find.text('Reject payment?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pumpAndSettle();

    expect(service.decisionCount, 1);
    expect(service.lastApproval, isFalse);
    expect(service.lastRejectionReason, reason);
    expect(service.payments.single.status, PaymentStatus.rejected);
    expect(find.text('No payments to review'), findsOneWidget);

    await tester.tap(find.textContaining('Rejected').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Rejected: $reason'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('canceling either rejection dialog does not submit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakePaymentService(
      payments: <Payment>[onlinePayment('reject-1')],
    );
    addTearDown(service.close);
    await openPaymentQueue(tester, service);

    await startRejection(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(service.decisionCount, 0);
    expect(find.text('Reject payment?'), findsNothing);

    await startRejection(tester);
    await tester.enterText(find.byType(TextField), 'Wrong receipt.');
    await tester.tap(find.widgetWithText(FilledButton, 'Reject payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(service.decisionCount, 0);
    expect(service.payments.single.status, PaymentStatus.pending);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a failed rejection returns to the pending state without success',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = _FakePaymentService(
        failDecision: true,
        payments: <Payment>[onlinePayment('reject-1')],
      );
      addTearDown(service.close);
      await openPaymentQueue(tester, service);
      await startRejection(tester);
      await tester.enterText(find.byType(TextField), 'Wrong receipt.');
      await tester.tap(find.widgetWithText(FilledButton, 'Reject payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
      await tester.pumpAndSettle();

      expect(service.decisionCount, 1);
      expect(service.payments.single.status, PaymentStatus.pending);
      expect(find.textContaining('test failure'), findsOneWidget);
      expect(find.text('Payment rejected.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('leaving Manage while rejection is in flight is lifecycle-safe', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final gate = Completer<void>();
    final service = _FakePaymentService(
      decisionGate: gate,
      payments: <Payment>[onlinePayment('reject-1')],
    );
    addTearDown(service.close);
    await openPaymentQueue(tester, service);
    await startRejection(tester);
    await tester.enterText(find.byType(TextField), 'Wrong receipt.');
    await tester.tap(find.widgetWithText(FilledButton, 'Reject payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reject'));
    await tester.pump();

    expect(service.decisionCount, 1);
    final rejectButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Reject'),
    );
    expect(rejectButton.onPressed, isNull);
    expect(service.decisionCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
