import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_config.dart';
import 'package:lyaideu/src/notifications/notification_api.dart';
import 'package:lyaideu/src/notifications/order_notification.dart';

/// Reading what `api/notifications.php` actually sends.
///
/// The body below is the endpoint's real shape — PHP's `json_encode` of the
/// row loop in `$loadFeed`, including the `order_status` this app added — so
/// that a change to the server that broke a field would break these tests
/// rather than the app.
void main() {
  group('OrderStage reads the server status verbatim', () {
    test('every status the orders table uses resolves to its own stage', () {
      const statuses = <String, OrderStage>{
        'Pending': OrderStage.pending,
        'Accepted': OrderStage.accepted,
        'Preparing': OrderStage.preparing,
        'Ready for pickup': OrderStage.ready,
        'Out for delivery': OrderStage.delivery,
        'Delivered': OrderStage.delivered,
        'Cancelled': OrderStage.cancelled,
      };

      statuses.forEach((status, expected) {
        expect(OrderStage.fromStatus(status), expected, reason: status);
      });
    });

    test('casing and stray whitespace do not hide a delivered order', () {
      expect(OrderStage.fromStatus(' delivered '), OrderStage.delivered);
      expect(OrderStage.fromStatus('DELIVERED'), OrderStage.delivered);
    });

    test(
      'a status this build has never heard of is unknown rather than live',
      () {
        // The dangerous direction is calling an unknown status "still going":
        // that pins the notification on screen with nothing behind it.
        expect(OrderStage.fromStatus('Teleporting'), OrderStage.unknown);
        expect(OrderStage.fromStatus('Teleporting').isLive, isFalse);
      },
    );

    test('no status at all is unknown, and unknown is not live', () {
      // This is what an older api/notifications.php looks like to the app, and
      // it is why the lock must not engage on a missing value.
      expect(OrderStage.fromStatus(null), OrderStage.unknown);
      expect(OrderStage.fromStatus(''), OrderStage.unknown);
      expect(OrderStage.fromStatus('   ').isLive, isFalse);
    });

    test('only delivered and cancelled count as finished', () {
      expect(OrderStage.delivered.isFinished, isTrue);
      expect(OrderStage.cancelled.isFinished, isTrue);
      for (final stage in <OrderStage>[
        OrderStage.pending,
        OrderStage.accepted,
        OrderStage.preparing,
        OrderStage.ready,
        OrderStage.delivery,
      ]) {
        expect(stage.isFinished, isFalse, reason: stage.name);
      }
    });
  });

  group('a row parses out of the real feed body', () {
    test('keeps the message, the link and the order status together', () {
      final feed = _feed(<String, dynamic>{
        'id': 91,
        'order_id': 128,
        'message': 'Ravi Kitchen picked up your order #128 - it is on the way!',
        'link': 'orders?id=128',
        'is_read': 0,
        'created_ts': 1767225600,
        'order_status': 'Out for delivery',
      });

      final item = feed.items.single;
      expect(item.id, 91);
      expect(item.orderId, 128);
      expect(item.isRead, isFalse);
      expect(item.stage, OrderStage.delivery);
      expect(item.isLive, isTrue);
      expect(item.target.toString(), 'https://lyaideu.com/orders?id=128');
    });

    test('an unread row survives PDO handing back "0" as a string', () {
      // `is_read` is TINYINT, which MySQL can return as the string "0". A naive
      // truthiness check reads that as read, and the badge silently drops a
      // message.
      final feed = _feed(<String, dynamic>{'id': 5, 'is_read': '0'});
      expect(feed.items.single.isRead, isFalse);
      expect(feed.items.single.isRead, isFalse);
    });

    test('a row with no order is never live, whatever the message says', () {
      final feed = _feed(<String, dynamic>{
        'id': 6,
        'order_id': null,
        'message': 'Your order #128 was delivered by Ram.',
        'order_status': '',
      });
      expect(feed.items.single.isLive, isFalse);
    });

    test('a row naming an order but with no status is not live', () {
      // The app must never lock the feed on the strength of a value it did not
      // get. See OrderStage.isLive.
      final feed = _feed(<String, dynamic>{
        'id': 7,
        'order_id': 128,
        'order_status': '',
      });
      expect(feed.items.single.isLive, isFalse);
    });

    test('the feed reports whether the server knows about order status', () {
      final withStatus = _feed(<String, dynamic>{
        'id': 1,
        'order_id': 2,
        'order_status': 'Preparing',
      });
      final withoutStatus = _feed(<String, dynamic>{'id': 1, 'order_id': 2});

      expect(withStatus.reportsOrderStatus, isTrue);
      expect(withoutStatus.reportsOrderStatus, isFalse);
    });
  });

  group('the feed is read leniently, because a strict read loses everything', () {
    test('one unusable row does not cost the user the other rows', () {
      final body = jsonEncode(<String, dynamic>{
        'unread': 2,
        'items': <Object?>[
          'not an object at all',
          <String, dynamic>{'no_id': true},
          <String, dynamic>{
            'id': 3,
            'order_id': 9,
            'message': 'Good row',
            'order_status': 'Preparing',
          },
        ],
      });

      final feed = _parse(body);
      expect(feed, isNotNull);
      // Only the row with a usable id is kept; the other two cannot be acted on
      // or deduplicated, so keeping them would only produce phantom entries.
      expect(feed!.items.map((i) => i.id), <int>[3]);
      expect(feed.unread, 2);
    });

    test('an unread count that is not a number falls back to zero', () {
      final feed = _parse(jsonEncode(<String, dynamic>{
        'unread': 'lots',
        'items': <Object?>[],
      }));
      expect(feed!.unread, 0);
    });

    test('a negative count cannot render as a negative badge', () {
      final feed = _parse(jsonEncode(<String, dynamic>{
        'unread': -4,
        'items': <Object?>[],
      }));
      expect(feed!.unread, 0);
    });

    test('a body that is not the feed at all is not mistaken for one', () {
      expect(_parse('not json'), isNull);
      expect(_parse('[]'), isNull);
      expect(_parse('<html>500</html>'), isNull);
    });
  });

  test('the app reads the same endpoint the website bell does', () {
    // If this ever drifts, the app and the website stop telling the user the
    // same things about the same order.
    expect(
      AppConfig.notificationsUrl.toString(),
      'https://lyaideu.com/api/notifications.php',
    );
  });
}

NotificationFeed _feed(Map<String, dynamic> item) => _parse(
  jsonEncode(<String, dynamic>{'unread': 1, 'items': <Object?>[item]}),
)!;

NotificationFeed? _parse(String body) => NotificationApi.parseFeed(body);
