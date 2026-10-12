import 'package:flutter/material.dart';

import '../onboarding_style.dart';

/// The one button on the screen: the thing that has to be impossible to miss.
///
/// [FilledButton] rather than a hand-rolled [GestureDetector], so that it keeps
/// the platform behaviour a button is expected to have — a focus highlight, the
/// right semantics, an ink response, and the pressed and disabled states. The
/// brand orange is passed explicitly instead of being taken from the
/// [ColorScheme], because the app's scheme is generated from the seed and lands
/// on a tonal variant of the orange rather than on the orange itself.
class OnboardingActionButton extends StatefulWidget {
  const OnboardingActionButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  /// The caption: "Next" while there is more to see, "Get Started" on the last.
  final String label;

  final VoidCallback onPressed;

  @override
  State<OnboardingActionButton> createState() => _OnboardingActionButtonState();
}

class _OnboardingActionButtonState extends State<OnboardingActionButton> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (_pressed == pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    // A [Listener] rather than the button's own highlight callbacks, because it
    // also sees the pointer when a finger slides off the button before letting
    // go, which would otherwise leave the button stuck pressed. Pointer events
    // bubble, so the listener does not steal the tap from the button.
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? OnboardingStyle.pressScale : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : OnboardingStyle.press,
        curve: Curves.easeOut,
        child: SizedBox(
          height: OnboardingStyle.buttonHeight,
          width: double.infinity,
          child: FilledButton(
            onPressed: widget.onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: OnboardingStyle.primary,
              foregroundColor: OnboardingStyle.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  OnboardingStyle.buttonRadius,
                ),
              ),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
            child: Text(widget.label),
          ),
        ),
      ),
    );
  }
}
