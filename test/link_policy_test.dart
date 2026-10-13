import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/link_policy.dart';

void main() {
  group('LinkPolicy.isExternal keeps the website in the WebView', () {
    test('for its own pages', () {
      expect(LinkPolicy.isExternal(Uri.parse('https://lyaideu.com/')), isFalse);
      expect(
        LinkPolicy.isExternal(Uri.parse('https://lyaideu.com/order/1234')),
        isFalse,
      );
      expect(
        LinkPolicy.isExternal(Uri.parse('https://www.lyaideu.com/checkout')),
        isFalse,
      );
    });

    test('for plain http links', () {
      expect(LinkPolicy.isExternal(Uri.parse('http://lyaideu.com/')), isFalse);
    });

    test('for the non http schemes a page legitimately uses', () {
      expect(LinkPolicy.isExternal(Uri.parse('about:blank')), isFalse);
      expect(
        LinkPolicy.isExternal(Uri.parse('blob:https://lyaideu.com/x')),
        isFalse,
      );
      expect(LinkPolicy.isExternal(Uri.parse('data:text/plain,hi')), isFalse);
    });

    test('but not for hosts that only look like a third party', () {
      expect(
        LinkPolicy.isExternal(Uri.parse('https://notfacebook.com/')),
        isFalse,
      );
      expect(
        LinkPolicy.isExternal(Uri.parse('https://facebook.com.example.org/')),
        isFalse,
      );
      expect(
        LinkPolicy.isExternal(Uri.parse('https://lyaideu.com/wa.me')),
        isFalse,
      );
    });
  });

  // Decides whether a tapped push opens the app or a browser. This is not the
  // same question as isExternal: inside the WebView an unknown host is already
  // a dead end, but a push link to one has to reach the browser rather than be
  // swallowed by a WebView that cannot render it.
  group('LinkPolicy.isSite decides where a tapped push opens', () {
    test('for pages of lyaideu.com, however they were typed', () {
      for (final url in [
        'https://lyaideu.com/orders?id=12',
        'https://lyaideu.com/',
        // A person filling in the URL field on the OneSignal dashboard far more
        // often writes the bare domain than the canonical form.
        'https://lyaideu.com',
        'https://www.lyaideu.com/orders?id=12',
        'http://lyaideu.com/orders?id=12',
      ]) {
        expect(LinkPolicy.isSite(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('but not for a host that merely ends with the name', () {
      // The dangerous one. An `endsWith('lyaideu.com')` would match all of
      // these and hand a stranger's page to the customer's app to render.
      for (final url in [
        'https://notlyaideu.com/orders?id=1',
        'https://lyaideu.com.example.org/',
        'https://evil-lyaideu.com/',
      ]) {
        expect(LinkPolicy.isSite(Uri.parse(url)), isFalse, reason: url);
      }
    });

    test('and not for anything that is not a web page', () {
      // A push pointing at a dialler or a messenger is not a page to show, so
      // it belongs to the operating system like any other external link.
      for (final url in [
        'tel:9779769955973',
        'mailto:hello@lyaideu.com',
        'whatsapp://send?text=hi',
      ]) {
        expect(LinkPolicy.isSite(Uri.parse(url)), isFalse, reason: url);
      }
    });

    test('and not for an unrelated site a notification may link to', () {
      expect(
        LinkPolicy.isSite(Uri.parse('https://instagram.com/lyaideu.np')),
        isFalse,
      );
      expect(
        LinkPolicy.isSite(Uri.parse('https://example.org/promo')),
        isFalse,
      );
    });

    test('a subdomain of the site still counts as the site', () {
      expect(
        LinkPolicy.isSite(Uri.parse('https://shop.lyaideu.com/orders')),
        isTrue,
      );
    });
  });

  group('LinkPolicy.isExternal hands other apps to the operating system', () {
    test('for social and chat hosts, including their subdomains', () {
      for (final url in [
        'https://facebook.com/lyaideu',
        'https://www.facebook.com/lyaideu',
        'https://m.facebook.com/lyaideu',
        'https://instagram.com/lyaideu.np',
        'https://www.instagram.com/lyaideu.np/',
        'https://wa.me/9779769955973',
        'https://api.whatsapp.com/send?phone=977',
        'https://youtube.com/watch?v=abc',
        'https://youtu.be/abc',
        'https://t.me/lyaideu',
      ]) {
        expect(
          LinkPolicy.isExternal(Uri.parse(url)),
          isTrue,
          reason: '$url should open outside the app',
        );
      }
    });

    test('for system schemes', () {
      for (final url in [
        'tel:+9779769955973',
        'mailto:hello@lyaideu.com',
        'sms:+9779769955973',
        'geo:27,84.5?q=Birendranagar',
        'market://details?id=com.whatsapp',
        'intent://scan/#Intent;scheme=zxing;end',
        'whatsapp://send?phone=977',
      ]) {
        expect(
          LinkPolicy.isExternal(Uri.parse(url)),
          isTrue,
          reason: '$url should open outside the app',
        );
      }
    });

    test('regardless of the casing used by the page', () {
      expect(
        LinkPolicy.isExternal(Uri.parse('https://FACEBOOK.com/lyaideu')),
        isTrue,
      );
      expect(LinkPolicy.isExternal(Uri.parse('TEL:+977')), isTrue);
    });
  });
}
