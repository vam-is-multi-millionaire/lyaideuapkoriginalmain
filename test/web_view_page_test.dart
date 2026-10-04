import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/web_view_page.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  group('keyboard inset ownership', () {
    test('is the page padding alone, never the Scaffold as well', () {
      // Scaffold defaults to resizeToAvoidBottomInset: true, which lays its body
      // out against minInsets.bottom = viewInsets.bottom, so the body arrives
      // already shortened by the keyboard. The padding below still grew by the
      // same amount, because WebViewPage reads its MediaQuery from above the
      // Scaffold where viewInsets is intact. Together that left the WebView with
      // screen - statusBar - 2 * keyboardHeight: a sliver against the top of the
      // screen, white below it, and .bottom-nav flung up to the top of the
      // display.
      expect(WebViewPage.scaffoldAvoidsBottomInset, isFalse);
    });
  });

  // The tests below drive the real Scaffold and the real padding against a
  // simulated keyboard and measure the box the page actually gets, so the
  // arithmetic that produced the white screen cannot come back quietly.

  group('page geometry', () {
    const size = Size(400, 800); // a typical phone in logical pixels
    const statusBar = 24.0;
    const navBar = 48.0;
    const keyboard = 350.0;
    const pageKey = Key('page');

    /// Lays the page out the way [WebViewPage] does and returns the box the
    /// WebView ends up occupying.
    ///
    /// The nesting is what makes this a real reproduction: the padding is
    /// computed from a [MediaQuery] read *above* the [Scaffold], exactly as
    /// `WebViewPage.build` does, because that State's context is an ancestor of
    /// the Scaffold. Reading it from inside the body instead would zero
    /// `viewInsets.bottom` and hide the bug completely.
    Future<Rect> pumpPage(
      WidgetTester tester, {
      required bool resizeToAvoidBottomInset,
      bool keyboardOpen = true,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          // Inside MaterialApp so the Scaffold keeps its Theme and
          // ScaffoldMessenger; this MediaQuery still wins for its own subtree.
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              viewPadding: const EdgeInsets.only(top: statusBar, bottom: navBar),
              padding: const EdgeInsets.only(top: statusBar, bottom: navBar),
              viewInsets: EdgeInsets.only(bottom: keyboardOpen ? keyboard : 0),
            ),
            child: Builder(
              builder: (BuildContext above) => Scaffold(
                resizeToAvoidBottomInset: resizeToAvoidBottomInset,
                body: Padding(
                  padding: WebViewPage.pageInsets(MediaQuery.of(above)),
                  child: const SizedBox.expand(key: pageKey),
                ),
              ),
            ),
          ),
        ),
      );

      return tester.getRect(find.byKey(pageKey));
    }

    testWidgets('fills the screen between the system bars, keyboard closed', (
      tester,
    ) async {
      final box = await pumpPage(
        tester,
        resizeToAvoidBottomInset: false,
        keyboardOpen: false,
      );
      expect(box, const Rect.fromLTRB(0, statusBar, 400, 800 - navBar));
    });

    testWidgets('is exactly the area above the keyboard, keyboard open', (
      tester,
    ) async {
      final box = await pumpPage(tester, resizeToAvoidBottomInset: false);
      // One status bar of clearance at the top and one keyboard of clearance at
      // the bottom, with the keyboard counted exactly once.
      expect(box, const Rect.fromLTRB(0, statusBar, 400, 800 - keyboard));
    });

    testWidgets('would have collapsed to a 76px sliver with the default', (
      tester,
    ) async {
      // Guards the diagnosis itself: this is the bug, kept as a test.
      // 800 - 350 (Scaffold) - 24 (status bar) - 350 (padding) = 76.
      final box = await pumpPage(tester, resizeToAvoidBottomInset: true);
      expect(box, const Rect.fromLTRB(0, statusBar, 400, statusBar + 76));
    });
  });

  group('insets hidden from the website', () {
    test('are exactly the ones that clear the app of double insets', () {
      expect(WebViewPage.insetsHiddenFromPage, <AndroidWebViewInsets>[
        AndroidWebViewInsets.statusBars,
        AndroidWebViewInsets.navigationBars,
        AndroidWebViewInsets.displayCutout,
        // The keyboard is here for the reason in the next test, not because any
        // safe-area rule reads it.
        AndroidWebViewInsets.ime,
      ]);
    });

    test('include the IME, so the keyboard is only counted once', () {
      // The page's bottom padding already lifts and shortens the WebView by the
      // height of the keyboard. Letting the WebView also shrink its own layout
      // viewport by that height laid the document out in
      // `screen - statusBar - 2 * keyboardHeight`: a sliver a few dozen pixels
      // tall, with everything past it clipped to white and `position: fixed`
      // elements such as .bottom-nav flung up into the middle of the screen.
      expect(
        WebViewPage.insetsHiddenFromPage,
        contains(AndroidWebViewInsets.ime),
      );
    });
  });

  // Each of the settings below exists only to make the page report the same
  // values a Chrome mobile browser reports. They are all one-way: turning any
  // of them off is what let the app drift away from the website, so they are
  // pinned here rather than left to the WebView defaults.

  group('browser viewport parity', () {
    test('lays the page out from the website viewport meta tag', () {
      // webview_flutter_android calls setUseWideViewPort(false), which makes the
      // WebView ignore the initial-scale of the viewport meta tag.
      expect(WebViewPage.viewportFollowsTheWebsite, isTrue);
    });

    test('leaves page zoom on so pinch and double tap zoom work', () {
      // webview_flutter_android sets the built in zoom controls but never
      // setSupportZoom(true), which is what actually enables page zoom.
      expect(WebViewPage.enablePageZoom, isTrue);
    });

    test('keeps text at 100 percent for every Android font size', () {
      // An Android WebView otherwise multiplies every rem by the device's
      // system font scale, which Chrome on Android ignores.
      expect(WebViewPage.browserTextZoom, 100);
    });
  });
}
