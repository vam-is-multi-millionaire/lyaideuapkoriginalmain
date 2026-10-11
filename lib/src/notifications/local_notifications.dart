import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../app_theme.dart';
import 'order_notification.dart';

/// The system side of order updates: the notification that appears in the
/// shade, heads up on the lock screen, and cannot be swiped away while an
/// order is still on its way.
///
/// ## Why this exists at all
///
/// `onesignal_flutter` is in the app, but lyaideu.com never calls the OneSignal
/// API — nothing on the server can send a push. The website's live updates are
/// a database feed that `js/notify.js` polls every five seconds, so that is
/// what the app polls too, and this is what turns each new row into something
/// the operating system shows the user. Push from OneSignal would need a server
/// side change and would still have to be reconciled with this feed.
///
/// ## Why it is an interface
///
/// The interesting decisions — *when* to post, when to take down, what may not
/// be cleared — live in `NotificationCenter`, and none of them can be checked
/// on a machine that has no Android. The narrow surface below is the seam that
/// lets those decisions be tested without one.
abstract class LocalNotificationPresenter {
  /// Whether the OS will show anything at all right now.
  Future<bool> canPost();

  /// Posts, or replaces, the undismissable notification for an order in flight.
  Future<void> showOngoing({
    required String title,
    required String message,
    required OrderStage stage,
    required Uri? payload,
  });

  /// Posts a single, dismissable notification.
  Future<void> showOnce({
    required int id,
    required String title,
    required String message,
    required Uri? payload,
    bool celebrate,
  });

  /// Takes the ongoing notification down.
  Future<void> clearOngoing();
}

/// The real [LocalNotificationPresenter], backed by `flutter_local_notifications`.
///
/// ## Why this exists at all
///
/// `onesignal_flutter` is in the app, but lyaideu.com never calls the OneSignal
/// API — nothing on the server can send a push. The website's live updates are
/// a database feed that `js/notify.js` polls every five seconds, so that is
/// what the app polls too, and this is what turns each new row into something
/// the operating system shows the user. Push from OneSignal would need a server
/// side change and would still have to be reconciled with this feed.
abstract final class LocalNotifications
    implements LocalNotificationPresenter {
  /// Android channel the order updates are posted to.
  ///
  /// The id is also the user visible channel name in Android settings, so it is
  /// spelled out rather than abbreviated. A channel's importance is fixed the
  /// first time it is created and cannot be raised afterwards, which is why it
  /// is created at [initialize] with [Importance.max] rather than being left to
  /// default: an existing install that had already been given a lower channel
  /// would otherwise silently keep not making a sound.
  static const String orderChannelId = 'lyaideu_order_updates';

  static const String orderChannelName = 'Order updates';

  static const String orderChannelDescription =
      'Progress of your orders, from the vendor accepting to the rider '
      'handing it over.';

  /// Channel for the one-off "your order arrived" confirmation.
  static const String deliveryChannelId = 'lyaideu_delivery';

  static const String deliveryChannelName = 'Deliveries';

  /// The id of the ongoing notification.
  ///
  /// Fixed, and the only ongoing one, so that every step of an order replaces
  /// the same notification instead of stacking up. The shade then shows a
  /// single truthful line — "Out for delivery" — rather than a stack of seven
  /// stale ones the user has to read past. The number is arbitrary but far from
  /// the low ids an app would use for one-off alerts, so the two cannot collide.
  static const int ongoingId = 810001;

  /// Base for one-off notification ids.
  ///
  /// Offset by the row's own id so that two notifications arriving in the same
  /// poll still get their own entry rather than the second replacing the first.
  static const int transientIdBase = 700000;

  static final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  /// Whether [initialize] has completed in this process.
  static bool get isInitialized => _isInitialized;

  /// Starts the plugin and creates the channels.
  ///
  /// Safe to call more than once and never throws: notifications are a
  /// convenience layer over a feed that already works, and a device that
  /// refuses to post them should still load the website. Failures are logged
  /// and swallowed so the caller does not have to.
  static Future<void> initialize({void Function(Uri url)? onOpen}) async {
    if (_isInitialized) return;

    try {
      await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          final payload = response.payload;
          if (payload == null || payload.isEmpty) return;
          final url = Uri.tryParse(payload);
          if (url != null && onOpen != null) onOpen(url);
        },
      );

      if (defaultTargetPlatform == TargetPlatform.android) {
        final android = plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            orderChannelId,
            orderChannelName,
            description: orderChannelDescription,
            importance: Importance.max,
          ),
        );
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            deliveryChannelId,
            deliveryChannelName,
            description: 'Confirmation that an order reached you.',
            importance: Importance.high,
          ),
        );
      }

      _isInitialized = true;
    } on Object catch (error) {
      debugPrint('Local notifications could not be started: $error');
    }
  }

  /// The presenter the app should hand to `NotificationCenter`.
  ///
  /// A single instance, because the ongoing notification is one thing with one
  /// life: if there were two presenters the centre could post the ongoing
  /// notification through one and cancel it through the other, and the
  /// undismissable notification would stay in the shade forever.
  static final LocalNotificationPresenter presenter = PluginLocalNotifications();
}

/// The real [LocalNotificationPresenter], backed by the plugin.
final class PluginLocalNotifications implements LocalNotificationPresenter {
  const PluginLocalNotifications();

  FlutterLocalNotificationsPlugin get _plugin => LocalNotifications.plugin;

  bool get _isInitialized => LocalNotifications.isInitialized;

  @override
  Future<bool> canPost() async {
    if (!_isInitialized) return false;
    if (defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      return await android?.areNotificationsEnabled() ?? false;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> showOngoing({
    required String title,
    required String message,
    required OrderStage stage,
    required Uri? payload,
  }) async {
    if (!_isInitialized) return;
    try {
      await _plugin.show(
        id: LocalNotifications.ongoingId,
        title: title,
        body: message,
        payload: payload?.toString(),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            LocalNotifications.orderChannelId,
            LocalNotifications.orderChannelName,
            channelDescription: LocalNotifications.orderChannelDescription,
            // max, with a heads-up banner: the order progressing while the user
            // is in another app is the single thing this notification is for.
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.progress,
            // Cannot be swiped away. See the doc comment.
            ongoing: true,
            autoCancel: false,
            // The shade keeps this even when the screen is locked, because an
            // order on its way is exactly what someone checks a lock screen for.
            visibility: NotificationVisibility.public,
            color: AppTheme.primary,
            colorized: false,
            showWhen: true,
          ),
        ),
      );
    } on Object catch (error) {
      debugPrint('Could not post the ongoing notification: $error');
    }
  }

  @override
  Future<void> showOnce({
    required int id,
    required String title,
    required String message,
    required Uri? payload,
    bool celebrate = false,
  }) async {
    if (!_isInitialized) return;
    try {
      await _plugin.show(
        id: LocalNotifications.transientIdBase + id,
        title: title,
        body: message,
        payload: payload?.toString(),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            celebrate
                ? LocalNotifications.deliveryChannelId
                : LocalNotifications.orderChannelId,
            celebrate
                ? LocalNotifications.deliveryChannelName
                : LocalNotifications.orderChannelName,
            channelDescription: celebrate
                ? 'Confirmation that an order reached you.'
                : LocalNotifications.orderChannelDescription,
            importance: celebrate ? Importance.high : Importance.max,
            priority: celebrate ? Priority.defaultPriority : Priority.high,
            autoCancel: true,
            ongoing: false,
            visibility: NotificationVisibility.public,
            color: celebrate ? const Color(0xFF1B8A4B) : AppTheme.primary,
            colorized: false,
            showWhen: true,
          ),
        ),
      );
    } on Object catch (error) {
      debugPrint('Could not post a notification: $error');
    }
  }

  @override
  Future<void> clearOngoing() async {
    if (!_isInitialized) return;
    try {
      await _plugin.cancel(id: LocalNotifications.ongoingId);
    } on Object catch (error) {
      debugPrint('Could not clear the ongoing notification: $error');
    }
  }
}
