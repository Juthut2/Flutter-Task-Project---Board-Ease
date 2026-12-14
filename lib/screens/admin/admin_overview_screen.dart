import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/payment.dart';
import '../../providers/admin_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/section_header.dart';
import '../../widgets/stat_card.dart';

/// Platform-wide snapshot plus the newest activity across every record type.
class AdminOverviewScreen extends StatelessWidget {
  const AdminOverviewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading && !admin.hasLoadedOnce) {
      return const Center(
        child: LoadingView(message: 'Loading platform activity...'),
      );
    }

    final cards = <Widget>[
      StatCard(
        label: 'Owners',
        value: '${admin.owners.length}',
        icon: Icons.storefront_outlined,
        color: const Color(0xFF2563EB),
        caption: 'Registered accounts',
      ),
      StatCard(
        label: 'Tenants',
        value: '${admin.tenants.length}',
        icon: Icons.people_outline_rounded,
        color: const Color(0xFF7C3AED),
        caption: 'Registered accounts',
      ),
      StatCard(
        label: 'Houses',
        value: '${admin.activeHouses.length}',
        icon: Icons.apartment_outlined,
        color: const Color(0xFF0F766E),
        caption: '${admin.houses.length} total',
      ),
      StatCard(
        label: 'Rooms',
        value: '${admin.rooms.length}',
        icon: Icons.meeting_room_outlined,
        color: const Color(0xFFB26A00),
        caption: '${admin.occupiedRooms} occupied',
      ),
      StatCard(
        label: 'Pending bookings',
        value: '${admin.pendingReservations}',
        icon: Icons.event_available_outlined,
        color: const Color(0xFFB26A00),
        caption: 'Awaiting owner review',
      ),
      StatCard(
        label: 'Pending payments',
        value: '${admin.pendingPayments}',
        icon: Icons.receipt_long_outlined,
        color: const Color(0xFF2563EB),
        caption: 'Awaiting verification',
      ),
      StatCard(
        label: 'Open maintenance',
        value: '${admin.pendingMaintenance}',
        icon: Icons.build_outlined,
        color: const Color(0xFFB3261E),
        caption: 'Reported issues',
      ),
      StatCard(
        label: 'Average rating',
        value: admin.reviews.isEmpty
            ? '—'
            : admin.reviewAverage.toStringAsFixed(1),
        icon: Icons.star_outline_rounded,
        color: const Color(0xFFF59E0B),
        caption:
            '${admin.reviews.length} '
            '${admin.reviews.length == 1 ? 'review' : 'reviews'}',
      ),
    ];

    final activity = _activity(context, admin);

    return RefreshIndicator(
      onRefresh: () async {
        admin.retry();
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.admin_panel_settings_outlined, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Read-only platform monitoring. Admin accounts are '
                      'created by the project owner in the Firebase console.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (admin.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorView(message: admin.errorMessage!, onRetry: admin.retry),
          ],
          const SizedBox(height: 18),
          const SectionHeader(
            title: 'Platform totals',
            subtitle: 'Owners, tenants, properties, and open work',
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 720 ? 4 : 2;
              const spacing = 10.0;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: <Widget>[
                  for (final card in cards) SizedBox(width: width, child: card),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          const SectionHeader(
            title: 'Recent activity',
            subtitle: 'Latest bookings, payments, reports, and reviews',
          ),
          const SizedBox(height: 8),
          if (activity.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No platform activity yet.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final item in activity) ...<Widget>[
              _ActivityTile(item: item),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }

  List<_ActivityItem> _activity(BuildContext context, AdminProvider admin) {
    final items = <_ActivityItem>[];
    for (final reservation in admin.reservations.take(30)) {
      items.add(
        _ActivityItem(
          icon: Icons.event_available_outlined,
          color: const Color(0xFF0F766E),
          title:
              '${reservation.tenantName.isEmpty ? 'Tenant' : reservation.tenantName} '
              'requested a room',
          subtitle:
              'Booking ${reservation.status.label.toLowerCase()} · '
              '${AppHelpers.formatDate(reservation.createdAt)}',
          at: reservation.createdAt,
        ),
      );
    }
    for (final payment in admin.payments.take(30)) {
      items.add(
        _ActivityItem(
          icon: Icons.receipt_long_outlined,
          color: payment.status == PaymentStatus.verified
              ? const Color(0xFF137A5B)
              : payment.status == PaymentStatus.rejected
              ? const Color(0xFFB3261E)
              : const Color(0xFFB26A00),
          title:
              '${payment.tenantName.isEmpty ? 'Tenant' : payment.tenantName} '
              'submitted '
              '${payment.isMoveIn ? 'a move-in payment' : 'rent'}',
          subtitle:
              '${AppHelpers.formatCurrency(payment.amount)} · '
              '${payment.status.label} · '
              '${AppHelpers.formatDate(payment.createdAt)}',
          at: payment.createdAt,
        ),
      );
    }
    for (final request in admin.maintenance.take(30)) {
      items.add(
        _ActivityItem(
          icon: Icons.build_outlined,
          color: const Color(0xFFB3261E),
          title:
              '${request.tenantSnapshot.name.isEmpty ? 'Tenant' : request.tenantSnapshot.name} '
              'reported: ${request.title}',
          subtitle:
              '${request.status.label} · '
              '${AppHelpers.formatDate(request.createdAt)}',
          at: request.createdAt,
        ),
      );
    }
    for (final review in admin.reviews.take(30)) {
      items.add(
        _ActivityItem(
          icon: Icons.star_outline_rounded,
          color: const Color(0xFFF59E0B),
          title:
              '${review.tenantName.isEmpty ? 'Tenant' : review.tenantName} '
              'rated ${review.isHouseReview ? 'a boarding house' : 'a room'} '
              '${review.stars}/5',
          subtitle:
              '${review.targetType.label} review · '
              '${AppHelpers.formatDate(review.updatedAt)}',
          at: review.updatedAt,
        ),
      );
    }
    items.sort((a, b) => b.at.compareTo(a.at));
    return items.take(12).toList(growable: false);
  }
}

class _ActivityItem {
  const _ActivityItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.at,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final DateTime at;
}

class _ActivityTile extends StatelessWidget {
  const _ActivityTile({required this.item});

  final _ActivityItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: item.color.withValues(alpha: 0.14),
          child: Icon(item.icon, color: item.color, size: 20),
        ),
        title: Text(
          item.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          item.subtitle,
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
