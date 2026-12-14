import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/constants.dart';
import 'core/theme.dart';
import 'core/theme_preferences.dart';
import 'providers/admin_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/boarding_house_provider.dart';
import 'providers/maintenance_provider.dart';
import 'providers/payments_provider.dart';
import 'providers/reservations_provider.dart';
import 'providers/reviews_provider.dart';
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
  final ThemePreferences _themePreferences = ThemePreferences();

  @override
  void initState() {
    super.initState();
    _themePreferences.addListener(_onThemeChanged);
    _themePreferences.load();
  }

  @override
  void dispose() {
    _themePreferences.removeListener(_onThemeChanged);
    _themePreferences.dispose();
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemePreferences>.value(
          value: _themePreferences,
        ),
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider()..initialize(),
        ),
        ChangeNotifierProvider<RoomsProvider>(create: (_) => RoomsProvider()),
        ChangeNotifierProvider<AdminProvider>(create: (_) => AdminProvider()),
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
        ChangeNotifierProxyProvider<AuthProvider, ReviewsProvider>(
          lazy: false,
          create: (_) => ReviewsProvider(),
          update: (_, auth, provider) {
            final reviews = provider ?? ReviewsProvider();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              reviews.syncWithUser(auth.user);
            });
            return reviews;
          },
        ),
      ],
      child: MaterialApp(
        title: AppConstants.appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: _navigatorKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: _themePreferences.themeMode,
        home: const AuthGate(),
        builder: (context, child) => SessionGuard(
          navigatorKey: _navigatorKey,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}
