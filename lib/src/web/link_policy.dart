import 'package:url_launcher/url_launcher.dart';

/// Third party hosts that belong to another app or site, and must therefore be
/// opened outside this app instead of replacing the page the user is reading.
const Set<String> _externalHosts = {
  'facebook.com',
  'instagram.com',
  'wa.me',
  'api.whatsapp.com',
  'web.whatsapp.com',
  'youtube.com',
  'youtu.be',
  't.me',
  'telegram.org',
};

/// URL schemes the operating system owns: `tel:` needs the dialler, `mailto:`
/// the mail client, `whatsapp:` the messenger, and so on.
const Set<String> _externalSchemes = {
  'tel',
  'mailto',
  'sms',
  'smsto',
  'mms',
  'geo',
  'market',
  'intent',
  'whatsapp',
  'tg',
};

/// Schemes that a WebView renders itself.
const Set<String> _webSchemes = {'http', 'https'};

/// Host of the site this app wraps, lower cased.
const String _siteHost = 'lyaideu.com';

/// Decides which navigations the app handles itself and which are handed to the
/// operating system.
abstract final class LinkPolicy {
  /// Whether [url] has to be opened outside the app.
  ///
  /// Everything on the LyaiDeu domain stays in the WebView, including
  /// sub-frames such as the embedded Google map, which never reach this check
  /// because only main-frame navigations are handed to the app.
  static bool isExternal(Uri url) {
    final scheme = url.scheme.toLowerCase();

    // Schemes such as `about:blank` or `blob:` are part of normal page
    // behaviour, so only the known system schemes are treated as external.
    if (!_webSchemes.contains(scheme)) {
      return _externalSchemes.contains(scheme);
    }

    final host = url.host.toLowerCase();
    return _externalHosts.any((h) => host == h || host.endsWith('.$h'));
  }

  /// Whether [url] is a page of lyaideu.com itself.
///
/// Deliberately narrower than [isExternal]. That answers "can the WebView
/// render this?", which is a different question with a different right answer
/// for an unknown host — inside the WebView, an unrecognised one is already a
/// dead end. This asks "is this ours?", which is what a tapped push needs in
/// order to decide whether to open the app or hand the link to a browser: a
/// link to some unrelated site is none of our business and must not take over
/// the customer's screen.
///
/// Both spellings of the domain count, because a person typing a link into the
/// OneSignal dashboard writes `lyaideu.com` far more often than the canonical
/// `https://lyaideu.com/...`, and neither spelling should decide differently.
static bool isSite(Uri url) {
  if (url.scheme != 'http' && url.scheme != 'https') return false;
  final host = url.host.toLowerCase();
  if (host == _siteHost || host == 'www.$_siteHost') return true;
  // `endsWith` rather than `==` so a subdomain counts, but the dot before it is
  // required — otherwise `notlyaideu.com` would pass as `lyaideu.com`.
  return host.endsWith('.$_siteHost');
}

/// Hands [url] to the operating system.
  ///
  /// Returns `false` when no installed app can handle it.
  static Future<bool> openExternally(Uri url) async {
    try {
      return await launchUrl(url, mode: LaunchMode.externalApplication);
    } on Object {
      // A missing handler throws on some platforms and returns false on
      // others; treat both as "nothing happened".
      return false;
    }
  }
}
