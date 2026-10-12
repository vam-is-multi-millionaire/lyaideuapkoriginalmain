import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'onboarding/onboarding_status.dart';

/// Decides what the app opens on: the onboarding, or the website.
///
/// This is the whole of the app's routing, and it exists so that the first-launch
/// question lives in one place instead of inside the WebView screen. Nothing
/// below it knows that onboarding exists, and nothing above it has to repeat the
/// answer.
///
/// Two rules, and they are the reason this is not simply a `bool` in `main`:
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
  }

  /// What Skip and Get Started both call.
  Future<void> _finish() async {
    if (_finishing || _completed == true) return;
    _finishing = true;

    await OnboardingStatus.markComplete();
    if (!mounted) return;
    setState(() => _completed = true);
  }

  @override
  Widget build(BuildContext context) {
    final completed = _completed;

    // The gap between launch and the answer is one platform round trip to the
    // preferences store. Filling it with the app's own background means the
    // handover is invisible: the native launch window is white, and so is the
    // WebView that loads lyaideu.com into a white page, and so is this.
    if (completed == null) {
      return const ColoredBox(
        color: AppTheme.surface,
        child: SizedBox.expand(),
      );
    }

    return completed ? widget.website : widget.onboarding(context, _finish);
  }
}
