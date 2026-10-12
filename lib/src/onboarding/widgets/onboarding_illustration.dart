import 'package:flutter/material.dart';

import '../onboarding_style.dart';

/// One onboarding illustration, drawn at whatever size it is given.
///
/// The three files are the same shape, so [BoxFit.contain] inside an
/// [AspectRatio] gives every slide the same visual scale without any per-slide
/// sizing. `contain` is also the reason the artwork is never cropped: the
/// rider on slide one and the phone on slide three are close to the edge of
/// their files, and `cover` would take a piece of each away on any screen that
/// is not exactly the aspect ratio the files were drawn at.
class OnboardingIllustration extends StatelessWidget {
  const OnboardingIllustration({
    required this.asset,
    required this.semanticLabel,
    super.key,
  });

  /// Path in the asset bundle.
  final String asset;

  /// What the picture shows, for a screen reader.
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: OnboardingStyle.illustrationAspectRatio,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) => Image.asset(
          asset,
          fit: BoxFit.contain,
          // The artwork is smooth gradients and soft edges, and is never scaled
          // up far from its own resolution, so `medium` is indistinguishable
          // from `high` here and costs a cheaper filter.
          filterQuality: FilterQuality.medium,
          // Keeps the decoded image in place if a page is built, rebuilt and
          // shown again during a swipe, instead of blanking for a frame.
          gaplessPlayback: true,
          semanticLabel: semanticLabel,
          cacheWidth: _decodeWidth(context, constraints.maxWidth),
          errorBuilder: _missing,
        ),
      ),
    );
  }

  /// How wide to decode the file at, in physical pixels.
  ///
  /// A 1122 x 1402 image is 6.3 MB as RGBA once decoded, and there are three of
  /// them. Decoding each one at the size it is actually drawn — a box about
  /// 280 logical pixels wide, so roughly 840 px on a 3x phone — cuts that
  /// several times over, and `ResizeImage` does the downscale during decode
  /// rather than allocating the full bitmap and throwing most of it away.
  ///
  /// Null when the width is not known yet, which leaves Flutter's own choice —
  /// decode at full size — rather than a guess.
  int? _decodeWidth(BuildContext context, double logicalWidth) {
    if (!logicalWidth.isFinite || logicalWidth <= 0) return null;
    final physical = logicalWidth * MediaQuery.devicePixelRatioOf(context);
    return physical.round().clamp(1, 2048).toInt();
  }

  /// What to draw when the file is not in the bundle.
  ///
  /// A missing asset should not be a crash, a grey box with a broken-image
  /// glyph in it, or a screen with no illustration at all: the copy, the
  /// pagination and the button all still work, and the slot keeps the size the
  /// artwork would have had, so nothing jumps when it is added. The tint is
  /// [OnboardingStyle.tint] for exactly this reason — it is a surface that
  /// reads as "ours" without competing with real artwork.
  static Widget _missing(
    BuildContext context,
    Object error,
    StackTrace? stack,
  ) {
    debugPrint('Onboarding illustration is missing: $error');
    return const SizedBox.expand(
      child: ColoredBox(color: OnboardingStyle.tint),
    );
  }
}
