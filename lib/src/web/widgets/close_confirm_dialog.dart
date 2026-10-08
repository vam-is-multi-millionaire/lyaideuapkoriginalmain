import 'package:flutter/material.dart';

/// Asks the user to confirm before the app is closed.
///
/// Android closes an activity the moment the back button empties its history, so
/// a back press on the home page would otherwise be indistinguishable from
/// pressing back on a browser tab that is already at its start. One question is
/// enough to tell the two apart, and it is the same question the user has
/// already learned to expect from every other Android app.
class CloseConfirmDialog extends StatelessWidget {
  const CloseConfirmDialog({super.key});

  /// Shows the dialog and reports whether the user chose to close the app.
  ///
  /// Dismissing it — the barrier, the system back button — counts as **No**,
  /// which is the safe reading of "the user did not tap Yes" and is why this
  /// never closes the app by accident.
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
      title: const Text('Close app?'),
      content: const Text('Are you sure you want to close application?'),
      actions: [
        TextButton(
          // "No" is the default answer, so it reads first and keeps the dialog's
          // left-handed spot, the way every other Android confirmation does.
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('No'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: TextButton.styleFrom(foregroundColor: theme.colorScheme.primary),
          child: const Text('Yes'),
        ),
      ],
    );
  }
}