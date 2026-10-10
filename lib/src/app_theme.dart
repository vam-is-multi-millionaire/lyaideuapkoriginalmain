import 'package:flutter/material.dart';

/// LyaiDeu brand colours and the app-wide [ThemeData].
abstract final class AppTheme {
  /// Primary brand colour, used by the app icon, splash screen and the small
  /// amount of native UI this app draws (progress bar, offline screen).
  ///
  /// Sampled from the official logo rather than picked separately, and kept in
  /// step with `brand_primary` in `android/.../res/values/colors.xml` and with
  /// BRAND in `tool/branding/generate_icons.py`, so the artwork and the UI are
  /// the same orange rather than three near misses.
  static const Color primary = Color(0xFFF05F02);

  /// Background painted behind the WebView and during startup, matching the
  /// white page background of the website to avoid a flash on load.
  static const Color surface = Colors.white;

  static ThemeData light() => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: primary, surface: surface),
    scaffoldBackgroundColor: surface,
  );
}
