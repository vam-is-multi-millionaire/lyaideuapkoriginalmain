import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/location_permission.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

/// The Geolocation prompt handler.
///
/// The part worth protecting is not "does the dialog appear" — that is Android's
/// job — but **who is allowed to have a position**. The WebView runs third
/// party frames for the payment providers and the map, and this app is trusted
/// with a customer's location. A wrong answer here hands a delivery app's
/// user's coordinates to whichever frame asked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.lyaideu.app/permissions');

  /// Stands in for the native side, so the whole flow can be driven without a
  /// device.
  ///
  /// Location and notifications now share this one channel, so a stub that
  /// answered every call would hide a handler asking about the wrong permission.
  /// Asserting the target here is part of what is being tested.
  void stubNative({bool granted = false, bool? requestResult}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(
            (call.arguments as Map)['target'],
            'location',
            reason: 'the geolocation handler must only ever ask about location',
          );
          switch (call.method) {
            case 'isGranted':
              return granted;
            case 'canAsk':
              return false;
            case 'request':
              return requestResult ?? granted;
          }
          return null;
        });
  }

  void clearNative() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  }

  tearDown(clearNative);

  group('only the LyaiDeu site is ever given a position', () {
    test('its own origin is', () {
      expect(LocationPermissions.isOwnSite('https://lyaideu.com'), isTrue);
    });

    test('a sub-origin of it is not', () {
      // The origin is the scheme, host and port, never a path. One that is not
      // exactly the site must not inherit its trust, because an attacker
      // controlling it can serve any script they like into the WebView.
      expect(LocationPermissions.isOwnSite('https://evil-lyaideu.com'), isFalse);
      expect(LocationPermissions.isOwnSite('https://lyaideu.com.evil.com'), isFalse);
      expect(LocationPermissions.isOwnSite('https://notlyaideu.com'), isFalse);
      expect(LocationPermissions.isOwnSite('https://lyaideu.computer'), isFalse);
    });

    test('a payment or map frame is not', () {
      // These are the frames lyaideu.com really embeds. A checkout that handed
      // a customer's location to the payment provider would be a serious
      // disclosure, and it would be the app's fault, not the site's.
      for (final origin in <String>[
        'https://esewa.com.np',
        'https://khalti.com',
        'https://www.google.com',
        'https://maps.google.com',
      ]) {
        expect(LocationPermissions.isOwnSite(origin), isFalse, reason: origin);
      }
    });

    test('plain http is not, even on the right host', () {
      expect(LocationPermissions.isOwnSite('http://lyaideu.com'), isFalse);
    });

    test('casing and surrounding space do not matter', () {
      expect(LocationPermissions.isOwnSite('https://LYAIDEU.COM'), isTrue);
      expect(LocationPermissions.isOwnSite('  https://lyaideu.com  '), isTrue);
    });

    test('nonsense is not', () {
      expect(LocationPermissions.isOwnSite(''), isFalse);
      expect(LocationPermissions.isOwnSite('not a url'), isFalse);
    });
  });

  group('a request from the site', () {
    test('is refused outright when it comes from anywhere else', () async {
      // The native side is never even consulted for another origin. Answering
      // "it happens to be granted already" would be the wrong reason to refuse.
      var nativeCalled = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            nativeCalled = true;
            return true;
          });

      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://esewa.com.np'),
      );

      expect(response.allow, isFalse);
      expect(response.retain, isFalse);
      expect(nativeCalled, isFalse);
    });

    test('is granted without a second dialog when already permitted', () async {
      var requests = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'request') requests++;
            return true;
          });
      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://lyaideu.com'),
      );

      expect(response.allow, isTrue);
      // Retained, so the WebView does not raise the prompt again on every
      // navigation of the session.
      expect(response.retain, isTrue);
      // The user already answered this once; putting a dialog in front of them
      // again on the second tap would be the app second-guessing them.
      expect(requests, 0);
    });

    test('asks the system, and grants on a yes', () async {
      stubNative(granted: false, requestResult: true);

      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://lyaideu.com'),
      );

      expect(response.allow, isTrue);
      expect(response.retain, isTrue);
    });

    test('denies on a no, and the website says so in its own words', () async {
      stubNative(granted: false, requestResult: false);

      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://lyaideu.com'),
      );

      expect(response.allow, isFalse);
      // Not retained: a refusal is not cached, so the user can grant it later
      // from settings and tap the button again without the answer being stuck.
      expect(response.retain, isFalse);
    });
  });

  group('a broken native side is a refusal, never a crash', () {
    test('a missing plugin denies', () async {
      clearNative();

      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://lyaideu.com'),
      );

      // The WebView is blocked on this Future, so it has to complete whatever
      // happens. A throw here would leave the page's getCurrentPosition hanging
      // until its own timeout instead of failing cleanly.
      expect(response.allow, isFalse);
    });

    test('a platform exception denies', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'nope');
          });

      final response = await LocationPermissions.respondTo(
        const GeolocationPermissionsRequestParams(origin: 'https://lyaideu.com'),
      );

      expect(response.allow, isFalse);
    });

    test('isGranted throws, so a caller can tell it apart from a refusal', () async {
      clearNative();
      // The distinction matters to AppPermissions: a `false` here is the user
      // saying no and the question was put, whereas a throw means it never
      // reached them. Collapsing the two would let one transient failure be
      // recorded as "asked".
      await expectLater(
        LocationPermissions.isGranted(),
        throwsA(isA<MissingPluginException>()),
      );
    });
  });
}
