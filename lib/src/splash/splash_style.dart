import 'package:flutter/material.dart';

import '../app_config.dart';
import '../app_theme.dart';

/// Design tokens for the animated splash screen.
///
/// The background is [AppTheme.primary] *by reference* rather than as a literal,
/// because that colour is the one thing about the splash that must not be free to
/// drift: Android paints its launch window in the same orange
/// (`brand_primary` in `android/.../res/values/colors.xml`), the mark is drawn on
/// top of both, and a splash that started on a near-miss orange would show as a
/// flash on every single launch. See the "Splash" section of README.md.
///
/// The whole show is one [duration] on one controller: long enough that the
/// spelling-out is seen rather than blinked past, short enough that nobody
/// waits on it. This is a launcher for a website, not a film title. The letters
/// arrive, the lockup dissolves, and the user is on lyaideu.com in a second and
/// a half.
abstract final class SplashStyle {
  /// The field the splash is painted on.
  static const Color background = AppTheme.primary;

  /// The name, in full-strength white like the road beside it.
  ///
  /// There used to be a sheen travelling across an off-white wordmark. It looked
  /// good and ran badly: a `ShaderMask` is a saveLayer, and rebuilding one over
  /// text every frame is the single most expensive thing this screen did. On a
  /// low-end phone sharing its first second with a WebView that is itself
  /// starting up, it dropped frames. So the shine went, and with nothing left to
  /// be brighter *than*, the wordmark went pure white to match the mark.
  static const Color wordmark = Color(0xFFFFFFFF);

  /// Drawn where the road mark would be if the file is not in the bundle.
  ///
  /// A translucent white on orange rather than a tint of the orange: the point of
  /// the placeholder is to still read as a mark on the splash, and
  /// `AppTheme.primaryTint` on this background is a pale peach panel that reads
  /// as an error state instead.
  static const Color missingMark = Color(0x33FFFFFF);

  /// The road, in the asset bundle. Written by `tool/branding/generate_icons.py`.
  static const String markAsset = 'assets/images/splash/splash_mark.webp';

  /// The name, as it is spelled out on screen.
  ///
  /// Taken from [AppConfig.appName] rather than written out again, so the word
  /// that animates on launch is the same string the launcher and the task
  /// switcher show. This is also the only place the letters come from, which is
  /// what makes the per-letter animation below a loop over one source.
  static const String wordmarkText = AppConfig.appName;

  /// Side of the square box the road mark is drawn in.
  ///
  /// 160 dp is the same box the native launch window draws `@drawable/splash_mark`
  /// in, and that is not a coincidence: the hand-over from the launch window to
  /// the first Flutter frame happens in about a frame, and at the same size on the
  /// same orange the mark is simply still there rather than jumping.
  static const double markExtent = 160;

  /// Gap between the mark and the wordmark.
  ///
  /// Measured from the bottom of the mark's box rather than from the bottom of
  /// its ink, which leaves about six dp of optical space around the road and
  /// another seven between the road and the cap height of the name.
  static const double markGap = 26;

  /// Size of the name.
  ///
  /// 40 dp puts it a touch wider than the road beside it, which is what makes the
  /// two read as one lockup rather than as a logo with a caption — and big enough
  /// to read across the room in the half second it is spelling itself out.
  static const double wordmarkSize = 40;

  /// Heavy, because a wordmark is not body copy.
  ///
  /// Poppins ExtraBold, registered in `pubspec.yaml` at exactly this weight so
  /// the engine loads the drawn face rather than synthesising one. Geometric
  /// and even-width, which is what makes seven separately-animating letters
  /// still read as one word: every letter carries the same visual weight, so
  /// no single arrival sticks out.
  static const FontWeight wordmarkWeight = FontWeight.w800;

  /// The face the name is set in.
  ///
  /// Poppins, and only on this screen: everything else in the app inherits the
  /// system Roboto from the theme, and the splash is the only place with a
  /// wordmark to set. One family, one file, one weight — see `pubspec.yaml`.
  static const String wordmarkFamily = 'Poppins';

  /// Space between two letters, since each letter is its own widget.
  ///
  /// Stands in for the tracking a single `Text` would have applied. Two pixels is
  /// close enough to tight tracking in a heavy face that the word still reads as
  /// one word rather than as seven initials.
  static const double wordmarkGap = 2;

  /// How far below its place a letter starts, as a fraction of its own height.
  ///
  /// A little over half a line, which is enough to read as arriving from below
  /// without the letters travelling far enough to look like they are being
  /// dropped onto the line.
  static const double letterRise = 0.55;

  /// The whole splash, entrance and exit together.
  ///
  /// 1500 ms is the entire budget: the first letter starts at 150 ms, the last
  /// lands at 1170 ms, and the fade takes the final 300. Long enough that the
  /// spelling-out is something a viewer actually sees rather than a blink
  /// between the static road and the loading page — short enough that nobody
  /// waits on it. There is no hold after the entrance and no looping idle after
  /// it: the screen starts leaving the moment the lockup is finished.
  ///
  /// Everything below is a fraction of this, so re-timing the whole thing is one
  /// number and the relationship between the parts is preserved.
  static const Duration duration = Duration(milliseconds: 1500);

  /// What [duration] becomes when reduced motion is asked for.
  ///
  /// A static splash that just sits there is worse than no splash at all, so with
  /// `MediaQuery.disableAnimationsOf` the lockup is simply there from the first
  /// frame and the screen goes away as soon as it has covered the engine's own
  /// startup. Enough to do the job it is there for, not enough to be a wait.
  static const Duration reducedMinimum = Duration(milliseconds: 300);

  /// Where the exit fade starts, as a fraction of [duration].
  ///
  /// 1200 ms, just after the last letter lands at 1170 ms: the screen starts
  /// leaving the moment the lockup is finished, with nothing held and nothing
  /// looped in between.
  static const double exitStart = 0.80;

  /// When the first letter arrives, as a fraction of [duration].
  ///
  /// Not zero. The first frame belongs to the road alone — Android has just
  /// handed over a screen showing nothing but it — and starting the words
  /// alongside would put eight things on screen at the same instant.
  static const double letterPhaseStart = 0.10;

  /// How far after the letter before it the next one arrives.
  ///
  /// 90 ms is about eleven frames at 120 Hz and five or six at 60 — slow enough
  /// that the spelling-out reads as an event rather than a flicker, fast enough
  /// that the word is together in about half a second.
  static const double letterPhaseStagger = 0.06;

  /// How long one letter takes to arrive.
  static const double letterPhaseLength = 0.32;

  /// Shared easing: quick out of the gate, slow into place.
  static const Curve curve = Curves.easeOutCubic;

  /// When letter [index] of [wordmarkText] arrives.
  ///
  /// Every letter runs on the one [duration] controller as an [Interval] of it,
  /// the way the onboarding gives each slide its own phase of the page's entrance.
  /// That means the letters cannot drift out of step with the exit fade, and
  /// there is a single controller to dispose of rather than one per letter.
  ///
  /// The stagger is a fixed [letterPhaseStagger] so that the word has a tempo of
  /// its own rather than one that depends on how many letters it happens to have.
  /// It is shortened only if that would push the last letter past the end of
  /// [duration], which is what keeps a renamed word from arriving half-drawn.
  static Interval letterPhase(int index, int count) {
    // Room between the first letter's start and the end of the entrance.
    final available = 1 - letterPhaseStart - letterPhaseLength;
    // The widest stagger the word can afford without running past the end.
    final widest = count <= 1 ? 0.0 : available / (count - 1);
    final stagger = widest < letterPhaseStagger ? widest : letterPhaseStagger;
    final begin = letterPhaseStart + stagger * index;

    return Interval(begin, begin + letterPhaseLength, curve: curve);
  }
}
