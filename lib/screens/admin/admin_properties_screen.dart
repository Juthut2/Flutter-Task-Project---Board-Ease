import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/boarding_house.dart';
import '../../models/room.dart';
import '../../providers/admin_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';

enum _PropertyView { houses, rooms }

/// Boarding houses and rooms across every owner.
class AdminPropertiesScreen extends StatefulWidget {
  const AdminPropertiesScreen({super.key});

  @override
  State<AdminPropertiesScreen> createState() => _AdminPropertiesScreenState();
}

class _AdminPropertiesScreenState extends State<AdminPropertiesScreen> {
  _PropertyView _view = _PropertyView.houses;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading && !admin.hasLoadedOnce) {
      return const Center(child: LoadingView(message: 'Loading properties...'));
    }

    final houses = [...admin.houses]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final rooms = [...admin.rooms]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return RefreshIndicator(
      onRefresh: () async {
        admin.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          SectionHeader(
            title: 'Properties',
            subtitle:
                '${admin.activeHouses.length} active houses · '
                '${admin.rooms.length} rooms · '
                '${admin.occupiedRooms} occupied',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: <Widget>[
              ChoiceChip(
                label: Text('Houses (${houses.length})'),
                selected: _view == _PropertyView.houses,
                onSelected: (_) => setState(() => _view = _PropertyView.houses),
              ),
              ChoiceChip(
                label: Text('Rooms (${rooms.length})'),
                selected: _view == _PropertyView.rooms,
                onSelected: (_) => setState(() => _view = _PropertyView.rooms),
              ),
            ],
          ),
          if (admin.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorView(message: admin.errorMessage!, onRetry: admin.retry),
          ],
          const SizedBox(height: 16),
          if (_view == _PropertyView.houses)
            if (houses.isEmpty)
              const EmptyState(
                icon: Icons.apartment_outlined,
                title: 'No boarding houses',
                message: 'Houses appear after an owner completes setup.',
              )
            else
              for (final house in houses) ...<Widget>[
                _HouseCard(
                  house: house,
                  ownerName: admin.userById(house.ownerId)?.name ?? '',
                  roomCount: rooms
                      .where((room) => room.effectiveHouseId == house.id)
                      .length,
                  occupied: rooms
                      .where(
                        (room) =>
                            room.effectiveHouseId == house.id &&
                            room.status == RoomStatus.occupied,
                      )
                      .length,
                ),
                const SizedBox(height: 8),
              ]
          else if (rooms.isEmpty)
            const EmptyState(
              icon: Icons.meeting_room_outlined,
              title: 'No rooms',
              message: 'Rooms appear after an owner adds them to a house.',
            )
          else
            for (final room in rooms) ...<Widget>[
              _RoomCard(
                room: room,
                houseName:
                    admin.houseById(room.effectiveHouseId)?.name ??
                    'Boarding house',
                ownerName: admin.userById(room.ownerId)?.name ?? '',
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({
    required this.house,
    required this.ownerName,
    required this.roomCount,
    required this.occupied,
  });

  final BoardingHouse house;
  final String ownerName;
  final int roomCount;
  final int occupied;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final address = house.fullAddress;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              house.name.isEmpty ? 'Unnamed house' : house.name,
              softWrap: true,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: house.archived
                  ? const StatusChip(
                      label: 'Archived',
                      color: Color(0xFF6B7280),
                      icon: Icons.archive_outlined,
                    )
                  : !house.setupComplete
                  ? const StatusChip(
                      label: 'Setup incomplete',
                      color: Color(0xFFB26A00),
                      icon: Icons.pending_outlined,
                    )
                  : StatusChip(
                      label: house.isActive ? 'Active' : 'Inactive',
                      color: house.isActive
                          ? const Color(0xFF137A5B)
                          : const Color(0xFF6B7280),
                      icon: house.isActive
                          ? Icons.check_circle_outline_rounded
                          : Icons.pause_circle_outline_rounded,
                    ),
            ),
            if (address.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                address,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Text(
              '${ownerName.isEmpty ? 'Owner' : ownerName} · '
              '$roomCount ${roomCount == 1 ? 'room' : 'rooms'} · '
              '$occupied occupied',
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoomCard extends StatelessWidget {
  const _RoomCard({
    required this.room,
    required this.houseName,
    required this.ownerName,
  });

  final Room room;
  final String houseName;
  final String ownerName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final tenant = room.tenantName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              room.name.isEmpty ? 'Unnamed room' : room.name,
              softWrap: true,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusChip.room(room.status),
            ),
            const SizedBox(height: 4),
            Text(
              '$houseName · ${AppHelpers.formatCurrency(room.monthlyRate)}/mo',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tenant.isEmpty
                  ? '${ownerName.isEmpty ? 'Owner' : ownerName} · Vacant'
                  : '${ownerName.isEmpty ? 'Owner' : ownerName} · '
                        'Tenant: $tenant',
              style: textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
