import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

import '../app_config.dart';
import 'order_notification.dart';

/// One poll of the notification feed, plus what the app needs to know about the
/// server itself.
class NotificationFeed {
  const NotificationFeed({
    required this.items,
    required this.unread,
    required this.reportsOrderStatus,
    required this.userId,
    required this.pushEnabled,
    required this.pushProblem,
  });

  /// Newest first, exactly as `api/notifications.php` orders them.
  final List<OrderNotification> items;

  /// The server's own unread count. Authoritative, and preferred over counting
  /// the items, because the feed is capped at 40 rows and a busy account can
  /// have more unread than are in it.
  final int unread;

  /// Whether the server answered with `order_status` values this build can
  /// understand.
  ///
  /// This is how the app detects that the matching change to
  /// `api/notifications.php` has actually been uploaded. Without it there is
  /// no way to know whether "this order has no status" means "the order is
  /// finished" or "the server is an older build", and guessing wrong in the
  /// first direction is what would pin a banner to the screen for an order that
  /// was delivered days ago.
  final bool reportsOrderStatus;

  /// The signed in customer's account id, or `0` when nobody is signed in.
  ///
  /// This is what lyaideu.com addresses push to, and the app hands it to
  /// [OneSignalService.bindUser] so the SDK knows whose orders to deliver. The
  /// server derives it from the very same session cookie this request was made
  /// with, so it adds no new authority — it is simply the name the customer was
  /// already being served under.
  ///
  /// A read that fails outright returns `null` rather than a feed, so the
  /// binding is never revisited on a dropped connection. `0` therefore means
  /// only one thing — the server genuinely reported nobody signed in — and the
  /// server is careful never to send it as a stand-in for an error it could not
  /// recover from.
  final int userId;

  /// Whether push is configured on this server, and if not, why not.
  ///
  /// A server that predates push sends neither key, which reads as "disabled
  /// with no reason" rather than as an error, so the app does not nag about a
  /// server that simply does not have the feature yet.
  final bool pushEnabled;

  /// Why push is not running, in words the server chose, or `''` when it is.
  ///
  /// Read from the feed so that a deployment where push was never switched on
  /// announces itself in logcat. This is the failure that looks like everything
  /// else: the app polls, nothing arrives, and without this line there is no way
  /// to tell a dead push config from a phone that is never contacted.
  final String pushProblem;

  bool get isEmpty => items.isEmpty;
}

/// Talks to the same endpoint the website's own bell uses.
///
/// The app signs in on lyaideu.com inside a WebView and never sees a password,
/// a token or a user id. What it does have is the WebView's cookie jar, which
/// holds the very `PHPSESSID` the website's PHP session is keyed on, so the
/// feed is read with that session and the app is told exactly what the signed
/// in customer would see in a browser. That is why this needs no server side
/// work of its own and why signing out on the website signs the app out too.
abstract final class NotificationApi {
  /// `api/notifications.php`, the same relative path `js/notify.js` polls.
  ///
  /// The `role` parameter is what the website sends to pick the right session
  /// cookie when a browser holds several at once. The app only ever signs in as
  /// a customer, so it is always the default customer session.
  static final Uri feedUri = AppConfig.notificationsUrl;

  /// How long a single poll may take before it is treated as a failure.
  ///
  /// Shorter than the poll interval on purpose: a request still in flight when
  /// the next one is due would pile up, and the feed a user is looking at is
  /// only useful if it is current.
  static const Duration timeout = Duration(seconds: 10);

  /// Reads the feed as the signed in user.
  ///
  /// Returns `null` when the request could not be completed — no network, a
  /// timeout, a server error. `null` is deliberately not an empty feed: an
  /// empty feed is a real answer that clears the banner, and the two must never
  /// be confused, or a dropped connection would wipe a live delivery off the
  /// screen.
  static Future<NotificationFeed?> fetch({http.Client? client}) async {
    final header = await _cookieHeader();
    if (header == null) return null;

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(
            feedUri,
            headers: <String, String>{
              HttpHeaders.cookieHeader: header,
              HttpHeaders.acceptHeader: 'application/json',
              'Cache-Control': 'no-store',
            },
          )
          .timeout(timeout);
      if (response.statusCode != 200) return null;
      return parseFeed(response.body);    } on Object catch (error) {
      debugPrint('Notification feed unavailable: $error');
      return null;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Marks every unread row as read.
  ///
  /// The endpoint takes the same `{ "all": true }` body the website sends, and
  /// marks *every* unread row rather than just the ones in the feed, which is
  /// why the server reports the count it changed.
  static Future<bool> markAllRead({http.Client? client}) =>
      _post(<String, dynamic>{'all': true}, client: client);

  /// Marks the given rows as read.
  static Future<bool> markRead(Iterable<int> ids, {http.Client? client}) =>
      _post(ids.toList(growable: false), client: client);

  static Future<bool> _post(Object body, {http.Client? client}) async {
    final header = await _cookieHeader();
    if (header == null) return false;

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .post(
            feedUri,
            headers: <String, String>{
              HttpHeaders.cookieHeader: header,
              HttpHeaders.contentTypeHeader: 'application/json',
              HttpHeaders.acceptHeader: 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
      if (response.statusCode != 200) return false;
      // The endpoint deliberately answers `{"ok": false}` rather than a non 200
      // when the write failed, because the UI has to decide whether to trust
      // its own optimistic update. So the body has to be read, not the status.
      final decoded = jsonDecode(response.body);
      return decoded is Map && decoded['ok'] == true;
    } on Object catch (error) {
      debugPrint('Could not mark notifications read: $error');
      return false;
    } finally {
      if (ownsClient) httpClient.close();
    }
  }

  /// Builds the `Cookie` header from the WebView's jar.
  ///
  /// Read fresh for every request rather than cached. The jar is the only
  /// evidence of who is signed in and it changes underneath the app — the
  /// Google sign-in callback sets it mid session, the site's own "stay logged
  /// in" cookie can restore or clear it — so a cached copy would keep asking
  /// as whoever the user was five minutes ago. It is one platform channel call
  /// every few seconds, which is not a cost worth optimising away.
  ///
  /// Returns `null` when the jar cannot be read at all, which is different
  /// from an empty string: that means no session, so there is nothing to ask
  /// about.
  static Future<String?> _cookieHeader() async {
    try {
      final cookies = await WebViewCookieManager().getCookies(
        domain: Uri.parse(AppConfig.homeUrl),
      );
      if (cookies.isEmpty) return null;
      return cookies
          .where((cookie) => cookie.name.isNotEmpty)
          .map((cookie) => '${cookie.name}=${cookie.value}')
          .join('; ');
    } on Object catch (error) {
      debugPrint('Could not read the WebView cookie jar: $error');
      return null;
    }
  }

  /// Parses a feed body.
  ///
  /// Public only so that the tests can drive the parser directly. The app
  /// itself has no reason to hold a body and parse it — the only way it reads a
  /// feed is over HTTP with the WebView's session cookie — and leaving the
  /// door open is honest about the tolerance this has rather than presenting it
  /// as a supported input.
  @visibleForTesting
  static NotificationFeed? parseFeed(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map) return null;

      final rawItems = decoded['items'];
      final items = <OrderNotification>[];
      if (rawItems is List) {
        for (final raw in rawItems) {
          if (raw is! Map) continue;
          final notification = OrderNotification.fromJson(
            raw.cast<String, dynamic>(),
          );
          if (notification.id > 0) items.add(notification);
        }
      }

      final unread = switch (decoded['unread']) {
        final int v => v,
        final num v => v.toInt(),
        final String v => int.tryParse(v.trim()) ?? 0,
        _ => 0,
      };

      return NotificationFeed(
        items: items,
        unread: unread < 0 ? 0 : unread,
        reportsOrderStatus: items.any(
          (notification) => notification.orderStatus.isNotEmpty,
        ),
        userId: switch (decoded['user_id']) {
          final int value => value,
          final num value => value.toInt(),
          final String value => int.tryParse(value.trim()) ?? 0,
          _ => 0,
        },
        pushEnabled: _asMap(decoded['push'])?['enabled'] == true,
        pushProblem:
            (_asMap(decoded['push'])?['reason'] as String?)?.trim() ?? '',
      );
    } on Object catch (error) {
      debugPrint('Malformed notification feed: $error');
      return null;
    }
  }

  /// Reads a nested JSON object, or null when it is not one.
  static Map<String, dynamic>? _asMap(Object? value) =>
      value is Map ? value.cast<String, dynamic>() : null;
}
