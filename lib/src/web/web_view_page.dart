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
  /// The on-screen keyboard is withheld for the same reason. An edge to edge
  /// window hands the WebView the IME inset, and the WebView then shrinks its
  /// *own* layout viewport by the height of the keyboard — a second time, on top
  /// of the padding applied by [pageInsets]. That on its own would only clip the
  /// page a little; [scaffoldAvoidsBottomInset] is what turned it into the white
  /// screen, and is the bigger half of the fix.
  ///
  /// With the IME inset withheld, the box this page gives the WebView is the
  /// only thing shaping the document: fixed elements resolve against it, and
  /// the WebView's own "scroll the focused field into view" pass measures
  /// against the same visible view. That is the geometry a mobile browser gives
  /// the same page.
  static const List<AndroidWebViewInsets> insetsHiddenFromPage =
      <AndroidWebViewInsets>[
        AndroidWebViewInsets.statusBars,
        AndroidWebViewInsets.navigationBars,
        AndroidWebViewInsets.displayCutout,
        AndroidWebViewInsets.ime,
      ];

  /// Whether the [Scaffold] may shrink its body for the on-screen keyboard.
  ///
  /// This must stay `false`, and it is the single most important setting on this
  /// page. `Scaffold.resizeToAvoidBottomInset` defaults to `true`, which lays
  /// the body out against `minInsets.bottom` — set to `viewInsets.bottom`, the
  /// height of the keyboard. The body therefore arrived here already shortened
  /// by the keyboard, and [pageInsets] then grew by the same amount again.
  ///
  /// What makes this so easy to miss is that `Scaffold` also rewrites the
  /// `MediaQuery` it hands to its body, zeroing `viewInsets.bottom` there
  /// (`removeViewInsets(removeBottom: true)`). Reading `MediaQuery` from inside
  /// the body suggests the keyboard has already been accounted for. It has not:
  /// `build` reads `MediaQuery` from its own `BuildContext`, which is an
  /// *ancestor* of the `Scaffold`, where `viewInsets.bottom` is untouched.
  ///
  /// Counting the keyboard twice left the WebView with
  /// `screen - statusBar - 2 * keyboardHeight` — 76 px on a 400 x 800 phone with
  /// a 350 px keyboard, which `page geometry` in the tests pins exactly. The
  /// page was squeezed into a sliver under the status bar, the 350 px between
  /// that sliver and the keyboard was bare scaffold background, and
  /// `position: fixed` rules such as `.bottom-nav` resolved against the sliver
  /// and were thrown up into the top of the screen.
  ///
  /// A `Scaffold` here holds no app bar, drawer or bottom sheet, so there is
  /// nothing of its own that needs to dodge the keyboard.
  static const bool scaffoldAvoidsBottomInset = false;

  /// The padding that keeps the page clear of the system UI and the keyboard.
  ///
  /// This is the app's only reaction to the keyboard, and it reacts to it once.
  /// [scaffoldAvoidsBottomInset] is what makes that true, and `ime` being in
  /// [insetsHiddenFromPage] is what stops the page reacting to it again.
  ///
  /// `bottom` is the height the keyboard takes up, which lifts and shortens the
  /// WebView to exactly the area above it. `max` covers both ways Android
  /// reports that: an inset driven keyboard arrives in `viewInsets`, while an
  /// `adjustResize` window reports the resized space in `viewPadding` and
  /// leaves `viewInsets` at zero.
  static EdgeInsets pageInsets(MediaQueryData media) => EdgeInsets.only(
    top: media.viewPadding.top,
    bottom: math.max(media.viewPadding.bottom, media.viewInsets.bottom),
  );

  /// Whether the page must be laid out from its own `viewport` meta tag.
  ///
  /// `webview_flutter_android` turns this off (`WebSettings.setUseWideViewPort(false)`)
  /// for the hybrid composition WebView, while its own legacy implementation and
  /// Chrome on Android both leave it on. With it off the WebView ignores the
  /// `initial-scale` of the viewport meta tag and lays the document out at the
  /// raw device width instead, so a page can end up at a different zoom level
  /// than it is in a browser. lyaideu.com declares
  /// `width=device-width, initial-scale=1.0`, and honouring that exactly is what
  /// a mobile browser does.
  static const bool viewportFollowsTheWebsite = true;

  /// Whether pinch and double tap zoom are available.
  ///
  /// Page zoom is off by default in an Android WebView: `webview_flutter_android`
  /// enables the built in zoom controls but never calls
  /// `WebSettings.setSupportZoom(true)`, which is what actually turns page zoom
  /// on. Chrome on Android has it on and lyaideu.com does not ask for
  /// `user-scalable=no`, so the app used to be the only place on the site where
  /// a user could not zoom in on a small label.
  static const bool enablePageZoom = true;

  /// The text zoom, in percent, that keeps page text at its website size.
  ///
  /// An Android WebView sizes text from the device's "Font size" display
  /// setting, which Chrome on Android deliberately ignores: Chrome scales text
  /// from its own "Font size" setting instead. At the Android default the two
  /// agree, but as soon as a user enlarges the system font the whole site
  /// renders up to 2.3 times larger inside the app than on the website,
  /// including the fallback sizing of form controls such as the search box.
  ///
  /// `WebSettings.setTextZoom` is an absolute percentage that replaces that
  /// system derived value, so pinning it to 100% puts the page back on the size
  /// a mobile browser gives it and keeps it there for every system font setting.
  /// Users who want larger text in the app get it from the same place they get
  /// it on the website.
  static const int browserTextZoom = 100;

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

    // Match the viewport, zoom and text sizing of Chrome on Android. See
    // [WebViewPage.viewportFollowsTheWebsite], [WebViewPage.enablePageZoom] and
    // [WebViewPage.browserTextZoom] for what each of these changes.
    await platform.setUseWideViewPort(WebViewPage.viewportFollowsTheWebsite);
    await platform.enableZoom(WebViewPage.enablePageZoom);
    await platform.setTextZoom(WebViewPage.browserTextZoom);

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
    // navigation bar and the on-screen keyboard. See [pageInsets] for why this
    // is the only place the keyboard is handled, and [insetsHiddenFromPage] for
    // why the page must not handle it as well.
    final pageInsets = WebViewPage.pageInsets(media);

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBackPressed());
      },
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        resizeToAvoidBottomInset: WebViewPage.scaffoldAvoidsBottomInset,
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
