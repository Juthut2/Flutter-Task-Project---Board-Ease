import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/boarding_house_provider.dart';
import '../admin/admin_shell.dart';
import '../owner/owner_house_form_screen.dart';
import '../owner/owner_shell.dart';
import '../tenant/tenant_shell.dart';
import 'login_screen.dart';
import 'splash_screen.dart';
import 'verify_email_screen.dart';

/// Routes based on the authenticated user's status and Firestore role.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    switch (auth.status) {
      case AuthStatus.unknown:
        return const SplashScreen();
      case AuthStatus.unauthenticated:
        return const LoginScreen();
      case AuthStatus.unverified:
        return const VerifyEmailScreen();
      case AuthStatus.authenticated:
        final user = auth.user;
        if (user == null) return const LoginScreen();
        if (user.isAdmin) return const AdminShell();
        return user.isOwner
            ? _OwnerGate(ownerId: user.uid)
            : const TenantShell();
    }
  }
}

/// Waits for the owner's boarding house, then routes to onboarding or the app.
class _OwnerGate extends StatelessWidget {
  const _OwnerGate({required this.ownerId});

  final String ownerId;

  @override
  Widget build(BuildContext context) {
    final houses = context.watch<BoardingHouseProvider>();
    if (!houses.isTracking(ownerId) || houses.isLoading) {
      return const SplashScreen();
    }

    final housesList = houses.houses;
    if (housesList.isEmpty) {
      // A read failure must not lock the owner out of the rest of the app.
      // The Account tab shows the error and a retry action instead.
      if (houses.errorMessage != null) return const OwnerShell();
      return OwnerHouseFormScreen(ownerId: ownerId, isOnboarding: true);
    }
    if (!housesList.any((house) => house.setupComplete)) {
      return OwnerHouseFormScreen(
        ownerId: ownerId,
        house: houses.house,
        isOnboarding: true,
      );
    }
    return const OwnerShell();
  }
}
