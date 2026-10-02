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
