import 'package:flutter/material.dart';

import '../splash_style.dart';
import 'splash_wordmark.dart';

/// The road, and the name spelling itself out under it.
///
/// Stateless and it owns nothing: [SplashScreen] above it runs the one
/// controller and passes the letter values down. That keeps the timing in one
/// readable place and means the letters cannot disagree with the exit fade
/// about when anything starts.
///
/// The road is a static image — no fade, no scale, no animation of any kind.
/// See [SplashStyle.markExtent] for why it must not fade (Android has already
/// drawn it by the time Flutter takes over), and it must not scale either: a
/// scale on a 160 dp image is a re-raster every frame for an effect nobody
/// asked for. The entrance belongs to the name, which is also what the name
/// being the point of the screen is for.
///
/// The whole thing is announced as one node. Seven separately animating `Text`
/// widgets would otherwise be seven nodes, and a screen reader would read out
/// "L. y. a. i. D. e. u." — which is both useless and, on a screen that lasts
/// under a second, actively annoying.
class SplashLockup extends StatelessWidget {
  const SplashLockup({required this.letters, super.key});

  /// One animation per letter of [SplashStyle.wordmarkText].
  final List<Animation<double>> letters;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: SplashStyle.wordmarkText,
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _Mark(),
            const SizedBox(height: SplashStyle.markGap),
            SplashWordmark(letters: letters),
          ],
        ),
      ),
    );
  }
}

/// The road mark itself.
class _Mark extends StatelessWidget {
  const _Mark();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      SplashStyle.markAsset,
      width: SplashStyle.markExtent,
      height: SplashStyle.markExtent,
      // The file is already square and already the right ratio, so this is only
      // here to say so explicitly rather than by accident.
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      // The splash is the first thing that paints, so there is nothing to keep
      // the decoded image alive between — but if the screen is rebuilt (a theme
      // change, a rotation) this is what stops the mark blanking for a frame.
      gaplessPlayback: true,
      // No `semanticLabel`. The lockup above already announces itself as one node
      // labelled "LyaiDeu", and this image sits inside an `ExcludeSemantics`; a
      // second label here would only be read out if that ever stopped being true.
      //
      // No `cacheWidth`, unlike `OnboardingIllustration`. That one is there to
      // stop a 1122 x 1402 illustration costing 6.3 MB of RGBA per file; this is
      // 512 x 512 and is on screen for under a second, so decoding it at full
      // size costs 1 MB and saves nothing worth the extra indirection.
      errorBuilder: _missing,
    );
  }

  /// What to draw when the mark is not in the bundle.
  ///
  /// A missing splash mark is not a crash and not a blank screen: the wordmark is
  /// the half that carries the name, and the placeholder holds the space the road
  /// would have had so the lockup does not jump when the file turns up. See
  /// [SplashStyle.missingMark] for why the stand-in is white on the orange.
  static Widget _missing(
    BuildContext context,
    Object error,
    StackTrace? stack,
  ) {
    debugPrint('Splash mark is missing: $error');
    return const SizedBox.square(
      dimension: SplashStyle.markExtent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SplashStyle.missingMark,
          borderRadius: BorderRadius.all(Radius.circular(24)),
        ),
      ),
    );
  }
}
