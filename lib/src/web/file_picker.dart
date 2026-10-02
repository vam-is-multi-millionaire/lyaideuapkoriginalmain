import 'package:flutter/services.dart';

/// Bridges a web file input to the Android system document picker.
///
/// The picker returns `content://` URIs, which the WebView can read through the
/// one-off read grant the document provider hands us. Camera capture is
/// deliberately not offered: it would need a camera permission and a
/// `FileProvider`, and the gallery already covers the site's upload cases.
class FilePicker {
  const FilePicker._();

  static const MethodChannel _channel = MethodChannel(
    'com.lyaideu.app/file_picker',
  );

  /// Opens the picker and returns the selected `content://` URIs.
  ///
  /// Returns an empty list when the user cancels, when the picker cannot be
  /// served, or when the native side is unavailable, so the WebView is always
  /// given an answer and the upload never hangs.
  static Future<List<String>> pick({
    required List<String> acceptTypes,
    required bool allowMultiple,
  }) async {
    try {
      final uris = await _channel.invokeListMethod<String>('pickFiles', {
        'mimeTypes': acceptTypes,
        'allowMultiple': allowMultiple,
      });
      return uris ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }
}
