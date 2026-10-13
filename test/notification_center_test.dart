import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/notifications/local_notifications.dart';
import 'package:lyaideu/src/notifications/notification_api.dart';
import 'package:lyaideu/src/notifications/notification_center.dart';
import 'package:lyaideu/src/notifications/order_notification.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Records what the app asked the operating system to do.
class FakePresenter implements LocalNotificationPresenter {
  final List<String> ongoing = <String>[];
  final List<String> once = <String>[];
  final List<String> cleared = <String>[];

  @override
  Future<void> showOngoing({
    required String title,
    required String message,
    required OrderStage stage,
    required Uri? payload,
  }) async => ongoing.add('$title | $message | ${payload ?? ''}');

  @override
  Future<void> showOnce({
    required int id,
    required String title,
    required String message,
    required Uri? payload,
    bool celebrate = false,
  }) async => once.add('$id|$title|$message|${celebrate ? 'celebrate' : ''}');

  @override
  Future<void> clearOngoing() async => cleared.add('cleared');
}

void main() {
  // The "already announced" set is persisted, so the platform has to exist
  // before the first poll writes to it.
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  group('the feed is locked while an order is genuinely in flight', () {
    test('a preparing order locks it', () async {
      final center = _center([
        _row(id: 1, orderId: 128, status: 'Preparing', message: 'Preparing'),
      ]);
      addTearDown(center.dispose);

      await center.refresh();

      expect(center.isLocked, isTrue);
      expect(center.liveOrder?.orderId, 128);
      expect(center.liveOrder?.stage, OrderStage.preparing);
    });

    test('a delivered order does not lock it', () async {
      final center = _center([
        _row(
          id: 1,
          orderId: 128,
          status: 'Delivered',
          message: 'Your order #128 was delivered by Ram. Enjoy!',
        ),
      ]);
      addTearDown(center.dispose);

      await center.refresh();

      expect(center.isLocked, isFalse);
      expect(center.liveOrder, isNull);
    });

    test('a cancelled order does not lock it either', () async {
      final center = _center([
        _row(
          id: 1,
          orderId: 128,
          status: 'Cancelled',
          message: 'Your order #128 was cancelled.',
        ),
      ]);
      addTearDown(center.dispose);

      await center.refresh();

      expect(center.isLocked, isFalse);
    });
  });

  group('while locked, the feed cannot be cleared', () {
    test('mark all read is refused and the server is never asked', () async {
      var askedServer = false;
      final center = NotificationCenter(
        readFeed: _feeder([_row(id: 1, orderId: 128, status: 'Preparing')]),
        markAllRead: () async {
          askedServer = true;
          return true;
        },
        presenter: FakePresenter(),
      );
      addTearDown(center.dispose);

      await center.refresh();
      expect(await center.markAllRead(), isFalse);
      // The point of refusing locally rather than asking and undoing: nothing
      // is written, so nothing can be half applied on the server.
      expect(askedServer, isFalse);
    });

    test('marking a single row read is refused too', () async {
      var askedServer = false;
      final center = NotificationCenter(
        readFeed: _feeder([_row(id: 1, orderId: 128, status: 'Preparing')]),
        markRead: (_) async {
          askedServer = true;
          return true;
        },
        presenter: FakePresenter(),
      );
      addTearDown(center.dispose);

      await center.refresh();
      expect(await center.markRead(<int>[1]), isFalse);
      expect(askedServer, isFalse);
    });

    test('the ongoing notification is what the lock is holding up', () async {
      // The rule the lock exists to serve. With no in-app banner any more, the
      // ongoing notification is the *only* place the order is tracked, so it
      // being posted and staying posted is the behaviour worth pinning.
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([
          _row(id: 1, orderId: 128, status: 'Out for delivery'),
        ]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();

      expect(center.isLocked, isTrue);
      expect(presenter.ongoing, hasLength(1));
      expect(presenter.cleared, isEmpty);
    });

    test('once delivered, clearing works again', () async {
      var status = 'Out for delivery';
      var marked = 0;
      final center = NotificationCenter(
        readFeed: () async => _feed([
          _row(id: 1, orderId: 128, status: status, message: 'Order #$status'),
        ]),
        markAllRead: () async {
          marked++;
          return true;
        },
        presenter: FakePresenter(),
      );
      addTearDown(center.dispose);

      await center.refresh();
      expect(await center.markAllRead(), isFalse, reason: 'still on the way');
      expect(marked, 0);

      status = 'Delivered';
      await center.refresh();
      expect(center.isLocked, isFalse);
      expect(await center.markAllRead(), isTrue);
      expect(marked, 1);
    });
  });

  group('the undismissable notification follows the order', () {
    test('it is posted when the order starts moving', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([
          _row(id: 1, orderId: 128, status: 'Accepted', message: 'accepted'),
        ]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();

      expect(presenter.ongoing, hasLength(1));
      expect(presenter.ongoing.single, contains('Order #128'));
      expect(
        presenter.ongoing.single,
        contains('https://lyaideu.com/orders?id=128'),
      );
    });

    test('it is rewritten, not stacked, as the order advances', () async {
      final presenter = FakePresenter();
      var status = 'Accepted';
      final center = NotificationCenter(
        readFeed: () async => _feed([
          _row(id: 2, orderId: 128, status: status, message: 'step $status'),
        ]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();
      status = 'Preparing';
      await center.refresh();
      await _settle();
      status = 'Out for delivery';
      await center.refresh();
      await _settle();

      expect(presenter.ongoing, hasLength(3));
      expect(presenter.ongoing.first, contains('Accepted'));
      expect(presenter.ongoing.last, contains('Out for delivery'));
      expect(presenter.cleared, isEmpty);
    });

    test('re-polling the same step does not re-alert', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([
          _row(id: 1, orderId: 128, status: 'Preparing', message: 'same'),
        ]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      for (var i = 0; i < 4; i++) {
        await center.refresh();
      }
      await _settle();

      // Every poll returns the identical row. Posting on each would buzz the
      // user's phone every five seconds for the whole delivery.
      expect(presenter.ongoing, hasLength(1));
    });

    test('it comes down by itself the moment the order is delivered', () async {
      final presenter = FakePresenter();
      var status = 'Out for delivery';
      final center = NotificationCenter(
        readFeed: () async =>
            _feed([_row(id: 1, orderId: 128, status: status, message: 'step')]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();
      expect(presenter.ongoing, hasLength(1));

      status = 'Delivered';
      await center.refresh();
      await _settle();

      expect(presenter.cleared, hasLength(1));
      expect(center.isLocked, isFalse);
    });

    test(
      'a delivery gets its own confirmation on top of being cleared',
      () async {
        final presenter = FakePresenter();
        final center = NotificationCenter(
          readFeed: _feeder([
            _row(
              id: 9,
              orderId: 128,
              status: 'Delivered',
              message: 'Your order #128 was delivered by Ram. Enjoy!',
            ),
          ]),
          presenter: presenter,
        );
        addTearDown(center.dispose);

        await center.refresh();
        await _settle();

        expect(presenter.once, hasLength(1));
        expect(presenter.once.single, contains('delivered'));
        expect(presenter.once.single, contains('celebrate'));
      },
    );

    test('steps of a live order do not also raise a one-off alert', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([_row(id: 1, orderId: 128, status: 'Preparing')]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();

      // The ongoing notification is already saying this, with the same words.
      expect(presenter.once, isEmpty);
    });
  });

  group('the server, not the message text, decides what is finished', () {
    test('an older api build never locks the feed', () async {
      // Without the order_status change every order reads as "unknown". The
      // dangerous failure would be treating unknown as still-going and pinning
      // a banner to the screen over an order delivered last month.
      final center = _center([
        _row(
          id: 1,
          orderId: 128,
          status: '',
          message: 'Your order #128 was delivered by Ram. Enjoy!',
        ),
      ]);
      addTearDown(center.dispose);

      await center.refresh();

      expect(center.isLocked, isFalse);
      expect(center.liveOrder, isNull);
    });

    test(
      'a status the app has never heard of does not lock the feed',
      () async {
        final center = _center([
          _row(id: 1, orderId: 128, status: 'Quantum Entangled'),
        ]);
        addTearDown(center.dispose);

        await center.refresh();

        expect(center.isLocked, isFalse);
      },
    );
  });

  group('a failed read never disturbs a live delivery', () {
    test('the banner and the lock survive a poll that could not complete', () async {
      var fail = false;
      final center = NotificationCenter(
        readFeed: () async => fail
            ? null
            : _feed([_row(id: 1, orderId: 128, status: 'Preparing')]),
        presenter: FakePresenter(),
      );
      addTearDown(center.dispose);

      await center.refresh();
      expect(center.isLocked, isTrue);

      fail = true;
      await center.refresh();

      // An empty feed would have cleared this. A dropped connection must not be
      // able to look like "your order is over".
      expect(center.isLocked, isTrue);
      expect(center.liveOrder?.orderId, 128);
      expect(center.unread, 1);
    });
  });

  group('the app polls before anyone has signed in', () {
    test(
      'signing in does not announce every row the account ever had',
      () async {
        // The ordinary first run: the app opens signed out, the feed is empty, and
        // nothing has been seen. The moment the user signs in, the server hands
        // back their whole history. Announcing all of it would fire one
        // notification per row from the past month, which is what the first
        // version of this app did.
        final presenter = FakePresenter();
        final old = DateTime.now().subtract(const Duration(days: 3));
        var signedIn = false;

        final center = NotificationCenter(
          readFeed: () async => signedIn
              ? _feed([
                  _row(
                    id: 5,
                    orderId: 128,
                    status: 'Delivered',
                    createdAt: old,
                  ),
                  _row(id: 4, orderId: 90, status: 'Delivered', createdAt: old),
                  _row(id: 3, orderId: 51, status: 'Delivered', createdAt: old),
                ])
              : _feed(const <OrderNotification>[]),
          presenter: presenter,
        );
        addTearDown(center.dispose);

        await center.refresh();
        signedIn = true;
        await center.refresh();
        await _settle();

        expect(presenter.once, isEmpty, reason: 'history is not news');
        // They are still counted as unread. Only the alert is withheld.
        expect(center.unread, 3);
      },
    );

    test(
      'a row from the last minute still alerts, even on that first poll',
      () async {
        final presenter = FakePresenter();
        var signedIn = false;
        final center = NotificationCenter(
          readFeed: () async => signedIn
              ? _feed([_row(id: 5, orderId: 128, status: 'Delivered')])
              : _feed(const <OrderNotification>[]),
          presenter: presenter,
        );
        addTearDown(center.dispose);

        await center.refresh();
        signedIn = true;
        await center.refresh();
        await _settle();

        // A row written seconds ago is news even if this is the first poll that
        // has ever seen anything.
        expect(presenter.once, hasLength(1));
      },
    );

    test(
      'switching accounts does not announce the other account either',
      () async {
        final presenter = FakePresenter();
        final old = DateTime.now().subtract(const Duration(days: 2));
        var account = 0;

        final center = NotificationCenter(
          readFeed: () async => account == 0
              ? _feed(const <OrderNotification>[])
              : _feed([
                  _row(
                    id: 77,
                    orderId: 500,
                    status: 'Delivered',
                    createdAt: old,
                  ),
                ]),
          presenter: presenter,
        );
        addTearDown(center.dispose);

        await center.refresh();
        account = 1;
        await center.refresh();
        await _settle();

        expect(presenter.once, isEmpty);
      },
    );

    test('signing out takes the undismissable notification down', () async {
      // An ongoing notification is not dismissable by the user, so if a sign-out
      // left it posted there would be nothing left able to remove it.
      final presenter = FakePresenter();
      var signedIn = true;
      final center = NotificationCenter(
        readFeed: () async => signedIn
            ? _feed([_row(id: 9, orderId: 128, status: 'Out for delivery')])
            : _feed(const <OrderNotification>[]),
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.refresh();
      await _settle();
      expect(presenter.ongoing, hasLength(1));

      signedIn = false;
      await center.refresh();
      await _settle();

      expect(presenter.cleared, hasLength(1));
      expect(center.isLocked, isFalse);
    });
  });

  group('a stale order is not held open forever', () {
    test('an order with no news for a day is treated as finished', () async {
      final stale = DateTime.now().subtract(
        NotificationCenter.liveOrderWindow + const Duration(minutes: 1),
      );
      final center = _center([
        _row(id: 1, orderId: 128, status: 'Out for delivery', createdAt: stale),
      ]);
      addTearDown(center.dispose);

      await center.refresh();

      expect(center.isLocked, isFalse);
    });

    test(
      'a slow delivery is not cut off, because every step resets it',
      () async {
        final recent = DateTime.now().subtract(const Duration(hours: 23));
        final center = _center([
          _row(
            id: 2,
            orderId: 128,
            status: 'Out for delivery',
            createdAt: recent,
          ),
        ]);
        addTearDown(center.dispose);

        await center.refresh();

        expect(center.isLocked, isTrue);
      },
    );
  });

  group('more than one order on the go', () {
    test(
      'a moving order keeps the lock even if another has gone quiet',
      () async {
        // The quiet one is old; the moving one is current. Releasing the lock here
        // would drop the live banner out from under the order actually being
        // tracked.
        final quiet = DateTime.now().subtract(const Duration(hours: 20));
        final now = DateTime.now();
        final center = _center([
          _row(id: 1, orderId: 128, status: 'Out for delivery', createdAt: now),
          _row(id: 2, orderId: 129, status: 'Preparing', createdAt: quiet),
        ]);
        addTearDown(center.dispose);

        await center.refresh();

        expect(center.isLocked, isTrue);
        expect(center.liveOrder?.orderId, 128);
      },
    );
  });

  group('tapping a notification opens the right page', () {
    test('a tap before the WebView exists is held, not dropped', () async {
      final center = _center([]);
      addTearDown(center.dispose);

      Uri? opened;
      // Cold start from a system notification: the app is still coming up and
      // no page has registered a handler yet.
      center.open(Uri.parse('https://lyaideu.com/orders?id=128'));
      expect(opened, isNull);

      center.attachOpenHandler((url) => opened = url);
      expect(opened.toString(), 'https://lyaideu.com/orders?id=128');
    });

    test('a tap after that goes straight through', () async {
      final center = _center([]);
      addTearDown(center.dispose);

      final opened = <Uri>[];
      center.attachOpenHandler(opened.add);
      center.open(Uri.parse('https://lyaideu.com/orders?id=7'));

      expect(opened, hasLength(1));
      expect(opened.single.queryParameters['id'], '7');
    });
  });

  // The server marks a row `pushed` only once OneSignal has actually accepted
  // it. Polling sees the same row a moment later and must keep its hands off it,
  // or a customer whose app happens to be open reads every order step twice.
  group('rows the server already pushed', () {
    test('are not announced a second time', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([
          _row(id: 91, message: 'Rider Ravi is on the way', wasPushed: true),
        ]),
        markAllRead: () async => true,
        markRead: (_) async => true,
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.once, isEmpty);
    });

    test('still count towards the badge, being unread', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([
          _row(id: 91, message: 'Pushed', wasPushed: true),
          _row(id: 90, message: 'Older', isRead: true),
        ]),
        markAllRead: () async => true,
        markRead: (_) async => true,
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.once, isEmpty);
      expect(center.unread, 1);
      expect(center.feed!.items, hasLength(2));
    });

    // The other half of the rule: `pushed` means the send was accepted, not
    // that it was attempted. A failed push leaves the row at 0 so polling
    // still alerts, which is the whole reason the flag is worth reading.
    test('an unpushed row is announced exactly as before', () async {
      final presenter = FakePresenter();
      final center = NotificationCenter(
        readFeed: _feeder([_row(id: 91, message: 'Push failed, so poll')]),
        markAllRead: () async => true,
        markRead: (_) async => true,
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.once, hasLength(1));
      expect(presenter.once.single, contains('Push failed, so poll'));
    });
  });

  // The ongoing banner is posted for every step of an order in flight, so it
  // collides with the server's push for exactly the same rows. It is also
  // undismissable and outlives the app, so a duplicate cannot be tidied away
  // later — it has to never be posted.
  group('the ongoing banner while push is working', () {
    NotificationCenter centre(
      List<OrderNotification> items,
      FakePresenter presenter, {
      bool pushEnabled = true,
    }) => NotificationCenter(
      readFeed: () async => NotificationFeed(
        items: items,
        unread: items.where((i) => !i.isRead).length,
        reportsOrderStatus: items.any((i) => i.orderStatus.isNotEmpty),
        userId: 128,
        pushEnabled: pushEnabled,
        pushProblem: '',
      ),
      markAllRead: () async => true,
      markRead: (_) async => true,
      presenter: presenter,
    );

    test('is not posted when the push already delivered the step', () async {
      final presenter = FakePresenter();
      final center = centre([
        _row(id: 91, orderId: 12, status: 'Out for delivery', wasPushed: true),
      ], presenter);
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.ongoing, isEmpty);
      expect(presenter.cleared, isEmpty);
    });

    test('comes back on its own when a step could not be pushed', () async {
      final presenter = FakePresenter();
      final center = centre([
        _row(id: 91, orderId: 12, status: 'Out for delivery'),
      ], presenter);
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.ongoing, hasLength(1));
      // The banner is titled from the stage's short label, not the raw status.
      expect(presenter.ongoing.single, contains('On the way'));
    });

    test('comes back on its own when the server cannot push at all', () async {
      // A deployment with no push_config.php must behave exactly as it did
      // before push existed, or upgrading the server would silence a customer.
      final presenter = FakePresenter();
      final center = centre(
        [
          _row(
            id: 91,
            orderId: 12,
            status: 'Out for delivery',
            wasPushed: true,
          ),
        ],
        presenter,
        pushEnabled: false,
      );
      addTearDown(center.dispose);

      await center.start();

      expect(presenter.ongoing, hasLength(1));
    });

    test('is taken down when push starts covering the order', () async {
      // The app may have posted the banner before push caught up. It is
      // undismissable, so declining to post it again would leave it sitting
      // there next to the push for good.
      final presenter = FakePresenter();
      final live = _row(id: 90, orderId: 12, status: 'Preparing');
      final pushed = _row(
        id: 91,
        orderId: 12,
        status: 'Out for delivery',
        wasPushed: true,
      );
      var feed = <OrderNotification>[live];
      final center = NotificationCenter(
        readFeed: () async => NotificationFeed(
          items: feed,
          unread: 2,
          reportsOrderStatus: true,
          userId: 128,
          pushEnabled: true,
          pushProblem: '',
        ),
        markAllRead: () async => true,
        markRead: (_) async => true,
        presenter: presenter,
      );
      addTearDown(center.dispose);

      await center.start();
      expect(presenter.ongoing, hasLength(1));

      feed = <OrderNotification>[pushed, live];
      await center.refresh();

      expect(presenter.cleared, contains('cleared'));
    });
  });
}

/// A centre whose feed never changes and that never posts for real.
NotificationCenter _center(List<OrderNotification> items) => NotificationCenter(
  readFeed: _feeder(items),
  markAllRead: () async => true,
  markRead: (_) async => true,
  presenter: FakePresenter(),
);

Future<NotificationFeed?> Function() _feeder(List<OrderNotification> items) =>
    () async => _feed(items);

NotificationFeed _feed(List<OrderNotification> items) => NotificationFeed(
  items: items,
  unread: items.where((item) => !item.isRead).length,
  reportsOrderStatus: items.any((item) => item.orderStatus.isNotEmpty),
  userId: 0,
  pushEnabled: true,
  pushProblem: '',
);

OrderNotification _row({
  required int id,
  int? orderId,
  String status = '',
  String message = 'An update',
  bool isRead = false,
  bool wasPushed = false,
  DateTime? createdAt,
}) => OrderNotification(
  id: id,
  orderId: orderId,
  message: message,
  link: orderId == null ? 'orders' : 'orders?id=$orderId',
  isRead: isRead,
  wasPushed: wasPushed,
  createdAt: createdAt ?? DateTime.now(),
  orderStatus: status,
);

/// Lets the fire-and-forget notifications actually land.
Future<void> _settle() =>
    Future<void>.delayed(Duration.zero)
        .then((_) => Future<void>.delayed(Duration.zero));
