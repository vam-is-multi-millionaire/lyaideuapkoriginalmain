import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_theme.dart';
import 'order_notification.dart';

/// The system side of order updates: the notification that appears in the
/// shade, heads up on the lock screen, and cannot be swiped away while an
/// order is still on its way.
///
/// ## Why this exists at all
///
/// `onesignal_flutter` in the app and the OneSignal call in lyaideu.com's
/// `lyaideu_notify()` are two halves of one system: the server sends the push,
/// and this is the half that has to keep working when the push has already been
/// delivered — the ongoing banner, the lock until delivered, and the alerts for
/// any order step whose push did not go out. The feed is polled every five
/// seconds and turned into what the operating system shows the user.
///
/// The two cover for each other rather than either being trusted alone: a row
/// the server managed to push carries `pushed` and is left alone here, and a row
/// it could not push is announced exactly as before.
///
/// Push is what survives the app being swiped out of recent apps. This polling
/// does not — it lives in the app process, so it stops the moment Android kills
/// that. See README.
///
/// ## Why it is an interface
///
/// The interesting decisions — *when* to post, when to take down, what may not
/// be cleared — live in `NotificationCenter`, and none of them can be checked
/// on a machine that has no Android. The narrow surface below is the seam that
/// lets those decisions be tested without one.
abstract class LocalNotificationPresenter {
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
/// `onesignal_flutter` in the app and the OneSignal call in lyaideu.com's
/// `lyaideu_notify()` are two halves of one system: the server sends the push,
/// and this is the half that has to keep working when the push has already been
/// delivered — the ongoing banner, the lock until delivered, and the alerts for
/// any order step whose push did not go out. The feed is polled every five
/// seconds and turned into what the operating system shows the user.
///
/// The two cover for each other rather than either being trusted alone: a row
/// the server managed to push carries `pushed` and is left alone here, and a row
/// it could not push is announced exactly as before.
///
/// Push is what survives the app being swiped out of recent apps. This polling
/// does not — it lives in the app process, so it stops the moment Android kills
/// that. See README.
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
  static const String orderChannelId = 'lyaideu_order_updates_$channelVersion';

  static const String orderChannelName = 'Order updates';

  static const String orderChannelDescription =
      'Progress of your orders, from the vendor accepting to the rider '
      'handing it over.';

  /// Channel for the one-off "your order arrived" confirmation.
  static const String deliveryChannelId = 'lyaideu_delivery_$channelVersion';

  static const String deliveryChannelName = 'Deliveries';

  /// Suffix that makes a channel id a *new* channel whenever anything Android
  /// fixes at creation time changes.
  ///
  /// ## Why the id has to change and deleting is not enough
  ///
  /// Android fixes a channel's sound, importance and vibration when the channel
  /// is created, and `createNotificationChannel` on an existing channel updates
  /// only its name and description. The obvious remedy — delete the channel and
  /// create it again under the same id — **does not work**, and it fails quietly:
  /// the platform keeps a deleted channel around for about a week so that a user
  /// who changes their mind gets their settings back, and recreating that id
  /// resurrects the *old* settings rather than taking the new ones.
  ///
  /// That is the bug this suffix exists to solve. It was diagnosed on a real
  /// device: the channel reported `mSound=content://settings/system/notification_sound`
  /// — the system default — immediately after a delete-then-create cycle that had
  /// definitely run, because the channel came back with the settings it had
  /// before it was deleted.
  ///
  /// So changing the sound means bumping this to the next version. The new id is
  /// a channel Android has never seen, and the sound applies on the first
  /// creation. [supersededChannelIds] is deleted once so the old ones do not sit
  /// in the customer's settings as dead entries.
  ///
  /// The same applies when the sound file itself was never there to name: the
  /// v3 channels were created while release builds were shipping without
  /// `res/raw/lyaideu_notification` (stripped by the resource shrinker — see
  /// `android/app/src/main/res/values/keep.xml`), so they point at a sound that
  /// does not resolve. v4 is the first version whose channels can actually play
  /// it.
  ///
  /// Note that [orderChannelId] is also named by the server, in
  /// `ONESIGNAL_ANDROID_CHANNEL` — both have to be changed together.
  static const String channelVersion = 'v4';

  /// Raw resource name of the notification sound, without the `.wav`.
  ///
  /// ## Where the file lives and why it is not an `assets/` entry
  ///
  /// `android/app/src/main/res/raw/lyaideu_notification.wav`.
  ///
  /// It has to be an Android *raw resource* and not a Flutter asset, because the
  /// sound belongs to the notification channel, and a channel names its sound as
  /// a resource inside the APK — `android.resource://<package>/raw/<name>`.
  /// Only something compiled into the APK under `res/raw` can be named that way.
  /// An entry in `pubspec.yaml`'s `assets` would be copied out of the APK at
  /// runtime and could not be attached to a channel at all.
  ///
  /// To use a different sound, replace that one file and rename [notificationSound]
  /// to match. The filename must be lowercase letters, digits and underscores
  /// only — a hyphen or a capital is rejected by the resource compiler.
  static const String notificationSound = 'lyaideu_notification';

  /// Whether the superseded channels have already been cleared on this install.
  ///
  /// See [_deleteSupersededChannels] for why this has to happen exactly once.
  static const String soundMigrationKey = 'lyaideu_channels_sound_v4';

  /// Channel ids from earlier versions, deleted once so a customer's settings
  /// screen is not left showing channels that can never fire again.
  ///
  /// This is a *retirement* list, not the live ones. The live ids carry
  /// [channelVersion] and are new to the platform, so the sound applies to them
  /// on creation — which is the whole reason they were renamed.
  ///
  /// Every id ever used has to stay in this list, permanently. A channel that is
  /// merely absent from it lingers in the customer's notification settings
  /// forever, taking up a row that does nothing.
  static const List<String> supersededChannelIds = <String>[
    'lyaideu_order_updates',
    'lyaideu_delivery',
    'lyaideu_order_updates_v2',
    'lyaideu_delivery_v2',
    'lyaideu_order_updates_v3',
    'lyaideu_delivery_v3',
  ];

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

        // Retire the channels from earlier versions. The live ones below carry a
        // fresh id, which is what actually makes the sound take effect.
        await _deleteSupersededChannels(android);

        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            orderChannelId,
            orderChannelName,
            description: orderChannelDescription,
            importance: Importance.max,
            playSound: true,
            sound: RawResourceAndroidNotificationSound(notificationSound),
          ),
        );
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            deliveryChannelId,
            deliveryChannelName,
            description: 'Confirmation that an order reached you.',
            importance: Importance.high,
            playSound: true,
            sound: RawResourceAndroidNotificationSound(notificationSound),
          ),
        );
      }

      _isInitialized = true;
    } on Object catch (error) {
      debugPrint('Local notifications could not be started: $error');
    }
  }

  /// Deletes channels from earlier [channelVersion]s.
  ///
  /// ## What this does and, more importantly, does not do
  ///
  /// It tidies up. It does **not** make the new sound play, and that is the
  /// whole point of the versioned ids: Android resurrects a deleted channel with
  /// its previous settings, so deleting and recreating under one id keeps the old
  /// sound and looks like the change simply had no effect.
  ///
  /// ## Why exactly once, never on every launch
  ///
  /// A deleted channel is gone from the customer's settings, and if that
  /// happened on every launch their record of having ever changed a setting
  /// would be erased repeatedly. A flag in shared preferences marks it as done.
  ///
  /// Failures are swallowed: a stale entry in a settings list is cosmetic,
  /// whereas throwing out of `initialize` would take notifications down too.
  static Future<void> _deleteSupersededChannels(
    AndroidFlutterLocalNotificationsPlugin? android,
  ) async {
    if (android == null) return;
    try {
      final preferences = SharedPreferencesAsync();
      if (await preferences.getBool(soundMigrationKey) ?? false) return;

      for (final id in supersededChannelIds) {
        await android.deleteNotificationChannel(channelId: id);
      }

      await preferences.setBool(soundMigrationKey, true);
      debugPrint(
        'Retired notification channels ${supersededChannelIds.join(', ')} in '
        'favour of "$orderChannelId" carrying "$notificationSound".',
      );
    } on Object catch (error) {
      debugPrint('Could not retire the old notification channels: $error');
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
            // Named on the channel rather than per notification: Android plays a
            // channel's sound and ignores this on a channel that already has
            // one. Set anyway so the two paths — the ongoing banner here, and a
            // push that arrives through OneSignal — cannot disagree about what
            // this order should sound like.
            playSound: true,
            sound: RawResourceAndroidNotificationSound(
              LocalNotifications.notificationSound,
            ),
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
            playSound: true,
            sound: RawResourceAndroidNotificationSound(
              LocalNotifications.notificationSound,
            ),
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
