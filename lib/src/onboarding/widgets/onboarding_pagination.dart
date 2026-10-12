import 'package:flutter/material.dart';

import '../onboarding_style.dart';

/// The three dots that say where the user is, and let them jump.
///
/// The active dot stretches into a short pill and the others stay 8 px circles,
/// which reads as a progress bar rather than as three unrelated marks. It is an
/// [AnimatedContainer] because there is no need for a controller here: the dot
/// only has to move between two states, and a declarative animation is disposed
/// of by the framework when the widget goes away.
class OnboardingPagination extends StatelessWidget {
  const OnboardingPagination({
    required this.count,
    required this.index,
    required this.onSelected,
    super.key,
  });

  /// How many slides there are.
  final int count;

  /// Which one is showing.
  final int index;

  /// Called with the slide the user tapped.
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        for (var position = 0; position < count; position++)
          _Dot(
            isActive: position == index,
            position: position,
            count: count,
            onTap: () => onSelected(position),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({
    required this.isActive,
    required this.position,
    required this.count,
    required this.onTap,
  });

  final bool isActive;
  final int position;
  final int count;
  final VoidCallback onTap;

  /// The tap target, which is far larger than the 8 px of paint inside it.
  ///
  /// Three of these are 132 px wide, which fits every phone the app runs on,
  /// and 44 dp tall is a target anyone can hit. Eight-pixel dots with no padding
  /// would be impossible to tap accurately on the slide they are meant to skip
  /// to, so the padding is the feature.
  static const Size target = Size(44, 44);

  static const double dotHeight = 8;
  static const double dotWidth = 8;
  static const double activeWidth = 24;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isActive,
      label: 'Page ${position + 1} of $count',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.fromSize(
          size: target,
          child: Center(
            child: AnimatedContainer(
              duration: OnboardingStyle.press,
              curve: OnboardingStyle.curve,
              width: isActive ? activeWidth : dotWidth,
              height: dotHeight,
              decoration: BoxDecoration(
                color: isActive
                    ? OnboardingStyle.primary
                    : OnboardingStyle.inactive,
                borderRadius: BorderRadius.circular(dotHeight),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
