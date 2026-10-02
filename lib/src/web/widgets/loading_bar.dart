import 'package:flutter/material.dart';

import '../../app_theme.dart';

/// A thin progress bar pinned to the top of the page while it loads.
///
/// It sits directly above the WebView so it never covers any website content.
class LoadingBar extends StatelessWidget {
  const LoadingBar({required this.progress, required this.visible, super.key});

  /// Page load progress in the range 0-100.
  final int progress;

  /// Whether a page is currently loading.
  final bool visible;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: LinearProgressIndicator(
          // Returning to 0 on completion makes the bar slide back and fade
          // out instead of snapping to full width and flashing.
          value: progress / 100,
          minHeight: 2.5,
          backgroundColor: Colors.transparent,
          valueColor: const AlwaysStoppedAnimation(AppTheme.primary),
        ),
      ),
    );
  }
}
