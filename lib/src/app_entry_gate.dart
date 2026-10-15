import 'dart:async';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'onboarding/onboarding_status.dart';
import 'permissions/app_permissions.dart';

/// Decides what the app opens on: the onboarding, or the website.
///
/// This is the whole of the app's routing, and it exists so that the first-launch
/// question lives in one place instead of inside the WebView screen. Nothing
/// below it knows that onboarding exists, and nothing above it has to repeat the
/// answer.
///
/// It also owns the one moment the app is allowed to interrupt the user with a
/// system dialog. Three rules, and they are the reason this is not simply a
/// `bool` in `main`:
///
/// * **The website is not built until onboarding is over.** [website] is only
///   inserted into the tree once the flag has been read, so nothing is fetched
///   and no cookie jar is touched behind the onboarding. That also means the
///   WebView — and everything expensive it brings with it — is created exactly
///   once, on the launch that needs it.
/// * **The flag is written before the answer changes.** [onboarding] is handed
///   the handler that writes it, so a Skip and a Get Started are the same path
///   and neither can navigate twice: the second press, or the press that lands
///   while the first write is still in flight, does nothing.
/// * **Nothing is asked of the user before the app has shown itself.** The
///   notification and location questions go out only once this gate has settled
///   on the website. See [_AppEntryGateState._askPermissions].
class AppEntryGate extends StatefulWidget {
  const AppEntryGate({
    required this.onboarding,
    required this.website,
    super.key,
  });

  /// Builds the onboarding screen.
  ///
  /// A builder rather than a widget because it has to be wired to this gate's
  /// own completion handler, and that is the only thing allowed to move the app
  /// on to [website].
  final Widget Function(
    BuildContext context,
    Future<void> Function() onFinished,
  )
  onboarding;

  /// The website. Built only once onboarding is out of the way.
  final Widget website;

  @override
  State<AppEntryGate> createState() => _AppEntryGateState();
}

class _AppEntryGateState extends State<AppEntryGate> {
  /// `null` until the stored answer has arrived.
  bool? _completed;

  /// Set before the first write, so a second press cannot start another.
  bool _finishing = false;

  /// Whether the permissions have been asked on this launch.
  bool _askedPermissions = false;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    // [OnboardingStatus.isComplete] answers `false` rather than throwing when
    // the store cannot be read, so there is no error case to handle here: the
    // worst that happens is a user sees the onboarding again.
    final completed = await OnboardingStatus.isComplete();
    if (!mounted) return;
    setState(() => _completed = completed);

    // Only for someone who has already been through the onboarding. The
    // first-launch path asks below, in [_finish].
    if (completed) _askPermissions();
  }

  /// What Skip and Get Started both call.
  Future<void> _finish() async {
    if (_finishing || _completed == true) return;
    _finishing = true;

    await OnboardingStatus.markComplete();
    if (!mounted) return;
    setState(() => _completed = true);

    _askPermissions();
  }

  /// Asks for notifications and location, once per launch, and never awaited.
  ///
  /// This is the only place either is asked from, and it is deliberately *after*
  /// the entry flow rather than inside it. The reason is that these two
  /// questions make no sense to a user who has not seen the app yet: a first
  /// launch used to open with a notification dialog and a location dialog
  /// stacked on top of the onboarding, so somebody who had not read a single
  /// word about LyaiDeu was being asked whether it could interrupt them and
  /// where they were. The same answer, asked a few seconds later once the
  /// website is loading behind it, is a question about the app they are looking
  /// at.
  ///
  /// A launch that has already been onboarded has no onboarding to wait for, so
  /// it asks as soon as the website is on screen — which is what it did before,
  /// and is what keeps [AppPermissions]' "ask again until granted" policy intact.
  /// Each launch goes through here once, because each launch builds a new gate.
  ///
  /// Neither awaited, for the reason the call moved here in the first place: it
  /// puts system dialogs in front of the user, and holding the frame for them
  /// would stall lyaideu.com behind them. Failures are logged inside
  /// [AppPermissions] and never thrown — a permission flow that cannot start
  /// must not stop the website from loading.
  ///
  /// Deferred by one frame on purpose, so the dialog can never appear in front
  /// of the onboarding it is waiting behind.
  void _askPermissions() {
    if (_askedPermissions) return;
    _askedPermissions = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(AppPermissions.requestOnLaunch());
    });
  }

  @override
  Widget build(BuildContext context) {
    final completed = _completed;

    // The gap between launch and the answer is one platform round trip to the
    // preferences store. Filling it with the app's own background means nothing
    // flashes: this is normally covered by `SplashScreen` anyway, which is what
    // the user sees, but it is still what gets painted — and painted in white,
    // because that is the page background behind the WebView, so finishing the
    // entry flow is not a colour change either.
    if (completed == null) {
      return const ColoredBox(
        color: AppTheme.surface,
        child: SizedBox.expand(),
      );
    }

    return completed ? widget.website : widget.onboarding(context, _finish);
  }
}
