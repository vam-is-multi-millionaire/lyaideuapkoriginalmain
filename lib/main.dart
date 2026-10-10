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

  // Start OneSignal before the first frame, so registration is under way
  // while the WebView is still being set up rather than after it.
  //
  // Deliberately not awaited. `OneSignal.initialize` returns once the SDK has
  // been configured locally — it is a couple of platform channel round trips —
  // and the device registers with OneSignal's own servers afterwards. Holding
  // `runApp` for it would delay the site by that much for no gain.
  //
  // A failure is logged rather than thrown: notifications are not what this
  // app is, and a push SDK that cannot start must not stop the WebView from
  // loading lyaideu.com.
  unawaited(
    OneSignalService.initialize().onError((Object error, StackTrace stack) {
      debugPrint('OneSignal could not be initialized: $error');
    }),
  );

  runApp(const LyaideuApp());
}
