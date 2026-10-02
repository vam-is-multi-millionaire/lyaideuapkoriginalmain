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
}
