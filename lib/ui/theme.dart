import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// iOS-style frosted glass design. Every screen sits on one soft
/// gradient backdrop (see [GlassBackdrop]); cards, inputs, dialogs
/// and the bottom bar are translucent surfaces with a bright rim
/// and a soft shadow, so the gradient shows through like frosted
/// glass. Text colours are chosen against the composited card
/// surface, not against the raw gradient, so body text keeps at
/// least 4.5:1 contrast in both modes; see
/// test/theme_contrast_test.dart.
///
/// No screen may paint a fixed opaque light surface or a fixed
/// light-mode text colour, or dark-mode text becomes unreadable.
/// Use [inkOf], [mutedOf], [tileTintOf], [tileTextOf],
/// [dangerOf] and [glassDecoration] instead of the fixed
/// constants when a colour is used for text or for a surface
/// behind text.
class RanTheme {
  static const accent = Color(0xFF2C7BE5);
  static const accentDark = Color(0xFF0B3D91);
  static const headerBlue = Color(0xFF1E6FD9);
  static const ink = Color(0xFF10233F);
  static const muted = Color(0xFF4A5C74);
  static const green = Color(0xFF2E9E5B);
  static const amber = Color(0xFFE8A317);
  static const blue = Color(0xFF2E7DE1);
  static const scarlet = Color(0xFFD9262C);

  /// Gradient backdrop stops, light mode: soft blue at the top
  /// fading to near-white at the bottom.
  static const lightGradientTop = Color(0xFFD8E8FA);
  static const lightGradientBottom = Color(0xFFF4F8FE);

  /// Gradient backdrop stops, dark mode: deep navy fading to a
  /// slightly lighter navy.
  static const darkGradientTop = Color(0xFF0A1222);
  static const darkGradientBottom = Color(0xFF132238);

  /// Opaque fallbacks for Material widgets that need a solid
  /// surface (menus, dropdowns, snackbars). These are the
  /// composited glass colours, never painted as page background.
  static const lightSurface = Color(0xFFF2F7FD);
  static const darkSurface = Color(0xFF16233A);
  static const darkSurfaceVariant = Color(0xFF1F2C3E);
  static const darkInk = Color(0xFFEDF2F7);
  static const darkMuted = Color(0xFFA9B7CC);
  static const darkTileTint = Color(0xFF1E2F47);
  static const darkTileText = Color(0xFF8FBDF5);
  static const darkDanger = Color(0xFFFF7A7E);
  static const darkBorder = Color(0xFF2C3A4E);

  /// Lighter success and warning colours for dark glass: the
  /// base green and amber read below 4.5:1 against the dark
  /// gradient, these read above 7:1.
  static const darkGreen = Color(0xFF4ADE80);
  static const darkAmber = Color(0xFFFBBF24);

  static const lightTileTint = Color(0xFFEAF3FF);
  static const lightBorder = Color(0xFFD9E6F7);

  /// Frosted glass fill for the current brightness.
  static Color glassFillOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0x17FFFFFF)
      : const Color(0x9EFFFFFF);

  /// Bright rim around a glass surface, for the current brightness.
  static Color glassBorderOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0x29FFFFFF)
      : const Color(0xCCFFFFFF);

  /// Soft shadow under a glass surface, for the current brightness.
  static Color glassShadowOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const Color(0x4D000000)
      : const Color(0x140F2B46);

  /// The full glass surface decoration: translucent fill, bright
  /// rim, soft shadow, large iOS-style radius.
  static BoxDecoration glassDecoration(
    BuildContext context, {
    double radius = 20,
  }) {
    return BoxDecoration(
      color: glassFillOf(context),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: glassBorderOf(context), width: 1),
      boxShadow: [
        BoxShadow(
          color: glassShadowOf(context),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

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

  /// Success text colour for the current brightness.
  static Color successOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkGreen : green;

  /// Warning text colour for the current brightness.
  static Color warningOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkAmber : amber;

  /// WCAG contrast ratio between two colours, from 1 to 21.
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final high = la > lb ? la : lb;
    final low = la > lb ? lb : la;
    return (high + 0.05) / (low + 0.05);
  }

  /// A translucent colour composited over an opaque backdrop, the
  /// way it actually appears on screen. Used by the contrast
  /// tests to check text against real glass surfaces.
  static Color compositeOver(Color foreground, Color backdrop) {
    final a = foreground.a;
    return Color.from(
      alpha: 1,
      red: foreground.r * a + backdrop.r * (1 - a),
      green: foreground.g * a + backdrop.g * (1 - a),
      blue: foreground.b * a + backdrop.b * (1 - a),
    );
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      surface: lightSurface,
      onSurface: ink,
      onSurfaceVariant: muted,
      surfaceContainerHighest: lightTileTint,
      outlineVariant: lightBorder,
    );
    return ThemeData(
      colorScheme: scheme,
      // Transparent so the GlassBackdrop gradient shows through.
      scaffoldBackgroundColor: Colors.transparent,
      useMaterial3: true,
      cardTheme: const CardThemeData(color: lightSurface),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: ink),
        systemOverlayStyle: SystemUiOverlayStyle.dark,
      ),
      bottomAppBarTheme: const BottomAppBarThemeData(color: Colors.transparent),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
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
        fillColor: const Color(0xA6FFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xCCFFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xCCFFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xF5FFFFFF),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xF5FFFFFF),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF1B2A44),
        contentTextStyle: TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        behavior: SnackBarBehavior.floating,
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
      scaffoldBackgroundColor: Colors.transparent,
      useMaterial3: true,
      cardTheme: const CardThemeData(color: darkSurface),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: darkInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: darkInk,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        iconTheme: IconThemeData(color: darkInk),
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      bottomAppBarTheme: const BottomAppBarThemeData(color: Colors.transparent),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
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
        fillColor: const Color(0x14FFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0x29FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0x29FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF6FA8F2), width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xF71A2942),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xF71A2942),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: Color(0xFF1B2A44),
        contentTextStyle: TextStyle(color: Colors.white),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: darkInk),
        bodyLarge: TextStyle(color: darkInk),
        bodySmall: TextStyle(color: darkMuted),
        titleMedium: TextStyle(color: darkInk),
        titleLarge: TextStyle(color: darkInk),
      ),
    );
  }
}

/// The single gradient backdrop behind the whole app. Screens
/// are transparent, so this gradient plus the two soft colour
/// blobs show through every glass surface.
class GlassBackdrop extends StatelessWidget {
  final Widget child;
  const GlassBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark
                    ? const [
                        RanTheme.darkGradientTop,
                        RanTheme.darkGradientBottom,
                      ]
                    : const [
                        RanTheme.lightGradientTop,
                        RanTheme.lightGradientBottom,
                      ],
              ),
            ),
          ),
        ),
        Positioned(
          top: -110,
          right: -90,
          child: _blob(
            320,
            dark ? const Color(0x991D4E89) : const Color(0x8C8FBDF5),
          ),
        ),
        Positioned(
          bottom: -120,
          left: -80,
          child: _blob(
            340,
            dark ? const Color(0x80155E63) : const Color(0x80B7E3C6),
          ),
        ),
        Positioned.fill(child: child),
      ],
    );
  }

  Widget _blob(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}

/// Frosted glass blur used by [RanCard] and the shell bottom bar.
/// Kept in one place so the blur strength stays consistent.
ImageFilter get glassBlur => ImageFilter.blur(sigmaX: 12, sigmaY: 12);
