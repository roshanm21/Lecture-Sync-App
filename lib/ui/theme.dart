import 'package:flutter/material.dart';

/// Purple-on-white theme. Solid surfaces, soft corners, one accent family.
///
/// The names below (green / glow / panel ...) are kept from the old retro
/// theme on purpose, so every screen keeps compiling. What they *mean* now:
///   glow      -> primary text (dark)
///   green     -> the violet accent
///   greenDark -> pressed / deeper violet
///   greenDeep -> soft lavender fill
class Retro {
  // surfaces
  static const bg = Color(0xFFF6F4FF); // app background
  static const panel = Color(0xFFFFFFFF); // cards
  static const panelHi = Color(0xFFEFEBFF); // soft fill / secondary buttons
  static const line = Color(0xFFE6E0FB); // hairlines

  // accents
  static const green = Color(0xFF6D4AFF); // primary violet
  static const greenDark = Color(0xFF5033D6); // pressed violet
  static const greenDeep = Color(0xFFE4DEFA); // lavender fill
  static const pink = Color(0xFFFF5FA8); // secondary accent
  static const mint = Color(0xFF17C3A2); // success / live

  // text
  static const glow = Color(0xFF1B1440); // primary text
  static const dim = Color(0xFF6E6796); // secondary text

  // states
  static const amber = Color(0xFFF59E0B);
  static const red = Color(0xFFFF4D6D);

  // clearer aliases for new code
  static const primary = green;
  static const primaryDark = greenDark;
  static const text = glow;
  static const textDim = dim;

  static const pixel = 'Poppins';
  static const mono = 'Poppins';

  /// Old call sites pass sizes tuned for a pixel font; scale them into
  /// sensible Poppins sizes so nothing has to be edited.
  static double _s(double v) => v * 0.70;

  static TextStyle h1([Color c = glow]) => TextStyle(
      fontFamily: pixel,
      fontSize: 24,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.4,
      color: c,
      height: 1.25);

  static TextStyle h2([Color c = glow]) => TextStyle(
      fontFamily: pixel,
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.9,
      color: c,
      height: 1.3);

  static TextStyle body([Color c = glow, double size = 22]) => TextStyle(
      fontFamily: mono,
      fontSize: _s(size),
      fontWeight: FontWeight.w400,
      color: c,
      height: 1.42);

  static TextStyle small([Color c = dim]) => TextStyle(
      fontFamily: mono,
      fontSize: _s(18),
      fontWeight: FontWeight.w400,
      color: c,
      height: 1.4);

  static ThemeData theme() {
    const scheme = ColorScheme.light(
      primary: green,
      onPrimary: Colors.white,
      secondary: pink,
      surface: panel,
      onSurface: glow,
      error: red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      fontFamily: pixel,
      splashFactory: InkRipple.splashFactory,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 15.5, color: glow),
        bodyMedium: TextStyle(fontSize: 14.5, color: glow),
        bodySmall: TextStyle(fontSize: 12.5, color: dim),
        titleLarge: TextStyle(
            fontSize: 20, fontWeight: FontWeight.w700, color: glow),
        titleMedium: TextStyle(
            fontSize: 15, fontWeight: FontWeight.w600, color: glow),
        labelLarge: TextStyle(
            fontSize: 13, fontWeight: FontWeight.w600, color: glow),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: glow,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: pixel,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
          color: glow,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panelHi,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: const TextStyle(fontSize: 14, color: dim),
        hintStyle: const TextStyle(fontSize: 14.5, color: dim),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: line, width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: green, width: 1.8),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: glow,
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        contentTextStyle: const TextStyle(
            fontFamily: mono, fontSize: 14.5, color: Colors.white),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: green,
        linearTrackColor: greenDeep,
        circularTrackColor: greenDeep,
      ),
      dividerColor: line,
      iconTheme: const IconThemeData(color: dim),
    );
  }
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      duration: const Duration(seconds: 3),
      margin: const EdgeInsets.all(14),
    ));
}
