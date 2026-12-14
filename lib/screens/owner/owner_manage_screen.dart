import 'package:material_ui/material_ui.dart';

import 'requests_hub_screen.dart';
import 'owner_reviews_screen.dart';
import 'tenants_screen.dart';

/// Owner "Manage" tab: reservation/payment/maintenance queues plus tenants.
class OwnerManageScreen extends StatefulWidget {
  const OwnerManageScreen({super.key});

  @override
  State<OwnerManageScreen> createState() => OwnerManageScreenState();
}

class OwnerManageScreenState extends State<OwnerManageScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final GlobalKey<RequestsHubScreenState> _requestsKey =
      GlobalKey<RequestsHubScreenState>();
  final GlobalKey<TenantsScreenState> _tenantsKey =
      GlobalKey<TenantsScreenState>();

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

  void showReservations() {
    _tabs.animateTo(0);
    _afterFrame(() => _requestsKey.currentState?.showReservations());
  }

  void showPayments() {
    _tabs.animateTo(0);
    _afterFrame(() => _requestsKey.currentState?.showPayments());
  }

  void showMaintenance() {
    _tabs.animateTo(0);
    _afterFrame(() => _requestsKey.currentState?.showMaintenance());
  }

  void showTenants({bool overdueOnly = false}) {
    _tabs.animateTo(1);
    _afterFrame(() => _tenantsKey.currentState?.setOverdueOnly(overdueOnly));
  }

  void _afterFrame(VoidCallback action) {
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
          tabs: const <Widget>[
            Tab(text: 'Requests'),
            Tab(text: 'Tenants'),
            Tab(text: 'Reviews'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: <Widget>[
              RequestsHubScreen(key: _requestsKey),
              TenantsScreen(key: _tenantsKey),
              const OwnerReviewsScreen(),
            ],
          ),
        ),
      ],
    );
  }
}
