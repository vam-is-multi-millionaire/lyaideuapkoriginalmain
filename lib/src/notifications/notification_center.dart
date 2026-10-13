import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_notifications.dart';
import 'notification_api.dart';
import 'one_signal_service.dart';
import 'order_notification.dart';

/// The app's live view of a customer's orders.
///
/// ## What this is
///
/// lyaideu.com already writes a row into `notifications` every time an order
/// moves — accepted, preparing, ready, rider assigned, picked up, delivered —
/// and the website's own bell reads those rows from `api/notifications.php`
/// every five seconds. This is that same read, done by the app so that an
/// order in progress stays visible on the lock screen and cannot be swiped away
/// until it is actually delivered.
///
/// ## The rule that shapes the whole class
///
/// While any order is genuinely in flight the feed is **locked**: the badge
/// cannot be cleared and the ongoing system notification stays put, and both
/// release themselves the moment the server reports the order delivered or
/// cancelled. Nothing here decides that on its own — it asks the server, via
/// the `order_status` the feed now carries. Guessing from the message text
/// would break the first time a message is reworded, which is the kind of break
/// nobody notices until a customer cannot clear a notification about an order
/// that finished in March.
class NotificationCenter extends ChangeNotifier
    with WidgetsBindingObserver {
  /// Creates the centre.
  ///
  /// The three hooks exist so that the whole thing — polling, the lock, the
  /// alert rules — can be driven from a test with no WebView, no cookie jar, no
  /// server and no plugin. Nothing in the app passes them.
  NotificationCenter({
    Future<NotificationFeed?> Function()? readFeed,
    Future<bool> Function()? markAllRead,
    Future<bool> Function(List<int> ids)? markRead,
    LocalNotificationPresenter? presenter,
  }) : _readFeed = readFeed ?? NotificationApi.fetch,
       _markAll = markAllRead ?? _postMarkAll,
       _markSome = markRead ?? _postMarkSome,
       _presenter = presenter ?? LocalNotifications.presenter;

  /// Poll interval while an order is in flight or something is unread.
  ///
  /// The website polls every 5 s unconditionally. The app matches that exactly
  /// while it matters — which is the only time a five second wait is felt — and
  /// relaxes when there is provably nothing to report, so a signed out or idle
  /// account is not asking the server for news every five seconds forever.
  static const Duration activeInterval = Duration(seconds: 5);

  /// Poll interval when the feed is empty and no order is in flight.
  static const Duration idleInterval = Duration(seconds: 20);

  /// How recent the newest row of an order has to be for the app to still call
  /// that order in flight.
  ///
  /// A safety valve, not a delivery rule. An order that has gone a full day
  /// without a single status change is abandoned, and treating it as live would
  /// lock the feed for good over an order nobody is waiting for. Every genuine
  /// step writes a row and resets this window, so a slow delivery is never cut
  /// off: only silence is.
  static const Duration liveOrderWindow = Duration(hours: 24);

  /// How recent an unread row has to be on the very first poll of a fresh
  /// install to raise an alert.
  ///
  /// Mirrors `FIRST_LOAD_ALERT_SECS` in the website's `js/notify.js`. Without
  /// it, installing the app would fire a notification for every unread row the
  /// account has ever accumulated.
  static const Duration firstLoadAlertWindow = Duration(seconds: 90);

  /// Stored ids of rows already announced, so a restart is quiet.
  static const String seenKey = 'lyaiideu_notification_seen_v1';

  /// Cap on the stored id list. The feed itself holds 40 rows, so this keeps
  /// several polls of slack without growing without bound.
  static const int seenLimit = 300;

  /// Reads the feed. `NotificationApi.fetch` in the app; a canned feed in a
  /// test.
  final Future<NotificationFeed?> Function() _readFeed;

  final Future<bool> Function() _markAll;
  final Future<bool> Function(List<int> ids) _markSome;

  /// Where notifications are actually posted.
  final LocalNotificationPresenter _presenter;

  NotificationFeed? _feed;
  final Set<int> _seen = <int>{};

  /// Orders currently in flight, newest first, one entry per order id.
  List<OrderNotification> _liveOrders = const <OrderNotification>[];

  void Function(Uri url)? _openHandler;
  Uri? _deferredUrl;

  Timer? _timer;
  bool _hasStarted = false;
  bool _isFetching = false;
  bool _reportedMissingOrderStatus = false;

  /// When this process first started polling, which is what makes a poll inside
  /// the first [firstLoadAlertWindow] a baseline rather than news.
  final DateTime _pollingStartedAt = DateTime.now();

  /// Identifies what the ongoing notification currently says, or `null` when
  /// there is not one posted.
  String? _ongoingSignature;

  /// The last feed successfully read, or `null` if there has never been one.
  NotificationFeed? get feed => _feed;

  /// How many rows the server says are unread.
  ///
  /// The server's own count rather than a count of the rows, because the feed is
  /// capped at 40 and a long lived account can hold more unread than that.
  int get unread => _feed?.unread ?? 0;

  /// The order an ongoing notification would be tracking, or `null`.
  ///
  /// `null` when nothing is in flight, which is what frees the notification.
  OrderNotification? get liveOrder =>
      _liveOrders.isEmpty ? null : _liveOrders.first;

  /// Whether the feed is locked — unread rows cannot be cleared and the ongoing
  /// system notification stays up.
  bool get isLocked => _liveOrders.isNotEmpty;

  /// Whether there is anything the app should be polling quickly for.
  bool get isBusy => isLocked || unread > 0;

  /// Starts polling.
  ///
  /// Called once the WebView has loaded its first page, because before that the
  /// WebView's cookie jar is empty and every poll would come back with nothing
  /// to say. Idempotent.
  Future<void> start() async {
    if (_hasStarted) return;
    _hasStarted = true;

    WidgetsBinding.instance.addObserver(this);

    await _restoreSeen();
    await refresh();
    _schedule();
  }

  /// Stops polling and unhooks the lifecycle observer.
  void stop() {
    _timer?.cancel();
    _timer = null;
    WidgetsBinding.instance.removeObserver(this);
    _hasStarted = false;
  }

  /// Reads the feed now, rather than waiting for the next tick.
  ///
  /// Exposed so that [didChangeAppLifecycleState] can catch the app up the
  /// moment it comes back to the foreground, which is the only moment a user
  /// reliably perceives as "the app is live again".
  Future<void> refresh() async {
    if (_isFetching) return;
    _isFetching = true;
    try {
      final NotificationFeed? fetched = await _readFeed();
      if (fetched == null) {
        // A failed read is not an empty feed. Nothing is cleared and nothing is
        // posted: a tunnel, a dead battery or a server error must never be able
        // to take a live delivery off the user's screen.
        _reschedule();
        return;
      }
      await _apply(fetched);
    } on Object catch (error) {
      debugPrint('Notification poll failed: $error');
    } finally {
      _isFetching = false;
    }
    _reschedule();
  }

  /// Marks every unread row as read, unless the feed is locked.
  ///
  /// Returns whether anything was actually marked, so the caller can decide
  /// whether its own optimistic update was honest. Refusing while locked is the
  /// whole "cannot be cleared until delivered" rule: the server is never even
  /// asked, so nothing can be cleared out from under it.
  ///
  /// Re-reads the feed afterwards rather than zeroing the badge locally. The
  /// count belongs to the server and is shared with the website, so the only
  /// honest way to show zero is for the server to say zero — and waiting for the
  /// next five second poll to find out would leave the badge lying on screen for
  /// that long after the user pressed the button.
  Future<bool> markAllRead() async {
    if (isLocked) return false;
    final marked = await _markAll();
    if (marked) await refresh();
    return marked;
  }

  /// Marks [ids] as read, unless the feed is locked.
  Future<bool> markRead(Iterable<int> ids) async {
    if (isLocked) return false;
    final list = ids.toList(growable: false);
    if (list.isEmpty) return false;
    final marked = await _markSome(list);
    if (marked) await refresh();
    return marked;
  }

  /// Opens [url] in the WebView.
  ///
  /// A notification can be tapped before the page that would receive the
  /// navigation exists — a cold start from the lock screen is the ordinary case,
  /// not the corner one — so the request is held until [attachOpenHandler] has
  /// something to give it to, rather than being dropped.
  void open(Uri url) {
    final handler = _openHandler;
    if (handler == null) {
      _deferredUrl = url;
      return;
    }
    handler(url);
  }

  /// Registers the WebView's navigation function.
  void attachOpenHandler(void Function(Uri url) handler) {
    _openHandler = handler;
    final deferred = _deferredUrl;
    if (deferred == null) return;
    _deferredUrl = null;
    handler(deferred);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Timers are throttled while the app is away, so the poll that was due
      // ten seconds ago may be a minute away. Catch up immediately rather than
      // leaving the user looking at a status the server has already moved past.
      unawaited(refresh());
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  Future<void> _apply(NotificationFeed fetched) async {
    final previous = _feed;
    _forgetOnSignOut(previous, fetched);
    unawaited(_syncPushIdentity(fetched));

    // A poll is a baseline when it is the first to see anything at all, or when
    // it lands within the freshness window of the app starting. The first case
    // covers a fresh install with an account already signed in; the second
    // covers signing in moments after launch, which is the ordinary first run.
    // After that, every unseen row is genuinely new news.
    final isBaseline =
        _seen.isEmpty ||
        DateTime.now().difference(_pollingStartedAt) < firstLoadAlertWindow;

    _warnIfPushUnavailable(fetched);

    _warnIfOrderStatusMissing(fetched);
    final fresh = _newlySeen(fetched.items, isBaseline: isBaseline);

    _feed = fetched;
    _liveOrders = _deriveLiveOrders(fetched.items);
    await _rememberSeen(fetched.items);

    notifyListeners();

    unawaited(_announce(fresh));
    unawaited(_syncOngoingNotification());
  }

  /// Tells the push SDK which customer's orders this device should hear about.
  ///
  /// Called from every successful poll, which is the only reliable moment to
  /// know: the app has no login of its own, and the WebView session that decides
  /// who the customer is is established long before this runs.
  ///
  /// `0` means the server reports nobody signed in, and the device is detached
  /// so a shared phone does not keep announcing the last customer's deliveries.
  /// A poll that fails outright never reaches here at all — `refresh` returns
  /// before `_apply` — so a tunnel cannot end somebody's push notifications.
  ///
  /// Deliberately not awaited: identity is in step by the next poll regardless,
  /// and nothing here should be able to delay the feed being applied.
  Future<void> _syncPushIdentity(NotificationFeed fetched) async {
    if (fetched.userId > 0) {
      await OneSignalService.bindUser(fetched.userId);
    } else {
      await OneSignalService.clearUser();
    }
  }

  /// Forgets what has been announced when the feed empties out.
  ///
  /// A feed going from rows to no rows, having had rows, is a sign-out: the
  /// server answers `{"unread":0,"items":[]}` for a signed out visitor and for
  /// a signed in user with nothing to say, but only the second can follow the
  /// first.
  ///
  /// Clearing here is what stops the next account to sign in — a different
  /// person on a shared phone, or the same person switching accounts — from
  /// having every unread row they have ever accumulated announced to them. It
  /// also makes the sign-in that follows a genuine baseline, so the freshness
  /// window applies to it as it should.
  ///
  /// `_ongoingSignature` is deliberately left alone. Zeroing it would make
  /// `_syncOngoingNotification` believe nothing had ever been posted, and it
  /// would skip the cancel — leaving an undismissable notification about the
  /// previous account's order stuck in the shade with nothing able to remove it.
  void _forgetOnSignOut(NotificationFeed? previous, NotificationFeed next) {
    if (next.items.isNotEmpty) return;
    if (previous == null || previous.items.isEmpty) return;
    _seen.clear();
  }

  /// Works out which orders are genuinely still moving.
  ///
  /// A row counts only if it names an order the server reported a real status
  /// for, and that status is neither delivered nor cancelled. Deduplicated by
  /// order id, because an order with four status changes produces four rows and
  /// only the newest of them is worth keeping.
  static List<OrderNotification> _deriveLiveOrders(List<OrderNotification> items) {
    final byOrder = <int, OrderNotification>{};
    for (final notification in items) {
      final orderId = notification.orderId;
      if (orderId == null || orderId <= 0) continue;
      if (!notification.isLive) continue;
      // `items` is newest first, so the first row seen for an order is its
      // most recent one and must win.
      byOrder.putIfAbsent(orderId, () => notification);
    }

    final live = byOrder.values.toList();
    if (live.isEmpty) return const <OrderNotification>[];

    // Guard against a delivery nobody is waiting for any more.
    //
    // This asks about the *newest* row across the live set, not the stalest one.
    // The first version asked about the oldest and dropped the whole set when
    // any single order went quiet, which is wrong in the exact case this
    // feature exists for: a customer with two orders on the go, one moving and
    // one slow, would have the lock released out from under the moving one by an
    // order that had merely gone quiet. The newest row is the one that proves
    // something is happening *right now*, which is the whole question.
    final newest = live
        .map((notification) => notification.createdAt)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (newest != null && DateTime.now().difference(newest) > liveOrderWindow) {
      return const <OrderNotification>[];
    }

    return live;
  }

  /// The rows that have not been announced before and are unread.
  ///
  /// Unread is the filter, not a preference: a row the user has already dealt
  /// with — in the app or on the website, they share one table — must not pop
  /// up again just because this app had never seen it.
  ///
  /// [isBaseline] marks the one poll that establishes what already exists, as
  /// opposed to reporting what has just happened. It matters because the app
  /// starts polling before anybody has signed in: the feed comes back empty,
  /// nothing has been seen, and then the moment the user signs in the server
  /// returns every unread row the account has ever accumulated. Without this,
  /// signing in to LyaiDeu would fire one notification per row from the past
  /// month, and the first version of this app did exactly that.
  ///
  /// Baseline rows are still recorded as seen — see [firstLoadAlertWindow] — so
  /// they appear in the feed, they count towards the badge, and they are never
  /// announced twice. Only the alert is withheld.
  List<OrderNotification> _newlySeen(
    List<OrderNotification> items, {
    required bool isBaseline,
  }) {
    final fresh = <OrderNotification>[];
    for (final notification in items) {
      final id = notification.id;
      if (id <= 0) continue;
      final alreadySeen = _seen.contains(id);
      _seen.add(id);
      if (alreadySeen || notification.isRead) continue;
      if (isBaseline && notification.age > firstLoadAlertWindow) continue;
      // A row the server already pushed is not news here. It is still recorded
      // as seen above and still counts towards the badge; only the alert is
      // withheld, because the customer already has it in the shade.
      if (notification.wasPushed) continue;
      fresh.add(notification);
    }
    return fresh;
  }

  /// Posts the one-off notifications for rows the ongoing one does not cover.
  ///
  /// Anything belonging to an order that is still in flight is left alone: the
  /// ongoing notification is already saying exactly that, with the same words,
  /// and posting a second one would make the user read the same news twice for
  /// every step of every order. What is left is the part that has no ongoing
  /// notification behind it — the delivery confirmation, a cancellation, and any
  /// row the server sent without an order at all.
  Future<void> _announce(List<OrderNotification> fresh) async {
    if (fresh.isEmpty) return;

    final liveIds = _liveOrders
        .map((order) => order.orderId)
        .whereType<int>()
        .toSet();

    for (final notification in fresh) {
      // Already delivered as a push while the app was closed or in the
      // background. OneSignal put it in the shade and the user saw it, so
      // announcing it again here is the same news twice for one event.
      //
      // `wasPushed` is written by the server only when OneSignal accepted the
      // message, so a failed push leaves this false and the alert still goes
      // out — the two paths cover for each other rather than either being
      // trusted to always work.
      if (notification.wasPushed) continue;

      final orderId = notification.orderId;
      if (orderId != null && liveIds.contains(orderId)) continue;

      final stage = notification.stage;
      final celebrated = stage == OrderStage.delivered;
      final title = switch (orderId) {
        null => 'LyaiDeu',
        final int id when celebrated => 'Order #$id delivered',
        final int id => 'Order #$id · ${stage.title}',
      };

      await _presenter.showOnce(
        id: notification.id,
        title: title,
        message: notification.message,
        payload: notification.target,
        celebrate: celebrated,
      );
    }
  }

  /// Keeps the ongoing system notification in step with the feed.
  ///
  /// Posts it when an order starts moving, rewrites it on every step, and takes
  /// it down — by itself, without the user doing anything — the moment the
  /// server says the order is delivered or cancelled. That last part is what
  /// makes an ongoing notification acceptable at all: it is undismissable, so
  /// its removal has to be automatic and truthful.
  ///
  /// ## When push is working, this stands down
  ///
  /// The server sends its own push for the same row, so maintaining this one as
  /// well means the customer is told about one order step twice — which is the
  /// complaint that produced this branch. `pushed` is the server's own word for
  /// "the customer already has this", so the app takes its hands off.
  ///
  /// Taking it *down* rather than merely declining to post it matters: the
  /// banner is undismissable and survives the app being closed, so one posted
  /// before push caught up would sit there forever next to the push, describing
  /// an order stage the customer had already been told about.
  ///
  /// This is a fallback, not a deletion. The moment a row arrives that push
  /// could not deliver, `pushed` is false again and the banner returns by
  /// itself, so a OneSignal outage puts the app back on its own two feet rather
  /// than leaving a customer with no notification at all.
  Future<void> _syncOngoingNotification() async {
    final order = liveOrder;

    if (order == null) {
      if (_ongoingSignature != null) {
        _ongoingSignature = null;
        await _presenter.clearOngoing();
      }
      return;
    }

    if (_pushAlreadyToldThem(order)) {
      if (_ongoingSignature != null) {
        _ongoingSignature = null;
        await _presenter.clearOngoing();
      }
      return;
    }

    // Re-posting the identical notification would re-alert the user every five
    // seconds, so the last one posted is remembered and only a real change to
    // the order or its stage goes back out.
    final signature = '${order.orderId}|${order.stage}|${order.message}';
    if (signature == _ongoingSignature) return;
    _ongoingSignature = signature;

    await _presenter.showOngoing(
      title: 'Order #${order.orderId} · ${order.stage.title}',
      message: order.message,
      stage: order.stage,
      payload: order.target,
    );
  }

  /// Whether the server's push has already delivered this order's newest step.
  ///
  /// Both conditions are required, and each rules out a way this could be wrong
  /// in the direction that silences a customer:
  ///
  /// * the server must actually be able to push, so a deployment that has not
  ///   uploaded `push_config.php` keeps its own notifications;
  /// * and this very row must be one that went out, because a row whose push
  ///   failed is exactly the row the app still owes an alert for.
  bool _pushAlreadyToldThem(OrderNotification order) =>
      (_feed?.pushEnabled ?? false) && order.wasPushed;

  /// Says once, in the log, that the server cannot send push.
  ///
  /// Push is what survives the app being closed, so a server where it is off
  /// looks exactly like a working app that has simply stopped telling anybody
  /// anything. One line, naming the reason the server gave, turns an afternoon
  /// of guessing into a single upload.
  ///
  /// A server that has simply not been given the push block reports nothing at
  /// all, and is left alone: that is an older deployment, not a broken one.
  void _warnIfPushUnavailable(NotificationFeed fetched) {
    if (_hasWarnedAboutPush) return;
    if (fetched.pushEnabled || fetched.pushProblem.isEmpty) return;
    _hasWarnedAboutPush = true;
    debugPrint(
      'Push notifications are not reaching this device: '
      '${fetched.pushProblem} Order updates will only appear while the app is '
      'running.',
    );
  }

  /// Whether [NotificationCenter] has already reported that push is off.
  bool _hasWarnedAboutPush = false;

  /// Says once, in the log, if the server is an older build than this app.
  ///
  /// Worth a line because the symptom is invisible: without `order_status`
  /// every order reads as "status unknown", nothing is ever live, and the app
  /// quietly falls back to a plain dismissable bell instead of an ongoing
  /// notification. A developer reading logcat should be able to tell that apart
  /// from the app simply having nothing to show.
  void _warnIfOrderStatusMissing(NotificationFeed fetched) {
    if (_reportedMissingOrderStatus) return;
    if (fetched.reportsOrderStatus) return;
    if (fetched.items.isEmpty) return;

    // A feed of nothing but rows with no order at all is genuinely all this
    // server can say, so only complain once rows carrying an order show up.
    if (!fetched.items.any((n) => (n.orderId ?? 0) > 0)) return;

    _reportedMissingOrderStatus = true;
    debugPrint(
      'Notification feed carries no order_status. Live order tracking and the '
      'undismissable notification are inactive until the updated '
      'api/notifications.php is uploaded to lyaideu.com.',
    );
  }

  void _schedule() {
    _timer?.cancel();
    if (!_hasStarted) return;
    _timer = Timer(isBusy ? activeInterval : idleInterval, () {
      unawaited(refresh());
    });
  }

  /// Arms the next poll.
  ///
  /// Deliberately unconditional. The alternative — refusing to arm while the
  /// app is not resumed — turns any lifecycle state the app happens to be
  /// resting in into a permanent stop, and a notification system that silently
  /// stops polling is the one failure nobody would notice until an order went
  /// undelivered. A background timer that gets throttled is harmless; a missing
  /// one is not. Catching up is [didChangeAppLifecycleState]'s job.
  void _reschedule() => _schedule();

  Future<void> _restoreSeen() async {
    try {
      final preferences = SharedPreferencesAsync();
      final stored = await preferences.getStringList(seenKey) ?? const <String>[];
      _seen.addAll(
        stored
            .map(int.tryParse)
            .whereType<int>()
            .where((id) => id > 0),
      );
    } on Object catch (error) {
      debugPrint('Could not restore seen notifications: $error');
    }
  }

  Future<void> _rememberSeen(List<OrderNotification> items) async {
    try {
      final ids = <int>{
        ..._seen,
        ...items.map((notification) => notification.id).where((id) => id > 0),
      }.toList()
        ..sort((a, b) => b.compareTo(a));
      await SharedPreferencesAsync().setStringList(
        seenKey,
        ids.take(seenLimit).map((id) => '$id').toList(growable: false),
      );
    } on Object catch (error) {
      // Losing this only means the next cold start re-evaluates a few rows it
      // has already seen. Worth a log line, never worth an error path.
      debugPrint('Could not store seen notifications: $error');
    }
  }

  static Future<bool> _postMarkAll() => NotificationApi.markAllRead();

  static Future<bool> _postMarkSome(List<int> ids) =>
      NotificationApi.markRead(ids);
}
