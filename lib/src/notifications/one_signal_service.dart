import 'package:flutter/foundation.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

import '../app_config.dart';

/// Re-exported so that callers can type an SDK argument without importing the
/// SDK itself.
///
/// The point of this wrapper is that `onesignal_flutter` is a dependency of
/// this file and nothing else. Anything needed to *name* an SDK type is
/// re-exported from here, so that a file which imports the SDK directly is
/// always a file with a call in it, and a compile error — not a review comment
/// — is what catches one.
export 'package:onesignal_flutter/onesignal_flutter.dart' show OSLogLevel;

/// Every interaction with the OneSignal SDK goes through here.
///
/// The wrapper exists so that no other file has to know which SDK is behind
/// push notifications. Swapping the provider, or a future major version of the
/// SDK, is then a change to this one file plus its call sites' imports, rather
/// than a search for `OneSignal.` across the app.
abstract final class OneSignalService {
  /// Whether [initialize] has already run in this process.
  ///
  /// Initialization is idempotent on purpose rather than guarded here, because
  /// `main` is the only caller and a guard that cannot be reached is worse than
  /// no guard. This flag records what actually happened, for [initialize] to
  /// report and for a hot restart to be visible in the logs.
  static bool _isInitialized = false;

  /// Whether the SDK has been initialized in this process.
  static bool get isInitialized => _isInitialized;

  /// Starts the SDK and registers this device with OneSignal.
  ///
  /// Called from `main` before `runApp`, so that registration runs while the
  /// first frame is still being prepared rather than after the app is already
  /// on screen and usable.
  ///
  /// Push permission is deliberately **not** requested here. The prompt belongs
  /// to the first launch of the app rather than to the SDK starting, so it lives
  /// in `NotificationPermission`, which runs once [initialize] has resolved.
  static Future<void> initialize({
    String appId = AppConfig.oneSignalAppId,
  }) async {
    // Verbose in debug builds so that a developer can watch the device
    // register — the SDK logs the subscription id as it is assigned — and off
    // in release, where a user's logcat is not the place for that.
    await OneSignal.Debug.setLogLevel(
      kDebugMode ? OSLogLevel.verbose : OSLogLevel.none,
    );

    await OneSignal.initialize(appId);
    _isInitialized = true;
  }

  /// Whether the operating system would still put a permission prompt in front
  /// of the user if one were requested right now.
  ///
  /// `false` once the user has answered the question — allowed *or* denied — so
  /// a caller that respects this can never raise a second prompt at somebody
  /// who has already given their answer.
  ///
  /// On Android 12 and older notifications need no runtime permission and the
  /// system shows nothing, but the SDK still reports the question as open, so
  /// this is only ever a reason to *ask*, never a reason to assume the answer.
  static Future<bool> canRequestPermission() =>
      OneSignal.Notifications.canRequest();

  /// Shows the system prompt for notification permission.
  ///
  /// The only place the app asks. Returns whether permission is held once the
  /// prompt has been answered.
  ///
  /// `fallbackToSettings` is passed as `true`, so a user who has denied for
  /// good is taken to the app's notification settings instead of being shown
  /// a prompt Android will not display — which would otherwise leave them with
  /// no way to say yes from inside the app at all.
  static Future<bool> requestPermission() =>
      OneSignal.Notifications.requestPermission(true);

  /// Associates this device with the account identified by [externalId].
  ///
  /// This app signs users in on lyaideu.com inside a WebView and never learns
  /// their id, so nothing calls this yet. It is here so that the day the site
  /// does surface one — or the day a LyaiDeu account is created — the call
  /// already exists and is a one-liner, instead of the SDK being reached into
  /// from a widget.
  static Future<void> login(String externalId) => OneSignal.login(externalId);

  /// Detaches the device from the user [login] attached it to.
  static Future<void> logout() => OneSignal.logout();

  /// Subscribes the device to notifications addressed to [email].
  static Future<void> addEmail(String email) => OneSignal.User.addEmail(email);

  /// Subscribes the device to notifications sent to [phoneNumber] over SMS.
  static Future<void> addSms(String phoneNumber) =>
      OneSignal.User.addSms(phoneNumber);

  /// Tags the current user with [value] under [key].
  ///
  /// Tags are what a segment in the OneSignal dashboard is built from, so this
  /// is how a future "notify me when my order ships" could be targeted at the
  /// people who actually placed one.
  static Future<void> addTag(String key, String value) =>
      OneSignal.User.addTagWithKey(key, value);

  /// Removes the tag [key] from the current user.
  static Future<void> removeTag(String key) => OneSignal.User.removeTag(key);

  /// How much the SDK writes to logcat.
  static Future<void> setLogLevel(OSLogLevel level) =>
      OneSignal.Debug.setLogLevel(level);
}