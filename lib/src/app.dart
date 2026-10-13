import 'dart:async';

import 'package:flutter/material.dart';

import 'app_config.dart';
import 'app_entry_gate.dart';
import 'app_theme.dart';
import 'notifications/local_notifications.dart';
import 'notifications/notification_center.dart';
import 'notifications/one_signal_service.dart';
import 'onboarding/onboarding_page.dart';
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

    // A tap on a push notification is the same navigation as a tap on one the
    // app posted itself, so it goes to the same [NotificationCenter.open]. That
    // method holds the URL until the WebView attaches, which is what makes a
    // cold start work: the notification is what launched the app, so the page
    // it points at does not exist yet when the tap arrives.
    //
    // The SDK replays any click that landed before this listener was
    // registered, so a tap that opened the app is not lost to a race.
    OneSignalService.addClickListener(_center.open);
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
      // The WebView is the app. Notification permission is asked from `main`,
      // before the first frame, so nothing has to wrap this to raise it.
      //
      // [AppEntryGate] is in front of it because a first launch opens on the
      // onboarding rather than on the site. It reads one flag, shows the
      // onboarding if the flag says the user has not been through it, and
      // swaps in the WebView once they have — so the site is not loaded, and
      // the WebView is not built, behind the onboarding.
      //
      // [NotificationCenter] is handed down rather than inherited because the
      // WebView is the only thing that can act on it — it starts the poll once
      // the cookie jar has a session, and it is what loads the page a tapped
      // notification points at. Nothing is drawn from it. It is owned here
      // rather than by [WebViewPage] so that it outlives the route, and so
      // that a notification tapped while the onboarding is still up is held by
      // `open` until the WebView attaches.
      home: AppEntryGate(
        onboarding: (
          BuildContext context,
          Future<void> Function() onFinished,
        ) => OnboardingPage(onFinished: onFinished),
        website: WebViewPage(notificationCenter: _center),
      ),
    );
  }
}
