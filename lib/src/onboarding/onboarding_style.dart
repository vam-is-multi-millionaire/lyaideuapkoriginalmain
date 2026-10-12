import 'package:flutter/material.dart';

import '../app_theme.dart';

/// Design tokens for the first-launch onboarding.
///
/// One colour here is the brand's, and it is [AppTheme.primary] *by reference*
/// rather than as a literal, so the onboarding cannot drift away from the
/// launcher icon, the splash screen or the notification tint. Everything else
/// is the neutral set the onboarding is drawn with.
///
/// The background is plain [AppTheme.surface] rather than a tint. That is
/// deliberate: the WebView behind this screen paints the same white while
/// lyaideu.com loads, so finishing the onboarding hands the user over to the
/// site with no colour change and nothing to notice.
abstract final class OnboardingStyle {
  /// The brand orange. Primary buttons and the active pagination dot.
  static const Color primary = AppTheme.primary;

  /// A soft tint of [primary]. Only ever a stand-in for artwork.
  static const Color tint = AppTheme.primaryTint;

  /// On top of [primary]: the button label.
  static const Color onPrimary = Color(0xFFFFFFFF);

  /// The heading of a slide, and any other text the user has to read first.
  static const Color heading = Color(0xFF111827);

  /// The description, and the Skip that lets a user past all of this.
  static const Color body = Color(0xFF6B7280);

  /// The pagination dots that are not the current slide.
  static const Color inactive = Color(0xFFD1D5DB);

  /// Width : height of every onboarding illustration.
  ///
  /// All three files are 1122 x 1402, so one shared ratio is what makes them
  /// line up at the same visual scale from slide to slide. Pinning it here
  /// rather than reading each file's own dimensions also means a replacement
  /// asset has to be deliberately re-framed rather than silently resizing one
  /// slide.
  static const double illustrationAspectRatio = 1122 / 1402;

  /// The text is capped at this width and centred.
  ///
  /// Without it a tablet or an unfolded foldable would set a 17 pt paragraph
  /// across 600 logical pixels, which is a very long measure for the eye and
  /// usually three or four ragged lines.
  static const double maxContentWidth = 460;

  /// Left and right gutter, on a 360 dp phone about 16 % of the screen.
  static const double horizontalPadding = 28;

  /// The CTA. 56 dp is above the 48 dp Material minimum, which is the right
  /// call for the one control a first-launch user has to find.
  static const double buttonHeight = 56;

  /// Corner radius of the CTA.
  static const double buttonRadius = 16;

  /// How far the CTA is pressed down, as a fraction of its size. Restrained on
  /// purpose: a button that visibly shrinks reads as a system control, and this
  /// one is meant to read as the app's own.
  static const double pressScale = 0.97;

  /// The illustration and copy settling in when a page arrives.
  static const Duration entrance = Duration(milliseconds: 320);

  /// How long a swipe to the next page, or a tap on a pagination dot, takes.
  static const Duration pageTransition = Duration(milliseconds: 340);

  /// The CTA's press response.
  static const Duration press = Duration(milliseconds: 110);

  /// Shared easing: quick out of the gate, slow into place.
  static const Curve curve = Curves.easeOutCubic;
}
