import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/boarding_house.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../services/boarding_house_service.dart';
import '../../services/room_service.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import 'owner_house_form_screen.dart';
import 'rooms_screen.dart';

/// Lists every boarding house owned by the signed-in owner.
class OwnerHousesScreen extends StatefulWidget {
  const OwnerHousesScreen({super.key});

  @override
  State<OwnerHousesScreen> createState() => _OwnerHousesScreenState();
}

class _OwnerHousesScreenState extends State<OwnerHousesScreen> {
  StreamSubscription<Map<String, int>>? _countsSubscription;
  Map<String, int> _roomCounts = const <String, int>{};

  @override
  void initState() {
    super.initState();
    final ownerId = context.read<AuthProvider>().user?.uid;
    if (ownerId != null && ownerId.isNotEmpty) {
      _countsSubscription = RoomService()
          .watchOwnerRoomCounts(ownerId)
          .listen(
            (counts) {
              if (mounted) setState(() => _roomCounts = counts);
            },
            onError: (_) {
              // Counts are informational; the house list still works.
            },
          );
    }
  }

  @override
  void dispose() {
    _countsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _openForm({BoardingHouse? house}) async {
    final ownerId = context.read<AuthProvider>().user?.uid;
    if (ownerId == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OwnerHouseFormScreen(ownerId: ownerId, house: house),
      ),
    );
  }

  void _openRooms(BoardingHouse house) {
    context.read<BoardingHouseProvider>().selectHouse(house.id);
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const RoomsScreen()));
  }

  Future<void> _setActive(BoardingHouse house, bool active) async {
    try {
      await context.read<BoardingHouseProvider>().setActive(
        house,
        active: active,
      );
      if (!mounted) return;
      AppHelpers.showSnackBar(
        context,
        active
            ? 'House is now visible to tenants.'
            : 'House is now hidden from tenants.',
      );
    } on BoardingHouseFailure catch (error) {
      if (!mounted) return;
      AppHelpers.showSnackBar(context, error.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      AppHelpers.showSnackBar(
        context,
        'Could not update the house. Check your connection and retry.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BoardingHouseProvider>();
    final houses = provider.houses;

    return Scaffold(
      appBar: AppBar(title: const Text('Boarding houses')),
      body: RefreshIndicator(
        onRefresh: () async {
          provider.retry();
          await Future<void>.delayed(const Duration(milliseconds: 600));
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
          children: <Widget>[
            if (provider.errorMessage != null)
              ErrorView(
                message: provider.errorMessage!,
                onRetry: provider.retry,
              ),
            if (provider.isLoading && houses.isEmpty)
              const LoadingView(message: 'Loading your boarding houses...')
            else if (houses.isEmpty)
              EmptyState(
                icon: Icons.apartment_outlined,
                title: 'No boarding houses yet',
                message:
                    'Add your first house, then create rooms for tenants to '
                    'browse.',
                action: FilledButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add boarding house'),
                ),
              )
            else
              for (final house in houses) ...<Widget>[
                _HouseCard(
                  house: house,
                  roomCount: _roomCounts[house.id] ?? 0,
                  selected: provider.selectedHouseId == house.id,
                  onTap: () => _openForm(house: house),
                  onManageRooms: () => _openRooms(house),
                  onSetActive: (active) => _setActive(house, active),
                ),
                const SizedBox(height: 12),
              ],
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_home_work_rounded),
        label: const Text('Add house'),
      ),
    );
  }
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({
    required this.house,
    required this.roomCount,
    required this.selected,
    required this.onTap,
    required this.onManageRooms,
    required this.onSetActive,
  });

  final BoardingHouse house;
  final int roomCount;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onManageRooms;
  final ValueChanged<bool> onSetActive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: selected
            ? BorderSide(color: scheme.primary, width: 1.4)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 86,
                  height: 86,
                  child: house.photoUrl == null
                      ? _photoPlaceholder(scheme)
                      : CachedNetworkImage(
                          imageUrl: house.photoUrl!,
                          fit: BoxFit.cover,
                          placeholder: (_, _) => _photoPlaceholder(scheme),
                          errorWidget: (_, _, _) => _photoPlaceholder(scheme),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            house.name.isEmpty ? 'Unnamed house' : house.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'House actions',
                          iconSize: 20,
                          onSelected: (value) {
                            if (value == 'edit') onTap();
                            if (value == 'rooms') onManageRooms();
                            if (value == 'active') {
                              onSetActive(!house.isActive);
                            }
                          },
                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                            const PopupMenuItem<String>(
                              value: 'edit',
                              child: Text('Edit details'),
                            ),
                            const PopupMenuItem<String>(
                              value: 'rooms',
                              child: Text('Manage rooms'),
                            ),
                            PopupMenuItem<String>(
                              value: 'active',
                              child: Text(
                                house.isActive ? 'Deactivate' : 'Activate',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      house.city.isEmpty ? 'City not set' : house.city,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(house.isActive ? 'Active' : 'Inactive'),
                          backgroundColor: house.isActive
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHighest,
                        ),
                        Text(
                          '$roomCount ${roomCount == 1 ? 'room' : 'rooms'}',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      house.setupComplete
                          ? 'Tap to edit details'
                          : 'Setup incomplete — tap to finish',
                      style: textTheme.bodySmall?.copyWith(
                        color: house.setupComplete
                            ? scheme.onSurfaceVariant
                            : scheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoPlaceholder(ColorScheme scheme) {
    return Container(
      color: scheme.surfaceContainerHighest,
      child: Icon(
        Icons.apartment_rounded,
        size: 30,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}
