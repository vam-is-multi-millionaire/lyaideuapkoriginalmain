import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';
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

  // Deliberately not awaited.
  //
  // `OneSignal.initialize` returns once the SDK has been configured locally — a
  // couple of platform channel round trips — and the device registers with
  // OneSignal's own servers afterwards, so awaiting it would delay the site for
  // that much and gain nothing. Nothing here is awaited for that reason, which
  // is also why the tap listener in `app.dart` may register before this has
  // finished; `OneSignalService` holds the handler until the SDK is ready.
  //
  // Failures are logged rather than thrown: push notifications are not what
  // this app is, and a failure must not stop the WebView from loading
  // lyaideu.com.
  //
  // The notification and location permissions used to be asked from here too.
  // They are not any more — they now wait until the app has finished its entry
  // flow and is showing the website, so that a user who has just installed the
  // app is not met by two system dialogs before they have seen what it is. See
  // `_askPermissions` in `src/app_entry_gate.dart`, which is the only place they
  // are asked from now.
  unawaited(_startNotifications());

  runApp(const LyaideuApp());
}

/// Starts the push SDK.
///
/// The permission question is *not* here. It goes through [AppPermissions] like
/// everything else, so notifications and location share one policy rather than
/// this file quietly holding a second one.
Future<void> _startNotifications() async {
  try {
    await OneSignalService.initialize();
  } on Object catch (error) {
    debugPrint('Push notifications could not be started: $error');
  }
}
