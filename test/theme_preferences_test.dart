import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/theme_preferences.dart';

class _MemoryThemeStore implements ThemeModeStore {
  _MemoryThemeStore([this.value]);

  String? value;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
    writes += 1;
  }
}

class _ThrowingThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => throw StateError('unavailable');

  @override
  Future<void> write(String value) async => throw StateError('unavailable');
}

void main() {
  group('ThemePreferences', () {
    test('defaults to system when nothing is stored', () async {
      final preferences = ThemePreferences(store: _MemoryThemeStore());

      await preferences.load();

      expect(preferences.themeMode, ThemeMode.system);
      expect(preferences.isLoaded, isTrue);
    });

    test('loads a saved light or dark choice', () async {
      final light = ThemePreferences(store: _MemoryThemeStore('light'));
      final dark = ThemePreferences(store: _MemoryThemeStore('dark'));

      await light.load();
      await dark.load();

      expect(light.themeMode, ThemeMode.light);
      expect(dark.themeMode, ThemeMode.dark);
    });

    test('treats an unknown stored value as system', () async {
      final preferences = ThemePreferences(store: _MemoryThemeStore('sepia'));

      await preferences.load();

      expect(preferences.themeMode, ThemeMode.system);
    });

    test('persists changes and restores them on the next launch', () async {
      final store = _MemoryThemeStore();
      final preferences = ThemePreferences(store: store);
      await preferences.load();

      await preferences.setThemeMode(ThemeMode.dark);
      expect(preferences.themeMode, ThemeMode.dark);
      expect(store.value, 'dark');
      expect(store.writes, 1);

      final restored = ThemePreferences(store: store);
      await restored.load();
      expect(restored.themeMode, ThemeMode.dark);
    });

    test('stays usable when secure storage is unavailable', () async {
      final preferences = ThemePreferences(store: _ThrowingThemeStore());

      await preferences.load();
      expect(preferences.themeMode, ThemeMode.system);

      await preferences.setThemeMode(ThemeMode.light);
      expect(preferences.themeMode, ThemeMode.light);
    });
  });
}
