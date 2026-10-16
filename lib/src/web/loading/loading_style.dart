import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_theme.dart';

/// Design tokens for the loading skeleton.
///
/// The skeleton is what the user looks at while lyaideu.com loads for the
/// first time: grey stand-ins for the homepage's own regions — header, hero,
/// category rails, bottom nav — drawn on the same white the site paints, so
/// the page arriving reads as the skeleton filling in rather than as a new
/// screen appearing.
///
/// Everything here is neutral grey on purpose. A skeleton that borrows the
/// brand orange for its buttons stops reading as a placeholder and starts
/// reading as content, which is exactly what it must never do: nothing on this
/// screen is tappable and nothing it shows is real.
///
/// The skeleton shows only until the first page finishes loading (and again
/// after an offline retry that has not yet succeeded). In-site navigations
/// never trigger it — the page's own loading state owns those, and flashing a
/// skeleton on every tap would be the app getting in the website's way.
abstract final class LoadingStyle {
  /// What the skeleton is painted on: the page's own white.
  ///
  /// [AppTheme.surface] by reference rather than as a literal, so a change to
  /// the page background cannot leave the skeleton sitting on the wrong white.
  static const Color background = AppTheme.surface;

  /// The resting colour of every placeholder block.
  static const Color block = Color(0xFFE8EAED);

  /// What the shimmer breathes towards and back from.
  static const Color shimmer = Color(0xFFF7F8FA);

  /// The colour of a block when motion is reduced and there is no shimmer.
  ///
  /// The midpoint of the pulse — (0xE8 + 0xF7) / 2 and so on down each
  /// channel — so the static skeleton is the same screen at rest rather than
  /// a third, flatter design.
  static const Color resting = Color(0xFFF0F1F3);

  /// One sweep of the shimmer across the blocks.
  ///
  /// Slow enough to read as breathing rather than flickering, fast enough that
  /// a two-second load still shows more than one full sweep.
  static const Duration sweep = Duration(milliseconds: 1400);

  /// How long the skeleton takes to dissolve once the page is there.
  ///
  /// Short and linear, like the splash's own exit: the point is an even
  /// dissolve into the website, not a second animation to watch.
  static const Duration fade = Duration(milliseconds: 300);

  /// The mark-sized logo stand-in, and the cart circle beside the search.
  static const double headerMark = 40;

  /// The search bar stand-in.
  static const double searchHeight = 44;
  static const double searchRadius = 22;

  /// Corner radius of squarish blocks: logo, hero, product images.
  static const double blockRadius = 12;

  /// Corner radius of pills: buttons, chips, the add control, nav dots.
  static const double pillRadius = 999;

  /// The hero banner stand-in.
  static const double heroHeight = 190;

  /// Heading, sub-copy and CTA stand-ins under the hero.
  static const double heroTitleWidth = 0.62;
  static const double heroTitleHeight = 22;
  static const double heroSubtitleWidth = 0.86;
  static const double heroSubtitleHeight = 14;
  static const double heroButtonWidth = 120;
  static const double heroButtonHeight = 44;

  /// The category chips under the hero.
  static const double chipWidth = 72;
  static const double chipHeight = 32;
  static const double chipGap = 8;

  /// Section heading: title on the left, "view all" on the right.
  ///
  /// The title takes what is left after the fixed link, so this row fits every
  /// width without measuring: a fractional title inside the row would need a
  /// finite width the row never gives it.
  static const double sectionTitleHeight = 20;
  static const double sectionLinkWidth = 72;
  static const double sectionLinkHeight = 14;

  /// Product cards in a rail.
  static const double cardWidth = 140;
  static const double cardImageHeight = 110;
  static const double cardGap = 12;
  static const double cardNameHeight = 14;
  static const double cardStoreHeight = 12;
  static const double cardStoreWidth = 0.7;
  static const double cardPriceWidth = 0.4;
  static const double cardPriceHeight = 14;
  static const double cardAddWidth = 56;
  static const double cardAddHeight = 28;

  /// The bottom navigation stand-in.
  static const double bottomNavHeight = 64;
  static const double navIconSize = 24;
  static const double navLabelWidth = 32;
  static const double navLabelHeight = 10;

  /// Vertical rhythm between regions.
  static const double sectionGap = 20;
  static const double tightGap = 12;
  static const double textGap = 6;
  static const double headerGap = 16;

  /// How the shimmer maps onto the blocks.
  ///
  /// The controller runs 0 to 1 per [sweep]; mapping it through half a cosine
  /// keeps both ends of the travel slow, so the blocks breathe rather than
  /// blink. 0 rests at [block], 0.5 peaks at [shimmer], 1 is back at rest.
  static double pulse(double progress) =>
      0.5 - 0.5 * math.cos(progress * 2 * math.pi);
}
