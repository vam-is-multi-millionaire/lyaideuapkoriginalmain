import 'dart:async';

import 'package:flutter/material.dart';

import 'app_config.dart';
import 'app_theme.dart';
import 'notifications/local_notifications.dart';
import 'notifications/notification_center.dart';
import 'web/web_view_page.dart';

/// Root widget of the LyaiDeu app.
class LyaideuApp extends StatefulWidget {
  const LyaideuApp({super.key});

  @override
  State<LyaideuApp> createState() => _LyaideuAppState();
}

class _LyaideuAppState extends State<LyaideuApp> {
  /// The live order feed.
  ///
  /// Owned here rather than by [WebViewPage] because its lifetime is not the
  /// WebView's. A notification arrives while the user is on any page of the
  /// site, and one that restarted with the WebView would re-read the feed from
  /// nothing every time they navigated, re-alerting on rows it had already
  /// announced. It is also the only way a tap on the system notification can be
  /// answered: the tap can land before any page exists, and see
  /// [NotificationCenter.open].
  final NotificationCenter _center = NotificationCenter();

  @override
  void initState() {
    super.initState();
    unawaited(LocalNotifications.initialize(onOpen: _center.open));
  }

  @override
  void dispose() {
    _center.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // The WebView is the whole app. Notification permission is asked from
      // `main`, before the first frame, so nothing has to wrap this to raise it.
      //
      // [NotificationCenter] is handed down rather than inherited because the
      // WebView is the only thing that can act on it — it starts the poll once
      // the cookie jar has a session, and it is what loads the page a tapped
      // notification points at. Nothing is drawn from it.
      home: WebViewPage(notificationCenter: _center),
    );
  }
}
