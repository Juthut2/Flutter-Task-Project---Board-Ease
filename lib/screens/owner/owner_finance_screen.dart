import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_status_colors.dart';
import '../../core/finance_stats.dart';
import '../../core/helpers.dart';
import '../../models/boarding_house.dart';
import '../../models/payment.dart';
import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/owner_finance_provider.dart';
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

enum _FinanceTrendMode { cashAndCoverage, coverageOnly, moveInCash }

/// Owner money overview for one month, with an all-time summary.
///
/// Cash and rent obligations are intentionally separated:
///
/// * "Collected" and the cash chart use the date a verified payment was
///   actually received (`verifiedAt`, falling back to `createdAt` for legacy
///   rows).
/// * "Expected", "Covered", "Outstanding", and the coverage chart use the
///   rental month the payment covers (`Payment.month`).
///
/// Move-in payments are never counted as monthly rent.
class OwnerFinanceScreen extends StatefulWidget {
  const OwnerFinanceScreen({
    super.key,
    this.initialMonth,
    this.embedded = false,
    this.financeProvider,
  });

  /// Test and deep-link hook. Defaults to the current month.
  final String? initialMonth;

  /// When embedded in the owner navigation bar, the shell already provides the
  /// scaffold and app bar.
  final bool embedded;

  /// Optional injected portfolio provider, used by tests. The screen creates
  /// its own provider when this is null.
  final OwnerFinanceProvider? financeProvider;

  @override
  State<OwnerFinanceScreen> createState() => _OwnerFinanceScreenState();
}

class _OwnerFinanceScreenState extends State<OwnerFinanceScreen> {
  static const String _allHousesValue = '__all_houses__';

  late String _month;
  late final OwnerFinanceProvider _portfolio;
  late final bool _ownsPortfolio;
  bool _allHouses = false;
  _FinanceTrendMode _trendMode = _FinanceTrendMode.cashAndCoverage;

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth ?? AppHelpers.currentMonth();
    _portfolio = widget.financeProvider ?? OwnerFinanceProvider();
    _ownsPortfolio = widget.financeProvider == null;
    _portfolio.addListener(_onPortfolioChanged);
  }

  @override
  void dispose() {
    _portfolio.removeListener(_onPortfolioChanged);
    if (_ownsPortfolio) {
      _portfolio.dispose();
    }
    super.dispose();
  }

  void _onPortfolioChanged() {
    if (mounted) setState(() {});
  }

  void _shiftMonth(int delta) {
    final next = AppHelpers.shiftMonth(_month, delta);
    final payments = _allHouses
        ? _portfolio.payments
        : context.read<PaymentsProvider>().payments;
    if (next.compareTo(_latestMonth(payments)) > 0) return;
    setState(() => _month = next);
  }

  /// The furthest month the owner can inspect: the current month, or a later
  /// month already covered by an advance payment.
  String _latestMonth(List<Payment> payments) {
    var latest = AppHelpers.currentMonth();
    for (final payment in payments) {
      if (payment.status != PaymentStatus.verified ||
          payment.paymentTypeNeedsReview) {
        continue;
      }
      if (payment.isMoveIn) {
        for (final month in payment.rentCoverage().keys) {
          if (month.compareTo(latest) > 0) latest = month;
        }
        continue;
      }
      if (payment.month.isEmpty) continue;
      if (payment.month.compareTo(latest) > 0) latest = payment.month;
    }
    return latest;
  }

  void _showAllHouses() {
    if (_allHouses) return;
    final ownerId = context.read<AuthProvider>().user?.uid ?? '';
    setState(() => _allHouses = true);
    if (ownerId.isNotEmpty) {
      _portfolio.watchOwner(ownerId);
    }
  }

  void _showOneHouse(String houseId) {
    if (_allHouses) {
      _portfolio.stop();
      setState(() => _allHouses = false);
    }
    context.read<BoardingHouseProvider>().selectHouse(houseId);
  }

  void _refresh(BuildContext context) {
    if (_allHouses) _portfolio.retry();
    context.read<RoomsProvider>().retry();
    context.read<PaymentsProvider>().retry();
    context.read<BoardingHouseProvider>().retry();
  }

  FinanceStats _portfolioStats(List<BoardingHouse> houses) {
    final roomsByHouse = <String, List<Room>>{};
    for (final room in _portfolio.rooms) {
      roomsByHouse.putIfAbsent(room.effectiveHouseId, () => <Room>[]).add(room);
    }
    if (roomsByHouse.isEmpty) return FinanceStats.empty(month: _month);

    final paymentsByHouse = <String, List<Payment>>{};
    for (final payment in _portfolio.payments) {
      paymentsByHouse
          .putIfAbsent(payment.houseId, () => <Payment>[])
          .add(payment);
    }
    final houseById = <String, BoardingHouse>{
      for (final house in houses) house.id: house,
    };

    final parts = <FinanceStats>[];
    for (final entry in roomsByHouse.entries) {
      parts.add(
        FinanceStats.compute(
          rooms: entry.value,
          payments: paymentsByHouse[entry.key] ?? const <Payment>[],
          month: _month,
          rules: houseById[entry.key]?.rules ?? const HouseRules(),
        ),
      );
    }
    return FinanceStats.combine(parts);
  }

  @override
  Widget build(BuildContext context) {
    final roomsProvider = context.watch<RoomsProvider>();
    final paymentsProvider = context.watch<PaymentsProvider>();
    final tenantsProvider = context.watch<TenantsProvider>();
    final housesProvider = context.watch<BoardingHouseProvider>();
    final allHouses = housesProvider.houses;
    final houses = allHouses.where((house) => !house.archived).toList();
    final selectedHouse = housesProvider.house;
    final rules = selectedHouse?.rules ?? const HouseRules();

    final stats = _allHouses
        ? _portfolioStats(allHouses)
        : FinanceStats.compute(
            rooms: roomsProvider.rooms,
            payments: paymentsProvider.payments,
            month: _month,
            rules: rules,
          );
    final error = _allHouses
        ? _portfolio.errorMessage
        : roomsProvider.errorMessage ?? paymentsProvider.errorMessage;
    final loading = _allHouses
        ? _portfolio.isLoading && _portfolio.rooms.isEmpty
        : (roomsProvider.isLoading && roomsProvider.rooms.isEmpty) ||
              (paymentsProvider.isLoading && paymentsProvider.payments.isEmpty);
    final currentMonth = AppHelpers.currentMonth();
    final darkMode = Theme.of(context).brightness == Brightness.dark;
    final isCurrent = _month == currentMonth;
    final latestMonth = _latestMonth(
      _allHouses ? _portfolio.payments : paymentsProvider.payments,
    );
    final canGoNext = _month.compareTo(latestMonth) < 0;
    final activeHistory = switch (_trendMode) {
      _FinanceTrendMode.cashAndCoverage => stats.cashHistory,
      _FinanceTrendMode.coverageOnly => stats.coverageHistory,
      _FinanceTrendMode.moveInCash => stats.moveInHistory,
    };
    final secondaryHistory = _trendMode == _FinanceTrendMode.cashAndCoverage
        ? stats.coverageHistory
        : null;
    final hasChartData =
        activeHistory.any((point) => point.amount > 0) ||
        (secondaryHistory?.any((point) => point.amount > 0) ?? false);
    final chartTitle = switch (_trendMode) {
      _FinanceTrendMode.cashAndCoverage => 'Cash received vs rent coverage',
      _FinanceTrendMode.coverageOnly => 'Rent coverage by rental month',
      _FinanceTrendMode.moveInCash => 'Move-in cash trend',
    };
    final chartSubtitle = switch (_trendMode) {
      _FinanceTrendMode.cashAndCoverage =>
        'Monthly rent by receipt date vs rent applied to its rental month; '
            'move-in is separate',
      _FinanceTrendMode.coverageOnly =>
        'Verified payments applied to the rental month they cover',
      _FinanceTrendMode.moveInCash =>
        'Advance rent and deposits by the date payment was received',
    };
    final chartSeriesLabel = switch (_trendMode) {
      _FinanceTrendMode.cashAndCoverage => 'Cash received',
      _FinanceTrendMode.coverageOnly => 'Rent coverage',
      _FinanceTrendMode.moveInCash => 'Move-in cash',
    };
    final chartSeriesColor = switch (_trendMode) {
      _FinanceTrendMode.cashAndCoverage =>
        darkMode ? AppStatusColors.cashDark : AppStatusColors.cashLight,
      _FinanceTrendMode.coverageOnly =>
        darkMode ? AppStatusColors.coverageDark : AppStatusColors.coverageLight,
      _FinanceTrendMode.moveInCash =>
        darkMode ? AppStatusColors.moveInDark : AppStatusColors.moveInLight,
    };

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
            isFuture: _month.compareTo(currentMonth) > 0,
            onPrevious: () => _shiftMonth(-1),
            onNext: canGoNext ? () => _shiftMonth(1) : null,
          ),
          if (houses.length > 1 || _allHouses) ...<Widget>[
            const SizedBox(height: 12),
            _ScopeSelector(
              houses: houses,
              allHouses: _allHouses,
              selectedHouseId: housesProvider.selectedHouseId,
              allValue: _allHousesValue,
              onChanged: (value) {
                if (value == _allHousesValue) {
                  _showAllHouses();
                } else {
                  _showOneHouse(value);
                }
              },
            ),
          ],
          const SizedBox(height: 16),
          if (error != null)
            ErrorView(message: error, onRetry: () => _refresh(context))
          else if (loading)
            const LoadingView(message: 'Loading this month...')
          else ...<Widget>[
            _SummaryGrid(stats: stats),
            const SizedBox(height: 14),
            _CoverageCard(stats: stats),
            const SizedBox(height: 22),
            SectionHeader(title: chartTitle, subtitle: chartSubtitle),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Cash + coverage'),
                  selected: _trendMode == _FinanceTrendMode.cashAndCoverage,
                  onSelected: (_) => setState(
                    () => _trendMode = _FinanceTrendMode.cashAndCoverage,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Rent coverage'),
                  selected: _trendMode == _FinanceTrendMode.coverageOnly,
                  onSelected: (_) => setState(
                    () => _trendMode = _FinanceTrendMode.coverageOnly,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Move-in cash'),
                  selected: _trendMode == _FinanceTrendMode.moveInCash,
                  onSelected: (_) =>
                      setState(() => _trendMode = _FinanceTrendMode.moveInCash),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 18, 14, 10),
                child: hasChartData
                    ? FinanceCollectionsChart(
                        history: activeHistory,
                        seriesLabel: chartSeriesLabel,
                        barColor: chartSeriesColor,
                        secondaryHistory: secondaryHistory,
                        secondaryLabel: 'Rent coverage',
                        secondaryColor: darkMode
                            ? AppStatusColors.coverageDark
                            : AppStatusColors.coverageLight,
                      )
                    : _EmptyChart(mode: _trendMode),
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
                  ? 'No verified rent received in '
                        '${AppHelpers.formatMonth(_month)}'
                  : '${stats.verifiedPayments.length} '
                        '${stats.verifiedPayments.length == 1 ? 'payment' : 'payments'} '
                        'received in ${AppHelpers.formatMonth(_month)}',
            ),
            const SizedBox(height: 10),
            if (stats.verifiedPayments.isEmpty)
              EmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No rent received this month',
                message:
                    'Cash collections appear in the month the payment was '
                    'verified. Payments covering this rental month are still '
                    'shown in the coverage card above.',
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
              'Cash totals use the date each payment was verified. The rental '
              'month a payment covers is shown on its card. Move-in payments '
              'cover advance rent and deposit, so they are tracked separately '
              'from monthly collections.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Overall statistics',
              subtitle: _allHouses
                  ? 'All-time verified rent across all your boarding houses'
                  : 'All-time verified rent for this boarding house',
            ),
            const SizedBox(height: 10),
            _OverallGrid(stats: stats),
            const SizedBox(height: 8),
            Text(
              'Overall obligations cover every rental month with a payment '
              'record plus the current month. Outstanding and overdue figures '
              'include unpaid past months.',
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
    required this.isFuture,
    required this.onPrevious,
    required this.onNext,
  });

  final String month;
  final bool isCurrent;
  final bool isFuture;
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
                    isCurrent
                        ? 'Current month'
                        : isFuture
                        ? 'Advance coverage'
                        : 'Monthly report',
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

class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({
    required this.houses,
    required this.allHouses,
    required this.selectedHouseId,
    required this.allValue,
    required this.onChanged,
  });

  final List<BoardingHouse> houses;
  final bool allHouses;
  final String? selectedHouseId;
  final String allValue;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final value = allHouses ? allValue : (selectedHouseId ?? houses.first.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: DropdownButtonFormField<String>(
          key: ValueKey<String>(value),
          initialValue: value,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Financial scope',
            prefixIcon: Icon(Icons.apartment_rounded),
            border: InputBorder.none,
          ),
          items: <DropdownMenuItem<String>>[
            DropdownMenuItem<String>(
              value: allValue,
              child: const Text(
                'All my boarding houses',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final house in houses)
              DropdownMenuItem<String>(
                value: house.id,
                child: Text(
                  house.name.isEmpty ? 'Unnamed house' : house.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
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
    final month = AppHelpers.formatMonth(stats.month);
    return _StatGrid(
      cards: <Widget>[
        StatCard(
          label: 'Collected',
          value: AppHelpers.formatCompactCurrency(stats.collected),
          icon: Icons.account_balance_wallet_outlined,
          color: scheme.primary,
          caption: 'Received in $month',
        ),
        StatCard(
          label: 'Expected',
          value: AppHelpers.formatCompactCurrency(stats.expected),
          icon: Icons.savings_outlined,
          color: const Color(0xFF2563EB),
          caption: 'Occupied rooms for $month',
        ),
        StatCard(
          label: 'Outstanding',
          value: AppHelpers.formatCompactCurrency(stats.outstanding),
          icon: Icons.hourglass_bottom_rounded,
          color: const Color(0xFFB26A00),
          caption: 'Uncovered rent for $month',
        ),
        StatCard(
          label: 'Collection rate',
          value: '${stats.collectionRate.toStringAsFixed(0)}%',
          icon: Icons.percent_rounded,
          color: const Color(0xFF137A5B),
          caption: 'Covered vs expected',
        ),
        StatCard(
          label: 'Occupancy',
          value: '${stats.occupancyRate.toStringAsFixed(0)}%',
          icon: Icons.meeting_room_outlined,
          color: const Color(0xFF0F766E),
          caption: '${stats.occupiedRooms} of ${stats.totalRooms} rooms',
        ),
        StatCard(
          label: 'Move-in received',
          value: AppHelpers.formatCompactCurrency(stats.moveInTotal),
          icon: Icons.key_rounded,
          color: const Color(0xFF6D28D9),
          caption: 'Advance rent + deposits in $month',
        ),
        StatCard(
          label: 'Deposits held',
          value: AppHelpers.formatCompactCurrency(stats.depositsHeld),
          icon: Icons.shield_outlined,
          color: const Color(0xFF0F766E),
          caption: 'Refundable, tracked separately',
        ),
        StatCard(
          label: 'Overdue tenants',
          value: '${stats.overdueTenants}',
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFB3261E),
          caption: 'Past due, not fully paid',
        ),
      ],
    );
  }
}

class _OverallGrid extends StatelessWidget {
  const _OverallGrid({required this.stats});

  final FinanceStats stats;

  @override
  Widget build(BuildContext context) {
    return _StatGrid(
      cards: <Widget>[
        StatCard(
          label: 'All-time collected',
          value: AppHelpers.formatCompactCurrency(stats.overallCollected),
          icon: Icons.account_balance_wallet_rounded,
          color: const Color(0xFF137A5B),
          caption: 'Verified rent received',
        ),
        StatCard(
          label: 'All-time expected',
          value: AppHelpers.formatCompactCurrency(stats.overallExpected),
          icon: Icons.savings_rounded,
          color: const Color(0xFF2563EB),
          caption: 'Rental months on record',
        ),
        StatCard(
          label: 'Outstanding',
          value: AppHelpers.formatCompactCurrency(stats.overallOutstanding),
          icon: Icons.hourglass_bottom_rounded,
          color: const Color(0xFFB26A00),
          caption: 'Unpaid across recorded months',
        ),
        StatCard(
          label: 'Overall rate',
          value: '${stats.overallCollectionRate.toStringAsFixed(0)}%',
          icon: Icons.percent_rounded,
          color: const Color(0xFF0F766E),
          caption: 'Covered vs expected, all time',
        ),
        StatCard(
          label: 'Rent payments',
          value: '${stats.overallVerifiedPayments}',
          icon: Icons.receipt_long_rounded,
          color: const Color(0xFF6D28D9),
          caption: 'Verified rent payments',
        ),
        StatCard(
          label: 'Occupied rooms',
          value: '${stats.overallOccupiedRooms} of ${stats.overallTotalRooms}',
          icon: Icons.meeting_room_rounded,
          color: const Color(0xFF0F766E),
          caption:
              '${stats.overallAvailableRooms} available \u2022 '
              '${stats.overallOccupancyRate.toStringAsFixed(0)}% occupancy',
        ),
        StatCard(
          label: 'Overdue tenants',
          value: '${stats.overallOverdueTenants}',
          icon: Icons.warning_amber_rounded,
          color: const Color(0xFFB3261E),
          caption: 'Any unpaid month past due',
        ),
        StatCard(
          label: 'All-time move-in',
          value: AppHelpers.formatCompactCurrency(stats.overallMoveInTotal),
          icon: Icons.key_rounded,
          color: const Color(0xFF6D28D9),
          caption: 'Advance rent + deposit received',
        ),
        StatCard(
          label: 'Deposits held',
          value: AppHelpers.formatCompactCurrency(stats.overallDepositsHeld),
          icon: Icons.shield_outlined,
          color: const Color(0xFF0F766E),
          caption: 'Refundable deposits on record',
        ),
        StatCard(
          label: 'Rejected submissions',
          value: '${stats.overallRejectedCount}',
          icon: Icons.block_outlined,
          color: const Color(0xFFB26A00),
          caption: 'Kept in review history',
        ),
      ],
    );
  }
}

/// Two-column metric grid that grows with large text instead of clipping.
class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.cards});

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) {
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

class _CoverageCard extends StatelessWidget {
  const _CoverageCard({required this.stats});

  final FinanceStats stats;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final month = AppHelpers.formatMonth(stats.month);
    final progress = stats.expected <= 0
        ? 0.0
        : (stats.covered / stats.expected).clamp(0.0, 1.0);
    final payments = stats.coveringPayments.length;
    return Card(
      color: scheme.secondaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.event_available_outlined, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Rent coverage for $month',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              stats.expected <= 0
                  ? 'No occupied rooms with rent due this month.'
                  : '${AppHelpers.formatCurrency(stats.covered)} of '
                        '${AppHelpers.formatCurrency(stats.expected)} covered',
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              stats.expected <= 0
                  ? 'Payments received in $month are still counted as cash.'
                  : '${AppHelpers.formatCurrency(stats.outstanding)} still '
                        'outstanding \u2022 $payments verified '
                        '${payments == 1 ? 'payment' : 'payments'} cover this '
                        'rental month',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  const _EmptyChart({required this.mode});

  final _FinanceTrendMode mode;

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
              switch (mode) {
                _FinanceTrendMode.cashAndCoverage =>
                  'No verified rent in the last 6 months',
                _FinanceTrendMode.coverageOnly =>
                  'No rent coverage in the last 6 months',
                _FinanceTrendMode.moveInCash =>
                  'No verified move-in payments in the last 6 months',
              },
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
