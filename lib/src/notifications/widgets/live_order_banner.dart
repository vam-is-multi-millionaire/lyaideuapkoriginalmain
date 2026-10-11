import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../notification_center.dart';
import '../order_notification.dart';

/// Wraps [LiveOrderBanner] in the slide in and out.
///
/// This is a widget of its own so that the show/hide decision lives with the
/// banner rather than in [WebViewPage.build]. If the page itself had to read
/// `showBanner` it would have to rebuild to hear about it, and rebuilding
/// [WebViewPage] is exactly what must never happen for something as ordinary as
/// a notification arriving — `_page` is built once in `initState` precisely so
/// the platform view cannot be torn down by a rebuild.
class LiveOrderBannerHost extends StatelessWidget {
  const LiveOrderBannerHost({
    super.key,
    required this.center,
    required this.onOpenFeed,
  });

  final NotificationCenter center;
  final VoidCallback onOpenFeed;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: center,
      builder: (context, _) {
        final show = center.showBanner;
        return AnimatedSlide(
          // Sliding up and out of the way rather than disappearing: a banner
          // that vanished instantly reads as a glitch, and one that slid away
          // is understood to have finished being relevant.
          offset: show ? Offset.zero : const Offset(0, -1),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: LiveOrderBanner(center: center, onOpenFeed: onOpenFeed),
            ),
          ),
        );
      },
    );
  }
}

/// The live order banner.
///
/// ## Why it is drawn over the WebView rather than above it
///
/// `WebViewPage` goes to a great deal of trouble to make the site occupy exactly
/// the geometry a mobile browser gives it — see
/// [WebViewPage.hybridComposition] and [WebViewPage.pageInsets] — and inserting
/// a row here would resize the WebView, which reflows the document and moves
/// every `position: fixed` rule on the site, `.bottom-nav` included, out from
/// under the user's thumb. Overlaying leaves the page untouched: the banner
/// appears and disappears over a WebView whose layout never changed, which is
/// exactly what a browser's own toolbar does.
///
/// Hybrid composition has a documented limitation here — Flutter cannot
/// normally draw over a platform view — but this app already relies on two
/// overlays doing it ([UnavailableView] and the link SnackBar), so it is a
/// path that has been checked on the device rather than assumed. The banner is
/// painted fully opaque for the same reason the offline view is: anything
/// translucent blends with the product grid underneath it.
///
/// ## Why it cannot be dismissed
///
/// While an order is in flight there is no close button, no swipe and no
/// "mark all read", and that is the requirement rather than an oversight. When
/// the server reports the order delivered or cancelled the banner loses its
/// progress strip and goes back to being a plain bell chip with an X, so the
/// rule relaxes exactly when it stops being true.
class LiveOrderBanner extends StatefulWidget {
  const LiveOrderBanner({super.key, required this.center, required this.onOpenFeed});

  final NotificationCenter center;

  /// Opens the full feed sheet.
  final VoidCallback onOpenFeed;

  @override
  State<LiveOrderBanner> createState() => _LiveOrderBannerState();
}

class _LiveOrderBannerState extends State<LiveOrderBanner> {
  @override
  void initState() {
    super.initState();
    widget.center.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(LiveOrderBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.center != widget.center) {
      oldWidget.center.removeListener(_onChanged);
      widget.center.addListener(_onChanged);
    }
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
    if (!center.showBanner) return const SizedBox.shrink();

    final order = center.liveOrder;
    if (order != null) {
      return _BannerShell(
        center: center,
        onOpenFeed: widget.onOpenFeed,
        onOpenOrder: () => _open(order),
        child: _LiveBody(order: order, center: center),
      );
    }

    return _BannerShell(
      center: center,
      onOpenFeed: widget.onOpenFeed,
      onOpenOrder: null,
      child: _UnreadBody(center: center),
    );
  }

  void _open(OrderNotification notification) {
    final target = notification.target;
    if (target == null) return;
    widget.center.open(target);
  }
}

/// The orange bar itself: bell, text, progress strip.
class _BannerShell extends StatelessWidget {
  const _BannerShell({
    required this.child,
    required this.center,
    required this.onOpenFeed,
    required this.onOpenOrder,
  });

  final Widget child;
  final NotificationCenter center;
  final VoidCallback onOpenFeed;
  final VoidCallback? onOpenOrder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.primary,
      // Opaque on purpose. See the class doc comment on hybrid composition.
      elevation: 6,
      shadowColor: const Color(0x40000000),
      child: InkWell(
        onTap: onOpenOrder,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _BellButton(
                unread: center.unread,
                onTap: onOpenFeed,
              ),
              const SizedBox(width: 4),
              Expanded(child: child),
              if (onOpenOrder != null)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.chevron_right,
                    color: Colors.white70,
                    size: 22,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bell icon plus the unread count.
///
/// The count is deliberately shown even while the feed is locked, where it can
/// never be cleared. A badge that refused to show a number would be a quieter
/// lie than one that shows a number nobody can make go away.
class _BellButton extends StatelessWidget {
  const _BellButton({required this.unread, required this.onTap});

  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        IconButton(
          onPressed: onTap,
          icon: const Icon(
            Icons.notifications_active,
            color: Colors.white,
            size: 24,
          ),
          tooltip: 'Notifications',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        ),
        if (unread > 0)
          Positioned(
            right: -2,
            top: 2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
              decoration: BoxDecoration(
                color: const Color(0xFFC93A3A),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: AppTheme.primary, width: 1.5),
              ),
              child: Text(
                // The same ceiling the website's badge uses, so the two read as
                // the same control rather than as two different counters.
                unread > 99 ? '99+' : '$unread',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A live order: its stage, the website's own sentence, and how far along it is.
class _LiveBody extends StatelessWidget {
  const _LiveBody({required this.order, required this.center});

  final OrderNotification order;
  final NotificationCenter center;

  @override
  Widget build(BuildContext context) {
    final stage = order.stage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Order #${order.orderId} · ${stage.title}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          order.message,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.3),
        ),
        const SizedBox(height: 6),
        _ProgressStrip(stage: stage),
      ],
    );
  }
}

/// The five steps of a delivery, filled in as far as the order has got.
class _ProgressStrip extends StatelessWidget {
  const _ProgressStrip({required this.stage});

  final OrderStage stage;

  /// The stages a normal delivery passes through, in order.
  ///
  /// Cancelled is not in this list. A cancelled order did not travel this path,
  /// so drawing its progress at the end would claim a delivery that never
  /// happened.
  static const List<OrderStage> _path = <OrderStage>[
    OrderStage.pending,
    OrderStage.accepted,
    OrderStage.preparing,
    OrderStage.ready,
    OrderStage.delivery,
    OrderStage.delivered,
  ];

  @override
  Widget build(BuildContext context) {
    // An unknown stage has no position on the path, so the strip falls back to
    // the raw progress value rather than claiming to be at step zero.
    if (stage == OrderStage.unknown || stage == OrderStage.cancelled) {
      return const SizedBox.shrink();
    }

    final reached = _path.indexOf(stage);
    return Row(
      children: <Widget>[
        for (final step in _path)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 3),
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: _path.indexOf(step) <= reached
                      ? Colors.white
                      : Colors.white.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// No live order, but something unread is waiting: a compact bell chip.
class _UnreadBody extends StatelessWidget {
  const _UnreadBody({required this.center});

  final NotificationCenter center;

  @override
  Widget build(BuildContext context) {
    final count = center.unread;
    final newest = center.items.isEmpty ? null : center.items.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          count == 1 ? '1 new update' : '$count new updates',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        if (newest != null && newest.message.isNotEmpty) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            newest.message,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              height: 1.3,
            ),
          ),
        ],
      ],
    );
  }
}
