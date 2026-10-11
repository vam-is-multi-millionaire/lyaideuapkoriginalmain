import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';
import 'src/notifications/one_signal_service.dart';
import 'src/permissions/app_permissions.dart';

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

  // Both of these are deliberately not awaited.
  //
  // `OneSignal.initialize` returns once the SDK has been configured locally — a
  // couple of platform channel round trips — and the device registers with
  // OneSignal's own servers afterwards, so awaiting it would delay the site for
  // that much and gain nothing. OneSignal sends no messages today anyway;
  // lyaideu.com never calls its API. See README.
  //
  // The permission requests are not awaited either, but for the opposite
  // reason: they put a system dialog in front of the user, and holding `runApp`
  // until they are answered would leave the app showing nothing at all — not
  // even a frame — for as long as the user takes to read them.
  //
  // Failures are logged rather than thrown: notifications and location are not
  // what this app is, and a permission flow that cannot start must not stop the
  // WebView from loading lyaideu.com.
  unawaited(_startNotifications());
  unawaited(AppPermissions.requestOnLaunch());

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
