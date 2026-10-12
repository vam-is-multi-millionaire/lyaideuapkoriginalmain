import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the onboarding has been seen, remembered between launches.
///
/// A single boolean in [SharedPreferences], which this app already uses for the
/// notification permission prompt, so onboarding costs no new dependency and no
/// second store to keep consistent.
///
/// Nothing else lives here. In particular this must never clear anything: the
/// website's session cookies and DOM storage belong to the WebView, and the rest
/// of the preferences belong to the notification code. Writing one key cannot
/// touch either, which is the reason it is written this way rather than by
/// rewriting a whole store.
abstract final class OnboardingStatus {
  /// The preference the whole feature turns on.
  static const String storageKey = 'hasCompletedOnboarding';

  /// Whether the user has finished the onboarding on some earlier launch.
  ///
  /// A read that fails answers `false`, the same direction the notification
  /// permission prompt takes when its own record cannot be read, and for the
  /// same reason: it costs one pass through three screens, whereas answering
  /// `true` would skip the onboarding for good and a user who never saw it. The
  /// failure is logged rather than hidden, because a store that cannot be read
  /// is worth knowing about before it is reported as "the onboarding keeps
  /// reappearing".
  static Future<bool> isComplete() async {
    try {
      return await SharedPreferencesAsync().getBool(storageKey) ?? false;
    } on Object catch (error) {
      debugPrint('Could not read the onboarding flag: $error');
      return false;
    }
  }

  /// Records that the onboarding is over.
  ///
  /// Deliberately swallows its failures. The user is on their way to the website
  /// either way, and blocking them on a disk write that may never succeed would
  /// be worse than the cost of it: if the write really did fail, the
  /// onboarding is shown again next launch, which is an irritation rather than
  /// a trap.
  static Future<void> markComplete() async {
    try {
      await SharedPreferencesAsync().setBool(storageKey, true);
    } on Object catch (error) {
      debugPrint('Could not record the onboarding as complete: $error');
    }
  }
}
