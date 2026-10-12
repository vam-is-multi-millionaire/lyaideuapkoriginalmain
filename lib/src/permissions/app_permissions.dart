import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The runtime permissions this app asks the user for.
///
/// Both go through exactly the same policy — [AppPermissions.askFor] — so
/// notifications and location cannot drift apart. That is the whole point of
/// this file: an earlier version had one permission behind a "first launch
/// only" flag and another asked on demand, and the two behaved nothing alike.
enum AppPermission {
  notifications(
    key: 'notification',
    target: 'notifications',
    label: 'Notifications',
  ),

  /// Coarse counts as granted. Android 12+ lets the user answer "Approximate",
  /// and an approximate fix still puts the delivery pin in the right
  /// neighbourhood.
  location(key: 'location', target: 'location', label: 'Location');

  const AppPermission({required this.key, required this.target, required this.label});

  /// Distinguishes the stored records of the two permissions.
  final String key;

  /// The name the native side knows this permission by.
  final String target;

  /// For the log. There is no in-app surface for it — the app draws nothing.
  final String label;
}

/// Asks Android for the permissions the app needs, on every launch, until the
/// user says yes.
///
/// ## The rule
///
/// A permission is asked for when all three hold:
///
/// * the user has not granted it;
/// * this app has never asked before, **or** the system still has a dialog left
///   to show;
/// * it is not already granted for some other reason.
///
/// They are asked one after another, never together, so two system dialogs
/// cannot end up stacked on top of each other.
///
/// ## Why "until granted" rather than "once"
///
/// The previous behaviour asked once per install and never again, which is
/// defensible for a question you only get one shot at. It is not defensible
/// when the reason the user said no was that the dialog arrived before they knew
/// what the app was: they may well have said yes to a moment later. This asks
/// again on the next launch, which is the last opportunity the app has before
/// the user gives up on the feature entirely.
///
/// ## Why it still stops
///
/// `canAsk` is the system's own answer to "would a dialog actually appear", and
/// it goes false permanently once the user declines for good — Android 11 and
/// newer treat a second refusal as "don't ask again". Asking past that point
/// would be a request the system silently refuses, every launch, forever, so
/// the app stops and says so in the log instead.
///
/// The only way out from there is the user themselves, in system settings.
/// There is no in-app prompt pointing them at it, because this app draws
/// nothing over the page; the website's own "Use my current location" message
/// tells the user where to look.
abstract final class AppPermissions {
  const AppPermissions._();

  static const MethodChannel _channel = MethodChannel('com.lyaideu.app/permissions');

  /// Stored record of whether the question has ever been put to the user.
  ///
  /// Not a record of the answer. It exists for one reason that the platform
  /// cannot answer on its own: `canAsk` is false both for a permission nobody has
  /// asked about and for one the user has refused for good, and only this
  /// record tells the two apart. Without it the very first prompt would be
  /// suppressed as though it had already been refused.
  ///
  /// Namespaced and versioned per permission because it outlives any particular
  /// version of this class, and because a change to what is stored must be able
  /// to change the key alongside it.
  static String askedKey(AppPermission permission) =>
      'lyaiideu_permission_asked_${permission.key}_v1';

  /// Whether [permission] is granted right now.
  static Future<bool> isGranted(AppPermission permission) =>
      _invoke('isGranted', permission);

  /// Whether Android would still show a dialog for [permission].
  static Future<bool> canAsk(AppPermission permission) =>
      _invoke('canAsk', permission);

  /// Shows the system dialog for [permission], if it would show one at all.
  ///
  /// Returns whether it is granted afterwards, which is `false` for a refusal,
  /// for "don't allow", and for any failure to reach the native side — all
  /// three meaning the same thing to every caller here.
  static Future<bool> request(AppPermission permission) =>
      _invoke('request', permission);

  /// Asks for [permission] if it is not granted and the system will still ask.
  ///
  /// Returns whether it is granted afterwards, so a caller can tell "already
  /// held" from "asked and refused".
  ///
  /// A failure to reach the native side, or an exception, is a `false` and never
  /// a throw: permissions are not what this app is, and a device that will not
  /// answer must still load lyaideu.com.
  static Future<bool> askFor(AppPermission permission) async {
    try {
      if (await isGranted(permission)) return true;

      final askedBefore = await _hasAsked(permission);

      // Both halves of this condition are needed, and neither can be short
      // circuited. `canAsk` is false for a permission nobody has asked about,
      // so it cannot be consulted on its own or the very first prompt would be
      // suppressed as a refusal. And it must be consulted *after* the app knows
      // it has asked before, because that is the only way a refusal for good can
      // ever be recognised: without this the app would keep calling
      // `requestPermissions` on every launch for ever, against a system that
      // silently refuses it every time.
      if (askedBefore && !await canAsk(permission)) {
        debugPrint(
          '${permission.label} was declined for good. Android will not ask '
          'again; it can only be granted from system settings.',
        );
        return false;
      }

      final granted = await request(permission);
      await _recordAsked(permission);
      return granted;
    } on Object catch (error) {
      // Deliberately does *not* record the ask. A question the user never saw
      // must not be counted as asked, or a device that could not reach the
      // system dialog would never get to ask at all.
      debugPrint('${permission.label} permission could not be requested: $error');
      return false;
    }
  }

  /// Asks for every permission this app needs, one after another.
  ///
  /// Sequential on purpose. Two system permission dialogs requested together
  /// arrive on top of each other, and the user answers one without ever seeing
  /// what the second was asking for.
  ///
  /// Called from exactly one place — `AppEntryGate._askPermissions` — which is
  /// the point where the app has finished deciding what to show and is about to
  /// settle on the website. On a first launch that is after the onboarding has
  /// been finished or skipped, so these dialogs never land on top of it.
  ///
  /// Never throws. A failure on one permission must not stop the other from
  /// being asked, and neither must stop the app starting.
  static Future<void> requestOnLaunch() async {
    for (final permission in AppPermission.values) {
      try {
        await askFor(permission);
      } on Object catch (error) {
        debugPrint('${permission.label} permission failed on launch: $error');
      }
    }
  }

  /// Runs one call to the native side.
  ///
  /// Failures are allowed to propagate rather than being turned into a `false`
  /// here, because the two mean very different things to [askFor]:
  ///
  /// * `false` is the user saying no, and the question *was* put to them.
  /// * A throw is the question never reaching them at all.
  ///
  /// Swallowing the second as a `false` would let a single transient native
  /// failure be recorded as "we asked", after which the next launch would read
  /// the permission as refused for good and never ask again. Every caller that
  /// must not throw handles that itself.
  static Future<bool> _invoke(String method, AppPermission permission) async =>
      await _channel.invokeMethod<bool>(method, <String, dynamic>{
        'target': permission.target,
      }) ??
      false;

  static Future<bool> _hasAsked(AppPermission permission) async {
    try {
      return await SharedPreferencesAsync().getBool(askedKey(permission)) ??
          false;
    } on Object {
      // An unreadable record is treated as "never asked". That direction costs
      // one redundant dialog at worst; the other direction would silently
      // suppress the first prompt forever.
      return false;
    }
  }

  static Future<void> _recordAsked(AppPermission permission) async {
    try {
      await SharedPreferencesAsync().setBool(askedKey(permission), true);
    } on Object catch (error) {
      debugPrint('Could not record the ${permission.label} prompt: $error');
    }
  }
}
