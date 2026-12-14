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
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/providers/boarding_house_provider.dart';
import 'package:rosalada_project_board_ease/providers/maintenance_provider.dart';
import 'package:rosalada_project_board_ease/providers/payments_provider.dart';
import 'package:rosalada_project_board_ease/providers/reservations_provider.dart';
import 'package:rosalada_project_board_ease/providers/rooms_provider.dart';
import 'package:rosalada_project_board_ease/providers/tenants_provider.dart';
import 'package:rosalada_project_board_ease/screens/auth/auth_gate.dart';
import 'package:rosalada_project_board_ease/screens/owner/owner_house_form_screen.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';
import 'package:rosalada_project_board_ease/services/maintenance_service.dart';
import 'package:rosalada_project_board_ease/services/payment_service.dart';
import 'package:rosalada_project_board_ease/services/reservation_service.dart';
import 'package:rosalada_project_board_ease/services/room_service.dart';

class _FakeBoardingHouseService implements BoardingHouseService {
  _FakeBoardingHouseService({this.stream, this.onSave});

  final Stream<List<BoardingHouse>>? stream;
  final Future<BoardingHouse> Function(BoardingHouse house)? onSave;
  final List<BoardingHouse> saved = <BoardingHouse>[];
  int saveCalls = 0;

  @override
  Stream<List<BoardingHouse>> watchOwnerHouses(String ownerId) {
    return stream ?? const Stream<List<BoardingHouse>>.empty();
  }

  @override
  Future<BoardingHouse> saveHouse(BoardingHouse house) async {
    saveCalls++;
    final handler = onSave;
    if (handler != null) return handler(house);
    saved.add(house);
    return house;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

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
  Stream<List<Room>> watchHouseRooms(String houseId) =>
      Stream<List<Room>>.value(const <Room>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeReservationService implements ReservationService {
  @override
  Stream<List<Reservation>> watchHouseReservations(
    String houseId, {
    required String ownerId,
  }) => Stream<List<Reservation>>.value(const <Reservation>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakePaymentService implements PaymentService {
  @override
  Stream<List<Payment>> watchHousePayments(
    String houseId, {
    required String ownerId,
  }) => Stream<List<Payment>>.value(const <Payment>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeMaintenanceService implements MaintenanceService {
  @override
  Stream<List<MaintenanceRequest>> watchHouseRequests(
    String houseId, {
    required String ownerId,
  }) => Stream<List<MaintenanceRequest>>.value(const <MaintenanceRequest>[]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _Host extends StatelessWidget {
  const _Host({required this.house});

  final BoardingHouse house;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => OwnerHouseFormScreen(
                ownerId: house.ownerId,
                house: house,
                isOnboarding: true,
              ),
            ),
          ),
          child: const Text('Open setup'),
        ),
      ),
    );
  }
}

void main() {
  final incompleteHouse = BoardingHouse(
    id: 'house-1',
    ownerId: 'owner-1',
    name: 'Rosalada Boarding House',
    contactPhone: '09866856454',
    province: 'Davao Del Sur',
    city: 'City of Davao',
    barangay: 'Barangay 27-C (Pob.)',
    street: '123 Sample Street',
    createdAt: DateTime(2026, 11, 24),
    setupComplete: false,
    migration: const <String, dynamic>{
      'source': 'legacy_house_document',
      'needsReview': true,
      'reviewReasons': <String>['house_name_needs_owner_input'],
    },
    migrationVersion: 2,
    needsReview: true,
    reviewReasons: const <String>['house_name_needs_owner_input'],
  );

  // Mirrors the live Phase F.5 house: the name and street are blank because the
  // owner must supply them, while the migrated address and audit metadata are
  // already stored.
  final liveMigratedHouse = BoardingHouse(
    id: 'Vi451zc9CKLPWrYr9V4m',
    ownerId: 'owner-1',
    name: '',
    contactPhone: '09866856454',
    province: 'Davao Del Sur',
    city: 'City of Davao',
    barangay: 'Barangay 27-C (Pob.)',
    street: '',
    createdAt: DateTime(2026, 11, 24, 12, 46, 6),
    setupComplete: false,
    migration: const <String, dynamic>{
      'source': 'legacy_house_document',
      'needsReview': true,
      'reviewReasons': <String>[
        'house_name_needs_owner_input',
        'address_legacy_rooms_have_different_streets',
      ],
      'legacyRoomCount': 2,
      'copiedFromHouseId': 'owner-1',
    },
    migrationVersion: 2,
  );

  Widget harness(BoardingHouseProvider provider, {BoardingHouse? house}) {
    return ChangeNotifierProvider<BoardingHouseProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: AppTheme.light,
        home: _Host(house: house ?? incompleteHouse),
      ),
    );
  }

  final owner = AppUser(
    uid: 'owner-1',
    name: 'Test Owner',
    email: 'owner@example.com',
    role: UserRole.owner,
    createdAt: DateTime(2026),
    gender: 'female',
    birthday: DateTime(1990, 1, 1),
  );

  Widget gateHarness(BoardingHouseProvider boardingHouses) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemePreferences>(
          create: (_) => ThemePreferences(),
        ),
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth(owner)),
        ChangeNotifierProvider<RoomsProvider>(
          create: (_) => RoomsProvider(service: _FakeRoomService()),
        ),
        ChangeNotifierProvider<ReservationsProvider>(
          create: (_) =>
              ReservationsProvider(service: _FakeReservationService()),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) => PaymentsProvider(service: _FakePaymentService()),
        ),
        ChangeNotifierProvider<MaintenanceProvider>(
          create: (_) =>
              MaintenanceProvider(service: _FakeMaintenanceService()),
        ),
        ChangeNotifierProvider<TenantsProvider>(
          create: (_) => TenantsProvider(),
        ),
        ChangeNotifierProvider<BoardingHouseProvider>.value(
          value: boardingHouses,
        ),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
    );
  }

  testWidgets('the AuthGate moves from onboarding to the owner dashboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[
        incompleteHouse,
      ]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);
    provider.watchOwner('owner-1');

    await tester.pumpWidget(gateHarness(provider));
    await tester.pumpAndSettle();

    expect(find.text('Finish setup'), findsOneWidget);
    expect(find.text('Overview'), findsNothing);

    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(find.text('Finish setup'), findsNothing);
    expect(find.text('Overview'), findsOneWidget);
    expect(service.saved, hasLength(1));
    expect(service.saved.single.setupComplete, isTrue);
  });

  testWidgets(
    'a migrated house with a blank name and street can finish setup',
    (tester) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = _FakeBoardingHouseService();
      final provider = BoardingHouseProvider(service: service);
      addTearDown(provider.dispose);

      await tester.pumpWidget(harness(provider, house: liveMigratedHouse));
      await tester.tap(find.text('Open setup'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).first,
        'Rosalada Boarding House',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Street address'),
        '123 Sample Street',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Finish setup'));
      await tester.pumpAndSettle();

      expect(find.text('Open setup'), findsOneWidget);
      expect(find.text('Finish setup'), findsNothing);
      expect(service.saved, hasLength(1));
      final saved = service.saved.single;
      expect(saved.id, liveMigratedHouse.id);
      expect(saved.name, 'Rosalada Boarding House');
      expect(saved.street, '123 Sample Street');
      // Editing the street must not clear the restored PSGC address even when
      // the lookup is unavailable in the test environment.
      expect(saved.province, 'Davao Del Sur');
      expect(saved.city, 'City of Davao');
      expect(saved.barangay, 'Barangay 27-C (Pob.)');
      expect(saved.setupComplete, isTrue);
      expect(saved.isVisibleToTenants, isTrue);
      expect(saved.migration, liveMigratedHouse.migration);
      expect(saved.migrationVersion, 2);
      expect(provider.needsSetup, isFalse);
    },
  );

  testWidgets('a completed house skips onboarding after a restart', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final complete = liveMigratedHouse.copyWith(
      name: 'Rosalada Boarding House',
      street: '123 Sample Street',
      setupComplete: true,
    );
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[complete]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);
    provider.watchOwner('owner-1');

    await tester.pumpWidget(gateHarness(provider));
    await tester.pumpAndSettle();

    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Finish setup'), findsNothing);
    expect(find.text('Open setup'), findsNothing);
  });

  testWidgets('finishing onboarding saves in place and leaves the form', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeBoardingHouseService();
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    await tester.pumpWidget(harness(provider));
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();

    expect(find.text('Finish setup'), findsOneWidget);

    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(find.text('Open setup'), findsOneWidget);
    expect(find.text('Finish setup'), findsNothing);
    expect(service.saved, hasLength(1));
    final saved = service.saved.single;
    expect(saved.id, incompleteHouse.id);
    expect(saved.setupComplete, isTrue);
    expect(saved.name, incompleteHouse.name);
    expect(saved.migration, incompleteHouse.migration);
    expect(saved.migrationVersion, 2);
    expect(provider.house?.id, incompleteHouse.id);
    expect(provider.needsSetup, isFalse);
  });

  testWidgets('a failed save stays on the form and shows the error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _FakeBoardingHouseService(
      onSave: (_) async {
        throw const BoardingHouseFailure(
          'Firestore denied the save. Check the rules and retry.',
        );
      },
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    await tester.pumpWidget(harness(provider));
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish setup'));
    await tester.pumpAndSettle();

    expect(find.text('Finish setup'), findsOneWidget);
    expect(find.text('Open setup'), findsNothing);
    expect(
      find.text('Firestore denied the save. Check the rules and retry.'),
      findsOneWidget,
    );
  });

  testWidgets('the finish button cannot submit twice while saving', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final completer = Completer<BoardingHouse>();
    final service = _FakeBoardingHouseService(onSave: (_) => completer.future);
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    await tester.pumpWidget(harness(provider));
    await tester.tap(find.text('Open setup'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Finish setup'));
    await tester.tap(find.text('Finish setup'));
    await tester.pump();
    expect(service.saveCalls, 1);
    expect(find.text('Saving...'), findsOneWidget);

    await tester.tap(find.text('Saving...'));
    await tester.pump();
    expect(service.saveCalls, 1);

    completer.complete(incompleteHouse.copyWith(setupComplete: true));
    await tester.pumpAndSettle();
    expect(find.text('Open setup'), findsOneWidget);
  });
}
