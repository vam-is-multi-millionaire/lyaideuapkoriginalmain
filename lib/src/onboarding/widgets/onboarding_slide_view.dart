import 'package:flutter/material.dart';

import '../onboarding_slide.dart';
import '../onboarding_style.dart';
import 'onboarding_illustration.dart';

/// One page of the onboarding: the illustration, and the copy under it.
///
/// Stateless, and it does not own its animation. The page above it holds one
/// controller per slide and passes the current value in, which keeps three
/// controllers to dispose in one place instead of three spread across children
/// that the [PageView] builds and discards as the user swipes.
class OnboardingSlideView extends StatelessWidget {
  const OnboardingSlideView({
    required this.slide,
    required this.entrance,
    super.key,
  });

  /// What this page says and shows.
  final OnboardingSlide slide;

  /// 0 while the page is arriving, 1 once it has settled.
  ///
  /// Always 1 for a page that has been seen, so coming back to a slide is
  /// instant rather than replaying the entrance.
  final Animation<double> entrance;

  /// The illustration gets two thirds of the free height and the copy the rest.
  ///
  /// The copy is the part with a fixed cost — a heading that is one or two lines
  /// at any font size, and a paragraph of three or four — while the artwork is
  /// happy to be any size at all, because [OnboardingIllustration] fits itself
  /// to whatever box it is given. Giving the artwork the larger share is what
  /// makes it the hero on a tall screen without the copy being squeezed on a
  /// short one.
  static const int illustrationFlex = 3;
  static const int copyFlex = 2;

  /// The gap between the artwork and the heading, scaled to the screen so a
  /// short phone does not spend what it has not got on air.
  static double gap(double height) =>
      (height * 0.028).clamp(14.0, 30.0).toDouble();

  @override
  Widget build(BuildContext context) {
    // The picture arrives first and the words follow it, so the page reads in
    // the same order every time it is opened.
    final pictureCurve = CurvedAnimation(
      parent: entrance,
      curve: const Interval(0, 0.72, curve: OnboardingStyle.curve),
    );
    final wordsCurve = CurvedAnimation(
      parent: entrance,
      curve: const Interval(0.22, 1, curve: OnboardingStyle.curve),
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: OnboardingStyle.horizontalPadding,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: OnboardingStyle.maxContentWidth,
            ),
            child: Column(
              children: <Widget>[
                Expanded(
                  flex: illustrationFlex,
                  child: FadeTransition(
                    opacity: pictureCurve,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.035),
                        end: Offset.zero,
                      ).animate(pictureCurve),
                      child: OnboardingIllustration(
                        asset: slide.asset,
                        semanticLabel: slide.imageLabel,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: gap(constraints.maxHeight)),
                Flexible(
                  flex: copyFlex,
                  child: _Copy(
                    slide: slide,
                    width: constraints.maxWidth,
                    entrance: wordsCurve,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The heading and the description.
class _Copy extends StatelessWidget {
  const _Copy({
    required this.slide,
    required this.width,
    required this.entrance,
  });

  final OnboardingSlide slide;

  /// The width of the page, used to size the type.
  final double width;

  final Animation<double> entrance;

  /// Type scales with the screen rather than being fixed.
  ///
  /// A 30 dp heading on a 320 dp phone takes four lines out of the space the
  /// artwork needed, and 30 dp on a tablet is small. Both ends are clamped so
  /// the range stays readable, and the Android system font scale is left to do
  /// what the user asked for — which is why the whole column can still overflow
  /// at a very large font size and [Flexible] below lets it scroll rather than
  /// clip.
  static double headingSize(double width) =>
      (width * 0.082).clamp(26.0, 34.0).toDouble();

  static double bodySize(double width) =>
      (width * 0.042).clamp(15.0, 17.0).toDouble();

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: entrance,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(entrance),
        child: SingleChildScrollView(
          // The scroll view is a safety net, not a feature: it is only ever
          // scrollable when a large system font has pushed the copy past the
          // share of the screen it was given. A vertical drag inside a
          // horizontal [PageView] is arbitrated normally, so it does not
          // interfere with swiping between slides.
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                slide.heading,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: OnboardingStyle.heading,
                  fontSize: headingSize(width),
                  fontWeight: FontWeight.w800,
                  height: 1.16,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                slide.body,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: OnboardingStyle.body,
                  fontSize: bodySize(width),
                  height: 1.5,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
