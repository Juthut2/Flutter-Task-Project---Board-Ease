import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/maintenance_provider.dart';
import '../../providers/payments_provider.dart';
import '../../providers/reservations_provider.dart';
import '../../providers/rooms_provider.dart';
import 'maintenance_screen.dart';
import 'owner_payments_screen.dart';
import 'reservations_screen.dart';

/// Owner inbox grouping reservation, maintenance, and payment review queues.
///
/// Each tab carries its own pending count so the bottom-navigation total can
/// always be traced to a specific queue.
class RequestsHubScreen extends StatefulWidget {
  const RequestsHubScreen({super.key});

  @override
  State<RequestsHubScreen> createState() => RequestsHubScreenState();
}

class RequestsHubScreenState extends State<RequestsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final GlobalKey<ReservationsScreenState> _reservationsKey =
      GlobalKey<ReservationsScreenState>();
  final GlobalKey<MaintenanceScreenState> _maintenanceKey =
      GlobalKey<MaintenanceScreenState>();
  final GlobalKey<OwnerPaymentsScreenState> _paymentsKey =
      GlobalKey<OwnerPaymentsScreenState>();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Opens the reservation queue and forces the pending-only filter.
  void showReservations() {
    _tabs.animateTo(0);
    _afterTab(() => _reservationsKey.currentState?.showPending());
  }

  /// Opens the maintenance queue and forces the pending filter.
  void showMaintenance() {
    _tabs.animateTo(1);
    _afterTab(() => _maintenanceKey.currentState?.showPending());
  }

  /// Opens the payment review queue and forces the pending filter.
  void showPayments() {
    _tabs.animateTo(2);
    _afterTab(() => _paymentsKey.currentState?.showPending());
  }

  void _afterTab(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = context.watch<RoomsProvider>();
    final reservations = context.watch<ReservationsProvider>();
    final maintenance = context.watch<MaintenanceProvider>();
    final payments = context.watch<PaymentsProvider>();
    final roomIds = roomsProvider.rooms.map((room) => room.id).toSet();
    final pendingReservations = reservations.pendingCount(roomsProvider.rooms);
    final pendingMaintenance = maintenance.pendingCountFor(roomIds);
    final pendingPayments = payments.pendingCountFor(roomIds);
    final errorMessage =
        reservations.errorMessage ??
        maintenance.errorMessage ??
        payments.errorMessage ??
        roomsProvider.errorMessage;

    return Column(
      children: <Widget>[
        if (errorMessage != null)
          _RequestCountError(
            message: errorMessage,
            onRetry: () {
              roomsProvider.retry();
              reservations.retry();
              maintenance.retry();
              payments.retry();
            },
          ),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          tabs: <Widget>[
            Tab(
              child: _TabLabel(
                label: 'Reservations',
                count: pendingReservations,
                failed: reservations.errorMessage != null,
                badgeKey: const Key('manage-badge-reservations'),
              ),
            ),
            Tab(
              child: _TabLabel(
                label: 'Maintenance',
                count: pendingMaintenance,
                failed: maintenance.errorMessage != null,
                badgeKey: const Key('manage-badge-maintenance'),
              ),
            ),
            Tab(
              child: _TabLabel(
                label: 'Payments',
                count: pendingPayments,
                failed: payments.errorMessage != null,
                badgeKey: const Key('manage-badge-payments'),
              ),
            ),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              ReservationsScreen(key: _reservationsKey),
              MaintenanceScreen(key: _maintenanceKey),
              OwnerPaymentsScreen(key: _paymentsKey),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tab label with an actionable pending count.
///
/// A failed stream shows `!` instead of a misleading `0`.
class _TabLabel extends StatelessWidget {
  const _TabLabel({
    required this.label,
    required this.count,
    required this.failed,
    required this.badgeKey,
  });

  final String label;
  final int count;
  final bool failed;
  final Key badgeKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (failed) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: 'Counts could not be loaded',
            child: Badge(key: badgeKey, label: const Text('!')),
          ),
        ] else if (count > 0) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: '$count pending',
            child: Badge.count(key: badgeKey, count: count),
          ),
        ],
      ],
    );
  }
}

class _RequestCountError extends StatelessWidget {
  const _RequestCountError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.cloud_off_rounded, color: scheme.onErrorContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Request counts may be incomplete. $message',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: scheme.onErrorContainer),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Retry'),
            ),
          ),
        ],
      ),
    );
  }
}
