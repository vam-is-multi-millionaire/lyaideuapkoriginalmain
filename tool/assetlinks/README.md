# App Links (`/.well-known/assetlinks.json`)

Google's account chooser has to run in real Chrome to show the Google accounts
that are actually on the phone, and the result has to come back into the app's
WebView rather than staying in Chrome. That handoff is an Android **App Link**,
and Android only trusts one if this file is served from the website.

Serve `assetlinks.json` at:

```
https://lyaideu.com/.well-known/assetlinks.json
```

with `Content-Type: application/json`, over plain HTTPS, and no redirect. The
path and the MIME type are both required — Android will not follow a redirect
for it, and the well-known path is the only one it looks at.

This file is the source of truth. The website repository carries the same
content at `.well-known/assetlinks.json`, and its `.cpanel.yml` copies that
directory explicitly because the deployment glob skips dot-directories. Keep the
two identical.

## The fingerprints in here are the debug and upload ones

`assetlinks.json` lists the SHA-256 of the certificate the app is **signed
with**, and Android matches the entry against the certificate of the APK it is
about to launch. The committed file lists two: the debug keystore's, and the
upload keystore's, because `android/app/build.gradle.kts` signs debug builds
with the upload key whenever `android/key.properties` exists (see "Release
signing" in the top-level README). Listing both keeps `flutter run` and a
release sideload trusted on either configuration.

**Before shipping to Google Play, add the Play App Signing fingerprint as well.**
Google re-signs the app bundle with its own key, so the upload keystore's
fingerprint is *not* the one that matters for a Play install; the one that
matters is the "App signing key certificate" shown in the Play Console under
*Release → Setup → App signing*. Add it to the same array:

```json
[
  {
    "relation": ["delegate_permission/common.handle_all_urls"],
    "target": {
      "namespace": "android_app",
      "package_name": "com.lyaideu.app",
      "sha256_cert_fingerprints": [
        "3B:EB:D4:C5:…:DE:A4",
        "AA:BB:CC:…:FF"
      ]
    }
  }
]
```

All of them can be listed at once, and all of them should be: the debug entry
covers a plain debug keystore, the upload entry covers local builds signed with
the upload key, and the Play entry makes the Play build work.

## Reading the fingerprints

```bash
# Debug keystore
keytool -list -v -keystore ~/.android/debug.keystore \
  -storepass android -alias androiddebugkey -keypass android

# Upload keystore (the path is the storeFile in android/key.properties)
keytool -list -v -keystore /absolute/path/to/upload-keystore.jks \
  -alias upload
```

Paste the `SHA256:` line verbatim, colons and all.

## Checking it is live

Android fetches and caches this file when the app is installed, so a change
only takes effect on a fresh install or after asking the system to verify the
domain again. Check the file itself first:

```bash
curl https://lyaideu.com/.well-known/assetlinks.json
```

Then, on a connected device:

```bash
adb shell pm verify-app-links --re-verify com.lyaideu.app
adb shell pm get-app-links com.lyaideu.app
```

The domain state should be `verified` (`0`). A state of `1024` means Android
could not match the installed APK's certificate to any fingerprint in the file,
which is what makes Chrome keep the Google callback instead of opening the app.

If the sign-in still lands in Chrome instead of the app, this file is the first
thing to look at — the app's intent filter is already scoped to
`/google_callback.php` only and needs no other change. Note that the site also
has a one-tap `app_handoff.php` fallback, so the sign-in still completes in the
app even when this file is missing or stale.

## Why the app needs this at all

See the "Google sign in" section of the top-level `README.md`, and the class
doc on `lib/src/web/google_sign_in.dart`.