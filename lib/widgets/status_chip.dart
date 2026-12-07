import 'package:material_ui/material_ui.dart';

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
        color: Color(0xFF137A5B),
        icon: Icons.check_circle_outline_rounded,
      ),
      RoomStatus.reserved => const StatusChip(
        label: 'Reserved',
        color: Color(0xFFB26A00),
        icon: Icons.schedule_rounded,
      ),
      RoomStatus.occupied => const StatusChip(
        label: 'Occupied',
        color: Color(0xFF2563EB),
        icon: Icons.person_outline_rounded,
      ),
    };
  }

  factory StatusChip.reservation(ReservationStatus status) {
    return switch (status) {
      ReservationStatus.pending => StatusChip(
        label: status.label,
        color: const Color(0xFFB26A00),
        icon: Icons.hourglass_top_rounded,
      ),
      ReservationStatus.approved => StatusChip(
        label: status.label,
        color: const Color(0xFF137A5B),
        icon: Icons.check_circle_outline_rounded,
      ),
      ReservationStatus.declined => StatusChip(
        label: status.label,
        color: const Color(0xFFB3261E),
        icon: Icons.cancel_outlined,
      ),
      ReservationStatus.cancelled => StatusChip(
        label: status.label,
        color: const Color(0xFF6B7280),
        icon: Icons.block_rounded,
      ),
    };
  }

  factory StatusChip.payment(PaymentStatus status) {
    return switch (status) {
      PaymentStatus.pending => StatusChip(
        label: status.label,
        color: const Color(0xFFB26A00),
        icon: Icons.hourglass_top_rounded,
      ),
      PaymentStatus.verified => StatusChip(
        label: status.label,
        color: const Color(0xFF137A5B),
        icon: Icons.verified_outlined,
      ),
      PaymentStatus.rejected => StatusChip(
        label: status.label,
        color: const Color(0xFFB3261E),
        icon: Icons.cancel_outlined,
      ),
    };
  }

  factory StatusChip.paymentMethod(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.gcash => const StatusChip(
        label: 'GCash',
        color: Color(0xFF2563EB),
        icon: Icons.account_balance_wallet_outlined,
      ),
      PaymentMethod.bank => const StatusChip(
        label: 'Bank transfer',
        color: Color(0xFF0F766E),
        icon: Icons.account_balance_outlined,
      ),
      PaymentMethod.cash => const StatusChip(
        label: 'Cash',
        color: Color(0xFF137A5B),
        icon: Icons.payments_outlined,
      ),
      PaymentMethod.online => const StatusChip(
        label: 'Online transfer',
        color: Color(0xFF6B7280),
        icon: Icons.receipt_long_outlined,
      ),
    };
  }

  factory StatusChip.maintenance(MaintenanceStatus status) {
    return switch (status) {
      MaintenanceStatus.pending => StatusChip(
        label: status.label,
        color: const Color(0xFFB26A00),
        icon: Icons.hourglass_top_rounded,
      ),
      MaintenanceStatus.inProgress => StatusChip(
        label: status.label,
        color: const Color(0xFF2563EB),
        icon: Icons.build_outlined,
      ),
      MaintenanceStatus.resolved => StatusChip(
        label: status.label,
        color: const Color(0xFF137A5B),
        icon: Icons.check_circle_outline_rounded,
      ),
    };
  }

  final String label;
  final Color color;
  final IconData? icon;

  /// Resolves a readable text/icon color for the tinted chip background.
  ///
  /// The supplied status colors sit on a light tint, which lowers contrast.
  /// Darkening them on light surfaces (and lightening them on dark surfaces)
  /// keeps labels legible without changing the recognizable tint.
  static Color foregroundFor(Color color, Brightness brightness) {
    return brightness == Brightness.dark
        ? Color.lerp(color, Colors.white, 0.22)!
        : Color.lerp(color, Colors.black, 0.22)!;
  }

  @override
  Widget build(BuildContext context) {
    final foreground = foregroundFor(color, Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: foreground.withValues(alpha: 0.28)),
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
