import 'package:material_ui/material_ui.dart';

import 'maintenance_screen.dart';
import 'owner_payments_screen.dart';
import 'reservations_screen.dart';

/// Owner inbox grouping reservation, maintenance, and payment review queues.
class RequestsHubScreen extends StatelessWidget {
  const RequestsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Column(
        children: <Widget>[
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: const EdgeInsets.symmetric(horizontal: 16),
            tabs: const <Widget>[
              Tab(text: 'Reservations'),
              Tab(text: 'Maintenance'),
              Tab(text: 'Payments'),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: <Widget>[
                ReservationsScreen(),
                MaintenanceScreen(),
                OwnerPaymentsScreen(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
