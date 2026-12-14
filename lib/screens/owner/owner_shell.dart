import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/room.dart';
import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../../providers/maintenance_provider.dart';
import '../../providers/payments_provider.dart';
import '../../providers/reservations_provider.dart';
import '../../providers/rooms_provider.dart';
import '../../providers/tenants_provider.dart';
import '../../widgets/app_navigation_bar.dart';
import '../../widgets/user_avatar.dart';
import '../shared/account_screen.dart';
import 'overdue_tenants_screen.dart';
import 'owner_dashboard_screen.dart';
import 'owner_finance_screen.dart';
import 'owner_manage_screen.dart';
import 'rooms_screen.dart';

class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key});

  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _index = 0;
  late final RoomsProvider _rooms;
  late final ReservationsProvider _reservations;
  late final PaymentsProvider _payments;
  late final MaintenanceProvider _maintenance;
  late final BoardingHouseProvider _houses;
  late final List<Widget> _tabs;
  final GlobalKey<RoomsScreenState> _roomsKey = GlobalKey<RoomsScreenState>();
  final GlobalKey<OwnerManageScreenState> _manageKey =
      GlobalKey<OwnerManageScreenState>();
  String? _boundHouseId;
  String? _boundOwnerId;

  static const List<String> _titles = <String>[
    'Dashboard',
    'Rooms',
    'Finance',
    'Manage',
    'Account',
  ];

  @override
  void initState() {
    super.initState();
    _rooms = context.read<RoomsProvider>();
    _reservations = context.read<ReservationsProvider>();
    _payments = context.read<PaymentsProvider>();
    _maintenance = context.read<MaintenanceProvider>();
    _houses = context.read<BoardingHouseProvider>();
    _houses.addListener(_onHousesChanged);
    // Never show a previous owner's directory while the new room stream loads.
    context.read<TenantsProvider>().reset();
    _tabs = <Widget>[
      OwnerDashboardScreen(
        onOpenRooms: () => _showRooms(),
        onOpenAvailableRooms: () => _showRooms(status: RoomStatus.available),
        onOpenTenants: () => _showTenants(),
        onOpenOverdue: _showOverdue,
        onOpenPendingRequests: _showPendingRequests,
        onOpenAccount: () => _select(4),
        onVerifyPayments: _showPayments,
        onMaintenance: _showMaintenance,
      ),
      RoomsScreen(key: _roomsKey),
      const OwnerFinanceScreen(embedded: true),
      OwnerManageScreen(key: _manageKey),
      const AccountScreen(),
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _bindSelectedHouse();
    });
  }

  @override
  void dispose() {
    _houses.removeListener(_onHousesChanged);
    _rooms.stop();
    _reservations.stop();
    _payments.stop();
    _maintenance.stop();
    super.dispose();
  }

  void _onHousesChanged() {
    if (mounted) _bindSelectedHouse();
  }

  /// Re-subscribes every owner stream to the selected house.
  void _bindSelectedHouse() {
    final houseId = _houses.selectedHouseId;
    if (houseId == null) {
      if (_boundHouseId != null) {
        _boundHouseId = null;
        _boundOwnerId = null;
        _rooms.stop();
        _reservations.stop();
        _payments.stop();
        _maintenance.stop();
      }
      return;
    }
    final ownerId = context.read<AuthProvider>().user?.uid ?? '';
    if (ownerId.isEmpty) return;
    if (houseId == _boundHouseId && ownerId == _boundOwnerId) return;
    _boundHouseId = houseId;
    _boundOwnerId = ownerId;
    _rooms.watchHouse(houseId);
    _reservations.watchHouse(houseId, ownerId: ownerId);
    _payments.watchHouse(houseId, ownerId: ownerId);
    _maintenance.watchHouse(houseId, ownerId: ownerId);
  }

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  void _showRooms({RoomStatus? status}) {
    _roomsKey.currentState?.setStatusFilter(status);
    _select(1);
  }

  void _showTenants({bool overdueOnly = false}) {
    _manageKey.currentState?.showTenants(overdueOnly: overdueOnly);
    _select(3);
  }

  void _showPendingRequests() {
    _manageKey.currentState?.showReservations();
    _select(3);
  }

  void _showPayments() {
    _manageKey.currentState?.showPayments();
    _select(3);
  }

  void _showMaintenance() {
    _manageKey.currentState?.showMaintenance();
    _select(3);
  }

  void _showOverdue() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const OverdueTenantsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final roomsProvider = context.watch<RoomsProvider>();
    final rooms = roomsProvider.rooms;
    final roomIds = rooms.map((room) => room.id).toSet();
    final reservationsProvider = context.watch<ReservationsProvider>();
    final maintenanceProvider = context.watch<MaintenanceProvider>();
    final paymentsProvider = context.watch<PaymentsProvider>();
    final pendingReservations = reservationsProvider.pendingCount(rooms);
    final pendingMaintenance = maintenanceProvider.pendingCountFor(roomIds);
    final pendingPayments = paymentsProvider.pendingCountFor(roomIds);
    final pending = pendingReservations + pendingMaintenance + pendingPayments;
    // A failed stream must not look like "zero pending work". Show an alert
    // badge until the owner can retry from the Manage screen.
    final countsFailed =
        roomsProvider.errorMessage != null ||
        reservationsProvider.errorMessage != null ||
        maintenanceProvider.errorMessage != null ||
        paymentsProvider.errorMessage != null;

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
        destinations: <NavigationDestination>[
          const NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.home_work_outlined),
            selectedIcon: Icon(Icons.home_work_rounded),
            label: 'Rooms',
          ),
          const NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet_rounded),
            label: 'Finance',
          ),
          NavigationDestination(
            icon: _ManageIcon(
              failed: countsFailed,
              count: pending,
              selected: false,
            ),
            selectedIcon: _ManageIcon(
              failed: countsFailed,
              count: pending,
              selected: true,
            ),
            label: 'Manage',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}

class _ManageIcon extends StatelessWidget {
  const _ManageIcon({
    required this.failed,
    required this.count,
    required this.selected,
  });

  final bool failed;
  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(selected ? Icons.inbox_rounded : Icons.inbox_outlined);
    final badgeKey = Key(
      selected ? 'manage-badge-total-selected' : 'manage-badge-total',
    );
    if (failed) {
      return Tooltip(
        message: 'Some request counts could not be loaded',
        child: Badge(key: badgeKey, label: const Text('!'), child: icon),
      );
    }
    return Badge.count(
      key: badgeKey,
      count: count,
      isLabelVisible: count > 0,
      child: icon,
    );
  }
}
