import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_config.dart';

/// Answers the Geolocation API's permission request on behalf of the WebView.
///
/// ## Why this file has to exist
///
/// `navigator.geolocation` does not reach the operating system on its own. The
/// WebView raises `WebChromeClient.onGeolocationPermissionsShowPrompt`, and
/// until a host app answers it the request is **denied silently** — no dialog,
/// no error, the page simply never gets a position. `webview_flutter_android`
/// installs exactly that denying default:
///
/// ```dart
/// } else {
///   // default don't allow
///   return callback.invoke(origin, false, false);
/// }
/// ```
///
/// That is why lyaideu.com's "Use my current location" button currently ends
/// with the site's own *"Check the browser permission and try again"* message
/// on a site the user has already been using in a browser successfully.
///
/// ## When the question is asked
///
/// Only when the website asks, which for lyaideu.com is only on the checkout
/// map, the profile address form and phone sign-up — three places where the
/// user has just tapped a button that says they want their location. Nothing is
/// requested at launch. The site used to show a first-visit banner and removed
/// it for exactly that reason, and an app that asked on every launch would be
/// reintroducing the interruption at a level the user cannot see coming.
///
/// No dialog of this app's own is drawn, so the user goes from tapping the
/// website's button straight to the Android system prompt. That is what Chrome
/// does, and it keeps the app's founding rule true — it draws nothing over the
/// page. The website already reports a refusal in its own words, in the place
/// the user was looking.
///
/// ## Who is ever given location
///
/// Only the app's own origin, and only over HTTPS. The WebView renders
/// third-party frames — the eSewa and Khalti payment forms, the Google map —
/// and they run in the same origin-aware world as the page. A payment iframe
/// asking for a customer's location is exactly the sort of request that should
/// not be answered by a delivery app on the user's behalf. The embedded map
/// needs no geolocation of its own: the site passes it coordinates.
abstract final class LocationPermissions {
  const LocationPermissions._();

  static const MethodChannel _channel = MethodChannel(
    'com.lyaideu.app/location_permission',
  );

  /// The host whose pages may be given a position.
  static final String _homeHost = Uri.parse(AppConfig.homeUrl).host.toLowerCase();

  /// Whether [origin] is the LyaiDeu site itself.
  ///
  /// Scheme matters as well as host. The manifest sets
  /// `usesCleartextTraffic="false"` so no page can be served over plain HTTP,
  /// and the Geolocation API is only offered to secure origins anyway — but
  /// checking here means a surprising origin cannot be granted by accident even
  /// if that ever changes.
  static bool isOwnSite(String origin) {
    final uri = Uri.tryParse(origin.trim());
    if (uri == null) return false;
    if (uri.scheme.toLowerCase() != 'https') return false;
    return uri.host.toLowerCase() == _homeHost;
  }

  /// Answers the WebView's geolocation prompt for [request].
  ///
  /// Always returns, which matters more than it looks: the caller is a
  /// `Future` the plugin awaits, and a prompt that never resolves leaves the
  /// page's `getCurrentPosition` hanging until its own timeout expires — long
  /// after the user has walked away.
  static Future<GeolocationPermissionsResponse> respondTo(
    GeolocationPermissionsRequestParams request,
  ) async {
    if (!isOwnSite(request.origin)) {
      debugPrint(
        'Location refused for ${request.origin}: not the LyaiDeu site.',
      );
      return const GeolocationPermissionsResponse(allow: false, retain: false);
    }

    // Ask first, prompt second. A user who already granted this has answered,
    // and putting a dialog in front of them every time they tap the website's
    // button would be the app second-guessing them.
    var granted = await isGranted();
    if (!granted) granted = await requestFromSystem();

    // Retained only on a grant. Caching a refusal would be worse than not
    // caching anything: the user could grant the permission from system
    // settings afterwards and tap the button again, and the WebView would
    // refuse them anyway on the strength of an answer the app made before they
    // had the chance to change their mind.
    return GeolocationPermissionsResponse(allow: granted, retain: granted);
  }

  /// Whether the operating system already lets this app read a position.
  ///
  /// Never prompts. Used to skip the system dialog entirely when the answer is
  /// already known, which is what keeps the site usable after the first grant:
  /// tapping "Use my current location" twice must not put a dialog in front of
  /// the user the second time.
  static Future<bool> isGranted() => _invoke('isGranted');

  /// Asks the operating system for location, showing the system dialog.
  ///
  /// Returns whether it is granted afterwards, which is `false` for a refusal,
  /// for "don't ask again", and for any failure to reach the native side. All
  /// three mean the same thing to the caller: the page does not get a position
  /// and says so itself.
  ///
  /// Both `ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION` are requested
  /// together, which is what makes Android 12 and newer offer the user the
  /// precise / approximate choice. On Android 11 and older the coarse grant is
  /// simply implied, and either is enough — the site's map is perfectly usable
  /// on an approximate fix.
  static Future<bool> requestFromSystem() => _invoke('request');

  static Future<bool> _invoke(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException catch (error) {
      debugPrint('Location permission "$method" failed: $error');
      return false;
    } on MissingPluginException {
      // Not Android, or the native side is not there. Either way the answer is
      // no; there is no fallback that could produce a position.
      return false;
    }
  }
}
