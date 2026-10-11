import '../app_config.dart';

/// How far along an order is.
///
/// The names mirror the `status` column of the `orders` table on lyaideu.com,
/// which is the only thing that can say for certain whether a delivery is over.
/// Matching the server's strings exactly means a new status shows up as
/// [OrderStage.unknown] rather than being silently mistaken for progress.
enum OrderStage {
  pending('Pending', 'Order placed'),
  accepted('Accepted', 'Accepted'),
  preparing('Preparing', 'Preparing'),
  ready('Ready for pickup', 'Ready for pickup'),
  delivery('Out for delivery', 'On the way'),
  delivered('Delivered', 'Delivered'),
  cancelled('Cancelled', 'Cancelled'),
  unknown('', 'In progress');

  const OrderStage(this.status, this.title);

  /// The exact value stored in `orders.status`, or `''` when the server did not
  /// report one.
  final String status;

  /// Short label for the banner, the progress strip and the feed sheet.
  ///
  /// Written so that "Order #128 is" followed by the lowercased title is a
  /// sentence, which is how the banner explains why a notification cannot be
  /// cleared yet.
  final String title;

  /// Reads [status] as the server wrote it.
  ///
  /// Matching is case insensitive and ignores surrounding space so that a
  /// status typed as `delivered ` still resolves, and anything unrecognised
  /// becomes [OrderStage.unknown] instead of throwing.
  static OrderStage fromStatus(String? status) {
    final needle = (status ?? '').trim().toLowerCase();
    if (needle.isEmpty) return OrderStage.unknown;
    for (final stage in OrderStage.values) {
      if (stage.status.toLowerCase() == needle) return stage;
    }
    return OrderStage.unknown;
  }

  /// Whether the order is finished, one way or another.
  bool get isFinished => this == OrderStage.delivered || this == OrderStage.cancelled;

  /// Whether the order is genuinely known to be still under way.
  ///
  /// [OrderStage.unknown] is **not** live. That is the whole point of this
  /// getter: "I cannot tell" must never be read as "do not let the user clear
  /// this", or an API that has not been deployed yet would pin a banner to the
  /// screen forever with nothing behind it. See [OrderNotification.isLive].
  bool get isLive => !isFinished && this != OrderStage.unknown;

  /// How far along the happy path this stage is, 0 through 1.
  ///
  /// Drives the progress strip in the banner. A cancelled order has no position
  /// on that path, so it reports as full rather than sitting at zero and
  /// looking like the delivery never started.
  double get progress => switch (this) {
    OrderStage.pending => 0.05,
    OrderStage.accepted => 0.25,
    OrderStage.preparing => 0.5,
    OrderStage.ready => 0.7,
    OrderStage.delivery => 0.9,
    OrderStage.delivered || OrderStage.cancelled => 1,
    OrderStage.unknown => 0,
  };
}

/// One row of the notification feed at `api/notifications.php`.
class OrderNotification {
  const OrderNotification({
    required this.id,
    required this.message,
    required this.link,
    required this.isRead,
    required this.createdAt,
    required this.orderStatus,
    this.orderId,
  });

  /// Primary key of the `notifications` row. Stable for the life of the row and
  /// the only thing the app can deduplicate on.
  final int id;

  /// The order this is about, or `null` when the row is not about an order.
  final int? orderId;

  /// The text the website's own bell shows.
  final String message;

  /// Site relative link, exactly as stored. `orders?id=12` for an order.
  final String link;

  final bool isRead;

  /// When the row was written, or `null` if the server sent something
  /// unparseable. Treated as "now" where a time is needed, so a missing
  /// timestamp degrades to being slightly too recent rather than never shown.
  final DateTime? createdAt;

  /// Raw `orders.status` for [orderId], or `''` when the server reported none.
  final String orderStatus;

  /// Where the order is.
  OrderStage get stage => OrderStage.fromStatus(orderStatus);

  /// Whether this row's order is still in flight.
  ///
  /// Requires a real order id *and* a real status. A row the server could not
  /// attach an order to is not a live order, whatever it says.
  bool get isLive => orderId != null && orderId! > 0 && stage.isLive;

  /// Whether the delivery this row belongs to is over.
  bool get isFinished => orderId != null && orderId! > 0 && stage.isFinished;

  /// The full site URL this notification opens.
  ///
  /// The feed stores links the way the website writes them — `orders?id=12`,
  /// `orders` — so resolving against the site root is what turns one into
  /// something the WebView can load. A link that is already absolute is left
  /// alone by `Uri.resolve`, which keeps this correct for both.
  Uri? get target {
    final trimmed = link.trim();
    if (trimmed.isEmpty) return null;
    final resolved = Uri.parse(AppConfig.homeUrl).resolve(trimmed);
    return resolved.hasScheme ? resolved : null;
  }

  /// How old this row is, used for the first-load freshness window.
  Duration get age =>
      DateTime.now().difference(createdAt ?? DateTime.now()).abs();

  factory OrderNotification.fromJson(Map<String, dynamic> json) {
    // The feed is served by PHP, which hands back JSON numbers and strings
    // interchangeably depending on the column type, so every field is coerced
    // rather than cast. A feed that cannot be read is worse than a feed that is
    // read leniently: one bad row should not cost the user every other
    // notification.
    final rawOrderId = json['order_id'];
    final orderId = switch (rawOrderId) {
      null => null,
      final int value => value,
      final num value => value.toInt(),
      final String value => int.tryParse(value.trim()),
      _ => null,
    };
    final rawCreated = json['created_ts'];

    return OrderNotification(
      id: _asInt(json['id']) ?? 0,
      orderId: orderId,
      message: (json['message'] as String?)?.trim() ?? '',
      link: (json['link'] as String?)?.trim() ?? '',
      // `!` would be wrong here: a missing or null `is_read` means unread, which
      // is the safe direction to be wrong in for a badge.
      isRead: _asInt(json['is_read']) == 1,
      createdAt: _asDateTime(json['created_at'], rawCreated),
      orderStatus: (json['order_status'] as String?)?.trim() ?? '',
    );
  }

  static int? _asInt(Object? value) => switch (value) {
    null => null,
    final int v => v,
    final num v => v.toInt(),
    final String v => int.tryParse(v.trim()),
    _ => null,
  };

  static DateTime? _asDateTime(Object? formatted, Object? epochSeconds) {
    final seconds = _asInt(epochSeconds);
    // Anything past 10^10 is milliseconds, not seconds. The website sends
    // seconds, but a future server change must not date every notification to
    // the year 5138 and have it silently read as "old".
    if (seconds != null && seconds > 0) {
      return DateTime.fromMillisecondsSinceEpoch(
        seconds > 10000000000 ? seconds : seconds * 1000,
      );
    }
    if (formatted is String && formatted.trim().isNotEmpty) {
      // The server formats for display ("12:30 pm"), which `DateTime.parse`
      // cannot read, so this only helps for a plain ISO value. Returning null
      // on failure is fine: [OrderNotification.age] then reads as "now".
      return DateTime.tryParse(formatted.trim());
    }
    return null;
  }
}
