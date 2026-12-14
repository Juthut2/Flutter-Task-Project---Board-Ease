import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/helpers.dart';
import '../../models/payment.dart';
import '../../providers/admin_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';
import '../../widgets/section_header.dart';
import '../../widgets/status_chip.dart';

/// Every rent and move-in submission across the platform.
class AdminPaymentsScreen extends StatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  State<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends State<AdminPaymentsScreen> {
  PaymentStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (admin.isLoading && !admin.hasLoadedOnce) {
      return const Center(child: LoadingView(message: 'Loading payments...'));
    }

    final all = [...admin.payments]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final visible = _filter == null
        ? all
        : all.where((payment) => payment.status == _filter).toList();
    final verifiedTotal = all
        .where((payment) => payment.status == PaymentStatus.verified)
        .fold<double>(0, (sum, payment) => sum + payment.amount);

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
            title: 'Payments',
            subtitle:
                '${AppHelpers.formatCurrency(verifiedTotal)} verified · '
                '${admin.pendingPayments} awaiting review',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              ChoiceChip(
                label: Text('All (${all.length})'),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
              for (final status in PaymentStatus.values)
                ChoiceChip(
                  label: Text(
                    '${status.label} '
                    '(${all.where((p) => p.status == status).length})',
                  ),
                  selected: _filter == status,
                  onSelected: (_) => setState(() => _filter = status),
                ),
            ],
          ),
          if (admin.errorMessage != null) ...<Widget>[
            const SizedBox(height: 12),
            ErrorView(message: admin.errorMessage!, onRetry: admin.retry),
          ],
          const SizedBox(height: 16),
          if (visible.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No payments',
              message: 'Payment submissions appear here once tenants pay rent.',
            )
          else
            for (final payment in visible) ...<Widget>[
              _AdminPaymentCard(
                payment: payment,
                houseName:
                    admin.houseById(payment.houseId)?.name ?? 'Boarding house',
                roomName: admin.roomById(payment.roomId)?.name ?? 'Room',
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
    );
  }
}

class _AdminPaymentCard extends StatelessWidget {
  const _AdminPaymentCard({
    required this.payment,
    required this.houseName,
    required this.roomName,
  });

  final Payment payment;
  final String houseName;
  final String roomName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final tenant = payment.tenantName;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    AppHelpers.formatCurrency(payment.amount),
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip.payment(payment.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              payment.isMoveIn
                  ? '${payment.paymentType.label} · '
                        'rent ${AppHelpers.formatCurrency(payment.effectiveRentAmount)}'
                        '${payment.effectiveDepositAmount > 0 ? ' · deposit ${AppHelpers.formatCurrency(payment.effectiveDepositAmount)}' : ''}'
                  : '${payment.paymentType.label} · ${AppHelpers.formatMonth(payment.month)}',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tenant.isEmpty ? 'Tenant' : tenant,
              softWrap: true,
              style: textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              '$houseName · $roomName',
              softWrap: true,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                StatusChip.paymentMethod(payment.method),
                Text(
                  'Submitted ${AppHelpers.formatDate(payment.createdAt)}',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (payment.verifiedAt != null)
                  Text(
                    'Verified ${AppHelpers.formatDate(payment.verifiedAt)}',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                if (payment.isRejected)
                  Text(
                    'Rejected ${AppHelpers.formatDate(payment.reviewedAt)}',
                    style: textTheme.labelSmall?.copyWith(color: scheme.error),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
