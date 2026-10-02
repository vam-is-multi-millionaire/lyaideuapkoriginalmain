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
