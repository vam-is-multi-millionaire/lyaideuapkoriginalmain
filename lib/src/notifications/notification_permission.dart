import 'package:shared_preferences/shared_preferences.dart';

import 'one_signal_service.dart';

/// Puts the notification permission question to the user, once, on the first
/// launch of the app.
///
/// ## Why a stored flag rather than a permission check
///
/// `OneSignalService.canRequestPermission` already answers "has this user been
/// asked yet" — but it answers it for the SDK, and only once the SDK has run.
/// It cannot cover the case this class exists for, which is the one where the
/// very first launch never got as far as asking: no network, a killed process,
/// a OneSignal error. The flag is written *after* the prompt, so a launch that
/// failed to reach the question is not recorded as having asked it, and the
/// next launch tries again instead of silently never prompting anybody.
///
/// ## Why `canRequestPermission` is still checked
///
/// Because the flag is written even when there is nothing to ask — see below —
/// the two checks cover different failures, and dropping either one reintroduces
/// a real bug:
///
/// * The flag alone lets a reinstall re-ask. Clearing app data takes the stored
///   flag with it, and on Android the OS has already recorded the previous
///   answer, so the prompt would come back to someone who has given it.
/// * `canRequestPermission` alone loses the retry. It is false for as long as
///   the SDK has not resolved the question, which on a first launch that never
///   reached OneSignal is every launch.
///
/// ## Why a failed request is not recorded
///
/// [request] is allowed to throw, and when it does the flag stays unset. That is
/// deliberate: recording a question that was never actually put would burn the
/// one prompt this app ever shows on a failure the user never saw.
abstract final class NotificationPermission {
  /// Whether the user has already been asked, stored under this key.
  ///
  /// Namespaced and versioned because it outlives any particular version of
  /// this class: a released build must never re-ask, and a flag whose meaning
  /// changes has to be able to change its name alongside it.
  static const String askedKey = 'notification_permission_asked_v1';

  /// Asks for notification permission, if this is the user's first launch.
  ///
  /// Returns without doing anything once [askedKey] is set, so the system
  /// prompt is shown at most once per install.
  ///
  /// [canRequest] and [request] default to the SDK. They are parameters rather
  /// than direct calls so that the decision can be driven without a device;
  /// nothing in the app passes them.
  static Future<void> requestOnFirstLaunch({
    Future<bool> Function()? canRequest,
    Future<bool> Function()? request,
  }) async {
    final preferences = SharedPreferencesAsync();
    if (await preferences.getBool(askedKey) ?? false) return;

    // The OS has already been asked and answered. `requestPermission` is
    // deliberately not called: with `fallbackToSettings` set it would answer a
    // settled question by navigating the user into system settings, which is a
    // surprising thing to do to somebody on their first launch. The flag is
    // still written, so that this is settled for good.
    final canAsk = (canRequest ?? OneSignalService.canRequestPermission)();
    if (!await canAsk) {
      await preferences.setBool(askedKey, true);
      return;
    }

    await (request ?? OneSignalService.requestPermission)();
    await preferences.setBool(askedKey, true);
  }
}