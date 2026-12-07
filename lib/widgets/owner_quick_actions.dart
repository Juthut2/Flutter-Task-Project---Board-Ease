import 'package:material_ui/material_ui.dart';

import 'responsive_action_row.dart';

/// Primary dashboard shortcuts for adding a room and reviewing requests.
class OwnerQuickActions extends StatelessWidget {
  const OwnerQuickActions({
    super.key,
    required this.pendingRequests,
    required this.onAddRoom,
    required this.onOpenRequests,
  });

  final int pendingRequests;
  final VoidCallback onAddRoom;
  final VoidCallback onOpenRequests;

  @override
  Widget build(BuildContext context) {
    return ResponsiveActionRow(
      children: <Widget>[
        FilledButton.icon(
          onPressed: onAddRoom,
          icon: const Icon(Icons.add_home_rounded),
          label: const Text('Add room'),
        ),
        OutlinedButton.icon(
          onPressed: onOpenRequests,
          icon: const Icon(Icons.event_available_outlined),
          label: Text('Requests ($pendingRequests)'),
        ),
      ],
    );
  }
}
