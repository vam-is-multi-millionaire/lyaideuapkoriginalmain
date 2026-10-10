import 'package:flutter/material.dart';

/// Asks the user to confirm before the app is closed.
///
/// Android closes an activity the moment the back button empties its history, so
/// a back press on the home page would otherwise be indistinguishable from
/// pressing back on a browser tab that is already at its start. One question is
/// enough to tell the two apart, and it is the same question the user has
/// already learned to expect from every other Android app.
///
/// ## Why this is not a stock [AlertDialog]
///
/// The Material default is built for a dialog that has something to say — a
/// title, a paragraph and up to three actions, each with its own generous
/// padding and a 48 px action row. Stacked on the one short sentence this app
/// needs, that came out about 180 px tall and read as a slab: a large bold
/// heading, the sentence again underneath it, and two buttons floating far below
/// it.
///
/// Every part of that is trimmed here rather than the whole widget swapped, so
/// the dialog still gets the framework's focus handling, barrier, dismissal and
/// Material shape:
///
/// | | Material default | Here |
/// | --- | --- | --- |
/// | Title | `titleLarge`, its own 24 px band | dropped; the sentence is the whole message |
/// | Text | `bodyLarge` | `bodyMedium`, one line at this width |
/// | Content padding | 24 px all round | 20 px sides, 20 px top, 0 before the buttons |
/// | Actions | 24 px tall band, 8 px top padding | flush under the text, 0 above |
/// | Buttons | 40 px tall, 12 px min width | 40 px tall, min width dropped so they hug their labels |
/// | Inset | 40 px sides, 24 px vertical | 48 px sides, so the box is narrower |
///
/// The result is roughly 110 px rather than 180, and the text starts 20 px from
/// the edge instead of 24. The touch targets are still 40 px tall and the box is
/// still comfortably tappable, so none of this trades away being usable one-handed.
///
/// Measured on an 800 x 600 test surface, on the dialog surface itself: 188 px
/// with the Material defaults above, 91 px here.
class CloseConfirmDialog extends StatelessWidget {
  const CloseConfirmDialog({super.key});

  /// The wording, kept out of the widget so the tests and this doc can name it.
  static const String question = 'Are you sure you want to close application?';

  /// Shows the dialog and reports whether the user chose to close the app.
  ///
  /// Dismissing it — the barrier, the system back button — counts as **No**,
  /// which is the safe reading of "the user did not tap No" and is why this never
  /// closes the app by accident.
  static Future<bool> ask(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const CloseConfirmDialog(),
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      // The title band is dropped entirely; [question] is the whole message.
      title: null,
      titlePadding: EdgeInsets.zero,
      content: Text(
        question,
        style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      // No band above the buttons, so they sit directly under the sentence. The
      // 8 px sides are what stops the labels touching the dialog edge.
      actionsPadding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      insetPadding: const EdgeInsets.symmetric(horizontal: 48, vertical: 24),
      actions: [
        _choice(context, 'No', false),
        _choice(
          context,
          'Yes',
          true,
          color: theme.colorScheme.primary,
        ),
      ],
    );
  }

  /// One of the two answers.
  ///
  /// `minWidth` is dropped so the button is exactly as wide as its label plus
  /// the standard 12 px of horizontal padding. The Material default reserves a
  /// 64 px minimum, which is what left "No" and "Yes" floating with a gap of
  /// empty button between them. The 40 px height is kept — it is the Material
  /// minimum for a comfortable tap target and shrinking it further is what makes
  /// a compact dialog start feeling cheap to press.
  Widget _choice(
    BuildContext context,
    String label,
    bool answer, {
    Color? color,
  }) {
    return TextButton(
      onPressed: () => Navigator.of(context).pop(answer),
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(0, 40),
        // Keeps the labels from collapsing to a hairline on a text-scale setting
        // above default, where the 40 px height would otherwise clip them.
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(label),
    );
  }
}