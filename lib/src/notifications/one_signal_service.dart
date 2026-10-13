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
export 'package:onesignal_flutter/onesignal_flutter.dart'
    show OSLogLevel, OSNotificationClickEvent;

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
  /// Push permission is deliberately **not** requested here, and neither is the
  /// prompt. Both live in `AppPermissions`, which owns one policy for
  /// notifications and location alike — asking from two places is how the two
  /// drifted apart in the first place.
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

    // A tap may already be waiting: `app.dart` registers its handler before
    // this point, because `main` does not await initialization.
    _attachClickListener();
  }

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

  /// The customer this device currently receives pushes for, or `null`.
  static int? _boundUserId;

  /// Ties the device to the LyaiDeu account [userId], so that lyaideu.com can
  /// address a push to "user 128" and have it arrive here.
  ///
  /// ## Why the external id is built here
  ///
  /// The server builds the matching string in `lyaideu_push_external_id()`
  /// (site_config.php). Both sides derive it from the same rule — `user_` plus
  /// the numeric account id — and **neither may invent its own format**. If they
  /// ever diverge the customer simply stops receiving order updates, with no
  /// error anywhere: OneSignal is asked to reach an alias nobody has, and
  /// reports success.
  ///
  /// Repeated calls for the same account are dropped. The feed is polled every
  /// five seconds, and re-running `login` on each one would be a pointless
  /// platform channel round trip forever.
  static Future<void> bindUser(int userId) async {
    if (userId <= 0 || _boundUserId == userId || !_isInitialized) return;
    final externalId = externalIdFor(userId);
    try {
      await OneSignal.login(externalId);
      _boundUserId = userId;
      debugPrint('Push notifications bound to $externalId.');
    } on Object catch (error) {
      debugPrint('Could not bind push notifications to a customer: $error');
    }
  }

  /// Detaches the device from whichever customer it was bound to.
  ///
  /// Called when the feed reports nobody signed in. Without it, a shared phone
  /// — or a customer who signed out and let somebody else sign in — would keep
  /// receiving the previous account's order updates, which is both a privacy
  /// problem and the sort of thing that gets an app uninstalled.
  static Future<void> clearUser() async {
    if (_boundUserId == null || !_isInitialized) return;
    final previous = _boundUserId;
    _boundUserId = null;
    try {
      await OneSignal.logout();
      debugPrint('Push notifications detached from user $previous.');
    } on Object catch (error) {
      debugPrint('Could not detach push notifications: $error');
    }
  }

  /// The OneSignal identity of a LyaiDeu customer.
  ///
  /// Must match `lyaideu_push_external_id()` on the server exactly.
  static String externalIdFor(int userId) => 'user_$userId';

  /// Routes a tap on a push notification to [onOpen].
  ///
  /// Registration is safe to call before the SDK has finished initialising,
  /// which is not a theoretical case: `main` starts [initialize] without
  /// awaiting it, so `LyaideuApp.initState` normally runs first. The handler is
  /// therefore held here and attached by [initialize] the moment the SDK is
  /// ready, rather than being dropped on the floor.
  ///
  /// That ordering is what makes a cold start work at all. The common case is a
  /// customer tapping a notification from the shade, which is what launched the
  /// app, so the click lands before anything in the app has started.
  /// `onesignal_flutter` buffers any click that arrives before a listener
  /// exists and replays it the moment one registers, so nothing is lost in
  /// between.
  static void addClickListener(void Function(Uri url) onOpen) {
    _pendingOpenHandler = onOpen;
    _attachClickListener();
  }

  static void Function(Uri url)? _pendingOpenHandler;

  static bool _clickListenerAttached = false;

  static void _attachClickListener() {
    final onOpen = _pendingOpenHandler;
    if (_clickListenerAttached || !_isInitialized || onOpen == null) return;
    _clickListenerAttached = true;

    OneSignal.Notifications.addClickListener((OSNotificationClickEvent event) {
      final url = _linkOf(event);
      if (url == null) return;
      debugPrint('Push notification tapped: $url');
      onOpen(url);
    });
  }

  /// The address a tapped push should open, or `null` when it carries none.
  ///
  /// ## Why this resolves instead of parsing
  ///
  /// The server sends the site's own **relative** link — `orders?id=12`, exactly
  /// as it is stored in the `notifications` table — because that is what the
  /// website's own bell uses and there is no reason for the two to differ.
  ///
  /// But a relative Uri handed straight to the WebView's `loadRequest` resolves
  /// against nothing, and the navigation quietly does nothing. That is precisely
  /// the bug this method exists to prevent: tapping a push opened the app and
  /// then sat on the home page, looking for all the world like a link that was
  /// not there. Resolving against [AppConfig.homeUrl] is the same thing
  /// [OrderNotification.target] does for a notification the app posted itself, so
  /// both paths open the same page for the same row.
  ///
  /// ## Why every field is read, not just one
  ///
  /// A message can carry its link in several places and they are not
  /// interchangeable, because they come from different parts of the OneSignal
  /// dashboard and different senders:
  ///
  /// * `result.url` — the **URL** field on a dashboard message, the one a person
  ///   fills in by hand. This is the one a manually sent promotion uses.
  /// * `notification.launchUrl` — the same URL as the SDK resolved it.
  /// * `additionalData['link']` — what this app's own server sends.
  /// * `additionalData['url']` — a custom field a dashboard message may carry.
  ///
  /// Reading only the first would make taps work for messages this app sent and
  /// silently do nothing for the ones an administrator composed by hand, which
  /// looks exactly like the feature not working at all. They are tried in that
  /// order and the first that resolves to something usable wins.
  static Uri? _linkOf(OSNotificationClickEvent event) {
    for (final link in _candidateLinks(event)) {
      final resolved = Uri.parse(AppConfig.homeUrl).resolve(link);
      if (resolved.hasScheme) return resolved;
    }
    return null;
  }

  /// Every link the tapped notification carries, most specific first.
  ///
  /// The `data` block is a free-form map, so every value is treated as
  /// untrusted and coerced rather than cast.
  static List<String> _candidateLinks(OSNotificationClickEvent event) {
    final links = <String>[];

    void add(Object? value) {
      if (value is String && value.trim().isNotEmpty) {
        links.add(value.trim());
      }
    }

    add(event.result.url);
    add(event.notification.launchUrl);
    final data = event.notification.additionalData;
    if (data != null) {
      add(data['link']);
      add(data['url']);
    }
    return links;
  }
}