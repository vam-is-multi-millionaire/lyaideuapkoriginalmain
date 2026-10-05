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
| Scrolling | Hybrid composition, so the page draws to the window at the display's own refresh rate — see [Scrolling performance](#scrolling-performance) |
| Page zoom | Off, so a pinch cannot magnify the layout — see [App-like behaviour](#app-like-behaviour) |
| Text selection | Off on the page body, kept working in form fields — see [App-like behaviour](#app-like-behaviour) |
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

The website itself is untouched: the app loads it over HTTPS, changes no
website code, adds no markup and no stylesheet, and duplicates no value that lives
in the site's own CSS. The single script it does run into the page is the one in
[App-like behaviour](#app-like-behaviour), and it only switches off a browser
affordance.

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
  lyaideu.com can keep evolving without the app drifting out of sync. (The one
  script this app does run is unrelated to layout — see
  [App-like behaviour](#app-like-behaviour).)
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

## App-like behaviour

Almost everything in this app is about staying out of the website's way. These two
settings are the other kind of decision: the places where the app deliberately stops
behaving like a browser, because the user opened an app.

### Page zoom is off

`WebViewPage.enablePageZoom` is `false`, so pinch and double tap zoom are disabled.
A two finger pinch that silently magnifies the entire layout — including the bottom
navigation and the sticky header — is browser behaviour that has no place here, and
lyaideu.com is a responsive layout that has nothing to pan to.

**That constant alone does not work, which is worth writing down.** It maps to
`WebSettings.setSupportZoom(false)`, which is documented as disabling "on-screen
zoom controls and gestures" and does switch off *page* zoom. It does not switch off
*pinch*. Measured on the device with a real two finger pinch, a build with only that
setting reached `visualViewport.scale` of **5**, with `innerWidth` still 360 — the
layout viewport never moved, so the gesture was scaling the visual viewport, which
Chromium gates separately, and no setting `webview_flutter_android` exposes reaches
it.

What does work is `touch-action`, consulted by the compositor's gesture arbitration
below the renderer and below every WebView setting:

| | |
| --- | --- |
| `touch-action: pan-x pan-y` | Keeps panning — scrolling, fling and pull to refresh are untouched — while dropping `pinch-zoom`, which is what a pinch needs to be treated as a zoom. Also drops double tap zoom |
| set on `documentElement` | The spec intersects `touch-action` up the ancestor chain from the touched element, so constraining `<html>` constrains the whole document without touching the site's own rules |
| `touch-action: none` | Would have been **wrong**: it also forbids panning, which would have stopped the page scrolling at all |
| `touch-action: manipulation` | Would also have been **wrong**: it *includes* `pinch-zoom` and only removes double tap zoom |
| `gesturestart` cancelled | Belt and braces. Chromium does not fire it for touch, but does for trackpad and stylus pinches |

Verified on the device, because `adb shell input` cannot synthesise two fingers and
the whole point was a gesture no other tool can produce: a two finger pinch was
dispatched through the DevTools protocol and `visualViewport.scale` was read back.

| build | scale after pinch |
| --- | --- |
| `setSupportZoom(false)` only | **5** |
| plus `touch-action: pan-x pan-y` | **1** |

Single finger scrolling was re-checked afterwards and is unaffected: two swipes in
the content area moved `documentElement.scrollTop` from 0 to 1483 with the scale
still 1.

The trade, stated plainly: pinch zoom is how a low vision user reads small text, so
this gives that up. Paired with `browserTextZoom` it pins the page to exactly the
size the website publishes, on every device. Both locks are one `false` and one
constant away if that call ever needs revisiting.

### Text selection is off outside form fields

A long press anywhere on the page used to raise blue selection handles and a
Copy / Share / Select all menu. On a product photo or a heading that is pure noise,
and it is the single most browser-looking thing about running the site in an app.

Zoom and the scrollbars were both solvable with a WebView setting. This one is not:
there is no `WebSettings` flag for text selection and `webview_flutter_android`
exposes none either. It takes a small script, run from `onPageFinished`, and it is
deliberately as narrow as the job allows:

| | |
| --- | --- |
| `user-select: none` on the document element | Nothing on the page body can be selected, so no handles ever appear |
| `contextmenu` prevented outside a field | Kills the long press menu; only the *default* is cancelled, so a long press gesture the site itself uses still reaches its own handlers |
| `user-select: text` restored on `focusin` | Search, login, cart and checkout keep typing, caret placement and copy/paste |

The one thing worth knowing about it is *how* the style is applied:
`element.style.setProperty(...)` goes through the CSSOM, which a
`Content-Security-Policy: style-src` cannot block — unlike a `<style>` element or a
`style=` attribute. So the app adds **no stylesheet and no markup** to the page and
cannot be defeated by a CSP the site tightens later. It duplicates no values from
the site's CSS and changes no layout; it only suppresses a browser affordance.

Verified on the device, because "the form fields still work" is the part that would
be easy to break:

* long press on a product photo or on a heading — no handles, no menu;
* tap the search box and type — text appears, caret moves, and a long press inside
  the field still offers Cut / Copy / Select all.

It runs on every page load and is idempotent, so it also covers the routes the site
pushes into itself. If the site ever rewrites its own `<html>` element the lock
would need re-applying; nothing on the site does. Confirmed on the page: the
document still has exactly one `<style>` element, the site's own.

The zoom lock next to it works the same way — same hook, same CSSOM mechanism, and
likewise no stylesheet added.

## Scrolling performance

Scrolling used to feel noticeably heavier than the same page in Chrome — about half
speed. It was neither the website nor Dart, and it was not a GPU driver problem.

`WebViewWidget` asks `webview_flutter_android` for a platform view and gets the
plugin's default composition, **Texture Layer Hybrid Composition**
(`displayWithHybridComposition: false` → `PlatformViewsService.initSurfaceAndroidView`).
In that mode the page does not draw to the window at all: the WebView rasterises into
an offscreen surface — a virtual display — and Flutter samples that texture and
redraws it inside its own frame, once per frame. Every scroll step therefore cost a
full-screen raster, a read-back and a second composite, and the presented frames
landed on a 16.6 ms grid. On a 120 Hz panel that is 60 Hz pacing, which is exactly
the "heavy, and about half speed" feeling.

`WebViewPage` now asks for hybrid composition instead, which puts the WebView itself
into the Android view hierarchy — the way Chrome draws this same page:

```dart
WebViewWidget.fromPlatformCreationParams(
  params: AndroidWebViewWidgetCreationParams(
    controller: platform,
    displayWithHybridComposition: WebViewPage.hybridComposition,
  ),
);
```

Measured on the device this app is developed on (RMX3686, Android 15, 1080 × 2412,
120 Hz) by flinging the home page and reading the presented frame timestamps back
out of SurfaceFlinger, in a release build:

```
                             median    mean     p90
Chrome on the same site    8.29 ms  8.77 ms  8.31 ms   (120.7 fps)
this app, hybrid          8.29 ms  8.50 ms  8.30 ms   (120.6 fps)
this app, texture layer  16.58 ms 19.47 ms 33.15 ms   ( 60.3 fps)
```

The texture layer version missed a 120 Hz slot on 83% of frames and carried a 33 ms
tail. Hybrid composition matches Chrome frame for frame, and while the page scrolls
the app now draws no more per frame than a browser tab does.

### The trade-off, and why it was measured rather than assumed

Hybrid composition is documented as unable to draw Flutter content *over* a platform
view. That would have hidden the only two pieces of UI this app owns: the
"No connection" screen and the SnackBar for a link no app can open. On this stack it
does not happen — checked on the device with throwaway builds rather than taken on
faith:

* a 50% opaque Flutter panel over the running site still blends with the product grid
  underneath it, so Flutter really is compositing on top;
* `UnavailableView` covers a dark page completely;
* hiding it again restores the same page and scroll position, with no reload and no
  crash.

This is the one thing to re-verify after upgrading Flutter or
`webview_flutter_android`, because it is the only remaining argument for the texture
layer.

### Ruled out, so it is not re-investigated

* **The Dart side is idle while scrolling.** There are three `setState` calls in
  the whole app — page load, network error and back-press — and no scroll
  listener, rebuild or animation ticker. No Dart optimisation will change this.
* **Hardware acceleration was already on**, and always has been:
  `android:hardwareAccelerated="true"` on the activity. Nothing here renders in
  software.
* **`enableZoom` carries no per-frame cost.** It maps to
  `WebSettings.setSupportZoom` and nothing else. It is off, deliberately — see
  [App-like behaviour](#app-like-behaviour) — and turning it back on would not
  change how the page scrolls.
* **`setUseWideViewPort(true)` is free for this site.** It would only cost a
  scaled composite if the layout width differed from the device width, and
  lyaideu.com declares `width=device-width`, so the scale factor is 1.0. The page
  is rendered as a proper mobile viewport and nothing is injected into it.
* **The `Stack` does not clip.** `Stack` defaults to `Clip.hardEdge`, but
  `RenderStack` only turns that into a real clip — and therefore into a
  `saveLayer` — once a positioned child actually overflows (`stack.dart:718`).
  The offline view is a `Positioned.fill`, so it fits exactly and no clip is
  applied. `clipBehavior: Clip.none` is set anyway to make that guarantee
  explicit rather than incidental: a `saveLayer` cannot hold an overlay plane, so
  it would drop the WebView onto Flutter's slow texture path and halve the frame
  rate. One day, a positioned child that overflows would silently reintroduce
  that. `page geometry` in the tests asserts `Clip.none`.

JavaScript, DOM storage and the HTTP cache are not involved either: the site runs
unmodified on the plugin's defaults, and the cache is left at `LOAD_DEFAULT` rather
than tuned, because a stale product, price or cart would be worse than a slower
first paint.

### Measuring it

`dumpsys gfxinfo` cannot see this: it reports HWUI frames in the app's own view
hierarchy, and neither Flutter's SurfaceView nor the WebView's compositing goes
through it. Read the frame timestamps off the layer that actually reaches the screen
instead — note that the layer carrying the page moves between compositions, so find
it rather than hard-coding a name:

```bash
adb shell am start -n com.lyaideu.app/.MainActivity
adb shell dumpsys SurfaceFlinger --list | grep lyaideu   # find the content layer
adb shell dumpsys SurfaceFlinger --latency-clear '<layer>'
# fling the page for about five seconds
adb shell dumpsys SurfaceFlinger --latency '<layer>'
```

The first three lines are the refresh period, the vsync period and the vsync id;
every row after them is one presented frame. Gaps near 8.3 ms on a 120 Hz panel are
frames on time, 16.6 ms is one dropped, and the p90 is what the eye notices. Use
Chrome on the same device as the control: it is the same page in the same renderer,
and it sets the ceiling.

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
MethodChannel contract, the page geometry under a simulated keyboard, the WebView
composition and chrome settings, and the offline view.