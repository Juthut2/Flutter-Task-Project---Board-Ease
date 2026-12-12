import 'package:material_ui/material_ui.dart';

import 'maintenance_screen.dart';
import 'owner_payments_screen.dart';
import 'reservations_screen.dart';

/// Owner inbox grouping reservation, maintenance, and payment review queues.
class RequestsHubScreen extends StatefulWidget {
  const RequestsHubScreen({super.key});

  @override
  State<RequestsHubScreen> createState() => RequestsHubScreenState();
}

class RequestsHubScreenState extends State<RequestsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final GlobalKey<ReservationsScreenState> _reservationsKey =
      GlobalKey<ReservationsScreenState>();
  final GlobalKey<MaintenanceScreenState> _maintenanceKey =
      GlobalKey<MaintenanceScreenState>();
  final GlobalKey<OwnerPaymentsScreenState> _paymentsKey =
      GlobalKey<OwnerPaymentsScreenState>();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Opens the reservation queue and forces the pending-only filter.
  void showReservations() {
    _tabs.animateTo(0);
    _afterTab(() => _reservationsKey.currentState?.showPending());
  }

  /// Opens the maintenance queue and forces the pending filter.
  void showMaintenance() {
    _tabs.animateTo(1);
    _afterTab(() => _maintenanceKey.currentState?.showPending());
  }

  /// Opens the payment review queue and forces the pending filter.
  void showPayments() {
    _tabs.animateTo(2);
    _afterTab(() => _paymentsKey.currentState?.showPending());
  }

  void _afterTab(VoidCallback action) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelPadding: const EdgeInsets.symmetric(horizontal: 16),
          tabs: const <Widget>[
            Tab(text: 'Reservations'),
            Tab(text: 'Maintenance'),
            Tab(text: 'Payments'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              ReservationsScreen(key: _reservationsKey),
              MaintenanceScreen(key: _maintenanceKey),
              OwnerPaymentsScreen(key: _paymentsKey),
            ],
          ),
        ),
      ],
    );
  }
}
