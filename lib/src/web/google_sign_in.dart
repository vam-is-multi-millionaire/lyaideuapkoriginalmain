import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_config.dart';

/// Runs LyaiDeu's "Sign in with Google" flow outside the WebView and brings the
/// result back into it.
///
/// ## Why the flow cannot stay inside the WebView
///
/// lyaideu.com's Google button is an ordinary server-side OAuth 2.0
/// authorization code flow:
///
/// ```
/// GET /google_login
///   -> 302 Set-Cookie: PHPSESSID=…  (and the OAuth `state` is stored in it)
///        Location: https://accounts.google.com/o/oauth2/v2/auth?…
///                  &prompt=select_account&redirect_uri=…%2Fgoogle_callback.php
/// GET /google_callback.php?code=…&state=…
///   -> the session is logged in and redirected to the page that asked for it
/// ```
///
/// Google builds the "choose an account" list out of **its own cookies in the
/// browser profile** (`SID`/`SSID` on `google.com`). Chrome has them. An
/// Android WebView has a completely separate cookie jar that has never seen
/// Google, so the chooser comes up with an empty list and falls straight through
/// to "Use another account" — the app behaves as if the phone had no Google
/// account on it, and the user is pushed into typing a new one.
///
/// Google deliberately does not enumerate the device's accounts into embedded
/// web content, so there is no WebView setting, cookie or script that can put
/// the phone's accounts into that list. The only component that has them is
/// real Chrome, so real Chrome is where the account chooser has to happen.
///
/// ## Why that still ends up logged in inside the app
///
/// Chrome and the WebView cannot share cookies, so handing the flow to Chrome
/// naively would sign the user in to lyaideu.com *in Chrome* and leave the app
/// logged out. The handoff therefore splits the flow in half:
///
/// 1. The **WebView** makes the `/google_login` request, so the `PHPSESSID`
///    that owns the OAuth `state` is created in the WebView's cookie jar.
/// 2. The redirect to `accounts.google.com` is intercepted and opened in a
///    Chrome Custom Tab, which is where the account chooser shows the accounts
///    that are actually on the phone. One tap signs in with Google.
/// 3. Google redirects to `https://lyaideu.com/google_callback.php?code=…`.
///    Android may route that to the app as a verified
///    [App Link](https://developer.android.com/training/app-links), but Chrome
///    does not hand a server-side redirect to an app without a user gesture, so
///    that alone cannot be relied on.
/// 4. If Chrome keeps the redirect, the site recognises the app-marked OAuth
///    state and shows `app_handoff.php`, which opens
///    `com.lyaideu.app://oauth?url=…` by itself. That deep link carries the
///    untouched callback URL back to the app, with a button as the fallback for
///    a browser that will not follow it automatically.
/// 5. Either way the app replays that exact URL **inside the WebView**. It
///    holds the `PHPSESSID` that matches the `state`, so the server validates
///    the state, exchanges the code and logs the session in — in the WebView,
///    where the rest of the app lives.
///
/// So the user taps their existing account once and lands back in the app
/// already signed in. The verified App Link is the zero-tap path when Android
/// trusts it; the deep-link page is the reliable path when Chrome blocks the
/// redirect. See the "Google sign in" section of the README.
abstract final class GoogleSignIn {
  /// Hosts that own Google's account chooser.
  ///
  /// `accounts.youtube.com` is here because Google's own sign-in bounces
  /// through it for some account-management paths. Anything else Google serves
  /// during the flow (`www.google.com`, `gds.google.com`, consent screens) is
  /// only ever reached from inside the Custom Tab, which owns itself.
  static const Set<String> _signInHosts = {
    'accounts.google.com',
    'accounts.youtube.com',
  };

  /// The one LyaiDeu path that must come back to the app.
  ///
  /// This has to stay in step with the `android:pathPrefix` in
  /// `MainActivity`'s App Link intent filter in the Android manifest; both are
  /// the same one-line fact about the website.
  static const String _callbackPath = '/google_callback.php';

  /// The site's Google entry point.
  ///
  /// It must run in the WebView, because its response is what creates the
  /// session that owns the OAuth `state`. The app asks for the app-marked
  /// variant so the website can tell this flow from an ordinary browser login.
  static const String _googleLoginPath = '/google_login';

  /// The app's own scheme, used when Chrome keeps the OAuth redirect instead of
  /// handing a verified App Link to the app.
  ///
  /// The value must match the second `<data>` intent filter in
  /// `AndroidManifest.xml`.
  static const String _handoffScheme = 'com.lyaideu.app';

  /// The host of the browser → app hand-off URL.
  static const String _handoffHost = 'oauth';

  /// Carries the callback URL from `MainActivity` to Dart.
  static const MethodChannel _channel = MethodChannel(
    'com.lyaideu.app/google_sign_in',
  );

  /// Whether [url] is a Google sign-in page that the WebView must not render.
  ///
  /// Only the first hop into Google reaches this check: once the flow is inside
  /// the Custom Tab, every later navigation belongs to Chrome and never comes
  /// back through the app.
  static bool isSignIn(Uri url) {
    final host = url.host.toLowerCase();
    return _signInHosts.any((h) => host == h || host.endsWith('.$h'));
  }

  /// Whether [url] is the LyaiDeu Google callback.
  ///
  /// This is the trust boundary for the App Link: the URL arrives from an
  /// `Intent` that any installed app is free to send, and the only thing the app
  /// does with a URL that passes is load it in the WebView. So the check is
  /// exact rather than generous — `https`, the app's own host and no other, and
  /// the one callback path and no other. A URL that does not match is dropped
  /// rather than reported.
  static bool isCallback(String url) {
    final parsed = Uri.tryParse(url);
    return parsed != null && _isCallbackUri(parsed);
  }

  static bool _isCallbackUri(Uri parsed) =>
      parsed.scheme.toLowerCase() == 'https' &&
      parsed.host.toLowerCase() == _homeHost &&
      parsed.path.toLowerCase() == _callbackPath;

  /// Returns the LyaiDeu callback carried by [url], or `null` if it carries
  /// none.
  ///
  /// Two shapes are accepted:
  ///
  /// * the callback URL itself, delivered by a verified App Link; and
  /// * `com.lyaideu.app://oauth?url=…`, the button on `app_handoff.php`, which
  ///   Chrome opens when it will not hand the OAuth redirect to the app.
  ///
  /// The second is only a carrier, so the URL it carries has to pass the same
  /// exact https check as the first. That keeps the trust boundary in one place:
  /// nothing is loaded in the WebView unless it is the app's own callback on
  /// the app's own host.
  static String? callbackFrom(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;

    if (_isCallbackUri(parsed)) return parsed.toString();

    if (parsed.scheme.toLowerCase() != _handoffScheme ||
        parsed.host.toLowerCase() != _handoffHost) {
      return null;
    }

    final carried = parsed.queryParameters['url'];
    if (carried == null) return null;

    final callback = Uri.tryParse(carried);
    if (callback == null || !_isCallbackUri(callback)) return null;
    return callback.toString();
  }

  /// Whether [url] is the site's Google entry point.
  ///
  /// It stays in the WebView; only the app-marked variant is requested. See
  /// [_googleLoginPath].
  static bool isGoogleLogin(Uri url) =>
      url.scheme.toLowerCase() == 'https' &&
      url.host.toLowerCase() == _homeHost &&
      url.path.toLowerCase() == _googleLoginPath;

  /// [url] with the app marker added, preserving any query the site put there
  /// (for example `?intent=link` from the Profile page).
  ///
  /// `google_login.php` stores the marker in the OAuth `state`; the callback
  /// reads it there even though it arrives in a different cookie jar. Nothing
  /// about the web flow changes, because only the app adds it.
  static Uri appLoginUrl(Uri url) => url.replace(
    queryParameters: <String, String>{...url.queryParameters, 'app': '1'},
  );

  /// The app's own host, taken from the site it wraps rather than repeated.
  static String get _homeHost =>
      Uri.parse(AppConfig.homeUrl).host.toLowerCase();

  /// Opens [url] in a Chrome Custom Tab so the user can pick a real account.
  ///
  /// `LaunchMode.inAppBrowserView` is what makes this a Custom Tab rather than
  /// the browser app: it is a tab in the app's own task, on top of the WebView.
  /// That is what lets the callback bring the user straight back to the app —
  /// `MainActivity` is `singleTask`, so the delivered link brings the task
  /// forward and closes the tab instead of stacking a second activity on top of
  /// it.
  ///
  /// The address bar is kept visible (`showTitle`) on purpose. This is a login,
  /// it is the one screen in the app that is not LyaiDeu's own design, and being
  /// able to see that the user really is on `accounts.google.com` is worth the
  /// one line of chrome.
  ///
  /// A device with no Custom Tabs provider at all falls back to the plugin's own
  /// in-app WebView, where the empty account list is what we started with.
  /// That is still better than stranding the user, and [handOffToChrome]
  /// reports it so the caller can say so.
  static Future<bool> handOffToChrome(Uri url) async {
    try {
      return await launchUrl(
        url,
        mode: LaunchMode.inAppBrowserView,
        browserConfiguration: const BrowserConfiguration(showTitle: true),
      );
    } on Object {
      // No browser on the device at all. `launchUrl` throws rather than
      // returning false on some platforms, so both shapes are folded together.
      return false;
    }
  }

  /// Installs the callback listener and returns a callback that already arrived.
  ///
  /// [complete] is called once per callback for as long as the engine lives,
  /// with the validated LyaiDeu callback URL rather than the raw Intent data.
  ///
  /// The App Link (or the `app_handoff.php` deep link) can cold-start the app,
  /// so a callback may already be waiting in `MainActivity` before Dart exists.
  /// The native side holds on to the URL rather than pushing it, so that cannot
  /// race with the handler installed here: either it is already stored and comes
  /// back from this call, or it arrives later through the handler.
  ///
  /// The one that already arrived is **returned** rather than pushed through
  /// [complete], because the first thing the app does with it is load it in
  /// place of the home page. Loading the home page first and the callback
  /// second would put the wrong page on screen and then replace it.
  static Future<String?> attach(
    Future<void> Function(String url) complete,
  ) async {
    if (!_isAndroid) return null;

    _channel.setMethodCallHandler((call) async {
      if (call.method != 'onGoogleCallback') return null;

      final raw = call.arguments;
      if (raw is! String) return null;

      final callback = callbackFrom(raw);
      if (callback != null) await complete(callback);
      return null;
    });

    final pending = await _takePendingCallback();
    return pending == null ? null : callbackFrom(pending);
  }

  static Future<String?> _takePendingCallback() async {
    try {
      return await _channel.invokeMethod<String>('takePendingCallback');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Google sign-in is an Android browser and App Link feature; no other
  /// platform is a supported target for this app.
  static bool get isAndroid => _isAndroid;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
}
