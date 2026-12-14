import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';
import 'package:rosalada_project_board_ease/core/theme_preferences.dart';
import 'package:rosalada_project_board_ease/models/app_user.dart';
import 'package:rosalada_project_board_ease/providers/auth_provider.dart';
import 'package:rosalada_project_board_ease/screens/shared/profile_view.dart';

class _MemoryThemeStore implements ThemeModeStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class _FakeAuth extends AuthProvider {
  _FakeAuth(this._user);

  final AppUser _user;

  @override
  AppUser? get user => _user;

  @override
  AuthStatus get status => AuthStatus.authenticated;
}

void main() {
  final tenant = AppUser(
    uid: 'tenant-1',
    name: 'Alexandra Longtenantname Sample',
    email: 'tenant@example.com',
    phone: '09171234567',
    role: UserRole.tenant,
    createdAt: DateTime(2026),
    gender: 'female',
    birthday: DateTime(2000, 1, 1),
  );

  testWidgets('appearance control switches the app theme and persists it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _MemoryThemeStore();
    final preferences = ThemePreferences(store: store);
    await preferences.load();

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemePreferences>.value(
        value: preferences,
        child: ChangeNotifierProvider<AuthProvider>.value(
          value: _FakeAuth(tenant),
          child: AnimatedBuilder(
            animation: preferences,
            builder: (context, _) => MaterialApp(
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: preferences.themeMode,
              home: const Scaffold(body: ProfileView()),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );

    await tester.tap(find.byKey(const Key('appearance-theme-dark')));
    await tester.pumpAndSettle();

    expect(preferences.themeMode, ThemeMode.dark);
    expect(store.value, 'dark');
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('appearance-theme-light')));
    await tester.pumpAndSettle();

    expect(preferences.themeMode, ThemeMode.light);
    expect(store.value, 'light');
    expect(tester.takeException(), isNull);
  });

  testWidgets('appearance choices fit a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final preferences = ThemePreferences(store: _MemoryThemeStore());

    await tester.pumpWidget(
      ChangeNotifierProvider<ThemePreferences>.value(
        value: preferences,
        child: ChangeNotifierProvider<AuthProvider>.value(
          value: _FakeAuth(tenant),
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: ProfileView()),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('appearance-theme-selector')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
