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
| Sign in with Google | The account chooser runs in a Chrome Custom Tab and the result comes back into the WebView through an App Link or the website's one-tap hand-off - see [Google sign in](#google-sign-in) |
| Page scrollbars | The WebView's own scrollbars are switched off, so the page owns the full screen — see [Chrome](#chrome) |
| Scrolling | Hybrid composition, so the page draws to the window at the display's own refresh rate — see [Scrolling performance](#scrolling-performance) |
| Page zoom | Off, so a pinch cannot magnify the layout — see [App-like behaviour](#app-like-behaviour) |
| Text selection | Off on the page body, kept working in form fields — see [App-like behaviour](#app-like-behaviour) |
| Loading indicator | None while browsing; a skeleton of the homepage covers the first paint — see [First paint](#first-paint) |
| Launch screen | The road and the name, animated on the brand orange, drawn *over* the site while it loads — see [Splash](#splash) |
| Back button | Goes back through the WebView history; on the home page it asks before closing — see [The back button](#the-back-button) |
| Push notifications | OneSignal, carrying the LyaiDeu road logo. Order updates arrive even with the app closed — see [Notifications](#notifications) and [Branding](#branding) |
| Offline / network errors | Full screen "No connection" view with a Retry button |
| External links | `tel:`, `mailto:`, social and chat links open in the matching app; everything else stays in the WebView |
| File / image upload | Native Storage Access Framework picker behind a `MethodChannel` |
| Permissions | The app itself declares `INTERNET` only. OneSignal's AAR contributes the rest through manifest merge — `POST_NOTIFICATIONS`, `C2D_MESSAGE` / `c2dm.RECEIVE` for FCM, `WAKE_LOCK`, `VIBRATE`, `RECEIVE_BOOT_COMPLETED`, `ACCESS_NETWORK_STATE`, `FOREGROUND_SERVICE`, and the per-manufacturer badge permissions. None is requested at runtime except `POST_NOTIFICATIONS`, and that only on the app's first launch |

## Project layout

```
lib/
  main.dart                        app entry point
  src/
    app.dart                       MaterialApp
    app_config.dart                site URL, app name and the OneSignal app id
    app_theme.dart                 brand colour and ThemeData
    app_entry_gate.dart            which screen a launch opens on, and the one
                                   place that may put a dialog in front of the
                                   user
    notifications/
      one_signal_service.dart      the only file that touches the OneSignal SDK
      notification_permission.dart asks for permission, once, on first launch
      order_notification.dart      a feed row, and the order stage it names
      notification_api.dart        the website's feed, read with the WebView's
                                   session cookies
      local_notifications.dart     the ongoing, undismissable system notification
      notification_center.dart     polling, the "cannot be cleared" lock, alerting
    permissions/
      app_permissions.dart         the one policy for asking for notifications
                                   and location, on every launch until granted,
                                   once the entry flow is over
    onboarding/
      onboarding_page.dart         the three first-launch screens and their
                                   navigation
      onboarding_slide.dart        one screen's copy and artwork, and the three
                                   of them
      onboarding_status.dart       the "has seen it" flag, in shared_preferences
      onboarding_style.dart        the onboarding's own tokens, off AppTheme
      widgets/
        onboarding_slide_view.dart artwork, heading and description on one page
        onboarding_illustration.dart  the asset, fitted without cropping
        onboarding_pagination.dart the three dots
        onboarding_action_button.dart  the rounded brand CTA
    splash/
      splash_screen.dart           the animated launch screen, and its timing
      splash_style.dart            the splash's own tokens, off AppTheme
      widgets/
        splash_backdrop.dart       the orange field and the light on it
        splash_lockup.dart         the road and the name spelling itself out
        splash_wordmark.dart       the name, one letter at a time
    web/
      web_view_page.dart           the WebView screen, its state and the back
                                   button policy
      link_policy.dart             in-app vs. external navigation rules
      google_sign_in.dart          Google sign-in hand-off, in both directions
      file_picker.dart             MethodChannel client for uploads
      location_permission.dart     who may be given a position, and who may not
      widgets/
        unavailable_view.dart      offline screen with Retry
        close_confirm_dialog.dart  No / Yes before closing from the home page
      loading/
        loading_style.dart         the skeleton's own tokens, off AppTheme
        widgets/
          page_skeleton.dart       the homepage in grey boxes
          skeleton_shimmer.dart    the one shared shimmer, and one block
          loading_overlay.dart     the fade that removes itself
android/app/src/main/
  kotlin/com/lyaideu/app/
    MainActivity.kt                hosts the WebView, the file picker, the
                                   location permission request and the Google
                                   callback App Link
tool/assetlinks/                   assetlinks.json to publish for the App Link
tool/branding/                     the official logo, the generator script and
                                   the icon masters it produces
assets/images/onboarding/          the three onboarding illustrations, WebP
assets/images/onboarding_*.png     their PNG masters, not shipped in the app
assets/images/splash/              the splash's road mark, WebP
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

The same key is also used for **debug** builds whenever the file exists, so a
phone never gets stuck holding an install `flutter run` cannot replace.
Android ties every install to its signing key: a debug-signed run over a
release-signed APK fails with `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, the run
dies, and the app on the phone stays exactly as it was — a stale splash with
no animation, no matter how many times the code is rebuilt. Sharing the key
makes debug and release installs replace each other freely, in both
directions, and it keeps the SHA-1 Google sign-in sees identical under
`flutter run` and in release. Without `key.properties` both build types fall
back to the debug keys and nothing changes.

### This project's upload key

The upload keystore for this checkout is kept outside the repository, at
`C:\Users\boomv\LyaiDeu-signing\upload-keystore.jks`. `android/key.properties`
points at it and holds its passwords; both are ignored by Git. Back the
keystore and that file up together, in two places, before the first upload:
losing the upload key means asking Google Play to reset it, and the Play
App Signing key that Google then holds cannot be recovered by anyone.

Google re-signs the bundle with its own app-signing certificate, so the
installed Play build's SHA-256 is not the upload key's. After the first upload,
copy the "App signing key certificate" SHA-256 from *Release → Setup → App
signing* into `tool/assetlinks/assetlinks.json` as well, or the Google sign-in
App Link falls back to Chrome on Play-installed builds.

## Play Store assets

Everything the store listing needs lives in `tool/play/`:

| File | Purpose |
| --- | --- |
| `play-store-icon-512.png` | 512×512 app icon |
| `play-store-feature-1024x500.png` | 1024×500 feature graphic |
| `generate_feature_graphic.py` | Regenerates the feature graphic from the icon and brand colours |
| `screenshots/01-home.png` … `06-onboarding.png` | Six 1080×1920 (9:16) phone screenshots, captured from the signed release build with no personal data |
| `store-listing.md` | Title, short and full description, review instructions, content-rating and data-safety answers |

The screenshots were taken with the display temporarily set to 1080×1920
(`adb shell wm size 1080x1920`, then `wm size reset`) because Play rejects
anything outside a 2:1 ratio and the device's native 1080×2412 is 2.23:1.

Regenerate the feature graphic with:

```bash
python tool/play/generate_feature_graphic.py
```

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

### First paint

The one exception is the very first paint. The page's own loading state cannot
show before the page exists, so a cold launch used to sit on a blank white
screen for the seconds lyaideu.com takes to arrive — after an animated splash,
a dead white rectangle reads as the app stalling.

`PageSkeleton` covers that gap with grey stand-ins for the homepage's own
regions, in the homepage's own order: header, hero, chips, two product rails,
bottom nav. It is drawn on the site's own white, so the page arriving reads as
the skeleton filling in rather than as a new screen. Nothing on it is text, an
image or a control — fixed-size boxes only, so there is nothing to localise,
nothing to tap, and nothing a screen reader announces.

Three rules keep it honest, and they are why it is not the progress bar back
again:

* **First paint only.** The skeleton dissolves on the first `onPageFinished`
  and never returns — in-site navigations belong to the page's own loading
  state, and flashing a skeleton on every tap would be the app getting in the
  website's way. The one exception is a retry after the offline view, which is
  still a first paint that has never succeeded.
* **No layers left behind.** Like the splash, the overlay fades out and takes
  itself out of the tree (`LoadingOverlay.onFinished`), so nothing keeps
  compositing over the WebView afterwards.
* **Cheap while the WebView is busy.** The shimmer is one repeating controller
  shared by every block, and each block only repaints its own grey — no
  `ShaderMask`, no saveLayers — during the exact seconds the WebView is
  chewing through its first page load. Reduced motion parks the shimmer and
  drops the fade, the same way the splash does.

## Google sign in

Tapping **Sign in with Google** used to land on a Google page with an *empty*
account list and a "Use another account" box, as though the phone had no Google
account on it. It is not a bug in the app and there is no WebView setting that
fixes it, so this section explains what is actually happening and what the app
does about it.

### Why the WebView could never show the accounts

lyaideu.com's Google button is an ordinary server-side OAuth 2.0 authorization
code flow:

```
GET /google_login
  -> 302  Set-Cookie: PHPSESSID=…      (the OAuth `state` is stored in it)
         Location: https://accounts.google.com/o/oauth2/v2/auth?…
                   &prompt=select_account
                   &redirect_uri=https%3A%2F%2Flyaideu.com%2Fgoogle_callback.php
GET /google_callback.php?code=…&state=…
  -> the session is logged in, then redirected to the page that asked for it
```

Google builds the "choose an account" list out of **its own cookies in the
browser profile** (`SID` / `SSID` on `google.com`). Chrome has them. An Android
WebView has a completely separate cookie jar that has never seen Google, so with
no session Google shows nothing and falls straight through to "Use another
account" — the app behaves as if the phone had no Google account on it, and the
user is pushed into typing a new one.

Google deliberately does not enumerate the device's accounts into embedded web
content. No `WebSettings` flag, no cookie, no injected script and no
third-party-cookie switch puts the phone's accounts into that list. The only
component on Android that has them is real Chrome, so real Chrome is where the
account chooser has to happen.

### The hand-off, and why the session still ends up in the app

Chrome and the WebView cannot share cookies, so just opening the flow in Chrome
would sign the user in to lyaideu.com *in Chrome* and leave the app logged out.
The flow is therefore split in half, and each half happens where it belongs:

| | Where | Why |
| --- | --- | --- |
| `GET /google_login?app=1` | **WebView** | its response creates the `PHPSESSID` holding the OAuth `state`; the app marker makes that state end in `.app` |
| `accounts.google.com` chooser | **Chrome Custom Tab** | the only place the phone's Google accounts are listed; one tap signs in |
| `GET /google_callback.php` | **Chrome** | Chrome has no matching `PHPSESSID`, but the `.app` state tells the site this is the app's flow |
| `app_handoff.php` → `com.lyaideu.app://oauth` | **Chrome → app** | the page opens the app by itself, carrying the untouched callback URL |
| the same URL, replayed | **WebView** | it holds the matching `PHPSESSID`, so the server validates the state, exchanges the code and logs the session in — where the rest of the app can see it |

A verified App Link can skip the hand-off page and deliver
`google_callback.php` straight to the app. That is the zero-tap path, but it is
not required: Chrome is allowed to keep a server-side OAuth redirect (a 302) in
the browser, and the hand-off page covers exactly that case. Either way the user
taps an account that is already on the phone once and lands back in the app
signed in.

### What changed

| File | Change |
| --- | --- |
| `lib/src/web/google_sign_in.dart` | Owns the Google hosts, the callback check, the app marker, the browser hand-off and the callback channel |
| `lib/src/web/web_view_page.dart` | Marks `/google_login` as an app flow, opens `accounts.google.com` in a Custom Tab, and replays the callback in the WebView |
| `MainActivity.kt` | Receives either callback carrier — including on a cold start — and forwards it over a `MethodChannel` |
| `AndroidManifest.xml` | A verified App Link for the https callback, a `com.lyaideu.app://oauth` filter for the browser hand-off, and `singleTask` so the existing WebView is the one that finishes the sign-in |
| `tool/assetlinks/assetlinks.json` | The file the website publishes for that App Link to be trusted |
| website: `google_login.php`, `google_callback.php`, `app_handoff.php` | Mark app flows, forward the untouched callback when Chrome has no state, and return it to the app |

The navigation delegate keeps the order it had. `/google_login` is the site's own
page and still stays in the WebView; the app asks for `?app=1` so the website can
tell an app flow from a web login. Only the redirect *out* to Google is taken
away, because that is the page the WebView cannot render. If the hand-off fails
because the device has no browser at all, the navigation is allowed through
rather than stranding the user on a dead button.

### What the website has to publish

The three PHP files above, plus one static file at
**`https://lyaideu.com/.well-known/assetlinks.json`**,
`Content-Type: application/json`, no redirect:

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.lyaideu.app",
      "sha256_cert_fingerprints": [
        "3B:EB:D4:C5:…:DE:A4",
        "72:F9:68:4D:…:DB:70"
      ]
    }
  }
]
```

A ready-made copy is in `tool/assetlinks/`, and `tool/assetlinks/README.md` has
the exact commands for reading the fingerprints out of the debug and upload
keystores. The committed file lists the debug and upload certificates. The Play
App Signing fingerprint has to be added to the same array after the first upload,
because Google re-signs the bundle with its own key.

The App Link is the zero-tap path. If it is not verified — for example on a fresh
Play install before the Play fingerprint is added — the browser keeps the
callback and `app_handoff.php` returns the user to the app with one tap. The app
never depends on the App Link to finish the sign-in.

### The trade-offs, stated plainly

* **The account chooser is Chrome's, not the app's.** It is the only place the
  phone's accounts exist, so the app has nothing to imitate. Its address bar is
  deliberately left visible: it is the one screen in the app that is not
  LyaiDeu's own design, and seeing that the user really is on `accounts.google.com`
  is worth the one line of chrome.
* **The hand-off page opens the app automatically, with a button behind it.**
  The page navigates to `com.lyaideu.app://oauth?url=…` as soon as it loads, so
  choosing an account returns the user to the app with no extra tap. The button
  is always rendered underneath as the fallback: a browser that requires a user
  gesture for that navigation, or one with JavaScript disabled, still completes
  the sign-in. Verified on Chrome 155 / Android 15, where the automatic launch
  happens without a prompt.
* **Cancelling the Custom Tab** returns to the login page, signed out and
  unchanged. Nothing is half-written, because the WebView never left `/login`.
  Cancelling *inside* Google comes back through the hand-off and shows the
  site's normal "cancelled" message.
* **The App Link is scoped to one path.** An unqualified host-only filter would
  pull every lyaideu.com link away from the browser, and an unverified one would
  raise a chooser dialog on each one.
* **The callback URL is validated before it is loaded.** It arrives in an `Intent`
  any installed app is free to send, and the custom scheme is exported to every
  app on the device. `GoogleSignIn.callbackFrom` accepts only the exact https
  callback on the app's own host and path, whether it arrives directly or inside
  `com.lyaideu.app://oauth?url=…`.

## Location

lyaiDeu asks for a position on the checkout map, the profile address form and
phone-number sign-up — all three behind a button the user has just tapped. In a
browser that works. In this app it silently did not, and this section is about
why, and about the two rules that decide who ends up with a position.

### Why it was failing

`navigator.geolocation` does not reach the GPS on its own. The WebView raises
`WebChromeClient.onGeolocationPermissionsShowPrompt` and waits for the host app
to answer it. `webview_flutter_android` installs an **automatic denial** when
nothing has:

```dart
} else {
  // default don't allow
  return callback.invoke(origin, false, false);
}
```

No dialog, no error, no position. Which is why the website's own button ended on
*"Could not get your location. Check the browser permission and try again"* — a
permission that does not exist in a wrapper app.

So `WebViewPage._applyPlatformFeatures` installs a handler:

```dart
await platform.setGeolocationPermissionsPromptCallbacks(
  onShowPrompt: LocationPermissions.respondTo,
);
```

`setGeolocationEnabled` is deliberately left alone: it already defaults to
`true`, and the prompt callback is the decision that actually matters.

### Only the site itself is ever given a position

This is the part with real weight. The WebView renders third-party frames —
the eSewa and Khalti payment forms, the Google map — and they live in the same
origin-aware world as the page. A checkout that handed a customer's location to
the payment provider would be a serious disclosure, and it would be **this app's**
fault rather than the site's, because the app is the one holding the permission.

`LocationPermissions.isOwnSite` matches on the exact origin — `https` plus the
app's own host — and denies everything else. It is tested against the frames the
site really embeds, and against the near-misses that are easy to get wrong:
`https://evil-lyaideu.com`, `https://lyaideu.com.evil.com`,
`https://lyaideu.computer`. None of them inherit the site's trust, because an
attacker who controls one of them can serve any script they like into the
WebView.

The embedded Google map needs none of this: the site passes it coordinates.

### When the question is asked

Twice over, and for two different reasons.

**When the website asks.** That is only after the user has tapped a button on
the checkout map, the address form or phone sign-up that says they want their
location. Nothing is prompted there that the user did not already ask for.

**And once per launch, on top.** If the permission is still not granted,
`AppPermissions.requestOnLaunch` asks again — see
[Permission is asked on every launch](#permission-is-asked-on-every-launch-until-it-is-granted)
for why a refusal no longer ends the conversation, and for why on a first launch
that question now waits until the onboarding is over rather than landing on top
of it. Between them, the two covers mean a user who never opens the checkout
still gets asked, and a user who opens it gets asked exactly when they wanted to
be.

No dialog of the app's own is drawn in either case. The user goes straight from
a tap to the Android system prompt, which is what Chrome does, and it keeps the
app's founding rule true: the app draws nothing over the page. A refusal is
reported by the website itself, in the place the user is already looking.

`ACCESS_FINE_LOCATION` and `ACCESS_COARSE_LOCATION` are declared together
because that is what makes Android 12+ offer the user the precise / approximate
choice. Coarse counts as a grant — an approximate fix still drops the pin in the
right neighbourhood. Asking is skipped entirely when the answer is already
known, so a second tap on the button does not put a dialog in front of a user who
has already given their answer.

The native side is `MainActivity.requestLocation`, using `Activity`'s own
`requestPermissions` rather than a support library, and it answers `false` on
`onDestroy` so a dialog the user walked away from cannot leave the page's
`getCurrentPosition` hanging.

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

## The back button

Back does one of three things, resolved by `WebViewPage.backAction`:

| | Condition | Result |
| --- | --- | --- |
| `history` | the WebView has somewhere to go back to | walk back, exactly as a browser |
| `confirmClose` | no history, and the user is on the home page | ask first — **No** / **Yes** |
| `close` | no history, anywhere else | close the app |

### Closing is `SystemNavigator.pop`, not `Navigator.pop`

This is what the black screen was, and it is worth writing down because the two
calls look interchangeable and are not.

`WebViewPage` is the app's **only** route — it is `MaterialApp.home`, with nothing
pushed on top of it. So when the history ran out, the old code set
`canPop: true` and called `Navigator.pop()`, which popped the last and only route
and left the `Navigator` with nothing to draw. The activity was never finished:
the window stayed up with no page in it, which is a black screen, and pressing
back again did nothing because there was no route left to pop.

```dart
// Before: pops the only route and leaves an empty window behind.
setState(() => _allowPop = true);
Navigator.of(context).pop();

// After: finishes the activity, so the app actually leaves the screen.
SystemNavigator.pop();
```

`PopScope.canPop` is now `false` for the whole app, so the framework never pops
this route on its own. Every back press is answered in
`_WebViewPageState._handleBackPressed` and nowhere else, which is what keeps the
empty-window state from being reachable again rather than merely fixed.

### Why only the home page asks

A back press that still has somewhere to go always takes it, whatever the page.
The site is ordinary pages, so pressing back on a product or the cart expects to
land on the page before it, and interrupting that with a question about closing
the app would be wrong.

So the question only appears at the one press that would otherwise take the user
somewhere they did not ask for — out of the app, from a start page where a
browser tab would simply go nowhere. That is also where Android is least
informative: it closes an activity the moment its history is empty, so without
the question the home page and "the app is gone" would be one gesture.

`WebViewPage.isHomePage` treats `/`, `/index`, `/index.php` and a search query on
any of them as the home page, because a search result is still the page the user
opened the app on. A lookalike host never counts, or back on it would close the
app instead of navigating.

`WebViewPage.confirmCloseOnHomePage` is `true`; it is the one flag that takes
this back to the bare Android behaviour.

### Dismissing the dialog means No

Tapping the barrier or pressing back on the dialog returns `null`, and
`CloseConfirmDialog.ask` reads that as **No**. Anything else would make a stray
back press close the app, which is the single thing the dialog exists to
prevent.

### The dialog is deliberately compact

The stock `AlertDialog` is built for a dialog that has something to say — a
title, a paragraph and up to three actions, each with generous padding and a
48 px action band. Stacked on the one short sentence this needs, that measured
**188 px tall** and read as a slab: a large bold heading, the sentence again
underneath it, and two buttons floating far below.

Every part is trimmed rather than the widget replaced, so the framework's focus
handling, barrier, dismissal and Material shape are all kept:

| | Material default | Here |
| --- | --- | --- |
| Title | `titleLarge`, its own 24 px band | dropped; the sentence is the whole message |
| Text | `bodyLarge` | `bodyMedium` |
| Content padding | 24 px all round | 20 px sides, 20 px top, 0 before the buttons |
| Actions | 24 px band, 8 px above | flush under the text, 4 px below |
| Buttons | 40 px tall, **64 px min width** | 40 px tall, **min width dropped** so each hugs its label |
| Inset | 40 px sides | 48 px sides |

That takes it to **91 px**, less than half, and the text starts 20 px from the
edge. The 64 px minimum button width is the one that did the most for the
*look*: it is why "No" and "Yes" sat with a gap of empty button between them.

Touch targets are deliberately **not** shrunk further. 40 px is the Material
minimum for a comfortable tap target, and `padding` is kept at the default 12 px
so the labels do not clip at large text scales. `compact` here means less
padding and no duplicated heading — not harder to press.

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

## Onboarding

Three screens, shown once, before the website. They exist to explain what
LyaiDeu delivers to someone opening the app for the first time; after that the
app goes straight to lyaideu.com.

### What decides

`AppEntryGate` (`lib/src/app_entry_gate.dart`) is the whole of the routing. It
reads one boolean from `SharedPreferences` and builds one of two screens. Two
rules matter:

* **The WebView is not built until onboarding is over.** It is not behind the
  onboarding with a transparent page in front of it; it is not in the tree at
  all. So nothing is fetched, no cookie jar is touched and no platform view is
  created while the onboarding is up, and the WebView is constructed exactly
  once, on the launch that needs it.
* **The flag is written before the answer changes.** Skip and Get Started are
  both wired to one handler, which writes `hasCompletedOnboarding` and *then*
  swaps the screen. A second press, or one that lands while the write is still
  in flight, does nothing.

`NotificationCenter` outlives this: a notification tapped while the onboarding is
still up is held by `open` and delivered once the WebView attaches, exactly as
it already was for a cold start.

### Why a blank white frame

Reading the flag is one platform round trip. That gap is filled with
`AppTheme.surface`, which is the same white the WebView paints while
lyaideu.com loads. The handover is therefore invisible, and the onboarding's own
background being white rather than tinted is what makes the last slide → website
transition not a colour change.

This frame is almost never seen. `SplashScreen` is in front of it for the first
1500 ms of every launch — see [Splash](#splash) — but it is still what gets
painted behind it, and painting it in the page's own white rather than the
splash's orange is what keeps the exit from being a colour change as well.

### Why the read cannot strand anyone

`OnboardingStatus.isComplete` answers `false` when the store cannot be read, and
`markComplete` swallows its own failures. Both errors are logged rather than
hidden. The chosen direction costs one pass through three screens; the other
direction skips the onboarding for good for someone who has never seen it.

Nothing else is written. The WebView's cookies and DOM storage belong to the
WebView and the rest of the preferences belong to the notification code — one
key cannot touch either.

### The illustrations

`assets/images/onboarding/*.webp`, three files at 1122 x 1402, which is why they
are all the same visual scale and why `pubspec.yaml` can declare the directory
rather than name them. The PNG masters sit one directory up and are
deliberately **not** declared: ~5.8 MB of artwork the app never draws.

Decoding is where the memory is, not the bundle. A 1122 x 1402 image is 6.3 MB as
RGBA and there are three of them, so `OnboardingIllustration` passes `cacheWidth`
and lets `ResizeImage` scale during decode rather than allocate the full bitmap.
`BoxFit.contain` inside a shared `AspectRatio` is what keeps `cover` from
cropping the rider on slide one or the phone on slide three, and a file that is
missing from the bundle degrades to a tinted panel of the right size rather than
a broken page.

### Motion

Short, once, and skippable. The illustration and the copy fade and rise in on
first arrival only, so coming back to a slide is instant. The entrance is
started from `ScrollUpdateNotification` during a swipe — which is dispatched for
a drag but **not** for a driven scroll — and from the Next button, the
pagination dots and the back button directly. `MediaQuery.disableAnimationsOf`
is honoured: with reduced motion the content is simply there.

### Layout

`LayoutBuilder` plus `Expanded`/`Flexible`, and a scroll view as a safety net on
the copy alone so a large system font can scroll instead of overflowing. Tested
at 320 x 480 with the font at 1.8x, at 360 x 560, and at 1024 x 700, where the
copy is capped at 460 dp rather than run across the whole width.

### What it does not say

The copy claims only what the service does: you order, you can follow it, it
arrives. No delivery time, no guarantee, no coverage beyond what the website
states. There is no age gate, and there should not be one — soft drinks, water,
juice and coffee are ordinary products. If legally restricted products are ever
sold, that belongs in their own category and purchase flow with whatever
verification the law requires, not in front of the app.

### What comes after it

Getting Started and Skip are the end of the onboarding, not the end of the entry
flow. The notification and location questions follow, asked by the same gate
that decided which screen to show, once the website is on screen. See
[Permission is asked on every launch](#permission-is-asked-on-every-launch-until-it-is-granted).

This ordering is the point of putting them there. A first launch used to open
with two system dialogs stacked on the onboarding, asking someone who had not
read a single word about LyaiDeu whether it could interrupt them and where they
were. Now they see the app, the site loads behind the question, and the answer
is about something on screen.

## Splash

Android paints its own launch window before Flutter exists: `brand_primary` with
the road mark in the middle, from `android/.../res/drawable/launch_background.xml`.
`SplashScreen` picks that window up and keeps it. Same orange, same mark, same
160 dp box — and then, underneath the road, the name writes itself out one letter
at a time, and the whole lockup dissolves to reveal lyaideu.com. A second and a
half, and the user is on the site — long enough to actually see the name being
spelled out, short enough that nobody waits on it.

### Why it is a wrapper and not a screen

`SplashScreen` takes a `child` and draws *over* it. `AppEntryGate` is built from
the very first frame, so the WebView exists and lyaideu.com starts loading while
the lockup is still arriving.

That is the entire design, and it is why the splash costs no loading time at
all: the DNS lookup, the TLS handshake and the first paint of the page all happen
underneath the animation, and by the time the splash leaves, the site is usually
already there. The alternative — showing the splash, then building the WebView —
would add about a second to the startup of an app that is nothing but a wrapper
around one website.

The other half of it is that nothing is awaited against the page. The splash
leaves on its own clock. A splash that waited for a slow network would sit there
looking finished, holding a user who has already decided the app is hung.

### Why the road does not fade in

This is the one that took the longest to get right, and it is worth stating
because the obvious implementation is wrong.

The mark was originally faded and scaled up from nothing, which looks good in
isolation and looks like a **blink** in the app. Android has *already drawn this
exact road, on this exact orange, at this exact 160 dp* by the time Flutter
takes over — so fading it in means the road goes from fully visible, to absent
for one frame, to visible again. Every launch, forever.

So the road is at full strength from the first frame and never moves at all. It
is a static image: no fade, no scale. The entrance belongs to the name
underneath it, which is what the name being the point of the screen is for. The
hand-off reads as *the same road, and now it has a name*.

### What moves, and when

Everything runs off **one** `AnimationController` with intervals of it, the same
way the onboarding gives each slide its own phase of the page's entrance. The
letters are intervals of it and so is the exit fade, which means nothing can
drift out of step with anything else and there is one controller to dispose of
rather than one per letter.

| | |
| --- | --- |
| The road | Static. It was already on screen before Flutter existed |
| The letters | 150 ms onward, 480 ms each, **90 ms apart** |
| The exit | 1200 – 1500 ms: a straight 300 ms fade over the page |

The last letter lands at 1170 ms and the fade starts at 1200 ms: the screen
starts leaving the moment the lockup is finished, with nothing held and nothing
looped in between.

The 90 ms stagger is about eleven frames at 120 Hz and five or six at 60 — slow
enough that the spelling-out reads as an event rather than a flicker, fast
enough that the word is together in about half a second. That is the difference
between reading the word being *spelled* and the word appearing.

The letters are separate `Text` widgets because Flutter has no per-glyph
animation. What that costs is the kerning of a single run — at this size in a
weight this heavy the pairs in `LyaiDeu` do not need it, and
`SplashStyle.wordmarkGap` stands in for the tracking a single `Text` would have
applied.

### Why there is no sheen

There used to be one: a `ShaderMask` travelling a band of white across an
off-white wordmark. It looked good and it ran badly.

A `ShaderMask` is a saveLayer, rebuilt over text every frame — and it ran
through the exact second a WebView is starting up underneath the splash, on
phones where the GPU was already busy. That is what dropped frames looked like:
the lag was never the letters, it was the shine. So the shine went, and with
nothing left for the wordmark to be brighter *than*, the wordmark went pure
white to match the road beside it.

The same pass took out the looping idle drift (two full-screen radial gradients
repainted every frame for the whole life of the splash) and the exit scale.
What is left is seven cheap fade-and-rise letters and one straight fade-out,
which is everything a quick splash needs and nothing a low-end phone will
stutter on. `splash_screen_test.dart` pins it: no `ShaderMask`, no
`ScaleTransition` and no `AnimatedBuilder` anywhere inside the lockup.

### The light

A flat fill of the brand orange would match the native launch window exactly,
which is the point, and it would also be a dead rectangle for most of a second.
`SplashBackdrop` paints the same orange and then two radial gradients on top of
it, once: a wide warm highlight behind the lockup, and a deeper pool in the far
corner so there is always somewhere for the field to be darkest. They are
painted rather than composited from gradient widgets because a gradient over a
solid colour is the same thing with a saveLayer and a shader cache attached —
and, crucially, the painter has no `repaint` listenable, so the picture is drawn
a single time and cached for the life of the splash.

There used to be drift here too, for slow connections. There is no slow
connection any more as far as the splash is concerned: it is gone in a second
and a half whether the site is ready or not, so there is nothing to keep
alive-looking.

### How long it stays

`SplashStyle.duration` is 1500 ms, and that is the whole show — entrance and
exit together, on one controller. The last letter lands at 1170 ms, the fade
takes the final 300, and there is no hold after the entrance and no looping
idle after it. A splash that has finished assembling and then sits there
breathing is a splash wasting the user's time on purpose.

The one controller is also the whole timing mechanism: no `Stopwatch`, no
`Future.delayed`, nothing wall-clock in the animated path. When the controller's
`forward()` completes, the exit fade has played and the screen is dissolved.

### Reduced motion

`MediaQuery.disableAnimationsOf` is honoured, and honoured completely: the
controller is parked where the entrance is over and the exit has not started, so
the finished lockup is simply there on the first frame, and there is no fade on
the way out either — a cross-fade *is* motion, and doing it halfway is not
honouring anything.

The hold drops to 300 ms, which is `SplashStyle.reducedMinimum`. A static splash
that sits there is worse than no splash at all, so it is cut to just long enough
to cover the engine's own startup.

### Accessibility

The lockup is announced as **one** node labelled `LyaiDeu`. Seven separately
animating `Text` widgets would otherwise be seven nodes, and a screen reader
would read out "L. y. a. i. D. e. u." — which is both useless and, on a screen
that lasts barely a second, actively annoying.

The splash sits under an `IgnorePointer`, because it covers a page that is still
loading and a tap that fell through would land on a WebView with no page in it.
`ignoringSemantics` is deliberately *not* set on it: since Flutter 3.8 an
`IgnorePointer` with `ignoring: true` only blocks semantics *actions* and leaves
the subtree readable, which is exactly what a splash wants — not pressable, still
announced.

The exit is a `FadeTransition` driven by a `Tween` from 1 to 0, which reads as
opacity 1 at the *start* — and that direction is load-bearing. Wired the other
way round, the fade sits at 0 while the splash is on screen, and
`RenderAnimatedOpacity` drops the semantics of everything under it while it is
there. That was a real bug once: the splash was invisible to a screen reader for
as long as it was **on** screen, and audible only while it was fading away.
Going 1 to 0 keeps the lockup present to the eye and to TalkBack for exactly as
long as it is visible.

### The artwork

`assets/images/splash/splash_mark.webp` is 512 × 512, lossless, and is written by
`tool/branding/generate_icons.py` from the same `tool/branding/splash_mark.png`
master as the per-density Android copies — so the road the animation draws cannot
drift away from the road the native launch window draws over the same orange.

512 px because that is 160 dp at 3x, the densest phone the app runs on, with a
little room to spare; the decoded bitmap is 1 MB rather than the 1.6 MB the
640 px master would be. Lossless because it is flat white on a transparent field
with a hard edge, and there is nothing to trade against: a lossy pass would
fringe the road against the orange it sits on.

The colour is `AppTheme.primary` **by reference**, not as a literal. It has to
agree with `brand_primary` in `android/.../res/values/colors.xml` and with
`BRAND` in `generate_icons.py`, because the native window and the Flutter splash
are the same orange on consecutive frames. See [Branding](#branding).

### The font

The name is set in Poppins ExtraBold, bundled in `assets/fonts/` under the Open
Font License and registered in `pubspec.yaml` at exactly weight 800, so the
engine loads the drawn face. It is used nowhere else: everything else inherits
the system Roboto from the theme, and the splash is the only screen with a
wordmark to set.

The letters also set `decoration: none` explicitly, and the lockup sits inside
a transparent `Material` — and both halves exist because of a real shipped bug.
The splash overlay has no `Scaffold`, so without either of them the wordmark
inherits `MaterialApp`'s fallback text style, whose yellow double underline
(`debugLabel: 'fallback style; consider putting your text in a Material'`)
printed under every letter on every device. `splash_screen_test.dart` asserts
both the face and the absent decoration, and the ambient style the `Material`
provides.

### What it costs

One `Image` of 512 × 512 and one decoded RGBA bitmap of about 1 MB, for a second
and a half. There is no font, no dependency, no shader layer and nothing that
survives the splash: when it finishes, `SplashScreen` takes its layer out of the
`Stack` and builds nothing at all. A splash left in the tree as a transparent
layer over the WebView is a layer the platform has to keep compositing for the
life of the app, over content that animates at the display's refresh rate.

### Debug builds

Judge the splash in profile or release mode, not under `flutter run`. A debug
startup presents a handful of brutally janky frames — measured on a real phone:
59 frames over eight seconds with a p99 of 850 ms, against 269 frames in
release — because JIT compilation, uncompiled shaders, image decoding, the
WebView and every plugin all pile onto the first second at once. A time-based
animation unfolds over however many frames actually present, so 1.5 s of splash
can come out as three static images: road, maybe a flash of text, website.
Release presents a frame per 8 ms and the same code plays smoothly.

If the phone does not change at all no matter how often `flutter run` is
repeated — same splash, same behaviour, as if the new code never arrived — the
run itself is failing to replace the app (the console says
`INSTALL_FAILED_UPDATE_INCOMPATIBLE`: the installed APK and the new build are
signed with different keys). Debug builds share the release key whenever
`android/key.properties` exists precisely so this cannot strand a phone on a
stale install; see [Release signing](#release-signing).

The one thing the code does to help both modes is warming the mark into the
image cache before the letters need it (`_precacheMark`, fire-and-forget), so
the decode never pops in halfway through the spelling on a slow device.

## Notifications

There are **two** notification systems in this app, and they do different jobs.
The one described first is the older one; the second is what actually tells a
customer their order moved.

| | What it is | What delivers it |
|---|---|---|
| **Push** | OneSignal SDK | lyaideu.com, calling OneSignal when an order moves |
| **Live order feed** | The website's own `notifications` table | The app, polling it every 5 seconds |

### Why there are two, and which one you actually receive

The feed is what the app *shows*. Push is what *reaches* you when the app is
closed. They are not alternatives, and neither replaces the other.

The app is a WebView. Its notification logic is Dart running inside the app
process, polling `api/notifications.php` every five seconds. **Swipe the app out
of your recent apps and Android kills the process — the polling stops, so
nothing is posted.** Reopen it, the first poll finds the rows it missed, and they
appear. That is not a bug in the notification code; it is the consequence of the
trigger living in the process that the swipe destroys.

Push is the part that survives that. It is delivered by Google's servers (FCM)
to a device with no app process running, which is the only thing that can do it.

Together they cover each other:

* **App closed** — push delivers. The user is told within a moment.
* **App open** — either path delivers, but never both. See "No double
  notifications" below.

#### How a push reaches the right person

The app never has a login of its own; it signs in on lyaideu.com inside the
WebView. So the identity it hands to OneSignal is the account id the server
already knows, taken from the very session the feed was read with:

1. `api/notifications.php` returns `user_id` alongside `unread` and `items` —
   the same identity the caller already proved by holding the session cookie, so
   it exposes nothing that was not already being served to that browser.
2. The app calls `OneSignal.login('user_128')` on every successful poll.
3. `lyaideu_notify()` sends to `include_aliases: { external_id: ["user_128"] }`.

Both sides derive that string the same way — `user_` plus the numeric account id
— from `lyaideu_push_external_id()` on the server and `OneSignalService.externalIdFor()`
in the app. **If they ever diverge, customers silently stop receiving pushes and
nothing reports an error**, which is why the format lives in exactly one place on
each side.

Sign-out reports `user_id: 0`, and the app calls `OneSignal.logout()`. Without
that, a shared phone would keep announcing the previous customer's deliveries.

#### Uploading the server side

Two files change, and both are safe to upload in any order:

| File | Change |
|---|---|
| `site_config.php` | `lyaideu_notify()` sends the push; adds the `pushed` column |
| `api/notifications.php` | returns `user_id` and `pushed` |
| `push_config.php` | **new, gitignored** — holds the REST API key |

`push_config.php` is gitignored because the key in it is a live credential. Note
that `sms_config.php` and `google_config.php` hold real secrets and are *not*
gitignored; they are committed. Worth fixing separately.

`push_config.php` is loaded lazily and behind a `defined()` check, so a
deployment that has not uploaded it yet behaves exactly as it did before push
existed, rather than fataling on every order update.

#### Using your own notification sound

The sound lives at:

```
android/app/src/main/res/raw/lyaideu_notification.wav
```

It is an **Android raw resource**, not a Flutter `assets/` entry, and that is
not a style choice. A channel names its sound as a resource compiled into the
APK — `android.resource://<package>/raw/lyaideu_notification` — so an asset
listed in `pubspec.yaml`, which is unpacked at runtime, could never be attached
to one. `flutter_local_notifications` takes the filename *without* the
extension: `RawResourceAndroidNotificationSound('lyaideu_notification')`.

Requirements, all of which the resource compiler or Android will reject:

| | |
|---|---|
| Filename | lowercase letters, digits, underscores only — no hyphens, no capitals |
| Format | PCM WAV. An MP3 renamed `.wav` is rejected |
| Channels | mono or stereo |
| Sample rate | 44,100 Hz |
| Bit depth | 16-bit |
| Length | under ~2 s |

`default` is the one name to watch for here beyond the obvious: it is a reserved
Java keyword, so a file called `default.wav` fails the build with *"default is
not a valid resource name"* rather than being quietly ignored. `lyaideu_notification`
is safe.

The name is repeated in three places that must agree, which is why it is a
constant rather than a string written inline:

* `LocalNotifications.notificationSound` in the app
* `ONESIGNAL_ANDROID_SOUND` in `push_config.php`, for pushes
* the **sound** on the OneSignal dashboard channel

#### How a push reaches the app's own channel

This is the part that makes a push *sound and pop up*, and OneSignal has two
different fields for it. Choosing the wrong one is why a push could arrive
without the custom sound and without a banner while looking completely healthy.

| Field | Addresses | Result on the device |
|---|---|---|
| `android_channel_id` | a channel the **dashboard** owns | OneSignal copies it to `OS_<uuid>` with the dashboard's importance and sound, locked at creation |
| `existing_android_channel_id` | a channel the **app** creates | the app's own channel, no copy — the app's sound and `Importance.max` used as they are |

The app creates `lyaideu_order_updates_v4` with the custom sound and
`Importance.max`, so addressing that id directly is all it takes. Measured on a
real device, the same message:

* via `android_channel_id` → importance 3, shade entry, no banner, wrong sound
* via `existing_android_channel_id` → importance 5, heads-up, the app's sound

No `android_sound` is sent alongside it. The channel already owns the sound, and
asking for one in the payload is what produced a second, soundless channel in
the first place.

Two failures worth remembering, because both look like a misconfigured sound
rather than a misrouted message:

* **An inline `channel` object** is accepted by the REST API with HTTP 200, so
  it appears to work, but it is ignored on delivery and the notification lands on
  `fcm_fallback_notification_channel` with `sound=null`.
* **A rejected send retries without a channel** and therefore *succeeds*, so the
  customer gets a silent notification rather than an error. The tell is the send
  taking twice as long, and a `[push]` line in the error log.

When the sound or importance changes, bump `channelVersion` in the app and
`ONESIGNAL_ANDROID_CHANNEL` on the server together — a new id is the only way to
change anything Android fixes at creation.

A mismatch does not throw. The notification appears and makes no sound, and the
app looks perfectly healthy — which is why `notification_sound_test.dart` reads
the actual file off disk and walks its chunk list, rather than testing the
constant against itself. Walking the chunks rather than reading fixed offsets
matters: a WAV written by most editors carries a `LIST` metadata chunk between
`fmt ` and `data`, and anything reading the audio length at byte 40 concludes a
perfectly good file is 0.00 s long.

#### Changing the sound: bump the channel version

Android fixes a channel's sound and importance **when the channel is created**.
`createNotificationChannel` on an existing channel updates only its name and
description, so a new sound cannot reach a device that already has the channel.

The obvious remedy — delete the channel and create it again under the same id —
**does not work, and fails quietly**. The platform retains a deleted channel for
about a week so a user who changes their mind gets their settings back, and
recreating that id resurrects the *old* settings. This was diagnosed on a real
device, where the channel still reported `mSound=content://settings/system/notification_sound`
immediately after a delete-then-create cycle that had certainly run.

So the channel ids carry a version suffix:

```dart
static const String channelVersion = 'v4';
static const String orderChannelId  = 'lyaideu_order_updates_$channelVersion';
static const String deliveryChannelId = 'lyaideu_delivery_$channelVersion';
```

**To use a different sound: bump `channelVersion` to the next version, and make
the same change to `ONESIGNAL_ANDROID_CHANNEL` in `push_config.php`.** The new
id is a channel Android has never seen, so the sound applies on first creation.
(The jump to `v4` was not a new sound but a missing file: release builds were
shipping without `res/raw/lyaideu_notification` at all — see below — and the
`v3` channels on existing installs point at a sound that does not resolve, so
they needed replacing exactly like a changed sound would.)

Every id ever used stays in `supersededChannelIds` permanently;
`_deleteSupersededChannels` removes them once, guarded by `soundMigrationKey`.
Anything left out of that list stays in the customer's notification settings
forever as a row that can never fire.

#### Release builds must keep the sound file

`R8` and the resource shrinker run on release builds, and they remove what
nothing in Java, Kotlin or XML names. The sound is reached only through the
Dart string `LocalNotifications.notificationSound`, which the plugin resolves
with `Resources.getIdentifier` at runtime — to the shrinker that is an unused
file. So release builds shipped without it while debug builds, which are never
shrunk, kept playing it: notifications arrived and made no sound of their own,
with no error anywhere.

`android/app/src/main/res/raw/keep.xml` names `@raw/lyaideu_notification`
explicitly, alongside the identical files OneSignal and Firebase ship for their
own resources. `notification_sound_test.dart` asserts the rule names the actual
sound, so removing either half fails loudly instead of shipping silently.

#### Making it pop up, not just sit in the shade

An order update that arrives silently is barely better than one that never
arrives: the customer sees the icon in the shade and nothing else happens.

On Android that is decided by the **channel importance**, and importance below
`HIGH` means no heads-up banner at all. Every push therefore carries
`priority: 10`, which OneSignal's Android SDK maps to a high-importance channel
(`NotificationPriorityMapper.toAndroidImportance`, where 10 is the high
threshold) plus `android_sound` so the banner is heard as well as seen.

This is set on **both** paths — including the retry below that drops the channel
id — because that retry is the path actually being taken today.

#### One one-time step in the OneSignal dashboard

Push naming the channel `lyaideu_order_updates` is **rejected** until that
channel exists in the dashboard — OneSignal only accepts a channel id it knows.
The channels API that would let the server create it returns 404 for this key.

So `lyaideu_push_send()` asks for the channel, and on that one specific error
retries once without it. Push works from the moment the files are uploaded, and
once the channel exists the retry stops being taken and every push lands on the
app's own max-importance, heads-up channel with the sound users already know.

To create it: OneSignal dashboard → **Messaging → Channels → Add Channel**, id
`lyaideu_order_updates`, importance **High** / user-visible name *Order updates*.
It must match `ONESIGNAL_ANDROID_CHANNEL` in `push_config.php` and
`LocalNotifications.orderChannelId` in the app.

> **Do this step for installs that are already on customers' phones.**
>
> Android fixes a channel's importance the first time it is created and refuses
> to raise it afterwards. A device that has been receiving pushes on OneSignal's
> own fallback channel has already fixed that channel at a low importance, and
> `priority: 10` cannot lift it.
>
> Naming `lyaideu_order_updates` sidesteps that entirely: the app already creates
> that channel at `Importance.max` on first launch, so it exists on every
> existing install and is already high enough. Creating it in the dashboard is
> what lets the server ask for it.

Until then, pushes land on OneSignal's default channel. They still arrive and
still pop up — that is what `priority: 10` fixes — but the banner belongs to
OneSignal's channel rather than the app's own.

#### No double notifications

When the app happens to be open, both paths see the same row. The server marks
the row `pushed = 1` **only when OneSignal actually accepted the message**, and
the app keeps its hands off any row that carries it.

That covers two things, because there were two duplicates:

* the **one-off alerts**, skipped in `_announce`;
* the **ongoing banner**, which is taken *down* rather than merely not posted.
  That matters more than it looks: it is undismissable and outlives the app, so
  one posted before push caught up would sit in the shade forever beside the
  push, still describing a stage the customer had already been told about.

The banner returns **by itself** the moment a row arrives that push could not
deliver, so a OneSignal outage puts the app back on its own two feet instead of
leaving a customer with nothing. Push is a shortcut, never the only path.

#### Tapping a push opens the order, not just the app

A link can reach a tapped notification in more than one place, and they are not
interchangeable — they come from different fields of the OneSignal dashboard and
from different senders:

| Where it came from | Where the app reads it |
|---|---|
| **URL** field on a dashboard message | `result.url`, then `notification.launchUrl` |
| This app's own server | `additionalData['link']` |
| A custom field on a dashboard message | `additionalData['url']` |

All four are tried, most specific first. Reading only the first would make taps
work for the messages this app sends and silently do nothing for the ones an
administrator composed by hand — which looks exactly like the feature not
working at all.

Every link is resolved against `AppConfig.homeUrl` before use:

```dart
final resolved = Uri.parse(AppConfig.homeUrl).resolve(link);
```

The server stores the site's own **relative** link (`orders?id=12`), and a
relative Uri handed to `loadRequest` resolves against nothing and quietly does
nothing. This is the same thing `OrderNotification.target` does, so both paths
open the same page for the same row.

Where it opens depends on where it points:

* **lyaideu.com** → inside the app, through `NotificationCenter.open`, which
  holds the URL until the WebView attaches. A cold start from the lock screen is
  the ordinary case, not the corner one.
* **anything else** → handed to the operating system, exactly as the same link
  tapped inside a page would be. A notification may legitimately point at
  Instagram or a blog post, and swallowing that into a WebView that cannot
  render it would be worse than opening it.

`LinkPolicy.isSite` answers that, and is deliberately narrower than
`LinkPolicy.isExternal`: inside the WebView an unknown host is already a dead
end, but a push link to one has to reach a browser. It requires a `.` before the
domain, so `notlyaideu.com` and `lyaideu.com.example.org` are correctly treated
as strangers.

#### Why the manifest has `com.onesignal.suppressLaunchURLs`

Left alone, the OneSignal SDK starts an intent for whatever URL a message
carries, so a link to lyaideu.com opens the customer's **browser beside the
app** instead of the app showing the page. That meta-data suppresses it so the
tap reaches the app, which then decides where the link belongs.

The trade-off is deliberate and worth knowing: if the OneSignal SDK ever fails
to initialise — logged as `Push notifications could not be started` — a tapped
link then opens nothing at all, where it would previously have opened a browser.
The listener attaches as soon as the SDK is ready and the SDK buffers clicks
until one exists, so the window is a fraction of a launch; but a silent SDK
failure is now a silent dead tap rather than an unwanted browser tab.

Only dashboard messages that set a **URL** are affected. This app's own order
pushes carry the link in `data` and never had a launch URL for the SDK to open,
which is why in-app taps already worked before this flag existed.

#### What push does not do

The **ongoing, undismissable** order notification stands down whenever the push
has actually delivered the step — see [No double notifications](#no-double-notifications).
It still exists, and still comes back on its own for any row push could not
deliver, but while push is working the customer sees one notification per order
step rather than two.

What push still cannot do is *replace* it: `ongoing: true` is a local flag
`flutter_local_notifications` sets, and a OneSignal-delivered notification cannot
carry it. So a customer who closes the app gets one ordinary notification per
step, and the persistent undismissable banner returns when they next open the
app.

#### Testing it

A push is only really tested by the app being closed:

1. Sign in, place an order.
2. Swipe the app out of your recent apps.
3. Move the order on from the vendor or rider dashboard.
4. The notification should arrive on a phone that is not running the app.

If it does not, read `error_log` for `[push]` lines — every rejection is logged
with OneSignal's own response, so the cause is legible rather than a guess.

### Live order notifications

These are the ones a customer actually experiences. They behave exactly like the
bell on lyaideu.com, because they read the same rows from the same table.

#### The website is the source, not a copy of it

`js/notify.js` on lyaideu.com already writes nothing and reads everything: the
site's PHP inserts a row into `notifications` on every order step, and the site's
own JavaScript polls `api/notifications.php` for them. The app polls that same
endpoint instead of maintaining its own copy, so there is no second source of
truth to drift and no message to word twice.

The app signs in on lyaideu.com inside a WebView and never sees a password or a
token, so `NotificationApi` reads the feed with the **WebView's own cookie jar** —
the same `PHPSESSID` the site's PHP session is keyed on. That is why signing in
on the website signs the app in, signing out signs it out, and no server-side
change was needed to authenticate. The cookies are re-read on every poll rather
than cached, because the jar changes underneath the app: the Google callback sets
it mid-session, and the site's own "stay logged in" cookie can restore or clear
it.

Polling starts on the WebView's first page load rather than at launch, because
until the site has been visited the jar holds no session and every poll would
come back empty.

#### Uploading this change to lyaideu.com is required

The app needs to know whether an order is still in flight, and the feed did not
say so. `api/notifications.php` has been changed to add **one additive field**:

```json
{ "id": 91, "order_id": 128, "message": "...", "link": "orders?id=128",
  "is_read": 0, "created_ts": 1767225600,
  "order_status": "Out for delivery" }
```

It is fetched in a **separate query** rather than joined onto the feed query, so:

* the feed query the website's own `notify.js` runs is byte for byte unchanged;
* a missing or renamed `orders` table cannot take the feed down — that block
  catches its own failure and reports an empty status;
* `notify.js` ignores any key it does not know, so the bell on the website
  behaves exactly as before.

**Upload that file to lyaideu.com before shipping the app.** Until you do, every
order reads as "status unknown", which the app deliberately treats as *not* live —
it will never hold an undismissable notification over a value it did not
receive. The app falls back to plain one-off alerts and logs one line to logcat
saying so:

```
Notification feed carries no order_status. Live order tracking and the
undismissable notification are inactive until the updated
api/notifications.php is uploaded to lyaideu.com.
```

#### "The user cannot clear it until it is delivered"

This is the whole point of reading `order_status` instead of guessing from the
message text. While the server reports any order in flight — `Pending`,
`Accepted`, `Preparing`, `Ready for pickup` or `Out for delivery` — the app:

* keeps an **ongoing** system notification posted with `ongoing: true`, which
  Android refuses to let a swipe remove;
* rewrites that same notification on every step rather than stacking a new one,
  so the shade shows one truthful line instead of seven stale ones;
* **never marks anything as read on its own**, so the website's own bell inside
  the page keeps showing its unread count and keeps withholding "Mark all read"
  for as long as the order is in flight.

The moment the server reports `Delivered` or `Cancelled`, the lock releases
itself: the ongoing notification is cancelled, and the website's bell becomes
clearable again because it is the same row with the same `is_read`. An
undismissable notification is only acceptable if its removal is automatic and
truthful.

There is **no in-app notification UI at all** — no banner, no overlay, no bell
of the app's own. Order updates reach the user through the system notification,
and the in-app list is the bell that lyaideu.com already draws inside the page,
over the same rows. That keeps the app's founding rule true: the website owns
the entire screen, and nothing this app draws can sit on top of it or change how
the page lays out.

Guards on that rule, each because its absence produces a specific wrong answer:

* **Unknown is not live.** A missing or unrecognised status must never be read
  as "still going", or an older server would hold an undismissable notification
  over the screen forever.
* **A failed poll is not an empty feed.** A dropped connection returns `null`
  and changes nothing. If it returned an empty feed, a tunnel would look
  identical to "your order is over" and would wipe a live delivery off screen.
* **A day of silence is not a live order.** An order with no row for 24 hours is
  abandoned, and holding the feed open for it helps nobody. Every real step
  writes a row and resets the window, so a slow delivery is never cut off — only
  silence is. The window is measured from the **newest** live row, so a quiet
  second order cannot release the lock on a moving one.
* **Multiple orders are tracked separately**, deduped by order id.

#### What the user sees

#### What the user sees

Only the system notification, and the website's own bell.

* An ongoing notification that cannot be swiped away, titled
  `Order #128 · On the way` and carrying the website's own sentence, rewritten
  on every step rather than stacked.
* A heads-up banner and a sound as each step lands, because the channel is
  created at `Importance.max`.
* Tapping it opens that order in the WebView. A tap that cold-starts the app
  lands before any page exists, so the URL is held until the WebView registers
  a navigation handler rather than being dropped.
* `Delivered` or `Cancelled` takes the notification down by itself, and posts a
  short confirmation instead.
* The in-app list is the bell lyaideu.com already draws inside the page, reading
  the same rows — so nothing this app draws can sit on top of the website or
  change how it lays out.

#### What it does not do

This is a poll, not a push. It runs while the app's process lives, and it cannot
post a notification to a phone whose app has been force-stopped or whose OS has
killed the process in the background. Making that work would mean a server-side
OneSignal call inside `lyaideu_notify()` — a real change to lyaideu.com, and one
that would have to be reconciled with this feed rather than replace it. Until
then the app polls on launch and again the instant it is resumed from the
background, and the website's own bell remains the always-on path.

#### Files

```
lib/src/notifications/
  order_notification.dart       a row, and OrderStage (Pending → Delivered)
  notification_api.dart         the feed over HTTP, with the WebView's cookies
  local_notifications.dart      flutter_local_notifications; the ongoing post
  notification_center.dart      polling, the lock, and when to alert
```

`NotificationCenter` draws nothing. It is the whole notification feature's logic
and it has no widget at all, which is what lets it be tested with no WebView, no
cookie jar, no server and no Android. Its feed reader, its mark-as-read writers
and its `LocalNotificationPresenter` are all constructor arguments. See
`notification_center_test.dart`.

---

## Push notifications (OneSignal)

Push notifications go through [OneSignal](https://onesignal.com/), pinned to
`onesignal_flutter` **5.5.2** — the Flutter SDK's stable channel. The App ID
lives in `AppConfig.oneSignalAppId`; it is not a secret, because it ships
inside the binary and the only credential that stays out of the app is the REST
API key, which this app never needs because it never sends anything itself.

**Nothing sends a push today.** lyaideu.com contains no reference to the
OneSignal API, so the SDK registers the device and then has nothing to deliver.
What the user actually receives is the live order feed above, which is driven by
the website's database rather than by a push server. This section is kept
because the integration is real and correct, and because turning it on is a
server-side change rather than an app-side one.

### One file owns the SDK

`lib/src/notifications/one_signal_service.dart` is the only file in the app
that imports `onesignal_flutter`. Everything else — initialization, identity,
tags, permission, logging level — is reached through it.

That is enforced by the imports rather than by convention: the one SDK type a
caller has to *name* to set a log level is re-exported from
`one_signal_service.dart`, so a file that imports the SDK directly is always a
file with a call in it. A compile error, not a review comment, is what catches
one.

### Permission is asked on every launch, until it is granted

`main()` starts the push SDK, not awaited: holding `runApp` until the SDK has
configured itself would delay the site for a couple of platform round trips and
gain nothing.

```dart
unawaited(_startNotifications());
```

The permissions are **not** asked from `main` any more. They go out from
`AppEntryGate._askPermissions`, which is the one place the app allows itself to
interrupt the user with a system dialog, and which fires only once the gate has
settled on the website:

* **First launch:** the user sees the onboarding first. Pressing Get Started or
  Skip writes the flag, swaps in the WebView, and *then* — one frame later, so
  the dialog can never land on top of the onboarding — asks. By then the site is
  loading behind it, which is also a better answer to "may LyaiDeu interrupt
  you" than a blank screen would have been.
* **Any later launch:** there is no onboarding to wait for, so it asks as soon as
  the website is on screen, exactly as it used to.

The rule itself is unchanged, and that is the point: it is still asked on every
launch until granted, because each launch builds a new gate and goes through
this once. `adb`-verified by declining both prompts and relaunching — both are
asked again.

```dart
WidgetsBinding.instance.addPostFrameCallback((_) {
  unawaited(AppPermissions.requestOnLaunch());
});
```

This replaced a first-launch-only flag, which had a real failure mode behind it:
a user who tapped "Don't allow" before they knew what the app was lost the
feature permanently, with no way back short of clearing app data. Asking until
the answer is yes is the right call for a question that may simply have been
answered too early.

`AppPermissions` is the only place either question is asked, so notifications
and location cannot drift apart — which is exactly how they had drifted, with one
behind a stored flag and the other asked on demand. One policy, one channel,
one set of rules.

Three rules, each because dropping it reintroduces a specific bug:

**The two are asked one after another, never together.** Android cannot show two
permission dialogs at once, and requesting them together produces a queue the
user answers without ever seeing what the second was asking for. There is a test
that fails if the second request starts while the first is still in flight.

**A refusal is recorded, a failure is not.** These look alike and must not be
treated alike. A `false` from the system is the user saying no, and the question
*was* put to them. A throw means it never reached them. Recording a failure as
an ask would let one transient native error mark the permission as asked, after
which the next launch would read it as refused for good and never ask again —
a permissions bug caused by a network blip.

**It stops when Android stops.** `canAsk` is
`shouldShowRequestPermissionRationale`, and it goes false permanently once the
user declines for good; Android 11 and newer treat a second refusal as "don't
ask again". Asking past that point would be a request the system silently refuses
on every launch for ever, so the app stops and says so in the log instead. The
only way back from there is the user, in system settings.

That last rule is also why the stored record exists at all, because `canAsk` is
false for a permission *nobody has asked about* too. The record is what tells
the two apart; without it the very first prompt of the app's life would be
suppressed as though it had already been refused.

### Android only

The iOS folder is still the untouched Flutter template — `com.example.lyaideu`,
no signing team, no app icon — so this integration is Android only, matching
[Notes and limitations](#notes-and-limitations). Nothing here is iOS-hostile
though: the wrapper is platform neutral, and the iOS half would need the
Notification Service Extension and its shared App Group added to the Xcode
project.

### The notification carries the logo

The status bar icon is the LyaiDeu road as a white silhouette, and the square
icon beside the notification text on Android 7.1+ is the logo in full colour.
Both are generated from the same `logooflyaideu.png` as the launcher icon — see
[Branding](#branding) for why the status bar one cannot simply be a copy of the
PNG, and for the one thing to watch: **a small icon set on a message in the
OneSignal dashboard overrides the app default**, so a message that already names
an icon keeps using it.

### Verifying

```bash
flutter run                        # debug build, verbose OneSignal logging
```

The system prompt appearing on the first launch *is* the check — it only appears
once the SDK has initialized, so seeing it means the app id matches the
dashboard and the device has reached OneSignal.

Because the prompt is shown **once per install**, a second `flutter run` will
not show it again. That is the intended behaviour, not a failure. To see it
again, clear app data from Android Settings → Apps → LyaiDeu → Storage, or
reinstall — but note that doing so mints a new push token and leaves the old
subscription orphaned in the dashboard as a duplicate, so **do not** do it on a
build whose registrations you care about.

## Branding

Every piece of artwork is derived from one file,
**`tool/branding/logooflyaideu.png`**. Nothing is drawn by hand. The script
needs Pillow (`pip install pillow`):

```bash
python tool/branding/generate_icons.py   # every icon + the splash mark
dart run flutter_launcher_icons          # the Android mipmap-* / adaptive layers
```

| Output | Goes to |
| --- | --- |
| `app_icon.png` | legacy launcher icon, via `flutter_launcher_icons` |
| `app_icon_foreground.png` | adaptive foreground layer, same |
| `splash_mark.png` | `@drawable/splash_mark`, white on the brand orange |
| `assets/images/splash/splash_mark.webp` | the copy `SplashScreen` draws — see [Splash](#splash) |
| `notification_icon.png` | `@drawable/ic_stat_onesignal_default` |
| `notification_large_icon.png` | `@drawable/ic_onesignal_large_icon_default` |

The per-density copies under `android/.../res/drawable-*dpi/` are written for
**every** bucket. A resource that only exists for one density cannot be resolved
on the others, which breaks the launch background on most devices rather than
on one.

The splash's WebP is written by the same script for the same reason: the road the
animated splash draws and the road the native launch window draws are two
copies of one file, and a hand-committed second copy is a copy that eventually
stops matching.

Drop a replacement `logooflyaideu.png` in before running the script if the
brand ever changes. Nothing else needs editing.

### The brand colour comes from the logo

`#F05F02` is sampled out of the logo, not picked separately, and it is written
down in three places that have to agree: `BRAND` in `generate_icons.py`,
`brand_primary` in `android/.../res/values/colors.xml`, and `AppTheme.primary`
in `lib/src/app_theme.dart`. It replaced the earlier `#E76608`, which was the
old favicon-derived orange and was visibly not the same colour as this logo.

The onboarding and the splash both take the colour from `AppTheme.primary` **by
reference** rather than repeating the hex. The onboarding adds exactly one token,
`AppTheme.primaryTint` (`#FFF0E5`); the splash adds none, because the splash is
the least appropriate place in an app to introduce a second brand colour. If you
ever want to change the brand, change it in those three places and both follow.

### Why the notification icon is not the logo file

Android renders a notification's small icon as a **silhouette**: it keeps only
the alpha channel and paints the shape in the system tint, which on every
launcher since Lollipop is white. The logo PNG therefore cannot be used as-is.
Its orange background is fully opaque, and an opaque background would paint as
a solid white *square* across the whole status bar.

So `ic_stat_onesignal_default` is generated white-on-transparent, and with two
adjustments for a 24dp target:

* **the dashes are filled in.** They are about a pixel wide at that size; as
  holes they alias into a scalloped edge, where a solid stroke still reads as a
  road.
* **the stroke is grown** by roughly 40%. The logo's road is ~8% of the icon's
  width, which is 2px of a 24px icon — legible but far more delicate than the
  shapes the status bar usually carries.

`ic_onesignal_large_icon_default`, the square icon beside the text on Android
7.1+, *is* shown in colour, so that one is the logo as-is.

### How the notification icons get picked up

No code is involved. The SDK looks up its default status bar icon by name and
takes the first that exists (`NotificationDisplayBuilder.kt`):

```
ic_stat_onesignal_default  ->  corona_statusbar_icon_default
->  ic_os_notification_fallback_white_24dp  ->  its own bundled bell
```

Generating the first name is therefore what replaces the default bell. Worth
knowing that **a small icon set on a message in the OneSignal dashboard
overrides this** — the dashboard value is resolved first, so an existing
message that already names an icon will keep using it.

## Notes and limitations

* **Third party cookies are on.** The site embeds eSewa/Khalti payments and a
  Google map in iframes; blocking their cookies breaks checkout inside the app.
  The WebView only ever loads lyaideu.com, so the exposure is limited to the
  providers the site itself embeds. Those same frames are refused a position —
  see [Location](#location).
* **No HTTP error screen.** The WebView reports HTTP errors for sub-resources
  too, so a broken image cannot be told apart from a broken page. The server
  renders its own error page instead, as it would in a browser. Only
  connectivity failures (DNS, refused connections, timeouts, TLS errors) raise
  the offline screen.
* **Camera capture is not offered for uploads.** It would need a camera
  permission and a `FileProvider`; the gallery covers the site's upload cases.
* **Location needs the device's own location services switched on.** The WebView
  gets its position from the platform, exactly as a browser does. If the user has
  location off system-wide, or is indoors with no provider fix available, the
  website's "Use my current location" reports that and offers the map to drag by
  hand — which is the site's own fallback, not an app failure.
* `android/gradle.properties` disables Kotlin incremental compilation, which
  otherwise fails on Windows with *"Storage for … is already registered"*.
* **Google sign-in needs the website's hand-off files deployed**
  (`google_login.php`, `google_callback.php`, `app_handoff.php`) and
  `/.well-known/assetlinks.json` published. Without the App Link file the
  browser hand-off still returns the user to the app, one tap later; without the
  PHP files the old "session expired" behaviour returns. See
  [Google sign in](#google-sign-in).
* **The keyboard covers the bottom of the page.** That is deliberate — see
  [The keyboard](#the-keyboard) — but it means a field low on a long form may
  sit behind it until the user scrolls.
* **Only Android is a supported target. The other platform folders are the
  untouched Flutter template defaults.** The splash is in Flutter, so it works
  anywhere — but the launch window it is designed to hand over from is Android's,
  and the iOS launch story is still the stock template. See
  [Splash](#splash).
* **Notifications are Android only.** OneSignal is integrated for Android; the
  iOS folder is still an untouched template, so the Notification Service
  Extension, its App Group and push entitlements are not set up — see
  [Notifications](#notifications).
* **Push closes the gap that polling could not.** Order updates reach a phone
  whose app has been swiped away, because lyaideu.com sends them through
  OneSignal. The *ongoing undismissable* notification is still app-process driven
  and still stops with the app — see [What push does not do](#what-push-does-not-do).
* **`push_config.php`, `site_config.php` and `api/notifications.php` on
  lyaideu.com must be uploaded before the app is shipped.** The first is
  gitignored and has to be uploaded by hand. Without them the app behaves exactly
  as it always has: polling only, no push. See [Notifications](#notifications).

## Tests

```bash
flutter analyze
flutter test
```

The tests cover the navigation policy (in-app vs. external), the file picker
MethodChannel contract, the Google sign-in hand-off (which URLs are taken away
from the WebView, which are trusted as the callback, and the cold-start race),
the back button policy (history first, ask on the root, close elsewhere, and what
counts as the home page) and the close dialog including that dismissing it means
No, the page geometry under a simulated keyboard, the WebView composition and
chrome settings, the offline view, and the onboarding.

`onboarding_page_test.dart` covers the three screens and the navigation between
them: that Next advances and the button follows the slide, that a swipe works,
that Get Started on the last slide finishes rather than looping, that the dots
follow the slide and are tappable at 44 dp, that Skip is offered on the first
two and is neither tappable nor announced on the third, that back goes to the
previous slide and only leaves the app from the first, that the illustrations
are all drawn at the same scale and keep their aspect ratio on a wide screen,
that nothing overflows at 320 x 480 with the font at 1.8x, and that reduced
motion means the copy is there at the first frame. It also pins the copy itself:
that no slide claims a delivery time, a guarantee, a safety property or an area.

`onboarding_status_test.dart` covers the flag: that a fresh install has not been
onboarded, that completing is remembered under exactly the documented key, that
completing twice is harmless, and that a store which cannot be read answers
"not yet" while a store which cannot be written to does not block finishing.

`app_entry_gate_test.dart` covers the decision: that a first launch opens on the
onboarding, that finishing writes the flag *before* the website appears, that
the WebView is not constructed until then and is then constructed exactly once,
and that a later launch goes straight through.

It also covers the permissions, which is where the ordering matters: that nothing
is asked while the onboarding is on screen; that finishing asks, in order and
never together, once the site is showing; that finishing twice does not ask
twice; that a later launch still asks, so a refusal can be revisited; and that a
native side which takes its time to answer does not hold the website up.

`splash_screen_test.dart` covers the launch screen, which is mostly about what
it must *not* do: that the lockup and the page behind it are both in the tree on
the very first frame; that the road is fully static, with every fade inside the
lockup belonging to a letter and no scale anywhere; that the name is seven
`Text`s, each with its own phase, all of which land before the exit fade starts;
that there is no `ShaderMask`, no `ScaleTransition` and no `AnimatedBuilder`
inside the lockup at all; that the background is `AppTheme.primary` by identity;
that the lockup is one announced node labelled `LyaiDeu` rather than seven; that
the whole show fits in a couple of seconds at most; that the splash takes
itself out of the
tree rather than lingering as a layer over the WebView; that taps do not fall
through it; and that reduced motion means the finished lockup at the first frame
and a 300 ms screen instead of 1500.

`loading_skeleton_test.dart` covers the first-paint skeleton: that it mimics a
full page rather than a spinner, with dozens of blocks; that it contains no
text and no images and so says nothing to a screen reader; that the blocks
breathe over a sweep and rest at the pulse midpoint with reduced motion; that
the overlay shows the skeleton while loading, dissolves it once the page is
there and reports back so the layer leaves the tree; and that reduced motion
means no shimmer and no fade.

`location_permission_test.dart` covers the origin policy, because that is where
getting it wrong would actually hurt somebody: that the site's own origin is
allowed, that `https://evil-lyaideu.com`, `https://lyaideu.com.evil.com`,
`https://lyaideu.computer` and plain `http` are not, that the eSewa, Khalti and
Google frames lyaideu.com really embeds are refused, and that a foreign origin is
refused *without even consulting the native side* — answering "it happens to be
granted already" would be the wrong reason to refuse. It also pins that an
existing grant does not put a second dialog in front of the user, that a refusal
is not retained so the user can change their mind from settings, and that the
WebView's prompt is always answered — a failure here has to come back as a
refusal, because a `Future` the plugin awaits that never completes leaves the
website's `getCurrentPosition` hanging until its own timeout.

`app_permissions_test.dart` covers the shared ask-on-launch policy for both
permissions at once: that a granted permission is never asked for; that the first
launch asks both, **one after another and never at the same time**; that each
permission keeps its own record so one answer cannot suppress the other's
question; that a refusal is asked again on every subsequent launch, until the
user says yes; that it stops entirely once Android stops showing dialogs; that a
permission *never* asked about is still asked, which is the trap
`shouldShowRequestPermissionRationale` sets; that a failure to reach the system
is recorded as neither a grant nor an ask; and that neither a broken channel nor
a missing one can stop the app from starting.

The live order feed is covered in two files. `order_notification_test.dart`
checks what the app makes of the server's actual response — every status the
`orders` table uses, PDO handing back `"0"` for `is_read`, a status this build
has never heard of, an older server that reports no status at all, and one
unusable row not costing the user the rest of the feed.

`notification_center_test.dart` covers the lock, because that is the behaviour
worth protecting: that a live order cannot be cleared and the server is never
even asked; that it releases itself the moment the order is delivered; that the
ongoing notification is posted, rewritten rather than stacked, and not
re-alerted by a poll that changed nothing; that it is taken down on sign-out,
because an undismissable notification nobody can remove is unrecoverable; that a
failed poll cannot be mistaken for a finished delivery; that a day of silence is
not a live order; that a quiet second order cannot release the lock on a moving
one; and that signing in does not announce every row the account ever had.
