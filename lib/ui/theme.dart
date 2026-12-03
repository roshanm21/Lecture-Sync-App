import 'package:flutter/material.dart';

/// Black + dark-green retro palette.
class Retro {
  static const bg = Color(0xFF000000);
  static const panel = Color(0xFF07140B);
  static const panelHi = Color(0xFF0C2214);
  static const green = Color(0xFF1E9E48); // main green
  static const greenDark = Color(0xFF0B4D22); // 3D button side
  static const greenDeep = Color(0xFF06301A);
  static const glow = Color(0xFF5CFF8A); // bright text / highlights
  static const dim = Color(0xFF3F7A52); // quiet text
  static const amber = Color(0xFFFFC94A); // edited / warnings
  static const red = Color(0xFFFF5A5A);

  static const pixel = 'PressStart'; // headings, buttons
  static const mono = 'VT323'; // body text

  static TextStyle h1([Color c = glow]) =>
      TextStyle(fontFamily: pixel, fontSize: 14, color: c, height: 1.5);
  static TextStyle h2([Color c = glow]) =>
      TextStyle(fontFamily: pixel, fontSize: 10, color: c, height: 1.6);
  static TextStyle body([Color c = glow, double size = 22]) =>
      TextStyle(fontFamily: mono, fontSize: size, color: c, height: 1.15);
  static TextStyle small([Color c = dim]) =>
      TextStyle(fontFamily: mono, fontSize: 18, color: c);

  static ThemeData theme() {
    final scheme = const ColorScheme.dark(
      primary: green,
      onPrimary: bg,
      secondary: glow,
      surface: panel,
      onSurface: glow,
      error: red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      fontFamily: mono,
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 22, color: glow),
        bodyMedium: TextStyle(fontSize: 20, color: glow),
        bodySmall: TextStyle(fontSize: 18, color: dim),
        titleLarge: TextStyle(fontFamily: pixel, fontSize: 14, color: glow),
        titleMedium: TextStyle(fontFamily: pixel, fontSize: 11, color: glow),
        labelLarge: TextStyle(fontFamily: pixel, fontSize: 10, color: glow),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        foregroundColor: glow,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(fontFamily: pixel, fontSize: 12, color: glow),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: Color(0xFF020A05),
        labelStyle: TextStyle(fontFamily: mono, fontSize: 20, color: dim),
        hintStyle: TextStyle(fontFamily: mono, fontSize: 20, color: dim),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: greenDark, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: green, width: 2),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: greenDeep,
        contentTextStyle: TextStyle(fontFamily: mono, fontSize: 20, color: glow),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: green),
      dividerColor: greenDark,
    );
  }
}

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}
