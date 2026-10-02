import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'src/app.dart';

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

  runApp(const LyaideuApp());
}
