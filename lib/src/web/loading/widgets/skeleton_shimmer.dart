import 'package:flutter/material.dart';

import '../loading_style.dart';

/// The breathing behind every skeleton block.
///
/// One repeating controller, shared by the whole skeleton through
/// [_ShimmerScope], so forty blocks cost one ticker rather than forty. Each
/// [SkeletonBlock] listens to the same animation and paints its own colour,
/// which is a repaint per block per frame but no layers anywhere — the
/// opposite trade from a `ShaderMask` sheen, and the right one for a screen
/// that sits on top of a WebView chewing through its first page load.
///
/// With reduced motion the controller never starts and every block rests at
/// [LoadingStyle.resting]: the skeleton is still there doing its job, it just
/// does not move.
class SkeletonShimmer extends StatefulWidget {
  const SkeletonShimmer({required this.child, super.key});

  /// The skeleton layout. Built once; only the blocks repaint.
  final Widget child;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  /// `MediaQuery.disableAnimationsOf` at the time of the last dependencies
  /// change. `null` until the first one, which is what starts the very first
  /// run.
  bool? _reduced;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: LoadingStyle.sweep,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Reduced motion can change while the skeleton is up — the accessibility
    // setting is toggled from a system screen, which is not this app — so this
    // is checked every time rather than once in initState.
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced == _reduced) return;
    _reduced = reduced;

    if (reduced) {
      // Parked where the pulse is halfway: `pulse(0.25)` is 0.5, so the blocks
      // below render exactly [LoadingStyle.resting] — the same screen at rest
      // rather than a third, flatter design.
      _controller.stop();
      _controller.value = 0.25;
    } else {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ShimmerScope(animation: _controller, child: widget.child);
  }
}

/// Carries the shimmer down to every [SkeletonBlock].
class _ShimmerScope extends InheritedWidget {
  const _ShimmerScope({required this.animation, required super.child});

  /// 0 to 1 and looping, or parked at 0.5 with reduced motion.
  final Animation<double> animation;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ShimmerScope>()!.animation;

  @override
  bool updateShouldNotify(_ShimmerScope old) => old.animation != animation;
}

/// One grey stand-in: a box that breathes between two greys.
///
/// Fixed size, always — a skeleton whose blocks resize with content is not a
/// skeleton but a layout bug waiting for real copy. Every dimension arrives
/// through the constructor from [LoadingStyle], so the shape of the homepage
/// is declared in one place and drawn in another.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    required this.width,
    required this.height,
    this.radius = LoadingStyle.blockRadius,
    super.key,
  });

  /// Logical pixels wide. `double.infinity` stretches to the Row or Column.
  final double width;

  /// Logical pixels tall.
  final double height;

  /// Corner radius. Blocks default to [LoadingStyle.blockRadius]; pills pass
  /// [LoadingStyle.pillRadius].
  final double radius;

  @override
  Widget build(BuildContext context) {
    // With reduced motion this animation never ticks and sits at 0.25, whose
    // pulse is exactly halfway — so the block below is simply the resting grey,
    // no second code path, and the colour at rest is exactly the colour the
    // pulse passes through.
    final animation = _ShimmerScope.of(context);

    return AnimatedBuilder(
      animation: animation,
      builder: (BuildContext context, Widget? child) => DecoratedBox(
        decoration: BoxDecoration(
          color: Color.lerp(
            LoadingStyle.block,
            LoadingStyle.shimmer,
            LoadingStyle.pulse(animation.value),
          ),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: child,
      ),
      child: SizedBox(width: width, height: height),
    );
  }
}
