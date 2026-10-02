import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_config.dart';
import '../app_theme.dart';
import 'file_picker.dart';
import 'link_policy.dart';
import 'widgets/loading_bar.dart';
import 'widgets/unavailable_view.dart';

/// Full screen [WebView] of the LyaiDeu website.
///
/// The app deliberately draws no chrome of its own: the website is already
/// responsive and owns the entire screen.
class WebViewPage extends StatefulWidget {
  const WebViewPage({super.key});

  /// Window insets the WebView must not report to the page.
  ///
  /// lyaideu.com is laid out for an ordinary mobile browser: its viewport meta
  /// tag sets no `viewport-fit=cover`, so the browser keeps the viewport inset
  /// from the system bars and reports `env(safe-area-inset-top)` and
  /// `env(safe-area-inset-bottom)` as `0px`. Every safe-area aware rule on the
  /// site relies on that, for example:
  ///
  /// ```css
  /// .profile-mheader { position: sticky; top: 0;
  ///   padding: calc(env(safe-area-inset-top, 0px) + .5rem) .8rem .5rem; }
  /// .bottom-nav     { position: fixed;
  ///   bottom: calc(env(safe-area-inset-bottom, 0px) + 10px); }
  /// ```
  ///
  /// This app is edge to edge, so the WebView would otherwise report the real
  /// status bar and navigation bar heights. Together with the system bar
  /// padding applied by this page the document would then clear them twice,
  /// which pushed the sticky profile header down and lifted the floating bottom
  /// navigation up away from the screen edge.
  ///
  /// Zeroing these insets before the WebView sees them restores the browser's
  /// `0px` values, so all of the site's safe-area rules fall back to their
  /// intended offsets. No CSS is injected and the website is left untouched.
  ///
  /// [AndroidWebViewInsets.ime] is deliberately left alone: the keyboard is
  /// handled by this page's bottom padding, and the document still needs to see
  /// the IME inset to keep a focused field above the keyboard.
  static const List<AndroidWebViewInsets> insetsHiddenFromPage =
      <AndroidWebViewInsets>[
        AndroidWebViewInsets.statusBars,
        AndroidWebViewInsets.navigationBars,
        AndroidWebViewInsets.displayCutout,
      ];

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> {
  late final WebViewController _controller;

  /// Page load progress in the range 0-100; `0` means "nothing loading".
  int _progress = 0;

  /// Whether a page failed to load and the offline view is covering the site.
  bool _isUnavailable = false;

  /// Set once the WebView is known to have no history left, which lets the
  /// framework close the app on the next back press.
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.surface)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: _handleProgress,
          onPageStarted: _handlePageStarted,
          onPageFinished: _handlePageFinished,
          onNavigationRequest: _handleNavigationRequest,
          onWebResourceError: _handleResourceError,
        ),
      );
    unawaited(_start());
  }

  /// Applies the Android only extras and then loads the site.
  Future<void> _start() async {
    await _applyPlatformFeatures();
    await _controller.loadRequest(Uri.parse(AppConfig.homeUrl));
  }

  Future<void> _applyPlatformFeatures() async {
    final platform = _controller.platform;
    if (platform is! AndroidWebViewController) return;

    // This runs first on purpose. It installs a listener on the native WebView
    // that filters window insets, and Android only delivers insets to a view
    // once it is attached to a window. The WebView is attached when the
    // platform view is created, which happens after the first frame, so the
    // earliest message sent from here is also the one that arrives before the
    // first inset dispatch.
    await platform.setInsetsForWebContentToIgnore(
      WebViewPage.insetsHiddenFromPage,
    );

    // File inputs are not wired up by the plugin by default.
    await platform.setOnShowFileSelector(
      (params) => FilePicker.pick(
        acceptTypes: params.acceptTypes,
        allowMultiple: params.mode == FileSelectorMode.openMultiple,
      ),
    );

    // The site embeds payment and map providers in iframes, which need their
    // own cookies to work inside the app's WebView.
    await AndroidWebViewCookieManager(
      const PlatformWebViewCookieManagerCreationParams(),
    ).setAcceptThirdPartyCookies(platform, true);
  }

  void _handleProgress(int progress) {
    if (!mounted) return;
    setState(() => _progress = progress);
  }

  void _handlePageStarted(String url) {
    if (!mounted) return;
    setState(() {
      _progress = 0;
      _isUnavailable = false;
    });
  }

  void _handlePageFinished(String url) {
    if (!mounted) return;
    setState(() => _progress = 0);
  }

  void _handleResourceError(WebResourceError error) {
    if (!mounted || error.isForMainFrame != true) return;
    if (!_isConnectivityFailure(error.errorType)) return;
    setState(() {
      _progress = 0;
      _isUnavailable = true;
    });
  }

  /// Only genuine connectivity problems are worth interrupting the page for.
  /// Everything else (a blocked asset, an unsupported scheme, a load cancelled
  /// by the browser process) is either harmless or not actionable.
  ///
  /// HTTP level failures are deliberately not handled here: the plugin reports
  /// them for sub-resources too, so a broken image cannot be told apart from a
  /// broken page. The server renders its own error page instead, exactly as it
  /// would in a browser.
  static bool _isConnectivityFailure(WebResourceErrorType? type) =>
      switch (type) {
        WebResourceErrorType.hostLookup ||
        WebResourceErrorType.connect ||
        WebResourceErrorType.io ||
        WebResourceErrorType.timeout ||
        WebResourceErrorType.redirectLoop ||
        WebResourceErrorType.failedSslHandshake => true,
        _ => false,
      };

  Future<NavigationDecision> _handleNavigationRequest(
    NavigationRequest request,
  ) async {
    // Sub-frames, such as the embedded Google map, always stay in the WebView.
    if (!request.isMainFrame) return NavigationDecision.navigate;

    final url = Uri.tryParse(request.url);
    if (url == null || !LinkPolicy.isExternal(url)) {
      return NavigationDecision.navigate;
    }

    if (!await LinkPolicy.openExternally(url) && mounted) {
      _reportUnhandledLink();
    }
    return NavigationDecision.prevent;
  }

  void _reportUnhandledLink() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No app on this device can open that link.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  void _retry() {
    unawaited(_controller.reload());
  }

  /// Walks back through the WebView history, or closes the app once there is
  /// nothing left to go back to.
  Future<void> _handleBackPressed() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
      return;
    }

    if (!mounted) return;
    setState(() => _allowPop = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    // Keep the site clear of the status bar, display cutouts, the gesture
    // navigation bar and the on-screen keyboard. This reproduces the geometry
    // the page gets in a mobile browser, whose viewport is inset from the
    // system bars; [insetsHiddenFromPage] then tells the page that those insets
    // are already accounted for, so it does not pad for them a second time.
    final pageInsets = EdgeInsets.only(
      top: media.viewPadding.top,
      bottom: math.max(media.viewPadding.bottom, media.viewInsets.bottom),
    );

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBackPressed());
      },
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        body: Stack(
          children: [
            Padding(
              padding: pageInsets,
              child: WebViewWidget(controller: _controller),
            ),
            Positioned(
              top: media.viewPadding.top,
              left: 0,
              right: 0,
              child: LoadingBar(progress: _progress, visible: _progress > 0),
            ),
            if (_isUnavailable)
              Positioned.fill(child: UnavailableView(onRetry: _retry)),
          ],
        ),
      ),
    );
  }
}
