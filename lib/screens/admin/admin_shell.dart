import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/app_navigation_bar.dart';
import '../../widgets/user_avatar.dart';
import '../shared/account_screen.dart';
import 'admin_overview_screen.dart';
import 'admin_payments_screen.dart';
import 'admin_people_screen.dart';
import 'admin_properties_screen.dart';
import 'admin_reviews_screen.dart';

/// Separate administrator shell for platform monitoring.
///
/// Admin accounts never share the owner or tenant navigation. This shell is
/// read-only: it lists platform activity and links to account settings.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;
  late final AdminProvider _admin;

  static const List<String> _titles = <String>[
    'Administration',
    'People',
    'Properties',
    'Payments',
    'Reviews',
  ];

  @override
  void initState() {
    super.initState();
    _admin = context.read<AdminProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _admin.start();
    });
  }

  @override
  void dispose() {
    _admin.stop();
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
                  message: 'Account',
                  child: UserAvatar(
                    name: user.name,
                    photoUrl: user.photoUrl,
                    radius: 16,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AccountScreen(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      body: IndexedStack(
        index: _index,
        children: const <Widget>[
          AdminOverviewScreen(),
          AdminPeopleScreen(),
          AdminPropertiesScreen(),
          AdminPaymentsScreen(),
          AdminReviewsScreen(),
        ],
      ),
      bottomNavigationBar: AppNavigationBar(
        selectedIndex: _index,
        onSelected: _select,
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard_rounded),
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'People',
          ),
          NavigationDestination(
            icon: Icon(Icons.apartment_outlined),
            selectedIcon: Icon(Icons.apartment_rounded),
            label: 'Places',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Money',
          ),
          NavigationDestination(
            icon: Icon(Icons.star_outline_rounded),
            selectedIcon: Icon(Icons.star_rounded),
            label: 'Reviews',
          ),
        ],
      ),
    );
  }
}
