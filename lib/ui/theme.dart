import 'package:flutter/material.dart';

/// Blue palette from the new 4-screen reference: blue header, soft
/// blue page background, white cards, blue primary buttons. Small
/// text stays dark blue for readability on white.
///
/// Dark mode keeps the same blue accent, but every surface and
/// text colour comes from the dark [ColorScheme]: dark cards with
/// light text. No screen may paint a fixed light surface or a
/// fixed light-mode text colour, or dark-mode text becomes
/// unreadable. Use [inkOf], [mutedOf], [tileTintOf],
/// [tileTextOf] and [dangerOf] instead of the fixed constants
/// when a colour is used for text or for a surface behind text.
class RanTheme {
  static const accent = Color(0xFF2C7BE5);
  static const accentDark = Color(0xFF0B3D91);
  static const headerBlue = Color(0xFF1E6FD9);
  static const bg = Color(0xFFEAF3FF);
  static const ink = Color(0xFF10233F);
  static const muted = Color(0xFF5A6B84);
  static const green = Color(0xFF2E9E5B);
  static const amber = Color(0xFFE8A317);
  static const blue = Color(0xFF2E7DE1);
  static const scarlet = Color(0xFFEB2E33);

  // Dark-mode surfaces and text. Each pair keeps at least 4.5:1
  // contrast for body text; see test/theme_contrast_test.dart.
  static const darkBg = Color(0xFF0E141D);
  static const darkSurface = Color(0xFF182230);
  static const darkSurfaceVariant = Color(0xFF1F2C3E);
  static const darkInk = Color(0xFFEDF2F7);
  static const darkMuted = Color(0xFFA9B7CC);
  static const darkTileTint = Color(0xFF1E2F47);
  static const darkTileText = Color(0xFF8FBDF5);
  static const darkDanger = Color(0xFFFF7A7E);
  static const darkBorder = Color(0xFF2C3A4E);

  static const lightTileTint = Color(0xFFEAF3FF);
  static const lightBorder = Color(0xFFD9E6F7);

  /// Main text colour for the current brightness.
  static Color inkOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkInk : ink;

  /// Secondary text colour for the current brightness.
  static Color mutedOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkMuted : muted;

  /// Tinted tile behind an accent icon, for the current brightness.
  static Color tileTintOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTileTint
      : lightTileTint;

  /// Text or icon colour on [tileTintOf], for the current brightness.
  static Color tileTextOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTileText
      : accentDark;

  /// Error and danger text colour for the current brightness.
  static Color dangerOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkDanger : scarlet;

  /// WCAG contrast ratio between two colours, from 1 to 21.
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final high = la > lb ? la : lb;
    final low = la > lb ? lb : la;
    return (high + 0.05) / (low + 0.05);
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      surface: Colors.white,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerHighest: lightTileTint,
      outlineVariant: lightBorder,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      useMaterial3: true,
      cardTheme: const CardThemeData(color: Colors.white),
      appBarTheme: const AppBarTheme(
        backgroundColor: headerBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD9E6F7)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFD9E6F7)),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: ink),
        bodyLarge: TextStyle(color: ink),
        bodySmall: TextStyle(color: muted),
        titleMedium: TextStyle(color: ink),
        titleLarge: TextStyle(color: ink),
      ),
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
      primary: const Color(0xFF6FA8F2),
      onPrimary: const Color(0xFF0B1E33),
      surface: darkSurface,
      onSurface: darkInk,
      onSurfaceVariant: darkMuted,
      surfaceContainer: darkSurfaceVariant,
      surfaceContainerHighest: darkTileTint,
      outlineVariant: darkBorder,
    );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: darkBg,
      useMaterial3: true,
      cardTheme: const CardThemeData(color: darkSurface),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0F2A52),
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: Colors.white,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkSurfaceVariant,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: darkBorder),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: darkInk),
        bodyLarge: TextStyle(color: darkInk),
        bodySmall: TextStyle(color: darkMuted),
        titleMedium: TextStyle(color: darkInk),
        titleLarge: TextStyle(color: darkInk),
      ),
      dialogTheme: const DialogThemeData(backgroundColor: darkSurface),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
      ),
    );
  }
}
