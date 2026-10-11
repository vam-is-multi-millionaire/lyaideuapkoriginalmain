import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/permissions/app_permissions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The launch-time permission policy, for both permissions at once.
///
/// The behaviour under test is the one that changed: a refusal no longer ends
/// the conversation. The old design asked once per install and never again,
/// which meant a user who tapped "Don't allow" before they knew what the app was
/// lost the feature permanently.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.lyaideu.app/permissions');

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// Which permissions the app actually put a system dialog in front of the
  /// user for on this run. Recorded from the `request` calls, which are the
  /// only ones that can reach the user.
  final Set<AppPermission> prompted = <AppPermission>{};

  /// Everything the app asked the native side about, for order assertions.
  final List<({String method, String target})> calls =
      <({String method, String target})>[];

  void stub({required bool granted, bool? canAsk, bool? requestResult}) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final target = (call.arguments as Map)['target'] as String;
          calls.add((method: call.method, target: target));
          switch (call.method) {
            case 'isGranted':
              return granted;
            case 'canAsk':
              return canAsk ?? false;
            case 'request':
              final permission = AppPermission.values.firstWhere(
                (p) => p.target == target,
              );
              prompted.add(permission);
              return requestResult ?? granted;
          }
          return null;
        });
  }

  /// Marks [permission] as having been asked about, the way a previous launch
  /// left it.
  Future<void> markAsked(AppPermission permission) =>
      SharedPreferencesAsync().setBool(AppPermissions.askedKey(permission), true);

  Future<bool> wasAsked(AppPermission permission) async =>
      await SharedPreferencesAsync().getBool(
        AppPermissions.askedKey(permission),
      ) ??
      false;

  group('both permissions run the same policy', () {
    test('a granted permission is never asked for', () async {
      prompted.clear();
      stub(granted: true);

      for (final permission in AppPermission.values) {
        expect(
          await AppPermissions.askFor(permission),
          isTrue,
          reason: permission.name,
        );
      }
      expect(prompted, isEmpty);
    });

    test('the first launch asks both', () async {
      prompted.clear();
      stub(granted: false, canAsk: false, requestResult: true);

      await AppPermissions.requestOnLaunch();

      expect(prompted, AppPermission.values.toSet());
    });

    test('each permission keeps its own record', () async {
      // A user who allowed notifications but refused location must still be
      // asked for location. One shared flag would let the first answer suppress
      // the second question.
      stub(granted: false, canAsk: true, requestResult: false);

      await AppPermissions.requestOnLaunch();

      expect(await wasAsked(AppPermission.notifications), isTrue);
      expect(await wasAsked(AppPermission.location), isTrue);
      expect(
        AppPermissions.askedKey(AppPermission.notifications),
        isNot(AppPermissions.askedKey(AppPermission.location)),
      );
    });
  });

  group('a refusal does not end the conversation', () {
    test('the next launch asks again', () async {
      stub(granted: false, canAsk: true, requestResult: false);

      // First launch: the user says no, and the system still has a dialog to
      // show, so the app records that it asked.
      await AppPermissions.requestOnLaunch();
      expect(prompted, contains(AppPermission.location));

      // Second launch, same refusal. This is the behaviour the change is for.
      prompted.clear();
      await AppPermissions.requestOnLaunch();

      expect(prompted, contains(AppPermission.location));
      expect(prompted, contains(AppPermission.notifications));
    });

    test('it keeps asking for as long as the system will ask', () async {
      stub(granted: false, canAsk: true, requestResult: false);

      for (var launch = 0; launch < 5; launch++) {
        prompted.clear();
        await AppPermissions.requestOnLaunch();
        expect(prompted, hasLength(2), reason: 'launch $launch');
      }
    });

    test('and stops the moment the user says yes', () async {
      stub(granted: false, canAsk: true, requestResult: false);
      await AppPermissions.requestOnLaunch();
      expect(prompted, hasLength(2));

      prompted.clear();
      stub(granted: true);
      await AppPermissions.requestOnLaunch();

      expect(prompted, isEmpty);
    });

    test('a grant from system settings also stops it', () async {
      await markAsked(AppPermission.location);
      stub(granted: true);

      prompted.clear();
      await AppPermissions.requestOnLaunch();

      expect(prompted, isEmpty);
    });
  });

  group('it stops asking once Android has stopped asking', () {
    test('and does not call the system at all', () async {
      // The user has refused for good. Calling `requestPermissions` here would
      // be a request the system silently refuses on every launch, for ever,
      // which is precisely the busy work this check exists to avoid.
      await markAsked(AppPermission.location);
      stub(granted: false, canAsk: false);

      final granted = await AppPermissions.askFor(AppPermission.location);

      expect(granted, isFalse);
      expect(prompted, isEmpty);
      expect(calls.any((c) => c.method == 'request'), isFalse);
    });

    test('but a permission never asked about is still asked', () async {
      // The same `false` means "never asked" when there is no record, and
      // reading it as "refused for good" would suppress the very first prompt
      // of the app's life.
      stub(granted: false, canAsk: false, requestResult: true);

      final granted = await AppPermissions.askFor(AppPermission.location);

      expect(granted, isTrue);
      expect(prompted, contains(AppPermission.location));
    });

    test('a user who revokes it in settings gets asked again', () async {
      // Revoking from settings returns the permission to a state where Android
      // will show the dialog again, which is what `canAsk` reports. The app's
      // stored record must not veto it.
      await markAsked(AppPermission.notifications);
      stub(granted: false, canAsk: true, requestResult: true);

      expect(await AppPermissions.askFor(AppPermission.notifications), isTrue);
      expect(prompted, contains(AppPermission.notifications));
    });
  });

  group('nothing here can stop the app from starting', () {
    test('a failing channel is a refusal, not a crash', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'boom');
          });

      for (final permission in AppPermission.values) {
        expect(await AppPermissions.askFor(permission), isFalse);
      }
    });

    test('a missing native side is a refusal, not a crash', () async {
      for (final permission in AppPermission.values) {
        expect(await AppPermissions.askFor(permission), isFalse);
      }
    });

    test('one permission failing does not stop the other', () async {
      // They go through one loop. A throw on the first must not leave the second
      // unasked for the rest of this app's life.
      var callsMade = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (callsMade++ == 0) throw PlatformException(code: 'boom');
            return true;
          });

      await AppPermissions.requestOnLaunch();

      expect(callsMade, greaterThan(1));
    });

    test('a failed launch does not record the ask', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw PlatformException(code: 'boom');
          });

      await AppPermissions.requestOnLaunch();

      // A question the user never saw must not be counted as asked, or a device
      // that could not reach the dialog would never get to ask at all.
      expect(await wasAsked(AppPermission.location), isFalse);
    });
  });

  group('the two dialogs are never on screen together', () {
    test('the second is only asked once the first is answered', () async {
      // Android cannot show two permission dialogs at once, and requesting them
      // together produces a queue the user answers without ever seeing what the
      // second one was asking for.
      var inFlight = 0;
      var overlapped = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method != 'request') return false;
            if (inFlight > 0) overlapped = true;
            inFlight++;
            await Future<void>.delayed(Duration.zero);
            inFlight--;
            return true;
          });

      await AppPermissions.requestOnLaunch();

      expect(overlapped, isFalse);
    });
  });

  group('the stored record means what it says', () {
    test('it is namespaced per permission and versioned', () async {
      // It outlives any particular version of the policy, so a change to what
      // is stored has to be able to change the key alongside it.
      expect(
        AppPermissions.askedKey(AppPermission.location),
        'lyaiideu_permission_asked_location_v1',
      );
      expect(
        AppPermissions.askedKey(AppPermission.notifications),
        'lyaiideu_permission_asked_notification_v1',
      );
    });
  });
}
