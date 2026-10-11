import 'dart:async';

import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../notification_center.dart';
import '../order_notification.dart';

/// The full notification feed, as a sheet over the site.
///
/// Deliberately the same list the website's bell dropdown shows, from the same
/// rows, so that a customer who knows the site finds the same things in the
/// same place. What differs is the footer: the button here is withheld, with a
/// reason, while an order is in flight, where the website would offer it.
///
/// Marking read writes through to the server rather than hiding a row locally,
/// because the app and the website share one `notifications` table. Clearing
/// something here really does clear it there.
class NotificationSheet extends StatefulWidget {
  const NotificationSheet({super.key, required this.center});

  final NotificationCenter center;

  /// Opens the sheet above [context].
  static Future<void> show(BuildContext context, NotificationCenter center) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // The sheet has to draw over the WebView, which is a platform view, so it
      // has to be opaque and it has to be a real route. See
      // [WebViewPage.hybridComposition].
      backgroundColor: Colors.white,
      barrierColor: const Color(0x66000000),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => NotificationSheet(center: center),
    );
  }

  @override
  State<NotificationSheet> createState() => _NotificationSheetState();
}

class _NotificationSheetState extends State<NotificationSheet> {
  @override
  void initState() {
    super.initState();
    widget.center.addListener(_onChanged);
  }

  @override
  void dispose() {
    widget.center.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final center = widget.center;
    final items = center.items;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const _SheetGrabber(),
            _Header(center: center),
            const Divider(height: 1, thickness: 1),
            Flexible(
              child: items.isEmpty
                  ? const _EmptyState()
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) => _Row(
                        notification: items[index],
                        onTap: () => _open(items[index]),
                      ),
                    ),
            ),
            _Footer(center: center),
          ],
        ),
      ),
    );
  }

  Future<void> _open(OrderNotification notification) async {
    final target = notification.target;
    if (target != null) widget.center.open(target);
    // No await: the WebView is already loading the order, and waiting for the
    // server to confirm the read before dismissing would leave the sheet
    // hanging over a page that has already changed underneath it.
    unawaited(widget.center.markRead(<int>[notification.id]));
  }
}

/// The drag handle at the top of the sheet.
class _SheetGrabber extends StatelessWidget {
  const _SheetGrabber();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFD8D8D8),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.center});

  final NotificationCenter center;

  @override
  Widget build(BuildContext context) {
    final unread = center.unread;
    final subtitle = unread == 0
        ? 'You are up to date'
        : (unread == 1 ? '1 unread' : '$unread unread');

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 8, 12),
      child: Row(
        children: <Widget>[
          const Icon(Icons.notifications, color: AppTheme.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Text(
                  'Notifications',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF222222),
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF777777),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: Color(0xFF777777)),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.notification, required this.onTap});

  final OrderNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stage = notification.stage;
    final live = notification.isLive;

    return InkWell(
      onTap: onTap,
      child: Container(
        // The same tint the website uses for an unread row, so the two agree.
        color: notification.isRead
            ? Colors.white
            : const Color(0xFFFFF4EC),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _Dot(stage: stage, live: live),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if ((notification.orderId ?? 0) > 0)
                    Text(
                      'Order #${notification.orderId} · ${stage.title}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: notification.isRead
                            ? FontWeight.w600
                            : FontWeight.w800,
                        color: const Color(0xFF222222),
                      ),
                    ),
                  Text(
                    notification.message,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.35,
                      fontWeight: notification.isRead
                          ? FontWeight.w400
                          : FontWeight.w600,
                      color: const Color(0xFF333333),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _age(notification),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF999999),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A plain "2 min ago" rather than a calendar date.
  ///
  /// Order news is only interesting for as long as it is recent, and the app
  /// cannot parse the server's 12 hour formatted string back into a date, so a
  /// relative age computed from the epoch it also sends is both simpler and more
  /// useful than a timestamp this app would have to guess at.
  static String _age(OrderNotification notification) {
    final created = notification.createdAt;
    if (created == null) return '';
    final elapsed = DateTime.now().difference(created);
    if (elapsed.inSeconds < 60) return 'just now';
    if (elapsed.inMinutes < 60) return '${elapsed.inMinutes} min ago';
    if (elapsed.inHours < 24) return '${elapsed.inHours} hr ago';
    if (elapsed.inDays == 1) return 'yesterday';
    if (elapsed.inDays < 7) return '${elapsed.inDays} days ago';
    return '${created.day}/${created.month}/${created.year}';
  }
}

/// The coloured dot: where the order is, and whether it is still moving.
class _Dot extends StatelessWidget {
  const _Dot({required this.stage, required this.live});

  final OrderStage stage;
  final bool live;

  static const Map<OrderStage, Color> _colours = <OrderStage, Color>{
    OrderStage.pending: Color(0xFF9E9E9E),
    OrderStage.accepted: Color(0xFF1E88E5),
    OrderStage.preparing: Color(0xFFF05F02),
    OrderStage.ready: Color(0xFF8E44AD),
    OrderStage.delivery: Color(0xFF00897B),
    OrderStage.delivered: Color(0xFF1B8A4B),
    OrderStage.cancelled: Color(0xFFC93A3A),
    OrderStage.unknown: Color(0xFFBDBDBD),
  };

  static const Map<OrderStage, IconData> _icons = <OrderStage, IconData>{
    OrderStage.pending: Icons.receipt_long,
    OrderStage.accepted: Icons.thumb_up_alt,
    OrderStage.preparing: Icons.restaurant,
    OrderStage.ready: Icons.takeout_dining,
    OrderStage.delivery: Icons.delivery_dining,
    OrderStage.delivered: Icons.check_circle,
    OrderStage.cancelled: Icons.cancel,
    OrderStage.unknown: Icons.circle,
  };

  @override
  Widget build(BuildContext context) {
    final colour = _colours[stage] ?? const Color(0xFFBDBDBD);
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.12),
        shape: BoxShape.circle,
        border: Border.all(
          color: live ? colour : colour.withValues(alpha: 0.4),
          width: live ? 2 : 1,
        ),
      ),
      child: Icon(_icons[stage] ?? Icons.circle, size: 17, color: colour),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.notifications_none,
            size: 40,
            color: Color(0xFFCCCCCC),
          ),
          SizedBox(height: 10),
          Text(
            'No notifications yet.',
            style: TextStyle(color: Color(0xFF777777), fontSize: 14),
          ),
          SizedBox(height: 4),
          Text(
            'Order updates will appear here as they happen.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Color(0xFFAAAAAA), fontSize: 12.5),
          ),
        ],
      ),
    );
  }
}

/// The footer: either the reason the feed cannot be cleared, or the button.
class _Footer extends StatelessWidget {
  const _Footer({required this.center});

  final NotificationCenter center;

  @override
  Widget build(BuildContext context) {
    final lockReason = center.lockReason;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
      ),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: lockReason != null
          ? Row(
              children: <Widget>[
                const Icon(
                  Icons.lock_outline,
                  size: 17,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    lockReason,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: Color(0xFF555555),
                    ),
                  ),
                ),
              ],
            )
          : Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: center.unread == 0
                    ? null
                    : () async {
                        await center.markAllRead();
                        if (!context.mounted) return;
                        unawaited(Navigator.of(context).maybePop());
                      },
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Mark all read'),
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  disabledForegroundColor: const Color(0xFFBBBBBB),
                ),
              ),
            ),
    );
  }
}
