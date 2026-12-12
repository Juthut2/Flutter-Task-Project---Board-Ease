import 'package:material_ui/material_ui.dart';

import 'responsive_action_row.dart';

/// Primary dashboard shortcuts with live counts for each review queue.
class OwnerQuickActions extends StatelessWidget {
  const OwnerQuickActions({
    super.key,
    required this.pendingReservations,
    required this.pendingPayments,
    required this.pendingMaintenance,
    required this.onAddRoom,
    required this.onReviewReservations,
    required this.onVerifyPayments,
    required this.onMaintenance,
  });

  final int pendingReservations;
  final int pendingPayments;
  final int pendingMaintenance;
  final VoidCallback onAddRoom;
  final VoidCallback onReviewReservations;
  final VoidCallback onVerifyPayments;
  final VoidCallback onMaintenance;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        ResponsiveActionRow(
          children: <Widget>[
            FilledButton.icon(
              onPressed: onAddRoom,
              icon: const Icon(Icons.add_home_rounded),
              label: const Text('Add room'),
            ),
            OutlinedButton.icon(
              onPressed: onReviewReservations,
              icon: const Icon(Icons.event_available_outlined),
              label: Text('Reservations ($pendingReservations)'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ResponsiveActionRow(
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: onVerifyPayments,
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text('Verify payments ($pendingPayments)'),
            ),
            OutlinedButton.icon(
              onPressed: onMaintenance,
              icon: const Icon(Icons.build_outlined),
              label: Text('Maintenance ($pendingMaintenance)'),
            ),
          ],
        ),
      ],
    );
  }
}
