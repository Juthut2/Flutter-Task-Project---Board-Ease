import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/providers/boarding_house_provider.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';

class _FakeBoardingHouseService implements BoardingHouseService {
  _FakeBoardingHouseService({this.stream, this.onSave});

  final Stream<List<BoardingHouse>>? stream;
  final Future<BoardingHouse> Function(BoardingHouse house)? onSave;
  BoardingHouse? saved;

  @override
  Stream<List<BoardingHouse>> watchOwnerHouses(String ownerId) {
    return stream ?? Stream<List<BoardingHouse>>.value(<BoardingHouse>[]);
  }

  @override
  Future<BoardingHouse> saveHouse(BoardingHouse house) async {
    saved = house;
    final handler = onSave;
    if (handler != null) return handler(house);
    return house;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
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
    createdAt: DateTime(2026, 12, 1),
    setupComplete: true,
  );

  final owner = AppUser(
    uid: 'owner-1',
    name: 'Test Owner',
    email: 'owner@example.com',
    role: UserRole.owner,
    createdAt: DateTime(2026),
  );

  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Test Tenant',
    email: 'tenant@example.com',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
  );

  test('loads the owner house and marks setup complete', () async {
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[house]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchOwner('owner-1');

    expect(provider.isLoading, isTrue);
    expect(provider.isTracking('owner-1'), isTrue);
    expect(provider.isTracking('someone-else'), isFalse);

    await pumpEventQueue();

    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNull);
    expect(provider.house?.name, 'Rosalada Boarding House');
    expect(provider.selectedHouseId, 'house-1');
    expect(provider.needsSetup, isFalse);
  });

  test('a missing house still needs onboarding', () async {
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchOwner('owner-1');
    await pumpEventQueue();

    expect(provider.house, isNull);
    expect(provider.errorMessage, isNull);
    expect(provider.needsSetup, isTrue);
  });

  test('a migrated house needs onboarding until it is confirmed', () async {
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[
        house.copyWith(setupComplete: false),
      ]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchOwner('owner-1');
    await pumpEventQueue();

    expect(provider.house, isNotNull);
    expect(provider.needsSetup, isTrue);
  });

  test(
    'incomplete onboarding prefers the auto-ID house over the legacy doc',
    () async {
      final legacy = house.copyWith(
        id: 'owner-1',
        name: '',
        setupComplete: false,
        migratedToHouseId: 'house-1',
      );
      final active = house.copyWith(
        id: 'house-1',
        name: '',
        setupComplete: false,
      );
      final service = _FakeBoardingHouseService(
        stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[
          legacy,
          active,
        ]),
      );
      final provider = BoardingHouseProvider(service: service);
      addTearDown(provider.dispose);

      provider.watchOwner('owner-1');
      await pumpEventQueue();

      expect(provider.house?.id, 'house-1');
      expect(provider.selectedHouseId, 'house-1');
      expect(provider.needsSetup, isTrue);
    },
  );

  test('syncWithUser follows owners and clears state for tenants', () async {
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[house]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    provider.syncWithUser(owner);
    expect(provider.isTracking('owner-1'), isTrue);
    await pumpEventQueue();
    expect(provider.house, isNotNull);

    provider.syncWithUser(tenant);
    expect(provider.house, isNull);
    expect(provider.ownerId, isNull);
    expect(provider.isTracking('owner-1'), isFalse);
    expect(provider.needsSetup, isTrue);
  });

  test('tracks several houses and ignores foreign selections', () async {
    final second = house.copyWith(id: 'house-2', name: 'Second House');
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[house, second]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchOwner('owner-1');
    await pumpEventQueue();

    expect(provider.houses, hasLength(2));
    expect(provider.house?.id, 'house-1');

    provider.selectHouse('house-2');
    expect(provider.selectedHouseId, 'house-2');
    expect(provider.house?.name, 'Second House');

    provider.selectHouse('house-not-owned');
    expect(provider.selectedHouseId, 'house-2');
  });

  test('saveHouse delegates to the service', () async {
    final service = _FakeBoardingHouseService(
      stream: Stream<List<BoardingHouse>>.value(<BoardingHouse>[house]),
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    await provider.saveHouse(house);

    expect(service.saved?.ownerId, 'owner-1');
    expect(service.saved?.isValid, isTrue);
  });

  test('saveHouse surfaces a safe failure', () async {
    final service = _FakeBoardingHouseService(
      onSave: (_) async {
        throw const BoardingHouseFailure('Could not save the house.');
      },
    );
    final provider = BoardingHouseProvider(service: service);
    addTearDown(provider.dispose);

    await expectLater(
      provider.saveHouse(house),
      throwsA(isA<BoardingHouseFailure>()),
    );
  });
}
