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

## The fingerprint in here is the debug one

`assetlinks.json` lists the SHA-256 of the certificate the app is **signed
with**, and Android matches the entry against the certificate of the APK it is
about to launch. `flutter run` installs a debug-signed build, so the debug
keystore is the only fingerprint needed while developing — which is what the
committed file contains.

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

Both can be listed at once, and both should be: the debug entry keeps `flutter
run` working and the Play entry makes the Play build work.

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
only takes effect on a fresh install (or after clearing the Play Store's
verification state). Check the file itself first:

```bash
curl https://lyaideu.com/.well-known/assetlinks.json
```

If the sign-in still lands in Chrome instead of the app, this file is the first
thing to look at — the app's intent filter is already scoped to
`/google_callback.php` only and needs no other change.

## Why the app needs this at all

See the "Google sign in" section of the top-level `README.md`, and the class
doc on `lib/src/web/google_sign_in.dart`.