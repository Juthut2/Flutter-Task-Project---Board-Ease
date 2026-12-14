import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosalada_project_board_ease/core/app_status_colors.dart';
import 'package:rosalada_project_board_ease/core/theme.dart';

double _contrastRatio(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  final lighter = first > second ? first : second;
  final darker = first > second ? second : first;
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('BoardEase theme', () {
    test('keeps the green identity and a warm secondary accent', () {
      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        expect(theme.useMaterial3, isTrue);
        expect(theme.colorScheme.primary, isNotNull);
        expect(theme.colorScheme.secondary, const Color(0xFFE0A33A));
      }
    });

    test('secondary accent text is readable in both themes', () {
      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        expect(
          _contrastRatio(
            theme.colorScheme.secondary,
            theme.colorScheme.onSecondary,
          ),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('finance chart series stay readable on both themes', () {
      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        final dark = theme.brightness == Brightness.dark;
        final cash = dark
            ? AppStatusColors.cashDark
            : AppStatusColors.cashLight;
        final coverage = dark
            ? AppStatusColors.coverageDark
            : AppStatusColors.coverageLight;
        expect(cash, isNot(coverage));
        expect(
          _contrastRatio(cash, theme.colorScheme.surface),
          greaterThanOrEqualTo(3),
        );
        expect(
          _contrastRatio(coverage, theme.colorScheme.surface),
          greaterThanOrEqualTo(3),
        );
      }
    });

    test('status chips stay legible on their tinted surfaces', () {
      const statuses = <Color>[
        AppStatusColors.pending,
        AppStatusColors.verified,
        AppStatusColors.rejected,
        AppStatusColors.overdue,
        AppStatusColors.inProgress,
        AppStatusColors.resolved,
        AppStatusColors.neutral,
      ];

      for (final theme in <ThemeData>[AppTheme.light, AppTheme.dark]) {
        final brightness = theme.brightness;
        for (final status in statuses) {
          final surface = Color.alphaBlend(
            AppStatusColors.surface(status, brightness),
            theme.colorScheme.surface,
          );
          final foreground = AppStatusColors.foreground(status, brightness);
          expect(
            _contrastRatio(foreground, surface),
            greaterThanOrEqualTo(4.5),
            reason: 'Status $status failed contrast in $brightness',
          );
        }
      }
    });
  });
}
