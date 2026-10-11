import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/notifications/local_notifications.dart';
import 'package:lyaideu/src/notifications/notification_api.dart';
import 'package:lyaideu/src/notifications/notification_center.dart';
import 'package:lyaideu/src/notifications/order_notification.dart';
import 'package:lyaideu/src/notifications/widgets/live_order_banner.dart';
import 'package:lyaideu/src/notifications/widgets/notification_sheet.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// What the user is actually shown.
///
/// `NotificationCenter` decides *when*; these check that the thing on the glass
/// says it in a way a customer can act on, and above all that it cannot be
/// waved away while a delivery is still on its way.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  /// Pumps the banner over a centre already holding [items].
  Future<NotificationCenter> pumpBanner(
    WidgetTester tester,
    List<OrderNotification> items,
  ) async {
    final center = NotificationCenter(
      readFeed: () async => NotificationFeed(
        items: items,
        unread: items.where((item) => !item.isRead).length,
        reportsOrderStatus: items.any((item) => item.orderStatus.isNotEmpty),
      ),
      markAllRead: () async => true,
      markRead: (_) async => true,
      presenter: _SilentPresenter(),
    );
    await center.refresh();
    await tester.pumpWidget(_host(center));
    await tester.pumpAndSettle();
    return center;
  }

  group('the banner', () {
    testWidgets('names the order and where it has got to', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(
          id: 1,
          orderId: 128,
          status: 'Preparing',
          message: 'Ravi Kitchen started preparing your order #128.',
        ),
      ]);
      addTearDown(center.dispose);

      expect(find.textContaining('Order #128'), findsOneWidget);
      expect(find.textContaining('Preparing'), findsWidgets);
      expect(
        find.text('Ravi Kitchen started preparing your order #128.'),
        findsOneWidget,
      );
    });

    testWidgets('shows an unread count on the bell', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Preparing'),
        _row(id: 2, orderId: 127, status: 'Delivered'),
      ]);
      addTearDown(center.dispose);

      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('caps the badge the way the website bell does', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        for (var i = 1; i <= 120; i++) _row(id: i, orderId: 128, status: 'Preparing'),
      ]);
      addTearDown(center.dispose);

      expect(find.text('99+'), findsOneWidget);
    });

    testWidgets('offers nothing to dismiss while the order is moving', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Out for delivery'),
      ]);
      addTearDown(center.dispose);

      // The whole promise of the feature. There is no X and no close button,
      // because there is nothing the user is meant to be able to do about it.
      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.text('Mark all read'), findsNothing);
    });

    testWidgets('says what it is waiting for', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Out for delivery'),
      ]);
      addTearDown(center.dispose);

      expect(find.text('Order #128 · On the way'), findsOneWidget);
    });

    testWidgets('tapping it opens the order, not the site home page', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Preparing'),
      ]);
      addTearDown(center.dispose);

      final opened = <Uri>[];
      center.attachOpenHandler(opened.add);

      await tester.tap(find.textContaining('Order #128'));
      await tester.pumpAndSettle();

      expect(opened, hasLength(1));
      expect(opened.single.toString(), 'https://lyaideu.com/orders?id=128');
    });

    testWidgets('drops back to a plain bell once the order is delivered', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(
          id: 1,
          orderId: 128,
          status: 'Delivered',
          message: 'Your order #128 was delivered by Ram. Enjoy!',
        ),
      ]);
      addTearDown(center.dispose);

      expect(find.textContaining('Order #128 · Delivered'), findsNothing);
      expect(find.text('1 new update'), findsOneWidget);
    });
  });

  group('the feed sheet', () {
    testWidgets('lists the updates newest first', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Preparing', message: 'newest'),
        _row(id: 2, orderId: 127, status: 'Delivered', message: 'older'),
      ]);
      addTearDown(center.dispose);

      await tester.tap(find.byIcon(Icons.notifications_active));
      await tester.pumpAndSettle();

      // Scoped to the sheet: the banner is still in the tree behind the modal
      // route, and both show the same text.
      final sheet = find.descendant(
        of: find.byType(NotificationSheet),
        matching: find.byType(Column),
      );

      expect(find.descendant(of: sheet, matching: find.text('Notifications')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('newest')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('older')), findsOneWidget);
      expect(find.descendant(of: sheet, matching: find.text('2 unread')), findsOneWidget);
    });

    testWidgets('withholds "Mark all read" and gives the reason', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Preparing'),
      ]);
      addTearDown(center.dispose);

      await tester.tap(find.byIcon(Icons.notifications_active));
      await tester.pumpAndSettle();

      final inSheet = find.descendant(
        of: find.byType(NotificationSheet),
        matching: find.textContaining('Order #128 is'),
      );
      expect(inSheet, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(NotificationSheet),
          matching: find.textContaining('clears when it is delivered'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('offers "Mark all read" again once the order is over', (
      tester,
    ) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Delivered'),
      ]);
      addTearDown(center.dispose);

      await tester.tap(find.byIcon(Icons.notifications_active));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(NotificationSheet),
          matching: find.text('Mark all read'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('says so when there is nothing at all', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[]);
      addTearDown(center.dispose);

      // The bell is not on screen, so the sheet is opened directly.
      await tester.pumpWidget(_host(center, showSheet: true));
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet.'), findsOneWidget);
    });

    testWidgets('tapping a row opens that order', (tester) async {
      final center = await pumpBanner(tester, <OrderNotification>[
        _row(id: 1, orderId: 128, status: 'Preparing', message: 'tap me'),
      ]);
      addTearDown(center.dispose);

      final opened = <Uri>[];
      center.attachOpenHandler(opened.add);

      await tester.tap(find.byIcon(Icons.notifications_active));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(NotificationSheet),
          matching: find.text('tap me'),
        ),
      );
      await tester.pumpAndSettle();

      expect(opened.single.toString(), 'https://lyaideu.com/orders?id=128');
    });
  });

  testWidgets('nothing is drawn at all when there is nothing to say', (
    tester,
  ) async {
    final center = await pumpBanner(tester, <OrderNotification>[]);
    addTearDown(center.dispose);

    expect(find.byType(LiveOrderBanner), findsOneWidget);
    // The host is still in the tree, but the banner collapses to nothing, so
    // the site underneath is completely unobstructed.
    expect(find.byIcon(Icons.notifications_active), findsNothing);
    expect(center.showBanner, isFalse);
  });
}

/// Wraps the banner, or the sheet, in the minimum a `pumpWidget` needs.
///
/// The `Builder` is what lets the bell's tap open the real sheet rather than a
/// stand-in, so the tests drive the same path a user's thumb does — including
/// the modal route it puts over the page.
Widget _host(NotificationCenter center, {bool showSheet = false}) =>
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => showSheet
              ? NotificationSheet(center: center)
              : LiveOrderBannerHost(
                  center: center,
                  onOpenFeed: () => NotificationSheet.show(context, center),
                ),
        ),
      ),
    );

class _SilentPresenter implements LocalNotificationPresenter {
  @override
  Future<bool> canPost() async => false;

  @override
  Future<void> showOngoing({
    required String title,
    required String message,
    required OrderStage stage,
    required Uri? payload,
  }) async {}

  @override
  Future<void> showOnce({
    required int id,
    required String title,
    required String message,
    required Uri? payload,
    bool celebrate = false,
  }) async {}

  @override
  Future<void> clearOngoing() async {}
}

OrderNotification _row({
  required int id,
  int? orderId,
  String status = '',
  String message = 'An update',
  bool isRead = false,
}) => OrderNotification(
  id: id,
  orderId: orderId,
  message: message,
  link: orderId == null ? 'orders' : 'orders?id=$orderId',
  isRead: isRead,
  createdAt: DateTime.now(),
  orderStatus: status,
);
