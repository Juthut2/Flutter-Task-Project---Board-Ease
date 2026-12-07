import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/helpers.dart';
import '../models/room_payment_methods.dart';
import 'proof_image_dialog.dart';
import 'section_header.dart';

/// Room-specific payment instructions shown before a tenant uploads proof.
///
/// Only information configured by the room owner is displayed. When the owner
/// has not set anything up, a neutral fallback asks the tenant to contact them.
class RoomPaymentInstructions extends StatelessWidget {
  const RoomPaymentInstructions({super.key, required this.methods});

  final RoomPaymentMethods methods;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SectionHeader(
          title: 'Payment instructions',
          subtitle: 'Pay using any option below, then submit your payment',
        ),
        const SizedBox(height: 10),
        if (!methods.hasAny)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.info_outline_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'The owner has not added payment instructions for this '
                      'room yet. Contact your owner for the payment details '
                      'before submitting.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          )
        else ...<Widget>[
          if (methods.gcash.enabled) ...<Widget>[
            _GcashCard(info: methods.gcash),
            const SizedBox(height: 10),
          ],
          if (methods.bank.enabled) ...<Widget>[
            _BankCard(info: methods.bank),
            const SizedBox(height: 10),
          ],
          if (methods.cash.enabled) ...<Widget>[
            _CashCard(info: methods.cash),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

class _GcashCard extends StatelessWidget {
  const _GcashCard({required this.info});

  final GcashPaymentInfo info;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return _MethodCard(
      icon: Icons.account_balance_wallet_outlined,
      title: 'GCash',
      children: <Widget>[
        if (info.accountName.isNotEmpty)
          _DetailRow(label: 'Account name', value: info.accountName),
        if (info.mobileNumber.isNotEmpty)
          _DetailRow(
            label: 'Mobile number',
            value: info.mobileNumber,
            onCopy: () => _copy(context, info.mobileNumber),
          ),
        if (info.hasQr) ...<Widget>[
          const SizedBox(height: 12),
          Text(
            'GCash QR code',
            style: textTheme.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: () => showProofImage(context, info.qrUrl),
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 132,
                      height: 132,
                      color: Colors.white,
                      padding: const EdgeInsets.all(6),
                      child: CachedNetworkImage(
                        imageUrl: info.qrUrl,
                        fit: BoxFit.contain,
                        placeholder: (_, _) => const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (_, _, _) => Icon(
                          Icons.qr_code_2_rounded,
                          size: 64,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.zoom_in_rounded,
                        size: 18,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tap the QR code to enlarge it.',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _BankCard extends StatelessWidget {
  const _BankCard({required this.info});

  final BankPaymentInfo info;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return _MethodCard(
      icon: Icons.account_balance_outlined,
      title: 'Bank transfer',
      children: <Widget>[
        if (info.bankName.isNotEmpty)
          _DetailRow(label: 'Bank', value: info.bankName),
        if (info.accountName.isNotEmpty)
          _DetailRow(label: 'Account name', value: info.accountName),
        if (info.accountNumber.isNotEmpty)
          _DetailRow(
            label: 'Account number',
            value: info.accountNumber,
            onCopy: () => _copy(context, info.accountNumber),
          ),
        if (info.instructions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            info.instructions,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _CashCard extends StatelessWidget {
  const _CashCard({required this.info});

  final CashPaymentInfo info;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final message = info.instructions.isNotEmpty
        ? info.instructions
        : 'Pay your rent in cash directly to your owner. Your payment will '
              'only be marked as paid after the owner confirms receiving it.';
    return _MethodCard(
      icon: Icons.payments_outlined,
      title: 'Cash',
      children: <Widget>[
        Text(
          message,
          style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, color: scheme.primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value, this.onCopy});

  final String label;
  final String value;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onCopy != null)
            IconButton(
              tooltip: 'Copy $label',
              visualDensity: VisualDensity.compact,
              onPressed: onCopy,
              icon: const Icon(Icons.copy_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}

Future<void> _copy(BuildContext context, String value) async {
  try {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    AppHelpers.showSnackBar(context, 'Copied to clipboard');
  } catch (_) {
    if (!context.mounted) return;
    AppHelpers.showSnackBar(
      context,
      'Could not copy automatically. Select the text and copy it manually.',
      isError: true,
    );
  }
}
