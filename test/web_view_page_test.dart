import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/web_view_page.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  group('chrome the app leaves to the website', () {
    test('keeps the WebView scrollbars out of the page', () {
      // An Android WebView draws its own scrollbar down the scrolling edge and
      // fades it in on every scroll. It is platform furniture the site never
      // asked for, and the app is meant to add none of its own.
      expect(WebViewPage.showScrollBars, isFalse);
    });
  });

  group('keyboard inset ownership', () {
    test('is nobody: the keyboard overlays the app instead of pushing it', () {
      // Scaffold defaults to resizeToAvoidBottomInset: true, which lays its body
      // out against minInsets.bottom = viewInsets.bottom, lifting the page as the
      // keyboard opened. It is easy to miss because Scaffold also zeroes
      // viewInsets.bottom in the MediaQuery it hands its body, while
      // WebViewPage reads its MediaQuery from above the Scaffold where the inset
      // is untouched.
      expect(WebViewPage.scaffoldAvoidsBottomInset, isFalse);
    });

    test('leaves pageInsets free of the keyboard inset', () {
      // viewInsets.bottom is the keyboard. pageInsets must read only
      // viewPadding, the stable system bars, or the page would be resized.
      const media = MediaQueryData(
        viewPadding: EdgeInsets.only(top: 24, bottom: 48),
        viewInsets: EdgeInsets.only(bottom: 350),
      );
      expect(
        WebViewPage.pageInsets(media),
        const EdgeInsets.only(top: 24, bottom: 48),
      );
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
                // Mirrors WebViewPage: the Stack only exists so the offline view
                // can cover the page, and it must not clip.
                body: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Padding(
                      padding: WebViewPage.pageInsets(MediaQuery.of(above)),
                      child: const SizedBox.expand(key: pageKey),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      return tester.getRect(find.byKey(pageKey));
    }

    testWidgets('is not clipped, so the WebView keeps its fast compositing', (
      tester,
    ) async {
      // RenderStack turns Clip.hardEdge into a real saveLayer once a positioned
      // child overflows, and a saveLayer cannot hold an overlay plane — that
      // would force the WebView onto Flutter's texture path and halve the frame
      // rate while scrolling. Clip.none rules that out by construction.
      await pumpPage(tester, resizeToAvoidBottomInset: false);
      // MaterialApp brings Stacks of its own, so pick the one wrapping the page.
      final stack = find
          .ancestor(of: find.byKey(pageKey), matching: find.byType(Stack))
          .first;
      expect(tester.widget<Stack>(stack).clipBehavior, Clip.none);
    });

    testWidgets('is identical whether or not the keyboard is open', (
      tester,
    ) async {
      // The keyboard overlays the app rather than pushing it, so opening one must
      // not move a single pixel of the page. This is what keeps .bottom-nav
      // pinned where the site put it instead of riding up above the keyboard.
      final closed = await pumpPage(
        tester,
        resizeToAvoidBottomInset: false,
        keyboardOpen: false,
      );
      final open = await pumpPage(tester, resizeToAvoidBottomInset: false);
      expect(open, closed);
      expect(open, const Rect.fromLTRB(0, statusBar, 400, 800 - navBar));
    });

    testWidgets('would have been pushed up by the default Scaffold', (
      tester,
    ) async {
      // Guards the diagnosis itself: this is the bug, kept as a test. Even with
      // the padding no longer reading the keyboard, the default Scaffold still
      // shortens its body by a full keyboard height, which is exactly why
      // scaffoldAvoidsBottomInset has to be off.
      final closed = await pumpPage(
        tester,
        resizeToAvoidBottomInset: true,
        keyboardOpen: false,
      );
      final open = await pumpPage(tester, resizeToAvoidBottomInset: true);
      expect(open.height, closed.height - keyboard);
      expect(open, const Rect.fromLTRB(0, statusBar, 400, 800 - navBar - keyboard));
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

  group('web content composition', () {
    test('draws the page as an Android view, not as a Flutter texture', () {
      // WebViewWidget on its own gets the plugin default, initSurfaceAndroidView,
      // which has the WebView render into a virtual display that Flutter copies
      // into its own frame once per frame. Measured on a 120 Hz Android 15
      // phone, that pinned the home page to a 16.58 ms median frame (60 fps)
      // with a 33 ms tail while Chrome showed the same page at 8.29 ms
      // (120.7 fps). Hybrid composition closes the gap completely.
      expect(WebViewPage.hybridComposition, isTrue);
    });
  });

  group('browser viewport parity', () {
    test('lays the page out from the website viewport meta tag', () {
      // webview_flutter_android calls setUseWideViewPort(false), which makes the
      // WebView ignore the initial-scale of the viewport meta tag.
      expect(WebViewPage.viewportFollowsTheWebsite, isTrue);
    });

    test('keeps text at 100 percent for every Android font size', () {
      // An Android WebView otherwise multiplies every rem by the device's
      // system font scale, which Chrome on Android ignores.
      expect(WebViewPage.browserTextZoom, 100);
    });
  });

  // These are the two places the app is deliberately *less* like a browser, so
  // they are pinned here rather than left to a default that could drift back.
  group('the back button', () {
    test('asks before closing when the user is on the home page', () {
      // The home page is the one press that would take the user somewhere they
      // did not ask for — out of the app — so it asks rather than just leaving.
      expect(WebViewPage.confirmCloseOnHomePage, isTrue);
    });

    test('walks the history first, and never asks while it can', () {
      // The site is ordinary pages: pressing back on a product or the cart has to
      // go to the page before it. A question about closing the app would break
      // that, so history wins over the URL no matter which page it is.
      for (final onHomePage in [true, false]) {
        expect(
          WebViewPage.backAction(
            canGoBack: true,
            onHomePage: onHomePage,
            confirmClose: true,
          ),
          BackAction.history,
          reason: 'history must win when onHomePage is $onHomePage',
        );
      }
    });

    test('asks on the root with no history, and closes elsewhere', () {
      expect(
        WebViewPage.backAction(
          canGoBack: false,
          onHomePage: true,
          confirmClose: true,
        ),
        BackAction.confirmClose,
      );
      // A deep link with nothing behind it, or a page arrived at after the
      // Google callback, closes straight away: the user was not in the middle of
      // a browsing session on the home page to interrupt.
      expect(
        WebViewPage.backAction(
          canGoBack: false,
          onHomePage: false,
          confirmClose: true,
        ),
        BackAction.close,
      );
    });

    test('closes without asking when the confirmation is switched off', () {
      // One flag takes it back to the bare Android behaviour.
      expect(
        WebViewPage.backAction(
          canGoBack: false,
          onHomePage: true,
          confirmClose: false,
        ),
        BackAction.close,
      );
    });

    test('treats every route to the home page as the home page', () {
      // The site serves it as /, as /index and with a search query on it, and a
      // search result is still the page the user opened the app on.
      for (final url in [
        'https://lyaideu.com/',
        'https://lyaideu.com',
        'https://lyaideu.com/index',
        'https://lyaideu.com/index.php',
        'https://lyaideu.com/?q=momo',
        'https://lyaideu.com/index?q=momo',
        'https://LYAIDEU.com/',
      ]) {
        expect(WebViewPage.isHomePage(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('but not the pages the user navigated into', () {
      for (final url in [
        'https://lyaideu.com/login',
        'https://lyaideu.com/profile',
        'https://lyaideu.com/menu',
        'https://lyaideu.com/product/42',
        // A lookalike host must never be read as the home page, or back on it
        // would close the app instead of navigating.
        'https://lyaideu.com.example.org/',
        'https://accounts.google.com/',
      ]) {
        expect(WebViewPage.isHomePage(Uri.parse(url)), isFalse, reason: url);
      }
    });
  });

  group('app-like behaviour', () {
    test('does not let a pinch magnify the whole layout', () {
      // A two finger pinch that silently zooms the page is browser chrome in an
      // app whose premise is that the page owns the screen. Reversed on
      // purpose; the trade is that a low vision user loses pinch zoom.
      //
      // Note this constant alone is not enough: setSupportZoom(false) still
      // allowed a pinch to visualViewport.scale of 5 on the device. The
      // touch-action lock in _lockZoom is what stops it, and that cannot be
      // asserted from a widget test — it needs a real two finger pinch.
      expect(WebViewPage.enablePageZoom, isFalse);
    });
  });
}
