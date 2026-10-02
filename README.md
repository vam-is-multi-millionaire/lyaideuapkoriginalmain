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
| Uses the whole screen | `SystemUiMode.edgeToEdge`, with the page padded clear of the status bar, cutouts, gesture bar and keyboard |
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

## Regenerating the launcher icon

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
MethodChannel contract, and the two Flutter-drawn widgets.