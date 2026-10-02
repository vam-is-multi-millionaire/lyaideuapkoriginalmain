import 'package:flutter/material.dart';

import '../../app_theme.dart';

/// Shown in place of the WebView when a page cannot be loaded, for example
/// while the device is offline or the server is unreachable.
class UnavailableView extends StatelessWidget {
  const UnavailableView({required this.onRetry, super.key});

  /// Invoked when the user asks to try loading the page again.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ColoredBox(
      color: AppTheme.surface,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.wifi_off_rounded,
                  size: 48,
                  color: AppTheme.primary,
                ),
                const SizedBox(height: 20),
                Text('No connection', style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  'We could not reach lyaideu.com. '
                  'Check your internet connection and try again.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 28),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
