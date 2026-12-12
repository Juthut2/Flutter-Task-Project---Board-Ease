import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants.dart';
import 'core/theme.dart';
import 'providers/auth_provider.dart';
import 'providers/boarding_house_provider.dart';
import 'providers/maintenance_provider.dart';
import 'providers/payments_provider.dart';
import 'providers/reservations_provider.dart';
import 'providers/rooms_provider.dart';
import 'providers/tenant_houses_provider.dart';
import 'providers/tenant_maintenance_provider.dart';
import 'providers/tenant_payments_provider.dart';
import 'providers/tenant_reservations_provider.dart';
import 'providers/tenant_rooms_provider.dart';
import 'providers/tenants_provider.dart';
import 'screens/auth/auth_gate.dart';
import 'widgets/session_guard.dart';

class BoardEaseApp extends StatefulWidget {
  const BoardEaseApp({super.key});

  @override
  State<BoardEaseApp> createState() => _BoardEaseAppState();
}

class _BoardEaseAppState extends State<BoardEaseApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider()..initialize(),
        ),
        ChangeNotifierProvider<RoomsProvider>(create: (_) => RoomsProvider()),
        ChangeNotifierProvider<ReservationsProvider>(
          create: (_) => ReservationsProvider(),
        ),
        ChangeNotifierProvider<PaymentsProvider>(
          create: (_) => PaymentsProvider(),
        ),
        ChangeNotifierProxyProvider<RoomsProvider, TenantsProvider>(
          create: (_) => TenantsProvider(),
          update: (_, rooms, tenants) {
            final directory = tenants ?? TenantsProvider();
            directory.syncFromRooms(rooms.rooms);
            return directory;
          },
        ),
        ChangeNotifierProvider<MaintenanceProvider>(
          create: (_) => MaintenanceProvider(),
        ),
        ChangeNotifierProxyProvider<AuthProvider, BoardingHouseProvider>(
          lazy: false,
          create: (_) => BoardingHouseProvider(),
          update: (_, auth, provider) {
            final houses = provider ?? BoardingHouseProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              houses.syncWithUser(auth.user);
            });
            return houses;
          },
        ),
        ChangeNotifierProvider<TenantRoomsProvider>(
          create: (_) => TenantRoomsProvider(),
        ),
        ChangeNotifierProvider<TenantHousesProvider>(
          create: (_) => TenantHousesProvider(),
        ),
        ChangeNotifierProxyProvider<AuthProvider, TenantReservationsProvider>(
          lazy: false,
          create: (_) => TenantReservationsProvider(),
          update: (_, auth, provider) {
            final reservations = provider ?? TenantReservationsProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              reservations.syncWithUser(auth.user);
            });
            return reservations;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, TenantPaymentsProvider>(
          lazy: false,
          create: (_) => TenantPaymentsProvider(),
          update: (_, auth, provider) {
            final payments = provider ?? TenantPaymentsProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              payments.syncWithUser(auth.user);
            });
            return payments;
          },
        ),
        ChangeNotifierProxyProvider<AuthProvider, TenantMaintenanceProvider>(
          lazy: false,
          create: (_) => TenantMaintenanceProvider(),
          update: (_, auth, provider) {
            final requests = provider ?? TenantMaintenanceProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              requests.syncWithUser(auth.user);
            });
            return requests;
          },
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        home: const AuthGate(),
        builder: (context, child) => SessionGuard(
          navigatorKey: _navigatorKey,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
