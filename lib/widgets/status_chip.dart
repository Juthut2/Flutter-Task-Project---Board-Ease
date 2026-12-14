import 'package:material_ui/material_ui.dart';

import '../core/app_status_colors.dart';
import '../models/maintenance_request.dart';
import '../models/payment.dart';
import '../models/reservation.dart';
import '../models/room.dart';

/// Compact colored status pill used across owner and tenant screens.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  factory StatusChip.room(RoomStatus status) {
    return switch (status) {
      RoomStatus.available => const StatusChip(
        label: 'Available',
        color: AppStatusColors.verified,
        icon: Icons.check_circle_outline_rounded,
      ),
      RoomStatus.reserved => const StatusChip(
        label: 'Reserved',
        color: AppStatusColors.pending,
        icon: Icons.schedule_rounded,
      ),
      RoomStatus.occupied => const StatusChip(
        label: 'Occupied',
        color: AppStatusColors.inProgress,
        icon: Icons.person_outline_rounded,
      ),
    };
  }

  factory StatusChip.reservation(ReservationStatus status) {
    return switch (status) {
      ReservationStatus.pending => StatusChip(
        label: status.label,
        color: AppStatusColors.pending,
        icon: Icons.hourglass_top_rounded,
      ),
      ReservationStatus.approved => StatusChip(
        label: status.label,
        color: AppStatusColors.verified,
        icon: Icons.check_circle_outline_rounded,
      ),
      ReservationStatus.declined => StatusChip(
        label: status.label,
        color: AppStatusColors.rejected,
        icon: Icons.cancel_outlined,
      ),
      ReservationStatus.cancelled => StatusChip(
        label: status.label,
        color: AppStatusColors.neutral,
        icon: Icons.block_rounded,
      ),
    };
  }

  factory StatusChip.payment(PaymentStatus status) {
    return switch (status) {
      PaymentStatus.pending => StatusChip(
        label: status.label,
        color: AppStatusColors.pending,
        icon: Icons.hourglass_top_rounded,
      ),
      PaymentStatus.verified => StatusChip(
        label: status.label,
        color: AppStatusColors.verified,
        icon: Icons.verified_outlined,
      ),
      PaymentStatus.rejected => StatusChip(
        label: status.label,
        color: AppStatusColors.rejected,
        icon: Icons.cancel_outlined,
      ),
    };
  }

  factory StatusChip.paymentMethod(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.gcash => const StatusChip(
        label: 'GCash',
        color: AppStatusColors.inProgress,
        icon: Icons.account_balance_wallet_outlined,
      ),
      PaymentMethod.bank => const StatusChip(
        label: 'Bank transfer',
        color: AppStatusColors.bankTransfer,
        icon: Icons.account_balance_outlined,
      ),
      PaymentMethod.cash => const StatusChip(
        label: 'Cash',
        color: AppStatusColors.verified,
        icon: Icons.payments_outlined,
      ),
      PaymentMethod.online => const StatusChip(
        label: 'Online transfer',
        color: AppStatusColors.neutral,
        icon: Icons.receipt_long_outlined,
      ),
    };
  }

  factory StatusChip.maintenance(MaintenanceStatus status) {
    return switch (status) {
      MaintenanceStatus.pending => StatusChip(
        label: status.label,
        color: AppStatusColors.pending,
        icon: Icons.hourglass_top_rounded,
      ),
      MaintenanceStatus.inProgress => StatusChip(
        label: status.label,
        color: AppStatusColors.inProgress,
        icon: Icons.build_outlined,
      ),
      MaintenanceStatus.resolved => StatusChip(
        label: status.label,
        color: AppStatusColors.resolved,
        icon: Icons.check_circle_outline_rounded,
      ),
    };
  }

  final String label;
  final Color color;
  final IconData? icon;

  /// Resolves a readable text/icon color for the tinted chip background.
  static Color foregroundFor(Color color, Brightness brightness) {
    return AppStatusColors.foreground(color, brightness);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final foreground = AppStatusColors.foreground(color, brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppStatusColors.surface(color, brightness),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppStatusColors.border(color, brightness)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
