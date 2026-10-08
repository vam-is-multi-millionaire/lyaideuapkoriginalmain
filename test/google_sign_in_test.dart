import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/google_sign_in.dart';

void main() {
  // The callback arrives over a MethodChannel, so the test binding has to exist
  // before the first one is set up.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('GoogleSignIn.isSignIn takes the account chooser away from the WebView', () {
    test('for the Google sign-in host the OAuth redirect lands on', () {
      // This is the exact hop lyaideu.com/google_login redirects to. The WebView
      // can only ever render it with an empty account list, because Google builds
      // that list from Chrome's cookies.
      final url = Uri.parse(
        'https://accounts.google.com/o/oauth2/v2/auth'
        '?client_id=174897112856-abc.apps.googleusercontent.com'
        '&redirect_uri=https%3A%2F%2Flyaideu.com%2Fgoogle_callback.php'
        '&response_type=code&scope=openid+email+profile&state=abc&prompt=select_account',
      );
      expect(GoogleSignIn.isSignIn(url), isTrue);
    });

    test('for the account management host Google bounces through', () {
      expect(
        GoogleSignIn.isSignIn(Uri.parse('https://accounts.youtube.com/signin')),
        isTrue,
      );
    });

    test('for subdomains and whatever casing the redirect used', () {
      expect(
        GoogleSignIn.isSignIn(Uri.parse('https://ACCOUNTS.GOOGLE.COM/o/oauth2/v2/auth')),
        isTrue,
      );
      expect(
        GoogleSignIn.isSignIn(Uri.parse('https://foo.accounts.google.com/x')),
        isTrue,
      );
    });

    test('but not for the half of the flow that belongs to the site', () {
      // /google_login must stay in the WebView: its response is what creates the
      // PHPSESSID holding the OAuth state, which the callback later has to
      // match. Letting Chrome run it would sign the user in over there instead.
      expect(
        GoogleSignIn.isSignIn(Uri.parse('https://lyaideu.com/google_login')),
        isFalse,
      );
    });

    test('and not for hosts that only look like Google', () {
      // Handing a URL to the browser because it merely resembles Google would
      // hand away the very page whose session the app needs.
      for (final url in [
        'https://notaccounts.google.com.example.org/x',
        'https://lyaideu.com/accounts.google.com',
        'https://accounts.google.com.example.org/o/oauth2/v2/auth',
        'https://evil-google.com/o/oauth2/v2/auth',
      ]) {
        expect(GoogleSignIn.isSignIn(Uri.parse(url)), isFalse, reason: url);
      }
    });
  });

  group('GoogleSignIn.isCallback only trusts the real callback', () {
    test('for the https URL Google redirects to', () {
      expect(
        GoogleSignIn.isCallback(
          'https://lyaideu.com/google_callback.php?code=4/0Aean&state=abc123',
        ),
        isTrue,
      );
    });

    test('and for the same URL in whatever casing it arrives', () {
      expect(
        GoogleSignIn.isCallback(
          'https://LYAIDEU.COM/Google_Callback.php?code=x',
        ),
        isTrue,
      );
    });

    test('but not for anything another app could put in an Intent', () {
      // The URL arrives from an Intent any installed app may send, and the only
      // thing done with one that passes is load it inside the app's WebView. A
      // page that merely looks like LyaiDeu's login is the whole phishing
      // surface here, so nothing looser than an exact match is allowed through.
      for (final url in [
        'http://lyaideu.com/google_callback.php?code=x',
        'https://lyaideu.com.example.org/google_callback.php?code=x',
        'https://accounts.google.com/google_callback.php?code=x',
        'https://lyaideu.com/other.php?code=x',
        'https://lyaideu.com/google_callback.php.example.org?code=x',
        'file:///etc/passwd',
        'javascript:alert(1)',
        'not a url at all',
        '',
      ]) {
        expect(GoogleSignIn.isCallback(url), isFalse, reason: url);
      }
    });
  });

  group('GoogleSignIn.attach', () {
    final channel = const MethodChannel('com.lyaideu.app/google_sign_in');

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    /// Makes [GoogleSignIn] believe it is running on Android, which is the only
    /// supported target.
    void runOnAndroid() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
    }

    test('hands back a callback that arrived before Dart existed', () async {
      // An App Link can cold-start the app, so the intent is there before the
      // Flutter engine is.
      runOnAndroid();
      const url = 'https://lyaideu.com/google_callback.php?code=x&state=y';
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'takePendingCallback' ? url : null,
      );

      expect(await GoogleSignIn.attach((_) async {}), url);
    });

    test('and completes every callback that arrives afterwards', () async {
      // The warm case: the Custom Tab is already open and the account is picked,
      // so the callback arrives through the installed handler.
      runOnAndroid();
      messenger.setMockMethodCallHandler(channel, (call) async => null);

      final seen = <String>[];
      await GoogleSignIn.attach((url) async => seen.add(url));
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          const MethodCall(
            'onGoogleCallback',
            'https://lyaideu.com/google_callback.php?code=warm',
          ),
        ),
        (_) {},
      );

      expect(seen, ['https://lyaideu.com/google_callback.php?code=warm']);
    });

    test('does nothing on a platform with no App Links', () async {
      // Only Android is a supported target, and reporting a callback on any
      // other one would mean reacting to a channel nothing can call.
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => fail('the channel must not be called on $call'),
      );

      expect(await GoogleSignIn.attach((_) async {}), isNull);
    });

    test('survives the native side being unavailable', () async {
      runOnAndroid();
      // No handler registered at all, which is what a platform channel that was
      // never wired up throws.
      expect(await GoogleSignIn.attach((_) async {}), isNull);
    });
  });
}