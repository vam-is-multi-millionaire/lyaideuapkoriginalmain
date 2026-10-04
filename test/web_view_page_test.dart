import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/web_view_page.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() {
  group('insets hidden from the website', () {
    test('are exactly the ones that drive env(safe-area-inset-*)', () {
      expect(WebViewPage.insetsHiddenFromPage, <AndroidWebViewInsets>[
        AndroidWebViewInsets.statusBars,
        AndroidWebViewInsets.navigationBars,
        AndroidWebViewInsets.displayCutout,
      ]);
    });

    test('keep the IME visible so the keyboard still works', () {
      // Zeroing the IME inset as well would break the bottom padding that lifts
      // a focused field above the keyboard.
      expect(
        WebViewPage.insetsHiddenFromPage,
        isNot(contains(AndroidWebViewInsets.ime)),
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