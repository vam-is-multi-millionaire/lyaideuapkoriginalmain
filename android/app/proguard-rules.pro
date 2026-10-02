# Flutter's v2 embedding resolves the generated plugin registrant by name, so
# these packages have to survive R8 even though nothing references them directly.
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }

# The webview_flutter and url_launcher plugins live under io.flutter.plugins and
# dispatch to pigeon generated APIs by name; keeping them also keeps those
# message handlers, which drive file uploads and cookies.
-keep class io.flutter.plugins.webviewflutter.** { *; }
-keep class io.flutter.plugins.urllauncher.** { *; }