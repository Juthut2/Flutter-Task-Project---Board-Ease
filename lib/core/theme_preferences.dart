import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

/// Storage abstraction for the theme choice.
///
/// Keeping this narrow makes the preference testable without a plugin channel
/// and keeps the secure-storage dependency out of the app widget.
abstract interface class ThemeModeStore {
  Future<String?> read();

  Future<void> write(String value);
}

/// Default store backed by [FlutterSecureStorage].
class SecureThemeModeStore implements ThemeModeStore {
  SecureThemeModeStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _themeModeKey = 'boardease_theme_mode';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _themeModeKey);

  @override
  Future<void> write(String value) =>
      _storage.write(key: _themeModeKey, value: value);
}

/// Persists the app-wide theme choice without coupling it to authentication.
class ThemePreferences extends ChangeNotifier {
  ThemePreferences({ThemeModeStore? store})
    : _store = store ?? SecureThemeModeStore();

  final ThemeModeStore _store;
  ThemeMode _themeMode = ThemeMode.system;
  bool _loaded = false;

  ThemeMode get themeMode => _themeMode;
  bool get isLoaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    try {
      final value = await _store.read();
      _themeMode = switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {
      _themeMode = ThemeMode.system;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      final value = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await _store.write(value);
    } catch (_) {
      // Keep the in-memory choice usable if secure storage is unavailable.
    }
  }
}
