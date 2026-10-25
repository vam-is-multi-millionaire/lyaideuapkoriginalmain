import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../app_config.dart';
import '../app_theme.dart';
import '../notifications/notification_center.dart';
import 'file_picker.dart';
import 'google_sign_in.dart';
import 'link_policy.dart';
import 'loading/widgets/loading_overlay.dart';
import 'loading/widgets/page_skeleton.dart';
import 'location_permission.dart';
import 'widgets/close_confirm_dialog.dart';
import 'widgets/unavailable_view.dart';

/// What the back button should do.
///
/// Lives at the top level rather than inside [WebViewPage] because Dart does not
/// allow a nested enum, and [WebViewPage.backAction] is the only thing that
/// produces one.
enum BackAction {
  /// Walk back through the WebView's history.
  history,

  /// Nothing left to go back to, and the user is on the site root: ask first.
  confirmClose,

  /// Nothing left to go back to, away from the root: close the app.
  close,
}

/// Full screen [WebView] of the LyaiDeu website.
///
/// The app deliberately draws no chrome of its own: the website is already
/// responsive and owns the entire screen.
///
/// That includes notifications. Order updates reach the user through the system
/// notification that [NotificationCenter] posts, and the in-app list is reached
/// through the bell that lyaideu.com draws inside the page itself — the same
/// bell, over the same rows, as in a browser. Nothing is overlaid on the
/// WebView, so the page's geometry is untouched and nothing here has to be kept
/// out of the site's way.
///
/// [notificationCenter] is still passed in, for the two things the WebView
/// alone can do: starting the poll once the cookie jar has a session, and
/// loading the page a tapped notification points at.
class WebViewPage extends StatefulWidget {
  const WebViewPage({super.key, required this.notificationCenter});

  /// The live order feed, owned by the app so that it outlives this route.
  final NotificationCenter notificationCenter;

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
  /// The on-screen keyboard is withheld so that it cannot move the page either.
  /// An edge to edge window hands the WebView the IME inset, and the WebView
  /// would shrink its *own* layout viewport by the height of the keyboard —
  /// which would drag every `position: fixed` element, `.bottom-nav` among them,
  /// up above the keyboard. Withheld, the keyboard is invisible to the document
  /// and simply covers it, which is what [pageInsets] assumes.
  static const List<AndroidWebViewInsets> insetsHiddenFromPage =
      <AndroidWebViewInsets>[
        AndroidWebViewInsets.statusBars,
        AndroidWebViewInsets.navigationBars,
        AndroidWebViewInsets.displayCutout,
        AndroidWebViewInsets.ime,
      ];

  /// Whether the WebView draws its own scroll bars.
  ///
  /// An Android WebView draws a scrollbar down the edge the content scrolls on,
  /// which fades in on every scroll and sits right beside the page's own chrome.
  /// It is platform furniture that the website never asked for, and this app's
  /// whole premise is that the page owns the entire screen — the same reasoning
  /// that keeps the app from drawing a nav bar or tabs of its own.
  ///
  /// This is a WebView setting rather than a page change: no CSS is injected and
  /// lyaideu.com still scrolls exactly as it does in a browser. Everything that
  /// makes scrolling work is untouched — fling, momentum, pull-to-refresh style
  /// overscroll, and the scroll-into-view pass that reveals a focused field.
  /// TalkBack still reports the page as scrollable, because this only stops the
  /// bar being drawn.
  static const bool showScrollBars = false;

  /// Whether the [Scaffold] may shrink its body for the on-screen keyboard.
  ///
  /// This must stay `false`. `Scaffold.resizeToAvoidBottomInset` defaults to
  /// `true`, which lays the body out against `minInsets.bottom` — set to
  /// `viewInsets.bottom`, the height of the keyboard. The body would therefore
  /// arrive here already shortened, lifting the page up as the keyboard opened.
  ///
  /// What makes this so easy to miss is that `Scaffold` also rewrites the
  /// `MediaQuery` it hands to its body, zeroing `viewInsets.bottom` there
  /// (`removeViewInsets(removeBottom: true)`). Reading `MediaQuery` from inside
  /// the body suggests the keyboard has already been accounted for. It has not:
  /// `build` reads `MediaQuery` from its own `BuildContext`, which is an
  /// *ancestor* of the `Scaffold`, where `viewInsets.bottom` is untouched.
  ///
  /// With this on, the WebView was squeezed into
  /// `screen - statusBar - 2 * keyboardHeight` — 76 px on a 400 x 800 phone with
  /// a 350 px keyboard, which `page geometry` in the tests pins exactly. The
  /// page sat in a sliver under the status bar, the 350 px between that sliver
  /// and the keyboard was bare scaffold background, and `.bottom-nav` resolved
  /// against the sliver and was thrown up into the top of the screen.
  ///
  /// A `Scaffold` here holds no app bar, drawer or bottom sheet, so there is
  /// nothing of its own that needs to dodge the keyboard.
  static const bool scaffoldAvoidsBottomInset = false;

  /// The padding that keeps the page clear of the system bars.
  ///
  /// The keyboard is deliberately absent. It floats over the app instead of
  /// pushing it, so this padding is the same whether or not a keyboard is open,
  /// and so is the WebView's box. `bottom` is therefore the navigation bar alone
  /// — a stable physical inset that Android reports as `viewPadding` — and never
  /// `viewInsets`, which is the keyboard.
  ///
  /// Every layer that could react to the keyboard is switched off so that this
  /// stays true:
  ///
  /// * [scaffoldAvoidsBottomInset] stops the `Scaffold` shortening its body.
  /// * `ime` in [insetsHiddenFromPage] stops the WebView shrinking the document
  ///   inside the box it is given.
  /// * `android:windowSoftInputMode="adjustNothing"` stops the window itself
  ///   being resized, which is the only thing that could move `viewPadding`.
  ///
  /// With all three in place a keyboard opening changes nothing about the
  /// layout, so `position: fixed` rules such as `.bottom-nav` hold their
  /// position and the keyboard simply covers them.
  static EdgeInsets pageInsets(MediaQueryData media) => EdgeInsets.only(
    top: media.viewPadding.top,
    bottom: media.viewPadding.bottom,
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

  /// Whether the page may be pinch or double tap zoomed.
  ///
  /// Off, deliberately, so the app feels like an app: a two finger pinch that
  /// silently magnifies the whole layout is browser behaviour that has no
  /// place in a wrapper whose entire premise is that the page owns the screen.
  ///
  /// This constant is necessary but **not sufficient**, which is the part worth
  /// knowing. It maps to `WebSettings.setSupportZoom(false)`, which is
  /// documented as disabling "on-screen zoom controls and gestures" and does
  /// switch off page zoom — but on the device a two finger pinch still reached
  /// `visualViewport.scale` of **5**, because Chromium gates pinch on the
  /// visual viewport separately and `webview_flutter_android` exposes nothing
  /// that reaches it. See [_lockZoom] for what actually stops it.
  ///
  /// What it costs, stated plainly: pinch zoom is how a low vision user reads
  /// small text, so this trades that away. Combined with [browserTextZoom] it
  /// pins the page to exactly the size the website publishes, which is the same
  /// fixed size in every app and every browser. It is one `false` here if that
  /// trade ever needs to be reversed.
  static const bool enablePageZoom = false;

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

  /// Whether the WebView is a real Android view or a texture Flutter samples.
  ///
  /// This is the one setting that decides how fast lyaideu.com scrolls inside
  /// the app, and it is worth spelling out, because `webview_flutter_android`
  /// does *not* pick this for you. [WebViewWidget] asks the plugin for a
  /// platform view and the plugin defaults to `PlatformViewsService
  /// .initSurfaceAndroidView`, which draws the WebView into an offscreen
  /// surface — a virtual display — and has Flutter copy that texture into its
  /// own frame, once per frame. The page therefore never draws to the window
  /// itself: every scroll step is a full screen raster by the WebView, a read
  /// back, and a redraw by Flutter on top of it. The presented frames also land
  /// on a 16.6 ms grid, so the pipeline ends up paced at half the refresh rate
  /// the display is capable of.
  ///
  /// Hybrid composition instead puts the WebView itself into the Android view
  /// hierarchy, which is exactly how Chrome draws this same page. The WebView
  /// writes straight to the window at the display's own refresh rate.
  ///
  /// Measured on a 120 Hz Android 15 phone (RMX3686) by flinging the home page
  /// and reading back the presented frame timestamps from SurfaceFlinger, in a
  /// release build:
  ///
  /// ```
  ///                             median    mean     p90
  ///   Chrome on the same site    8.29 ms  8.77 ms  8.31 ms   (120.7 fps)
  ///   this app, hybrid          8.29 ms  8.50 ms  8.30 ms   (120.6 fps)
  ///   this app, texture layer  16.58 ms 19.47 ms 33.15 ms   ( 60.3 fps)
  /// ```
  ///
  /// The texture layer version missed a 120 Hz slot on 83% of frames and had a
  /// long tail of 33 ms gaps, which is the "heavy, about half speed" scrolling.
  /// Hybrid composition matches Chrome frame for frame.
  ///
  /// Hybrid composition is documented as unable to draw Flutter content *over*
  /// a platform view, so the two pieces of app-drawn UI this app owns were
  /// checked on the device rather than assumed. A 50% opaque Flutter panel
  /// over the running site still blends with the product grid underneath it, so
  /// [UnavailableView] and the unhandled link SnackBar keep working exactly as
  /// they did. Re-check this if Flutter or `webview_flutter_android` is
  /// upgraded, because it is the only reason to prefer the texture layer.
  static const bool hybridComposition = true;

  /// Whether a back press on the site root has to be confirmed first.
  ///
  /// A browser tab at its start page goes nowhere when you press back, so a back
  /// press on the home page is the one press in the whole app that would take
  /// the user somewhere they did not ask for — out of the app. Android closes an
  /// activity the instant its history is empty, so without this the home page
  /// and "the app is gone" are the same gesture.
  ///
  /// Turning it off restores the bare behaviour: one press, no question. The
  /// other two cases are unaffected either way, because they are about the
  /// *history*, not the URL — a back press that still has somewhere to go takes
  /// it, and a back press that is about to close the app from a deeper page is
  /// what Android users already expect to close it.
  static const bool confirmCloseOnHomePage = true;

  /// Resolves what a back press does.
  ///
  /// History is checked first and always wins. The site is a set of ordinary
  /// pages, so the user pressing back on a product or the cart expects to go to
  /// the page before it, and it must not be interrupted by a question about
  /// closing an app they are still browsing.
  ///
  /// Only once there is nothing left to go back to does the URL matter, and then
  /// only to decide between asking and closing. A user who has been bounced from
  /// /login to a callback and back — the Google sign-in — or who landed on a deep
  /// link with no history behind it, closes straight away rather than being asked
  /// about a decision they were not in the middle of making.
  static BackAction backAction({
    required bool canGoBack,
    required bool onHomePage,
    required bool confirmClose,
  }) {
    if (canGoBack) return BackAction.history;
    return onHomePage && confirmClose
        ? BackAction.confirmClose
        : BackAction.close;
  }

  /// Whether [url] is the site root, the page [confirmCloseOnHomePage] guards.
  ///
  /// Compared on path rather than on the whole URL: the home page is reached as
  /// `/`, as `/index` and as `/?q=search`, and a search result *is* still the
  /// home page the user opened the app on. Any other LyaiDeu path — the cart, a
  /// product, /profile — is a page they navigated into and back out of
  /// normally.
  static bool isHomePage(Uri url) {
    if (url.host.toLowerCase() !=
        Uri.parse(AppConfig.homeUrl).host.toLowerCase()) {
      return false;
    }

    final path = url.path.toLowerCase();
    return path.isEmpty ||
        path == '/' ||
        path == '/index' ||
        path == '/index.php';
  }

  @override
  State<WebViewPage> createState() => _WebViewPageState();
}

class _WebViewPageState extends State<WebViewPage> {
  late final WebViewController _controller;

  /// The WebView, built once in [initState] so that a rebuild of [WebViewPage]
  /// can never tear the platform view down and put it back.
  late final Widget _page;

  /// Whether a page failed to load and the offline view is covering the site.
  bool _isUnavailable = false;

  /// Whether the first page has finished loading.
  ///
  /// Flips once, on the first `onPageFinished`, and starts the skeleton's
  /// fade-out. Later navigations never touch it: the skeleton is strictly a
  /// first-paint stand-in, and flashing it on every tap would be the app
  /// getting in the website's way.
  bool _contentVisible = false;

  /// Whether the skeleton has finished fading and left the tree.
  ///
  /// Set from [LoadingOverlay.onFinished], so no transparent layer is left
  /// compositing over the WebView for the rest of the session.
  bool _loadingGone = false;

  /// The last Google callback replayed into the WebView.
  ///
  /// A Google authorization code is single use, so replaying one that has
  /// already been redeemed makes the server see a spent `state` and bounce to
  /// the website's hand-off page — which, now that the hand-off is automatic,
  /// would launch the app again with the same callback. Remembering the last
  /// one breaks that loop at the one place that decides to load it.
  ///
  /// Two genuine sign-ins can never collide here: every flow starts with a new
  /// random `state`, so an identical URL only ever means a duplicate delivery.
  String? _lastGoogleCallback;

  /// The URL the WebView is currently on, kept so a back press can tell the site
  /// root from any other page without asking the platform over a channel.
  ///
  /// `onPageStarted` is the point at which a navigation has been committed, so
  /// this is the page on screen rather than one merely requested. `currentUrl()`
  /// would be authoritative too, but a back press is answered synchronously
  /// from this, which keeps the dialog from appearing a frame late.
  Uri? _currentUrl;

  /// Takes the text selection handles and the long press "Copy / Share" menu
  /// away from the page body.
  ///
  /// There is no `WebSettings` flag for this and `webview_flutter_android`
  /// exposes none either, so unlike zoom and the scrollbars it cannot be a
  /// setting on the WebView. It is a script instead, and it is deliberately as
  /// small as the job allows:
  ///
  /// * `user-select: none` on the document element. `user-select` is set
  ///   through `style.setProperty`, i.e. the CSSOM, which a
  ///   `Content-Security-Policy: style-src` cannot block the way it blocks a
  ///   `<style>` element. No stylesheet is added to the page and no markup is
  ///   touched.
  /// * `contextmenu` is only prevented outside a form field, and only its
  ///   default is cancelled — propagation still reaches the site's own
  ///   handlers, so a long press gesture the site itself uses keeps working.
  /// * A field that gains focus gets `user-select: text` back. Search, login,
  ///   cart and checkout all depend on typing, moving the caret and copying an
  ///   address, and selection has to work there or the app is simply broken.
  ///   Focus always precedes any such gesture, so keying off `focusin` covers
  ///   every case without polling the DOM for fields it has not seen yet.
  ///
  /// The guard flag makes re-running it a no-op, so the call is safe on every
  /// page load and on any route the site pushes into itself.
  static const String _lockTextSelection = r'''
(function () {
  if (window.__lyaideuSelectionLocked) return;
  window.__lyaideuSelectionLocked = true;

  var select = function (node, value) {
    node.style.setProperty('user-select', value);
    node.style.setProperty('-webkit-user-select', value);
  };

  select(document.documentElement, 'none');

  var isEditable = function (node) {
    for (var el = node; el && el.nodeType === 1; el = el.parentElement) {
      var name = el.tagName;
      if (name === 'INPUT' || name === 'TEXTAREA' || el.isContentEditable) {
        return true;
      }
    }
    return false;
  };

  document.addEventListener('focusin', function (e) {
    if (isEditable(e.target)) select(e.target, 'text');
  }, true);

  document.addEventListener('focusout', function (e) {
    if (isEditable(e.target)) select(e.target, 'none');
  }, true);

  document.addEventListener('contextmenu', function (e) {
    if (!isEditable(e.target)) e.preventDefault();
  }, true);
})();
''';

  /// Stops pinch and double tap zoom, which survive [enablePageZoom] being off.
  ///
  /// `WebSettings.setSupportZoom(false)` is documented as disabling "on-screen
  /// zoom controls and gestures", and it does switch off page zoom — but it does
  /// *not* switch off pinch. Measured on the device, with a two finger pinch
  /// dispatched through the DevTools protocol, a build with only
  /// `setSupportZoom(false)` still reached `visualViewport.scale` of **5**, with
  /// `innerWidth` unchanged at 360. The layout viewport never moved; the gesture
  /// was scaling the visual viewport, which Chromium gates separately from page
  /// zoom, and no setting `webview_flutter_android` exposes reaches it.
  ///
  /// `touch-action` is the switch that does work, because it is consulted by the
  /// compositor's gesture arbitration, below the renderer and below every
  /// WebView setting:
  ///
  /// * `pan-x pan-y` keeps panning — so scrolling, fling and pull to refresh are
  ///   untouched — while dropping `pinch-zoom`, which is what a pinch needs in
  ///   order to be treated as a zoom. It also drops double tap zoom.
  /// * It is set on the document element because the spec's algorithm intersects
  ///   the `touch-action` of every ancestor of the touched element up to the
  ///   scrolling box, so constraining `<html>` constrains the whole document
  ///   without touching the site's own rules.
  /// * `touch-action: none` would have been the wrong value: it also forbids
  ///   panning, which would have stopped the page scrolling at all.
  /// * `touch-action: manipulation` would also have been wrong: it *includes*
  ///   `pinch-zoom` and only removes double tap zoom.
  ///
  /// The `gesturestart` listener is belt and braces: Chromium does not fire it
  /// for touch, but it does for the trackpad and stylus style pinch, and
  /// cancelling it costs nothing.
  static const String _lockZoom = r'''
(function () {
  if (window.__lyaideuZoomLocked) return;
  window.__lyaideuZoomLocked = true;

  document.documentElement.style.setProperty('touch-action', 'pan-x pan-y');

  var swallow = function (e) { e.preventDefault(); };
  document.addEventListener('gesturestart', swallow);
  document.addEventListener('gesturechange', swallow);
  document.addEventListener('gestureend', swallow);
})();
''';

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppTheme.surface)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: _handlePageStarted,
          onPageFinished: _handlePageFinished,
          onNavigationRequest: _handleNavigationRequest,
          onWebResourceError: _handleResourceError,
        ),
      );
    _page = _buildPage();
    unawaited(_start());
  }

  /// Builds the WebView in the composition described by
  /// [WebViewPage.hybridComposition].
  ///
  /// [WebViewWidget] alone always gets the plugin's default, the texture layer
  /// composition, so the Android creation params are what actually choose how
  /// the page is drawn. On any platform that is not the Android WebView the
  /// ordinary widget is used unchanged.
  Widget _buildPage() {
    final platform = _controller.platform;
    if (platform is! AndroidWebViewController) {
      return WebViewWidget(controller: _controller);
    }

    return WebViewWidget.fromPlatformCreationParams(
      params: AndroidWebViewWidgetCreationParams(
        controller: platform,
        displayWithHybridComposition: WebViewPage.hybridComposition,
      ),
    );
  }

  /// Applies the Android only extras, listens for the Google callback and then
  /// loads the site.
  ///
  /// A Google callback that arrived before Dart was listening — the App Link can
  /// cold-start the app — is loaded *instead of* the home page rather than after
  /// it, so the user never sees the wrong page and then a replacement.
  Future<void> _start() async {
    await _applyPlatformFeatures();
    // Let the feed drive this WebView before the first page loads, so a tap on
    // a system notification that cold started the app has somewhere to go.
    // `open` holds the request until this call attaches, so ordering this
    // first is what makes that path work rather than dropping the navigation.
    widget.notificationCenter.attachOpenHandler((url) {
      if (!mounted) return;
      unawaited(_controller.loadRequest(url));
    });
    final callback = await GoogleSignIn.attach(_completeGoogleSignIn);
    // Remembered for the same reason as in [_completeGoogleSignIn]: a second
    // delivery of this exact callback must not redeem the code twice.
    _lastGoogleCallback = callback;
    await _controller.loadRequest(Uri.parse(callback ?? AppConfig.homeUrl));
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

    // Keep the platform's own scrollbars out of the page's screen. Applied to
    // both axes so there is a single rule rather than one per direction; the
    // site is responsive to `width=device-width`, so it has no horizontal
    // scrolling to indicate in the first place.
    if (platform.supportsSetScrollBarsEnabled()) {
      await platform.setVerticalScrollBarEnabled(WebViewPage.showScrollBars);
      await platform.setHorizontalScrollBarEnabled(WebViewPage.showScrollBars);
    }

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

    // Geolocation is the other thing the plugin leaves unanswered by default,
    // and it answers "no" rather than asking. lyaideu.com asks for a position on
    // the checkout map, the profile address form and phone sign-up, so without
    // this the website's own "Use my current location" button silently fails.
    //
    // `setGeolocationEnabled` is deliberately not called: it already defaults
    // to true, and setting it would only invite the question of what false would
    // mean here — the answer is that the prompt above already refuses, which is
    // the decision that actually matters.
    await platform.setGeolocationPermissionsPromptCallbacks(
      onShowPrompt: LocationPermissions.respondTo,
    );
  }

  void _handlePageStarted(String url) {
    if (!mounted) return;
    setState(() {
      _isUnavailable = false;
      _currentUrl = Uri.tryParse(url);
    });
  }

  /// Takes the browser's text selection and zoom gestures off the page once it
  /// has loaded.
  ///
  /// `onPageFinished` is the earliest point at which there is a document to
  /// touch, and both scripts are idempotent, so re-running them for every
  /// navigation — including the ones the site makes to itself — costs nothing.
  ///
  /// The first finish also dissolves the loading skeleton: only the first one
  /// touches [_contentVisible], so a sub-frame finishing early merely starts
  /// the fade a moment sooner, and no later navigation can bring the skeleton
  /// back.
  Future<void> _handlePageFinished(String url) async {
    if (mounted && !_contentVisible) {
      setState(() => _contentVisible = true);
    }

    // Polling starts here rather than in `initState` because the feed is read
    // with the WebView's cookie jar, and that jar holds no session until the
    // site has been visited at least once. Starting earlier would mean every
    // poll from launch until sign in came back empty.
    unawaited(widget.notificationCenter.start());

    try {
      await Future.wait(<Future<void>>[
        _controller.runJavaScript(_lockTextSelection),
        _controller.runJavaScript(_lockZoom),
      ]);
    } on Object {
      // The document can be gone again by the time this arrives, for example
      // when a navigation is superseded immediately. Both are cosmetic
      // refinements, so there is nothing worth reporting and nothing to undo.
    }
  }

  void _handleResourceError(WebResourceError error) {
    if (!mounted || error.isForMainFrame != true) return;
    if (!_isConnectivityFailure(error.errorType)) return;
    setState(() => _isUnavailable = true);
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
    if (url == null) return NavigationDecision.navigate;

    // The site's Google entry point must run in the WebView: its response is
    // what creates the PHPSESSID that owns the OAuth state. Ask for the
    // app-marked variant, which makes the state recognisable to the callback
    // even though Google's redirect is handled by Chrome's cookie jar. The
    // marker is added here rather than by the website so an ordinary browser
    // sign-in keeps the web flow untouched.
    if (GoogleSignIn.isAndroid &&
        GoogleSignIn.isGoogleLogin(url) &&
        !url.queryParameters.containsKey('app')) {
      await _controller.loadRequest(GoogleSignIn.appLoginUrl(url));
      return NavigationDecision.prevent;
    }

    // Google's account chooser is the one page the WebView cannot render
    // usefully: it lists the accounts from Chrome's cookies, which the WebView
    // does not have, so it shows an empty list and pushes the user into typing a
    // new address. Chrome is where the phone's accounts are, so the sign-in
    // runs there. See [GoogleSignIn] for the whole round trip.
    if (GoogleSignIn.isSignIn(url)) {
      if (await GoogleSignIn.handOffToChrome(url) || !mounted) {
        return NavigationDecision.prevent;
      }
      // No browser on the device to hand off to. Letting the WebView try is
      // still better than stranding the user on a dead button, and it lands
      // them on the plain email form they can still sign in with.
      return NavigationDecision.navigate;
    }

    if (!LinkPolicy.isExternal(url)) return NavigationDecision.navigate;

    if (!await LinkPolicy.openExternally(url) && mounted) {
      _reportUnhandledLink();
    }
    return NavigationDecision.prevent;
  }

  /// Finishes a Google sign-in that Chrome sent back through the App Link or
  /// the `app_handoff.php` deep link.
  ///
  /// The URL is Google's redirect to LyaiDeu's own callback path, carrying the
  /// authorization code and the `state` that the WebView's own cookie jar holds
  /// the other half of. Loading it here — rather than letting Chrome load it —
  /// is what puts the session in the WebView, which is the only place the rest
  /// of the app can see it.
  ///
  /// [GoogleSignIn.attach] has already unwrapped and validated the carrier, but
  /// the URL is checked again here: it still arrived from an `Intent` any
  /// installed app can send, and this is the only place that decides to load it.
  ///
  /// A callback that was already replayed is dropped rather than loaded again:
  /// its authorization code has been redeemed, so the server would reject the
  /// spent `state` and send the page back to the hand-off — which would launch
  /// the app once more. See [_lastGoogleCallback].
  Future<void> _completeGoogleSignIn(String url) async {
    if (!mounted || !GoogleSignIn.isCallback(url)) return;
    if (url == _lastGoogleCallback) return;
    _lastGoogleCallback = url;
    await _controller.loadRequest(Uri.parse(url));
  }

  void _reportUnhandledLink() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No app on this device can open that link.'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  /// Takes the skeleton out of the tree once it has faded.
  void _removeLoading() {
    if (!mounted || _loadingGone) return;
    setState(() => _loadingGone = true);
  }

  void _retry() {
    unawaited(_controller.reload());
  }

  /// Answers the system back button.
  ///
  /// Three cases, resolved by [WebViewPage.backAction]: walk back through the
  /// WebView's history, ask before closing, or close.
  ///
  /// Closing is [SystemNavigator.pop], which finishes the Android activity and
  /// lets the app leave the screen. It used to be `Navigator.pop`, and that is
  /// where the black screen came from: [WebViewPage] is the only route in the
  /// app, so popping it left the [Navigator] with nothing to draw and the window
  /// stayed up showing — nothing. The activity was never finished, the app
  /// simply had no page left in it.
  ///
  /// `canPop` is false for the whole app so the framework never pops this route
  /// on its own. The back button is answered here and nowhere else, which is
  /// what keeps that from being reachable again.
  Future<void> _handleBackPressed() async {
    final action = WebViewPage.backAction(
      canGoBack: await _controller.canGoBack(),
      onHomePage: WebViewPage.isHomePage(
        _currentUrl ?? Uri.parse(AppConfig.homeUrl),
      ),
      confirmClose: WebViewPage.confirmCloseOnHomePage,
    );

    switch (action) {
      case BackAction.history:
        await _controller.goBack();
      case BackAction.confirmClose:
        if (!mounted) return;
        if (await CloseConfirmDialog.ask(context)) _close();
      case BackAction.close:
        _close();
    }
  }

  /// Leaves the screen for good.
  void _close() {
    if (!mounted) return;
    SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the site clear of the status bar, display cutouts and the gesture
    // navigation bar, and clear of nothing else. The keyboard deliberately does
    // not appear here: see [pageInsets].
    final pageInsets = WebViewPage.pageInsets(MediaQuery.of(context));

    return PopScope(
      // Never let the framework pop this route. See [_handleBackPressed].
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_handleBackPressed());
      },
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        resizeToAvoidBottomInset: WebViewPage.scaffoldAvoidsBottomInset,
        // The Stack is only here so the offline view can cover the page; the page
        // itself is the sole child that is not positioned.
        //
        // The loading skeleton joins it, over the page and under the offline
        // view: first paint belongs to the skeleton, genuine failures belong
        // to the offline view, and only one of them is ever in the tree. The
        // skeleton leaves the tree entirely once it has faded (see
        // [_removeLoading]), so it never costs a compositing layer afterwards.
        //
        // clipBehavior is Clip.none on purpose. Stack defaults to Clip.hardEdge,
        // and RenderStack turns that into a real clip (a saveLayer) only once a
        // positioned child overflows. A saveLayer cannot hold an overlay plane,
        // so it would drop the WebView onto Flutter's slow texture-composition
        // path and cost frames on every scroll. The offline view is a
        // Positioned.fill, so it fits exactly and the clip never engages — but
        // relying on that is fragile, because adding any positioned child that
        // overflows later would silently reintroduce it. Declaring Clip.none
        // removes the footgun. `page geometry` in the tests asserts it.
        body: Stack(
          clipBehavior: Clip.none,
          children: [
            Padding(padding: pageInsets, child: _page),
            if (!_loadingGone && !_isUnavailable)
              Positioned.fill(
                child: Padding(
                  // The same insets as the page, so the skeleton stands exactly
                  // where the site will be: the handover reads as the skeleton
                  // filling in rather than as a new screen arriving.
                  padding: pageInsets,
                  child: LoadingOverlay(
                    visible: !_contentVisible,
                    onFinished: _removeLoading,
                    child: const PageSkeleton(),
                  ),
                ),
              ),
            if (_isUnavailable)
              Positioned.fill(child: UnavailableView(onRetry: _retry)),
          ],
        ),
      ),
    );
  }
}
