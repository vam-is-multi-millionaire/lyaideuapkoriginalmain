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

  /// A soft tint of [primary], for the one place the onboarding needs a
  /// surface of its own: standing in for an illustration that has not been
  /// added yet, so a missing file degrades to a blank panel of the right size
  /// rather than to a broken page.
  ///
  /// The onboarding takes [primary] from here rather than repeating the hex, so
  /// that it cannot drift away from the launcher icon, the splash and the
  /// notification tint. See the "Branding" section of README.md for why this
  /// value is the one sampled out of the logo.
  static const Color primaryTint = Color(0xFFFFF0E5);

  static ThemeData light() => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: primary, surface: surface),
    scaffoldBackgroundColor: surface,
  );
}
