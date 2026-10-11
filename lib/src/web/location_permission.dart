import 'package:flutter/foundation.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_config.dart';
import '../permissions/app_permissions.dart';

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
/// That is why lyaideu.com's "Use my current location" button ended on its own
/// *"Check the browser permission and try again"* message: a permission that
/// did not exist in a wrapper app.
///
/// ## When the question is asked
///
/// Twice over, deliberately, and for different reasons.
///
/// **When the website asks.** lyaideu.com asks for a position on the checkout
/// map, the profile address form and phone-number sign-up, three places where
/// the user has just tapped a button that says they want their location.
/// Nothing is prompted here that the user did not already ask for.
///
/// **And once per launch, on top.** If it is still not granted,
/// [AppPermissions.requestOnLaunch] asks again. See that class for why asking
/// until the answer is yes is the right call for a question the user may well
/// have answered before they knew what the app was.
///
/// No dialog of this app's own is drawn in either case, so the user goes from a
/// tap to the Android system prompt. That is what Chrome does, and it keeps the
/// app's founding rule true: it draws nothing over the page. The website
/// already reports a refusal in its own words, in the place the user was
/// looking.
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
  /// Always returns, and that matters more than it looks: the caller is a
  /// `Future` the plugin awaits, and a prompt that never resolves leaves the
  /// page's `getCurrentPosition` hanging until its own timeout expires — long
  /// after the user has walked away. A failure to reach the system is therefore
  /// answered as a plain refusal rather than allowed to escape.
  static Future<GeolocationPermissionsResponse> respondTo(
    GeolocationPermissionsRequestParams request,
  ) async {
    if (!isOwnSite(request.origin)) {
      debugPrint(
        'Location refused for ${request.origin}: not the LyaiDeu site.',
      );
      return const GeolocationPermissionsResponse(allow: false, retain: false);
    }

    bool granted;
    try {
      // Ask first, prompt second. A user who already granted this has answered,
      // and putting a dialog in front of them every time they tap the website's
      // button would be the app second-guessing them.
      granted = await isGranted();
      if (!granted) granted = await requestFromSystem();
    } on Object catch (error) {
      debugPrint('Could not reach the system for location: $error');
      granted = false;
    }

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
  ///
  /// Throws if the native side cannot be reached, so that a caller can tell
  /// "not granted" from "could not find out". [respondTo] is the one that has to
  /// survive it.
  static Future<bool> isGranted() =>
      AppPermissions.isGranted(AppPermission.location);

  /// Asks the operating system for location, showing the system dialog.
  ///
  /// Goes through [AppPermissions] rather than straight to the platform, so that
  /// this path and the once-per-launch ask share one policy and one idea of what
  /// the system will and will not still ask about.
  static Future<bool> requestFromSystem() =>
      AppPermissions.request(AppPermission.location);
}
