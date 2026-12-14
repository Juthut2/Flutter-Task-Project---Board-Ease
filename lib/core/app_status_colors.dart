import 'package:material_ui/material_ui.dart';

/// Central BoardEase status palette.
///
/// The base colours keep their recognizable hue in both themes. Widgets should
/// use [foreground] and [surface] so labels stay legible on light and dark
/// backgrounds instead of painting the raw colour as text.
abstract final class AppStatusColors {
  static const Color pending = Color(0xFFB26A00);
  static const Color verified = Color(0xFF137A5B);
  static const Color rejected = Color(0xFFB3261E);
  static const Color overdue = Color(0xFFB3261E);
  static const Color inProgress = Color(0xFF2563EB);
  static const Color resolved = Color(0xFF137A5B);
  static const Color neutral = Color(0xFF6B7280);
  static const Color bankTransfer = Color(0xFF0F766E);

  /// Warm accent used for ratings and non-status highlights.
  static const Color warmAccent = Color(0xFFF59E0B);

  // Finance chart series. Light-theme values are deep, dark-theme values are
  // lifted so the two series stay distinct and legible on either surface.
  static const Color cashLight = Color(0xFF0E7C66);
  static const Color cashDark = Color(0xFF75D4BA);
  static const Color coverageLight = Color(0xFF51585A);
  static const Color coverageDark = Color(0xFFB7C0BE);
  static const Color moveInLight = Color(0xFF6D28D9);
  static const Color moveInDark = Color(0xFFC4B5FD);

  /// Readable text/icon colour for a tinted status surface.
  static Color foreground(Color color, Brightness brightness) {
    return brightness == Brightness.dark
        ? Color.lerp(color, Colors.white, 0.32)!
        : Color.lerp(color, Colors.black, 0.24)!;
  }

  /// Low-emphasis tint behind a status label.
  static Color surface(Color color, Brightness brightness) {
    return color.withValues(alpha: brightness == Brightness.dark ? 0.22 : 0.12);
  }

  /// Border colour for a tinted status surface.
  static Color border(Color color, Brightness brightness) {
    return foreground(color, brightness).withValues(alpha: 0.32);
  }
}
