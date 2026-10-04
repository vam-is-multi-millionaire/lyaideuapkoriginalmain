# LyaiDeu

Android app for [lyaideu.com](https://lyaideu.com/) — anything delivery in
Birendranagar, Surkhet.

The app is a full screen WebView wrapper. The website is already responsive, so
it is rendered exactly as it appears on the web; the app adds no navigation bar,
no bottom tabs and no other chrome of its own.

## What it does

| Requirement | How it is handled |
| --- | --- |
| Loads the site on open | `WebViewController.loadRequest` in `initState` |
| Uses the whole screen | `SystemUiMode.edgeToEdge`, with the page padded clear of the status bar, cutouts and gesture bar |
| Matches the browser's safe-area behaviour | System bar insets are withheld from the page — see [Safe areas](#safe-areas) |
| On-screen keyboard | Counted exactly once, by the page padding alone — see [The keyboard](#the-keyboard) |
| JavaScript, cookies, storage | `JavaScriptMode.unrestricted`; DOM storage and multi-window support are enabled by the plugin; third party cookies are enabled for the payment and map iframes the site embeds |
| In-site navigation | Handled entirely inside the WebView |
| Back button | Goes back through the WebView history, exits once there is none |
| Loading indicator | Thin brand-coloured bar pinned above the page |
| Offline / network errors | Full screen "No connection" view with a Retry button |
| External links | `tel:`, `mailto:`, social and chat links open in the matching app; everything else stays in the WebView |
| File / image upload | Native Storage Access Framework picker behind a `MethodChannel` |
| Permissions | `INTERNET` only |

## Project layout

```
lib/
  main.dart                        app entry point
  src/
    app.dart                       MaterialApp
    app_config.dart                site URL and app name
    app_theme.dart                 brand colour and ThemeData
    web/
      web_view_page.dart           the WebView screen and its state
      link_policy.dart             in-app vs. external navigation rules
      file_picker.dart             MethodChannel client for uploads
      widgets/
        loading_bar.dart           progress indicator
        unavailable_view.dart      offline screen with Retry
android/app/src/main/
  kotlin/com/lyaideu/app/
    MainActivity.kt                hosts the WebView and the file picker
tool/branding/                     launcher icon sources + generator script
test/                              unit and widget tests
```

The website itself is untouched: the app loads it over HTTPS and adds nothing
to the page.

## Requirements

* Flutter 3.47 or newer (Dart 3.13+)
* Android SDK with API 36, JDK 17+
* Android 7.0 (API 24) or newer on the device

## Running

```bash
flutter pub get
flutter run                 # debug build on a connected device
```

## Building a release

```bash
# App Bundle for Google Play. Google splits the ABIs, so users download ~15 MB.
flutter build appbundle --release

# Direct install. --split-per-abi keeps each file to a single architecture.
flutter build apk --release --split-per-abi
```

Outputs land in `build/app/outputs/bundle/release/` and
`build/app/outputs/flutter-apk/`.

Bump `version:` in `pubspec.yaml` before every upload.

## Release signing

Without any configuration the release build is signed with the debug keys, which
is fine for local testing but not for the Play Store. To sign properly, create
`android/key.properties` (already in `.gitignore`):

```properties
storePassword=<keystore password>
keyPassword=<key password>
keyAlias=upload
storeFile=/absolute/path/to/upload-keystore.jks
```

`android/app/build.gradle.kts` picks the file up automatically and uses the
`release` signing config for release builds.

## Safe areas

The site is authored for an ordinary mobile browser. Its viewport meta tag sets
no `viewport-fit=cover`, so a browser keeps the viewport **inset** from the
system bars and reports `env(safe-area-inset-top)` / `env(safe-area-inset-bottom)`
as `0px`. Thirteen rules depend on that, for example:

```css
/* css/style.css */
.profile-mheader { position: sticky; top: 0;
  padding: calc(env(safe-area-inset-top, 0px) + .5rem) .8rem .5rem; }
.bottom-nav     { position: fixed;
  bottom: calc(env(safe-area-inset-bottom, 0px) + 10px); }
```

This app is edge to edge, so the WebView itself was reporting the real status
bar and navigation bar heights. Combined with the padding the app applies, the
page cleared the system bars **twice** — which pushed `.profile-mheader` down and
lifted `#bottomNav` up off the screen edge.

The fix is one call, in `WebViewPage`:

```dart
await platform.setInsetsForWebContentToIgnore([
  AndroidWebViewInsets.statusBars,
  AndroidWebViewInsets.navigationBars,
  AndroidWebViewInsets.displayCutout,
  AndroidWebViewInsets.ime,
]);
```

It installs a `setOnApplyWindowInsetsListener` that zeroes those insets before
the WebView sees them, so `env(safe-area-inset-*)` resolves to `0px` exactly as
in a browser and every one of those rules falls back to its intended offset.

This is deliberate rather than a workaround:

* **No CSS is injected and the website is untouched.** The app never reaches into
  page markup or duplicates values that live in the site's stylesheets, so
  lyaideu.com can keep evolving without the app drifting out of sync.
* **It is not per-component.** `style.css` uses `env(safe-area-inset-*)` in 13
  places — `#flashStack`, `.toast`, `.loc-banner`, `.bn-mini-cart`,
  `.cart-summary`, the KYC sheet and the category overlay among them. Fixing the
  mechanism fixes all of them at once.
* **The opposite fix would have broken other pages.** `.topbar`, the header used
  on every non-profile page, has *no* safe-area handling. Making the WebView
  genuinely full bleed would have hidden it behind the status bar.
* **It cannot regress responsiveness.** The viewport width is untouched, so every
  `@media` breakpoint still resolves against the same value.

The call is made first in `_applyPlatformFeatures`, before any other plugin
message. Android only delivers insets to a view once it is attached to a window,
which happens when the platform view is created after the first frame, so
listening first guarantees the listener is in place before the first dispatch.

## The keyboard

The keyboard inset was being applied **three** times over, by three independent
layers. Any one of them on its own is correct; together they left the WebView
with `screen − statusBar − 2 × keyboardHeight`.

| Layer | What it did |
| --- | --- |
| `Scaffold` | `resizeToAvoidBottomInset` defaults to `true`, so it laid its body out against `minInsets.bottom = viewInsets.bottom` — the body arrived already shortened by the keyboard |
| `WebViewPage` | Grew its own bottom padding by the keyboard height, lifting and shortening the WebView again |
| Android WebView | An edge to edge window also hands the WebView the IME inset, which shrinks the WebView's **internal layout viewport** by the same height a third time |

The `Scaffold` was by far the largest contributor and the reason the bug was so
severe. It is easy to miss because `Scaffold` *also* rewrites the `MediaQuery` it
hands to its body, zeroing `viewInsets.bottom` there
(`removeViewInsets(removeBottom: true)`) — so the padding looks like it is
reading a sanitised value. It is not: `WebViewPage.build` reads `MediaQuery`
from its **own** `BuildContext`, which is an *ancestor* of the `Scaffold`, where
`viewInsets.bottom` is still the full keyboard height.

On a 400 × 800 phone with a 350 px keyboard, the WebView ended up **76 px** tall
in the top corner. From that single number came every symptom:

* **The website shot up to the top of the screen**, because the sliver it was
  squeezed into sat under the status bar.
* **Half the screen went white.** The sliver ended at y = 100 and the keyboard
  started at y = 450, so the 350 px between them was bare `scaffoldBackground`.
* **`.bottom-nav` jumped to the top of the display.** It is `position: fixed`, so
  it resolved against the bottom of that 76 px sliver rather than the screen.

### The fix

```dart
Scaffold(
  resizeToAvoidBottomInset: WebViewPage.scaffoldAvoidsBottomInset, // false
  ...
)
```

Turning it off makes the padding in `WebViewPage.pageInsets` the app's only
reaction to the keyboard, and it reacts exactly once:

* the WebView's box is the area between the status bar and the top of the
  keyboard — 426 px in the example above, not 76;
* the document lays out in exactly that box, so nothing is clipped and no white
  gap is left behind;
* `position: fixed` rules resolve against that box, so `.bottom-nav` sits 10 px
  above the keyboard, where a browser puts it;
* the WebView's own "scroll the focused field into view" pass still works,
  because the view it measures against is now the visible one.

`ime` staying in `insetsHiddenFromPage` closes the third layer, so the document
does not shrink a second time inside the box it was just given.

`pageInsets` takes the `max` of `viewPadding.bottom` and `viewInsets.bottom`
because Android reports the keyboard both ways: an inset driven keyboard arrives
in `viewInsets`, while an `adjustResize` window reports the resized space in
`viewPadding` and leaves `viewInsets` at zero.

### Keeping it fixed

`test/web_view_page_test.dart` drives the real `Scaffold` and the real padding
against a simulated keyboard and asserts the box the page gets, in all three
states: keyboard closed, keyboard open, and keyboard open with the `Scaffold`
back on its default. That last one asserts the 76 px sliver, so the bug cannot
come back unnoticed. Note that the test has to read its `MediaQuery` from a
context *above* the `Scaffold` — reading it from inside the body zeroes
`viewInsets.bottom` and hides the bug completely.

## Branding

The icon is derived from the site's own logo (`tool/branding/source/site_favicon.png`),
recoloured to white on the `#E76608` brand background. The script needs Pillow
(`pip install pillow`):

```bash
python tool/branding/generate_icons.py   # rebuild tool/branding/*.png and the splash
dart run flutter_launcher_icons          # rebuild android res/mipmap-*
```

Drop a refreshed copy of the site favicon into `tool/branding/source/` before
running the script if the logo ever changes.

## Notes and limitations

* **Third party cookies are on.** The site embeds eSewa/Khalti payments and a
  Google map in iframes; blocking their cookies breaks checkout inside the app.
  The WebView only ever loads lyaideu.com, so the exposure is limited to the
  providers the site itself embeds.
* **No HTTP error screen.** The WebView reports HTTP errors for sub-resources
  too, so a broken image cannot be told apart from a broken page. The server
  renders its own error page instead, as it would in a browser. Only
  connectivity failures (DNS, refused connections, timeouts, TLS errors) raise
  the offline screen.
* **Camera capture is not offered for uploads.** It would need a camera
  permission and a `FileProvider`; the gallery covers the site's upload cases.
* `android/gradle.properties` disables Kotlin incremental compilation, which
  otherwise fails on Windows with *"Storage for … is already registered"*.
* Only Android is a supported target. The other platform folders are the
  untouched Flutter template defaults.

## Tests

```bash
flutter analyze
flutter test
```

The tests cover the navigation policy (in-app vs. external), the file picker
MethodChannel contract, the page geometry under a simulated keyboard, and the two
Flutter-drawn widgets.