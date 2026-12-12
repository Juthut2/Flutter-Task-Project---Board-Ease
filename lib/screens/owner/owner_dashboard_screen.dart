import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../core/owner_stats.dart';
import '../../models/boarding_house.dart';
import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/maintenance_provider.dart';
import '../../providers/payments_provider.dart';
import '../../providers/reservations_provider.dart';
import '../../providers/rooms_provider.dart';
import '../../widgets/complete_profile_banner.dart';
import '../../widgets/dashboard_attention_card.dart';
import '../../widgets/dashboard_greeting_card.dart';
import '../../widgets/dashboard_stats_grid.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/owner_quick_actions.dart';
import '../../widgets/room_card.dart';
import '../../widgets/section_header.dart';
import '../shared/profile_screen.dart';
import 'owner_finance_screen.dart';
import 'owner_houses_screen.dart';
import 'room_detail_screen.dart';
import 'room_form_screen.dart';

class OwnerDashboardScreen extends StatelessWidget {
  const OwnerDashboardScreen({
    super.key,
    required this.onOpenRooms,
    required this.onOpenAvailableRooms,
    required this.onOpenTenants,
    required this.onOpenOverdue,
    required this.onOpenPendingRequests,
    required this.onOpenAccount,
    required this.onVerifyPayments,
    required this.onMaintenance,
  });

  final VoidCallback onOpenRooms;
  final VoidCallback onOpenAvailableRooms;
  final VoidCallback onOpenTenants;
  final VoidCallback onOpenOverdue;
  final VoidCallback onOpenPendingRequests;
  final VoidCallback onOpenAccount;
  final VoidCallback onVerifyPayments;
  final VoidCallback onMaintenance;

  void _refresh(BuildContext context) {
    context.read<RoomsProvider>().retry();
    context.read<ReservationsProvider>().retry();
    context.read<PaymentsProvider>().retry();
    context.read<MaintenanceProvider>().retry();
  }

  Future<void> _refreshAsync(BuildContext context) async {
    _refresh(context);
    await Future<void>.delayed(const Duration(milliseconds: 700));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    if (user == null) return const SizedBox.shrink();

    final roomsProvider = context.watch<RoomsProvider>();
    final reservationsProvider = context.watch<ReservationsProvider>();
    final paymentsProvider = context.watch<PaymentsProvider>();
    final maintenanceProvider = context.watch<MaintenanceProvider>();
    final housesProvider = context.watch<BoardingHouseProvider>();
    final selectedHouseId = housesProvider.selectedHouseId;
    final rules = housesProvider.house?.rules ?? const HouseRules();
    final roomIds = roomsProvider.rooms.map((room) => room.id).toSet();
    final stats = OwnerStats.compute(
      rooms: roomsProvider.rooms,
      reservations: reservationsProvider.reservations,
      payments: paymentsProvider.payments,
      rules: rules,
    );
    final error =
        roomsProvider.errorMessage ??
        reservationsProvider.errorMessage ??
        paymentsProvider.errorMessage ??
        maintenanceProvider.errorMessage;
    final isLoading = roomsProvider.isLoading && roomsProvider.rooms.isEmpty;

    return RefreshIndicator(
      onRefresh: () => _refreshAsync(context),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          if (!user.hasCompleteProfile) ...<Widget>[
            CompleteProfileBanner(
              onComplete: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProfileScreen(startInEditMode: true),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          DashboardGreetingCard(
            name: user.name,
            roomCount: stats.totalRooms,
            onTap: onOpenAccount,
          ),
          const SizedBox(height: 14),
          _HouseSelector(
            housesProvider: housesProvider,
            onManageHouses: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const OwnerHousesScreen(),
              ),
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            ErrorView(message: error, onRetry: () => _refresh(context)),
          ],
          const SizedBox(height: 20),
          SectionHeader(
            title: 'Overview',
            subtitle: 'Live totals for the selected boarding house',
            action: TextButton.icon(
              onPressed: () => _refresh(context),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Refresh'),
            ),
          ),
          const SizedBox(height: 12),
          if (isLoading)
            const LoadingView(message: 'Loading your dashboard...')
          else
            DashboardStatsGrid(
              stats: stats,
              onOpenRooms: onOpenRooms,
              onOpenAvailable: onOpenAvailableRooms,
              onOpenOccupied: onOpenTenants,
              onOpenPending: onOpenPendingRequests,
              onOpenFinance: () => _openFinance(context),
              onOpenOverdue: onOpenOverdue,
            ),
          const SizedBox(height: 22),
          SectionHeader(title: 'Quick actions'),
          const SizedBox(height: 10),
          OwnerQuickActions(
            pendingReservations: stats.pendingReservations,
            pendingPayments: paymentsProvider.pendingCountFor(roomIds),
            pendingMaintenance: maintenanceProvider.pendingCountFor(roomIds),
            onAddRoom: () => _addRoom(context, user.uid, selectedHouseId),
            onReviewReservations: onOpenPendingRequests,
            onVerifyPayments: onVerifyPayments,
            onMaintenance: onMaintenance,
          ),
          const SizedBox(height: 22),
          DashboardAttentionCard(
            pending: stats.pendingReservations,
            overdue: stats.overdueTenants,
            onOpenReservations: onOpenPendingRequests,
            onOpenOverdue: onOpenOverdue,
          ),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Your rooms',
            subtitle: stats.totalRooms == 0
                ? 'Add your first room to start accepting tenants'
                : '${stats.totalRooms} total, ${stats.availableRooms} available',
            action: TextButton(
              onPressed: onOpenRooms,
              child: const Text('View all'),
            ),
          ),
          const SizedBox(height: 10),
          if (roomsProvider.rooms.isEmpty && !isLoading)
            EmptyState(
              icon: Icons.home_work_outlined,
              title: 'No rooms yet',
              message:
                  'Create a room with photos, rent, and a full PSGC address '
                  'so tenants can find it.',
              action: FilledButton.icon(
                onPressed: () => _addRoom(context, user.uid, selectedHouseId),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add your first room'),
              ),
            )
          else
            for (final room in roomsProvider.rooms.take(3)) ...<Widget>[
              RoomCard(room: room, onTap: () => _openRoom(context, room)),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  void _addRoom(BuildContext context, String ownerId, String? houseId) {
    if (houseId == null) {
      AppHelpers.showSnackBar(
        context,
        'Add or select a boarding house before creating rooms.',
        isError: true,
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoomFormScreen(ownerId: ownerId, houseId: houseId),
      ),
    );
  }

  void _openRoom(BuildContext context, Room room) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoomDetailScreen(roomId: room.id),
      ),
    );
  }

  void _openFinance(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const OwnerFinanceScreen()));
  }
}

/// Dropdown that re-scopes every dashboard total to one of the owner's houses.
class _HouseSelector extends StatelessWidget {
  const _HouseSelector({
    required this.housesProvider,
    required this.onManageHouses,
  });

  final BoardingHouseProvider housesProvider;
  final VoidCallback onManageHouses;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final houses = housesProvider.houses;
    final selected = housesProvider.house;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: <Widget>[
            Icon(Icons.apartment_rounded, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: houses.isEmpty
                  ? Text(
                      'No boarding house selected',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  : DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: ValueKey<String>(
                          housesProvider.selectedHouseId ?? 'none',
                        ),
                        value: selected?.id,
                        isExpanded: true,
                        isDense: true,
                        hint: const Text('Select a boarding house'),
                        items: houses
                            .map(
                              (house) => DropdownMenuItem<String>(
                                value: house.id,
                                child: Text(
                                  house.name.isEmpty
                                      ? 'Unnamed house'
                                      : house.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            housesProvider.selectHouse(value);
                          }
                        },
                      ),
                    ),
            ),
            IconButton(
              tooltip: 'Manage boarding houses',
              onPressed: onManageHouses,
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
      ),
    );
  }
}
