# LyaiDeu

Android app for [lyaideu.com](https://lyaideu.com/) — anything delivery in
Birendranagar, Surkhet.

The app is a full screen WebView wrapper. The website is already responsive, so
it is rendered exactly as it appears on the web; the app adds no navigation bar,
no bottom tabs, no progress bar and no other chrome of its own.

## What it does

| Requirement | How it is handled |
| --- | --- |
| Loads the site on open | `WebViewController.loadRequest` in `initState` |
| Uses the whole screen | `SystemUiMode.edgeToEdge`, with the page padded clear of the status bar, cutouts and gesture bar |
| Matches the browser's safe-area behaviour | System bar insets are withheld from the page — see [Safe areas](#safe-areas) |
| On-screen keyboard | Overlays the app without resizing it, so the page never shifts — see [The keyboard](#the-keyboard) |
| JavaScript, cookies, storage | `JavaScriptMode.unrestricted`; DOM storage and multi-window support are enabled by the plugin; third party cookies are enabled for the payment and map iframes the site embeds |
| In-site navigation | Handled entirely inside the WebView |
| Page scrollbars | The WebView's own scrollbars are switched off, so the page owns the full screen — see [Chrome](#chrome) |
| Loading indicator | None. The app draws no progress bar; the page loads against the white surface — see [Chrome](#chrome) |
| Back button | Goes back through the WebView history, exits once there is none |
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

## Chrome

The app's premise is that the website owns the entire screen and the app adds
nothing to it. That rules out an Android WebView scrollbar, which is drawn down
the edge the content scrolls on and fades in on every scroll — platform furniture
lyaideu.com never asked for. It is turned off in `_applyPlatformFeatures`:

```dart
if (platform.supportsSetScrollBarsEnabled()) {
  await platform.setVerticalScrollBarEnabled(WebViewPage.showScrollBars);
  await platform.setHorizontalScrollBarEnabled(WebViewPage.showScrollBars);
}
```

Applied to both axes so there is one rule rather than one per direction; the site
is responsive to `width=device-width` and has no horizontal scrolling to indicate
in the first place.

This is a WebView setting, not a page change, so no CSS is injected and the site
keeps scrolling exactly as it does in a browser. Fling, momentum, overscroll and
the scroll-into-view pass that reveals a focused field are all untouched, and
TalkBack still reports the page as scrollable — only the bar stops being drawn.

### The progress bar

The app used to draw a 2.5 px brand-coloured `LinearProgressIndicator` across the
top of the screen for every navigation. It is gone, along with `loading_bar.dart`
and the `_progress` state and `onProgress` / `onPageFinished` handlers that only
existed to feed it.

It was the last thing the app drew over the page, and the same reasoning applies:
the site is a phone layout that loads against a white background, and a segmented
orange bar sliding across the status bar edge is the one piece of chrome that
read as an app rather than as the website. Feedback now comes from the page's own
loading state, with the "No connection" screen reserved for genuine connectivity
failures — which is the only case where the user cannot otherwise tell what
happened.

## Scrolling performance

Scrolling inside the app can feel noticeably less smooth than the same page in
Chrome. This is architectural, not a bug, and it is worth understanding before
trying to "fix" it.

In Chrome the browser owns the whole pipeline and the page draws straight to the
display. Here the page is a platform view inside Flutter, so **two** surfaces are
composited every frame — Flutter's and the WebView's. `webview_flutter_android`
uses hybrid composition by default (`displayWithHybridComposition: false` →
`initSurfaceAndroidView`), which is Flutter's recommended mode, but it still adds
a full-screen composite at 1080 × 2400 that a browser does not pay. Whether that
composite lands on a cheap hardware overlay or falls back to a per-frame GPU copy
is decided by the GPU driver, and Mali-based budget and mid-range chips are known
to be poor at promoting two surfaces at once.

What has been ruled out, so that none of it is re-investigated later:

* **The Dart side is idle while scrolling.** There are three `setState` calls in
  the whole app — page load, network error and back-press — and no scroll
  listener, rebuild or animation ticker. No Dart optimisation will change this.
* **`enableZoom(true)` is free.** It maps to `WebSettings.setSupportZoom(true)`
  and nothing else; it carries no per-frame cost.
* **`setUseWideViewPort(true)` is free for this site.** It would only cost a
  scaled composite if the layout width differed from the device width, and
  lyaideu.com declares `width=device-width`, so the scale factor is 1.0.
* **The `Stack` does not clip.** `Stack` defaults to `Clip.hardEdge`, but
  `RenderStack` only turns that into a real clip — and therefore into a
  `saveLayer` — once a positioned child actually overflows (`stack.dart:718`).
  The offline view is a `Positioned.fill`, so it fits exactly and no clip is
  applied. `clipBehavior: Clip.none` is set anyway to make that guarantee
  explicit rather than incidental: a `saveLayer` cannot hold an overlay plane, so
  it would drop the WebView onto Flutter's slow texture path and halve the frame
  rate. One day, a positioned child that overflows would silently reintroduce
  that. `page geometry` in the tests asserts `Clip.none`.

To measure rather than guess, on a device with `adb` available:

```bash
adb shell dumpsys gfxinfo com.lyaideu.app reset
# scroll the page for about five seconds
adb shell dumpsys gfxinfo com.lyaideu.app | grep -A6 "Total frames"
```

The fix, if the numbers justify it, is a GPU/driver or Flutter engine change
rather than anything in this repository — most plausibly rendering Flutter into a
`TextureView` (`RenderMode.texture`) so only one surface needs promoting. That is
a global trade-off, so it should not be flipped on a hunch.

## The keyboard

**The keyboard overlays the app. It never resizes, pans or shifts it.** Opening
one must not move a single pixel of the page, which is what keeps
`position: fixed` rules such as `.bottom-nav` pinned exactly where the site put
them instead of riding up above the keyboard.

Android offers three independent layers that can react to the keyboard, and all
three had to be switched off:

| Layer | Default | Set to |
| --- | --- | --- |
| The window itself | `windowSoftInputMode="adjustResize"` | `adjustNothing` |
| `Scaffold` | `resizeToAvoidBottomInset: true` | `false` |
| The WebView's layout viewport | shrinks by the IME inset | `ime` withheld via `insetsHiddenFromPage` |
| `WebViewPage`'s own padding | grew by `viewInsets.bottom` | reads `viewPadding` only |

`pageInsets` is now just the system bars:

```dart
bottom: media.viewPadding.bottom   // never viewInsets, which is the keyboard
```

`viewPadding` is a stable physical inset; `viewInsets` is the keyboard. Reading
the first and ignoring the second is what makes the page's box constant.

### Why the window mode had to change too

Above API 29 this is already guaranteed: `SystemUiMode.edgeToEdge` calls
`setDecorFitsSystemWindows(false)`, and `adjustResize` no longer resizes the
window. Below API 29 that call does not exist — Flutter falls back to the
`SYSTEM_UI_FLAG_LAYOUT_*` flags — and `adjustResize` *would* still shrink the
window.

The trap is that Android reports that shrink through
`MediaQuery.viewPadding.bottom` rather than `viewInsets.bottom`. So on those
devices the keyboard would keep pushing the page up no matter what
`WebViewPage` did with the inset. `adjustNothing` is what makes the guarantee
hold across the whole `minSdk 24` range.

### What this costs

Because nothing in the app reacts to the keyboard, the WebView does not know one
is open. A field in the lower part of the page can end up behind the keyboard,
and the WebView will only scroll it as far as its own viewport — which runs
behind the keyboard — allows. Sites that care about this normally handle it
themselves with `visualViewport` or `scroll-padding-bottom`; lyaideu.com is free
to do the same without the app having to.

### Keeping it fixed

`test/web_view_page_test.dart` drives the real `Scaffold` and the real padding
against a simulated keyboard and asserts that the page's box is **byte-identical**
with the keyboard open and closed, plus the counterfactual showing the default
`Scaffold` still loses a full keyboard height. Note that the test has to read its
`MediaQuery` from a context *above* the `Scaffold` — reading it from inside the
body zeroes `viewInsets.bottom` and hides the problem completely.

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
* **The keyboard covers the bottom of the page.** That is deliberate — see
  [The keyboard](#the-keyboard) — but it means a field low on a long form may
  sit behind it until the user scrolls.
* Only Android is a supported target. The other platform folders are the
  untouched Flutter template defaults.

## Tests

```bash
flutter analyze
flutter test
```

The tests cover the navigation policy (in-app vs. external), the file picker
MethodChannel contract, the page geometry under a simulated keyboard, the
WebView chrome settings, and the offline view.