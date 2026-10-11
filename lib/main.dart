import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';
import 'src/notifications/notification_permission.dart';
import 'src/notifications/one_signal_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Draw behind the status and navigation bars so the website gets the whole
  // screen. `WebViewPage` keeps the page itself clear of the system UI, the
  // display cutout and the on-screen keyboard, so the bars always sit on the
  // app's white background and need dark icons.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // Start OneSignal before the first frame, so registration is under way
  // while the WebView is still being set up rather than after it.
  //
  // Deliberately not awaited. `OneSignal.initialize` returns once the SDK has
  // been configured locally — it is a couple of platform channel round trips —
  // and the device registers with OneSignal's own servers afterwards. Holding
  // `runApp` for it would delay the site by that much for no gain.
  //
  // The permission prompt is chained onto the *same* future rather than started
  // alongside it. Asking is a call into the SDK, so it has to happen after the
  // SDK is up, and ordering it here means the first launch asks exactly once
  // however long initialization took.
  //
  // A failure is logged rather than thrown: notifications are not what this
  // app is, and a push SDK that cannot start must not stop the WebView from
  // loading lyaideu.com. It also leaves the "asked" flag unwritten, so the next
  // launch asks again rather than the prompt being lost to a bad network.
  unawaited(_startNotifications());

  runApp(const LyaideuApp());
}

/// Brings push notifications up, then asks for permission if this is the
/// user's first launch.
Future<void> _startNotifications() async {
  try {
    await OneSignalService.initialize();
    await NotificationPermission.requestOnFirstLaunch();
  } on Object catch (error) {
    debugPrint('Push notifications could not be started: $error');
  }
}
