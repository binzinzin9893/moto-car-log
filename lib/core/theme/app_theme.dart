import 'package:material_ui/material_ui.dart';

/// App theme. Deliberately a different identity from Pantry Expiry
/// (deep slate-blue seed vs Pantry's green) — shared engineering, distinct
/// look per the team's Apple 4.1/4.3 discipline. Final brand color/icon
/// are still pending the owner's decision (spec section 7).
class AppTheme {
  const AppTheme._();

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1D4E6B),
      brightness: brightness,
    );

    return ThemeData(
      colorScheme: colorScheme,
      // Bundled in pubspec.yaml (assets/fonts). One font family for the
      // whole app so Vietnamese text renders with full diacritics
      // everywhere instead of depending on the device's stock font.
      fontFamily: 'BeVietnamPro',
      useMaterial3: true,
      scaffoldBackgroundColor: colorScheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
      ),
      listTileTheme: ListTileThemeData(iconColor: colorScheme.primary),
    );
  }
}
