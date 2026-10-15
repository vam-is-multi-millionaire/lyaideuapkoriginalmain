import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../splash_style.dart';

/// The orange field the lockup is drawn on, and the light lying across it.
///
/// A flat fill of [SplashStyle.background] would be perfectly matched to the
/// native launch window underneath it — which is the point — but it is also a
/// dead rectangle for most of a second. So the fill is exactly the launch
/// window's colour with two things painted on top of it, once: a wide warm
/// highlight behind the lockup, and a deeper pool in the far corner that keeps
/// the corners from going flat.
///
/// Painted once and never again, on purpose. This used to drift and breathe on
/// a looping controller, repainting two full-screen radial gradients every frame
/// for the whole life of the splash. On a phone spending its first second also
/// starting up a WebView, that is what dropped frames looked like. A static
/// picture of light is free; moving light is the most expensive thing on this
/// screen, and nothing about an 800 ms splash needs it.
class SplashBackdrop extends StatelessWidget {
  const SplashBackdrop({required this.child, super.key});

  /// The lockup, centred.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: SplashStyle.background,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          const CustomPaint(painter: _LightPainter()),
          Center(child: child),
        ],
      ),
    );
  }
}

class _LightPainter extends CustomPainter {
  const _LightPainter();

  /// Highlight radius, as a share of the shorter side. Wide enough that it falls
  /// off past the lockup rather than having an edge near it.
  static const double highlightRadius = 0.78;

  /// The highlight's strength. Fixed: there is no animation to breathe against.
  static const double highlightAlpha = 0.17;

  /// The corner pool. Deeper than the background rather than lighter, because
  /// lightening all four corners flattens the field and darkening them frames it.
  static const double poolAlpha = 0.30;
  static const double poolRadius = 0.95;

  /// Lifted out of [SplashStyle.background] towards its hue's white, which is
  /// what a light source on a coloured surface would actually do to it.
  static const Color highlight = Color(0xFFFF9C4A);

  /// [SplashStyle.background] taken down towards black, along its own hue, so the
  /// shadowed corner stays the same colour rather than going grey.
  static const Color pool = Color(0xFFB33F00);

  @override
  void paint(Canvas canvas, Size size) {
    final shortest = math.min(size.width, size.height);

    // Sitting above centre, because the lockup is below centre once the wordmark
    // is under the mark, and a light directly behind it flattens it.
    final centre = Offset(size.width * 0.5, size.height * 0.4);

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader =
            RadialGradient(
              colors: <Color>[
                highlight.withValues(alpha: highlightAlpha),
                highlight.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: centre,
                radius: shortest * highlightRadius,
              ),
            ),
    );

    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader =
            RadialGradient(
              colors: <Color>[
                pool.withValues(alpha: poolAlpha),
                pool.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: Offset(size.width * 0.5, size.height * 1.05),
                radius: shortest * poolRadius,
              ),
            ),
    );
  }

  // No `repaint`: nothing drives this painter, so it paints exactly once and
  // the picture is cached for the life of the splash.
  @override
  bool shouldRepaint(_LightPainter old) => false;
}
