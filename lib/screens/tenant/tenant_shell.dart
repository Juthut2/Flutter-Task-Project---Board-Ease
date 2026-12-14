import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/tenant_houses_provider.dart';
import '../../providers/tenant_reservations_provider.dart';
import '../../providers/tenant_rooms_provider.dart';
import '../../widgets/app_navigation_bar.dart';
import '../../widgets/user_avatar.dart';
import '../shared/account_screen.dart';
import 'browse_houses_screen.dart';
import 'my_rental_screen.dart';
import 'payments_screen.dart';
import 'tenant_maintenance_screen.dart';

class TenantShell extends StatefulWidget {
  const TenantShell({super.key});

  @override
  State<TenantShell> createState() => _TenantShellState();
}

class _TenantShellState extends State<TenantShell> {
  int _index = 0;
  late final TenantRoomsProvider _rooms;
  late final TenantHousesProvider _houses;
  late final TenantReservationsProvider _reservations;
  late final List<Widget> _tabs;

  static const List<String> _titles = <String>[
    'Browse houses',
    'My rental',
    'Payments',
    'Maintenance',
    'Account',
  ];

  @override
  void initState() {
    super.initState();
    _rooms = context.read<TenantRoomsProvider>();
    _houses = context.read<TenantHousesProvider>();
    _reservations = context.read<TenantReservationsProvider>();
    _tabs = <Widget>[
      const BrowseHousesScreen(),
      MyRentalScreen(
        onBrowse: () => _select(0),
        onOpenPayments: () => _select(2),
      ),
      TenantPaymentsScreen(onBrowse: () => _select(0)),
      TenantMaintenanceScreen(onBrowse: () => _select(0)),
      const AccountScreen(),
    ];
    // Payments and maintenance are bound to AuthProvider through
    // ChangeNotifierProxyProvider in app.dart, so they re-subscribe for the
    // signed-in tenant automatically.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = context.read<AuthProvider>().user;
      if (user == null) return;
      _rooms.watchAll(tenantId: user.uid);
      _houses.watchAll();
      _reservations.watchMine(user.uid);
    });
  }

  @override
  void dispose() {
    _rooms.stop();
    _houses.stop();
    _reservations.stop();
    super.dispose();
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: <Widget>[
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Tooltip(
                  message: 'Profile',
                  child: UserAvatar(
                    name: user.name,
                    photoUrl: user.photoUrl,
                    radius: 16,
                    onTap: () => _select(4),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: _index,
        onSelected: _select,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.search_rounded),
            selectedIcon: Icon(Icons.search_rounded),
            label: 'Browse',
          ),
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Rental',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Payments',
          ),
          NavigationDestination(
            icon: Icon(Icons.build_outlined),
            selectedIcon: Icon(Icons.build_rounded),
            label: 'Repairs',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}
