import 'package:flutter_test/flutter_test.dart';
import 'package:rosalada_project_board_ease/models/boarding_house.dart';
import 'package:rosalada_project_board_ease/models/room.dart';
import 'package:rosalada_project_board_ease/providers/tenant_houses_provider.dart';
import 'package:rosalada_project_board_ease/services/boarding_house_service.dart';

class _FakeHouseService implements BoardingHouseService {
  _FakeHouseService(this.responses);

  final List<Stream<List<BoardingHouse>>> responses;
  int calls = 0;

  @override
  Stream<List<BoardingHouse>> watchHouses() {
    final index = calls < responses.length ? calls : responses.length - 1;
    calls++;
    return responses[index];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

BoardingHouse house(String id, String name) {
  return BoardingHouse(
    id: id,
    ownerId: id,
    name: name,
    contactPhone: '09171234567',
    province: 'Laguna',
    city: 'Santa Rosa',
    barangay: 'Balibago',
    street: '12 Mabini Street',
    createdAt: DateTime(2026, 12, 1),
    setupComplete: true,
  );
}

Room room({required String houseId}) {
  return Room(
    id: 'room-1',
    ownerId: houseId,
    houseId: houseId,
    name: 'Sunny Studio',
    description: 'A bright studio.',
    monthlyRate: 4500,
    deposit: 4500,
    capacity: 1,
    status: RoomStatus.available,
    createdAt: DateTime(2026, 12, 1),
  );
}

void main() {
  test('loads every house and looks one up by id and room', () async {
    final service = _FakeHouseService(<Stream<List<BoardingHouse>>>[
      Stream<List<BoardingHouse>>.value(<BoardingHouse>[
        house('owner-1', 'Rosalada Boarding House'),
        house('owner-2', 'Sunrise Rooms'),
      ]),
    ]);
    final provider = TenantHousesProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchAll();
    expect(provider.isLoading, isTrue);
    await pumpEventQueue();

    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNull);
    expect(provider.houses, hasLength(2));
    expect(provider.houseById('owner-1')?.name, 'Rosalada Boarding House');
    expect(provider.houseById('missing'), isNull);
    expect(
      provider.houseForRoom(room(houseId: 'owner-2'))?.name,
      'Sunrise Rooms',
    );
    final legacyRoom = Room(
      id: 'room-2',
      ownerId: 'owner-1',
      name: 'Legacy Room',
      description: 'No houseId.',
      monthlyRate: 2000,
      deposit: 2000,
      capacity: 1,
      status: RoomStatus.available,
      createdAt: DateTime(2026, 12, 1),
    );
    expect(provider.houseForRoom(legacyRoom)?.id, 'owner-1');
  });

  test('stop clears the directory and retry reconnects', () async {
    final service = _FakeHouseService(<Stream<List<BoardingHouse>>>[
      Stream<List<BoardingHouse>>.error(Exception('offline')),
      Stream<List<BoardingHouse>>.value(<BoardingHouse>[
        house('owner-1', 'Rosalada Boarding House'),
      ]),
    ]);
    final provider = TenantHousesProvider(service: service);
    addTearDown(provider.dispose);

    provider.watchAll();
    await pumpEventQueue();

    expect(provider.isLoading, isFalse);
    expect(provider.errorMessage, isNotNull);
    expect(provider.houses, isEmpty);

    provider.retry();
    await pumpEventQueue();

    expect(provider.errorMessage, isNull);
    expect(provider.houses, hasLength(1));
    expect(provider.houseById('owner-1'), isNotNull);

    provider.stop();
    expect(provider.houses, isEmpty);
    expect(provider.isLoading, isTrue);
  });
}
