import 'package:flutter/material.dart';

import 'app_config.dart';
import 'app_theme.dart';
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
      // The WebView is the whole app. Notification permission is asked from
      // `main`, before the first frame, so nothing has to wrap this to raise it.
      home: const WebViewPage(),
    );
  }
}
