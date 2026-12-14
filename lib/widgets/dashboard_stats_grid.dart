import 'package:material_ui/material_ui.dart';

import '../core/app_status_colors.dart';
import '../core/helpers.dart';
import '../core/owner_stats.dart';
import 'stat_card.dart';

/// Two-column dashboard metric grid. Every card opens the list behind it.
class DashboardStatsGrid extends StatelessWidget {
  const DashboardStatsGrid({
    super.key,
    required this.stats,
    required this.onOpenRooms,
    required this.onOpenAvailable,
    required this.onOpenOccupied,
    required this.onOpenPending,
    required this.onOpenFinance,
    required this.onOpenOverdue,
  });

  final OwnerStats stats;
  final VoidCallback onOpenRooms;
  final VoidCallback onOpenAvailable;
  final VoidCallback onOpenOccupied;
  final VoidCallback onOpenPending;
  final VoidCallback onOpenFinance;
  final VoidCallback onOpenOverdue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cards = <Widget>[
      StatCard(
        label: 'Total rooms',
        value: '${stats.totalRooms}',
        icon: Icons.home_work_outlined,
        color: scheme.primary,
        caption: '${stats.reservedRooms} reserved',
        onTap: onOpenRooms,
      ),
      StatCard(
        label: 'Available',
        value: '${stats.availableRooms}',
        icon: Icons.check_circle_outline_rounded,
        color: AppStatusColors.verified,
        caption: 'Ready to reserve',
        onTap: onOpenAvailable,
      ),
      StatCard(
        label: 'Occupied',
        value: '${stats.occupiedRooms}',
        icon: Icons.people_outline_rounded,
        color: AppStatusColors.inProgress,
        caption: 'Tenants assigned',
        onTap: onOpenOccupied,
      ),
      StatCard(
        label: 'Pending requests',
        value: '${stats.pendingReservations}',
        icon: Icons.hourglass_top_rounded,
        color: AppStatusColors.pending,
        caption: 'Awaiting your review',
        onTap: onOpenPending,
      ),
      StatCard(
        label: 'Monthly collections',
        value: AppHelpers.formatCompactCurrency(stats.monthlyCollections),
        icon: Icons.payments_outlined,
        color: scheme.tertiary,
        caption: 'Received this month',
        onTap: onOpenFinance,
      ),
      StatCard(
        label: 'Overdue tenants',
        value: '${stats.overdueTenants}',
        icon: Icons.warning_amber_rounded,
        color: AppStatusColors.overdue,
        caption: 'Past due, not fully paid',
        onTap: onOpenOverdue,
      ),
    ];

    // Lay the cards out in equal-height rows so they can grow with large text
    // sizes instead of being clipped by a fixed card height.
    const columns = 2;
    final rows = <Widget>[];
    for (var start = 0; start < cards.length; start += columns) {
      final rowCards = cards.skip(start).take(columns).toList();
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (var index = 0; index < columns; index++) ...<Widget>[
                if (index > 0) const SizedBox(width: 12),
                Expanded(
                  child: index < rowCards.length
                      ? rowCards[index]
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
      if (start + columns < cards.length) {
        rows.add(const SizedBox(height: 12));
      }
    }
    return Column(children: rows);
  }
}
