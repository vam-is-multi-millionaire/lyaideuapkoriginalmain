import 'package:flutter/material.dart';

import 'one_signal_service.dart';

/// Confirms that the OneSignal SDK is wired up, and asks for notification
/// permission once the user has seen what they are agreeing to.
///
/// It wraps the app's only screen and does nothing else, so it is a widget
/// rather than a service: the observer it registers has to outlive the call
/// that creates it, and a `State` field is the framework's own answer to that.
///
/// ## Why a widget at all
///
/// The registration the dialog reports on happens inside
/// `OneSignalService.initialize`, in `main`, before the first frame — so the
/// subscription id may already be a real one by the time anything is built.
/// Waiting for a *change* to be announced would therefore miss it entirely,
/// and the dialog would never appear on exactly the runs where the integration
/// is working best.
///
/// Two things follow from that, and both are load-bearing:
///
/// * The id is read once immediately, as well as on every change.
/// * The observer is held in [_observer] and removed in [dispose]. The SDK
///   keeps a hard reference to it, so a closure created in `initState` and
///   then forgotten would keep this whole [State] — and the `BuildContext`
///   captured alongside it — alive for the life of the process.
class PushSubscriptionVerifier extends StatefulWidget {
  const PushSubscriptionVerifier({required this.child, super.key});

  /// The app's only screen, shown unchanged.
  final Widget child;

  @override
  State<PushSubscriptionVerifier> createState() =>
      _PushSubscriptionVerifierState();
}

class _PushSubscriptionVerifierState extends State<PushSubscriptionVerifier> {
  /// The observer currently registered with the SDK.
  ///
  /// Kept so that [dispose] can hand back the identical function — the SDK
  /// identifies observers by reference, so a fresh closure would not remove
  /// the old one, it would just leave it registered.
  OnPushSubscriptionChangeObserver? _observer;

  /// Whether the dialog has already been raised.
  ///
  /// Guards against a second one, which the observer would otherwise produce:
  /// the id arrives as a `local-` placeholder first and is replaced with the
  /// real one moments later, and a re-registration produces the same event
  /// again. One dialog per app run is the whole intent.
  bool _hasShownDialog = false;

  @override
  void initState() {
    super.initState();
    _observer = _handleSubscriptionChange;
    OneSignalService.addSubscriptionObserver(_observer!);
    // Read once up front. `initialize` has already run, so a working
    // integration has usually finished registering before this widget is
    // built, and waiting to be told would mean never being told.
    _maybeConfirm();
  }

  @override
  void dispose() {
    final observer = _observer;
    if (observer != null) {
      OneSignalService.removeSubscriptionObserver(observer);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  /// Reacts to the SDK reporting a new push subscription state.
  void _handleSubscriptionChange(OSPushSubscriptionChangedState state) {
    _maybeConfirm(subscriptionId: state.current.id);
  }

  /// Raises the integration confirmation dialog, at most once per app run,
  /// and only once [subscriptionId] is a real registration.
  ///
  /// Reads the SDK's current id when given nothing to report, which is what
  /// the call from [initState] does.
  void _maybeConfirm({String? subscriptionId}) {
    if (_hasShownDialog) return;
    final id = subscriptionId ?? OneSignalService.subscriptionId;
    if (!OneSignalService.isRegistered(id)) return;

    _hasShownDialog = true;

    // Deferred to the end of the frame. The first change typically lands while
    // the first frame is still being built, and there is no Navigator above
    // this widget yet at that point — pushing a route from `initState` throws
    // instead of appearing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showDialog<void>(
        context: context,
        // Not dismissible: this dialog is what leads to the permission
        // request, and a stray tap on the barrier would let the user get past
        // it without ever being asked the question.
        barrierDismissible: false,
        builder: (context) => const _IntegrationCompleteDialog(),
      );
    });
  }
}

class _IntegrationCompleteDialog extends StatelessWidget {
  const _IntegrationCompleteDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Your OneSignal SDK integration is complete!'),
      content: const Text(
        'You can now send Push Notifications & In-App Messages through '
        'OneSignal. Tap below to enable push notifications.',
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
            // The prompt follows the acknowledgement rather than preceding
            // it: the question only means anything once the user knows what
            // the app is and what it wants to tell them.
            OneSignalService.requestPermission();
          },
          child: const Text('Got it'),
        ),
      ],
    );
  }
}
