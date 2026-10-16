import 'dart:async';

import 'package:flutter/material.dart';

import '../loading_style.dart';

/// Covers the page with the skeleton, then dissolves and gets out of the tree.
///
/// [visible] starts `true` and flips to `false` exactly once, when the page it
/// covers has finished loading. The overlay fades out over [LoadingStyle.fade]
/// and then removes itself, so no transparent layer is left compositing over
/// the WebView for the rest of the session.
///
/// The overlay is never interactive: it sits over a page that is still
/// loading, and a tap landing on the WebView behind it would go to a document
/// that is not there yet.
///
/// With reduced motion there is no fade — the skeleton is simply there, and
/// then it is simply gone. A cross-fade *is* motion, and honouring the
/// preference halfway is not honouring it.
class LoadingOverlay extends StatefulWidget {
  const LoadingOverlay({
    required this.visible,
    required this.onFinished,
    required this.child,
    super.key,
  });

  /// Whether the skeleton is still needed. Flips `true` to `false` once.
  final bool visible;

  /// Called once the fade has finished, so the owner can take the overlay out
  /// of the tree entirely rather than compositing an empty layer over the
  /// WebView for the rest of the session.
  final VoidCallback onFinished;

  /// The skeleton. Built once; removed after the fade.
  final Widget child;

  @override
  State<LoadingOverlay> createState() => _LoadingOverlayState();
}

class _LoadingOverlayState extends State<LoadingOverlay>
    with SingleTickerProviderStateMixin {
  /// Runs the dissolve. Reads 1 while the skeleton is up, 0 once gone.
  ///
  /// Wired 1 to 0 rather than 0 to 1 on purpose: a fade that starts at 0
  /// drops everything under it from the semantics tree for as long as it sits
  /// there. Starting at 1 keeps the overlay present for exactly as long as it
  /// is visible.
  late final Animation<double> _dissolve;

  late final AnimationController _controller;

  /// Whether the fade has finished and the overlay has left the tree.
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: LoadingStyle.fade);
    _dissolve = Tween<double>(begin: 1, end: 0).animate(_controller);
  }

  @override
  void didUpdateWidget(LoadingOverlay old) {
    super.didUpdateWidget(old);
    if (!widget.visible && old.visible) unawaited(_fadeOut());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Plays the dissolve, then leaves the tree.
  Future<void> _fadeOut() async {
    if (MediaQuery.disableAnimationsOf(context)) {
      _finish();
      return;
    }

    // Disposing the widget, or a test ending mid-fade, stops the ticker and
    // makes the future fail with [TickerCanceled]. That is the expected end of
    // this call, not a problem.
    try {
      await _controller.forward().orCancel;
    } on TickerCanceled {
      return;
    }
    _finish();
  }

  void _finish() {
    if (_gone || !mounted) return;
    setState(() => _gone = true);
    widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    return IgnorePointer(
      child: FadeTransition(opacity: _dissolve, child: widget.child),
    );
  }
}
