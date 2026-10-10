import 'package:flutter/material.dart';

import 'app_config.dart';
import 'app_theme.dart';
import 'notifications/push_subscription_verifier.dart';
import 'web/web_view_page.dart';

/// Root widget of the LyaiDeu app.
class LyaideuApp extends StatelessWidget {
  const LyaideuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // The verifier draws nothing itself — it watches the OneSignal
      // subscription and shows its dialog over whatever is on screen, so the
      // WebView stays the only page in the app.
      home: const PushSubscriptionVerifier(child: WebViewPage()),
    );
  }
}
