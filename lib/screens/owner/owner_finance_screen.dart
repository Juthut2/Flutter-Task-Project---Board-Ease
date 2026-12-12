import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/finance_stats.dart';
import '../../core/helpers.dart';
import '../../models/boarding_house.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/payments_provider.dart';
import '../../providers/rooms_provider.dart';
import '../../providers/tenants_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/finance_collections_chart.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/owner_payment_card.dart';
import '../../widgets/section_header.dart';
import '../../widgets/stat_card.dart';
import 'overdue_tenants_screen.dart';

/// Owner money overview for one month.
///
/// Totals always come from verified monthly rent. Move-in payments are shown
/// on the payment screens but never counted as monthly collections.
class OwnerFinanceScreen extends StatefulWidget {
  const OwnerFinanceScreen({
    super.key,
    this.initialMonth,
    this.embedded = false,
  });

  /// Test and deep-link hook. Defaults to the current month.
  final String? initialMonth;

  /// When embedded in the owner navigation bar, the shell already provides the
  /// scaffold and app bar.
  final bool embedded;

  @override
  State<OwnerFinanceScreen> createState() => _OwnerFinanceScreenState();
}

class _OwnerFinanceScreenState extends State<OwnerFinanceScreen> {
  late String _month;

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth ?? AppHelpers.currentMonth();
  }

  void _shiftMonth(int delta) {
    final next = AppHelpers.shiftMonth(_month, delta);
    if (next.compareTo(AppHelpers.currentMonth()) > 0) return;
    setState(() => _month = next);
  }

  void _refresh(BuildContext context) {
    context.read<RoomsProvider>().retry();
    context.read<PaymentsProvider>().retry();
    context.read<BoardingHouseProvider>().retry();
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = context.watch<RoomsProvider>();
    final paymentsProvider = context.watch<PaymentsProvider>();
    final tenantsProvider = context.watch<TenantsProvider>();
    final rules =
        context.watch<BoardingHouseProvider>().house?.rules ??
        const HouseRules();
    final stats = FinanceStats.compute(
      rooms: roomsProvider.rooms,
      payments: paymentsProvider.payments,
      month: _month,
      rules: rules,
    );
    final error = roomsProvider.errorMessage ?? paymentsProvider.errorMessage;
    final loading =
        (roomsProvider.isLoading && roomsProvider.rooms.isEmpty) ||
        (paymentsProvider.isLoading && paymentsProvider.payments.isEmpty);
    final currentMonth = AppHelpers.currentMonth();
    final isCurrent = _month == currentMonth;

    final body = RefreshIndicator(
      onRefresh: () async {
        _refresh(context);
        await Future<void>.delayed(const Duration(milliseconds: 600));
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: <Widget>[
          _MonthSelector(
            month: _month,
            isCurrent: isCurrent,
            onPrevious: () => _shiftMonth(-1),
            onNext: isCurrent ? null : () => _shiftMonth(1),
          ),
          const SizedBox(height: 16),
          if (error != null)
            ErrorView(message: error, onRetry: () => _refresh(context))
          else if (loading)
            const LoadingView(message: 'Loading this month...')
          else ...<Widget>[
            _SummaryGrid(stats: stats),
            const SizedBox(height: 22),
            const SectionHeader(
              title: 'Collections trend',
              subtitle: 'Verified monthly rent, last 6 months',
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 18, 14, 10),
                child: stats.history.every((point) => point.collected <= 0)
                    ? const _EmptyChart()
                    : FinanceCollectionsChart(history: stats.history),
              ),
            ),
            if (stats.overdueTenants > 0) ...<Widget>[
              const SizedBox(height: 16),
              _OverdueBanner(
                count: stats.overdueTenants,
                onOpen: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const OverdueTenantsScreen(),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Verified rent payments',
              subtitle: stats.verifiedPayments.isEmpty
                  ? 'No verified rent payments for this month yet'
                  : '${stats.verifiedPayments.length} '
                        '${stats.verifiedPayments.length == 1 ? 'payment' : 'payments'} '
                        'this month',
            ),
            const SizedBox(height: 10),
            if (stats.verifiedPayments.isEmpty)
              const EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'Nothing collected yet',
                message:
                    'Verified rent payments appear here. Move-in payments '
                    'are tracked separately from monthly collections.',
              )
            else
              for (final payment in stats.verifiedPayments) ...<Widget>[
                OwnerPaymentCard(
                  payment: payment,
                  tenantName:
                      tenantsProvider
                          .tenantFor(payment.tenantId, payment.tenantSnapshot)
                          ?.name
                          .trim() ??
                      (payment.tenantName.isEmpty
                          ? 'Tenant'
                          : payment.tenantName),
                  tenantPhotoUrl: tenantsProvider
                      .tenantFor(payment.tenantId, payment.tenantSnapshot)
                      ?.photoUrl,
                  roomName:
                      roomsProvider.roomById(payment.roomId)?.name ??
                      'Room removed',
                ),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 6),
            Text(
              'Move-in payments cover advance rent and deposit, so they are '
              'not included in monthly collections.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Finance')),
            body: body,
          );
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.month,
    required this.isCurrent,
    required this.onPrevious,
    required this.onNext,
  });

  final String month;
  final bool isCurrent;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Previous month',
              onPressed: onPrevious,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Column(
                children: <Widget>[
                  Text(
                    AppHelpers.formatMonth(month),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    isCurrent ? 'Current month' : 'Monthly report',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: onNext,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.stats});

  final FinanceStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cards = <Widget>[
      StatCard(
        label: 'Collected',
        value: AppHelpers.formatCompactCurrency(stats.collected),
        icon: Icons.account_balance_wallet_outlined,
        color: scheme.primary,
        caption: 'Verified rent this month',
      ),
      StatCard(
        label: 'Expected',
        value: AppHelpers.formatCompactCurrency(stats.expected),
        icon: Icons.savings_outlined,
        color: const Color(0xFF2563EB),
        caption: 'Occupied rooms only',
      ),
      StatCard(
        label: 'Outstanding',
        value: AppHelpers.formatCompactCurrency(stats.outstanding),
        icon: Icons.hourglass_bottom_rounded,
        color: const Color(0xFFB26A00),
        caption: 'Unpaid rent this month',
      ),
      StatCard(
        label: 'Collection rate',
        value: '${stats.collectionRate.toStringAsFixed(0)}%',
        icon: Icons.percent_rounded,
        color: const Color(0xFF137A5B),
        caption: 'Collected vs expected',
      ),
      StatCard(
        label: 'Occupancy',
        value: '${stats.occupancyRate.toStringAsFixed(0)}%',
        icon: Icons.meeting_room_outlined,
        color: const Color(0xFF0F766E),
        caption: '${stats.occupiedRooms} of ${stats.totalRooms} rooms',
      ),
      StatCard(
        label: 'Overdue tenants',
        value: '${stats.overdueTenants}',
        icon: Icons.warning_amber_rounded,
        color: const Color(0xFFB3261E),
        caption: 'Past due date, not fully paid',
      ),
    ];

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

class _EmptyChart extends StatelessWidget {
  const _EmptyChart();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 190,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.bar_chart_rounded,
              size: 36,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              'No verified rent in the last 6 months',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _OverdueBanner extends StatelessWidget {
  const _OverdueBanner({required this.count, required this.onOpen});

  final int count;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.45),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, color: scheme.error),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '$count overdue ${count == 1 ? 'tenant' : 'tenants'} this '
                  'month',
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
