import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/notifications/notification_permission.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  // The stored flag is a platform channel away, so the test binding has to
  // exist before the first one is set up.
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> requested;

  setUp(() {
    requested = <String>[];
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  /// Runs a launch in which the OS would still show a prompt.
  Future<void> launch({bool canRequest = true}) =>
      NotificationPermission.requestOnFirstLaunch(
        canRequest: () async => canRequest,
        request: () async {
          requested.add('asked');
          return true;
        },
      );

  /// Reads the flag the way a later launch would find it.
  Future<bool> hasAsked() async =>
      await SharedPreferencesAsync().getBool(NotificationPermission.askedKey) ??
      false;

  group('NotificationPermission asks once, on the first launch', () {
    test('and puts the question on that launch', () async {
      await launch();

      expect(requested, ['asked']);
    });

    test('and records that the user has been asked', () async {
      await launch();

      expect(await hasAsked(), isTrue);
    });

    test('but never on any launch after it', () async {
      await launch();
      await launch();
      await launch();

      // Once for the whole install, not once per launch.
      expect(requested, ['asked']);
    });

    test('and not before it either — the first launch is the one that asks', () async {
      // Nothing to assert beyond the single call: the point is that the very
      // first thing that happens is the question, with no prior launch needed.
      await NotificationPermission.requestOnFirstLaunch(
        canRequest: () async => true,
        request: () async {
          requested.add('asked');
          return true;
        },
      );

      expect(requested, ['asked']);
    });
  });

  group('NotificationPermission does not re-ask a settled question', () {
    test('when the OS says it would not show a prompt anyway', () async {
      // The user reinstalled: app data is gone, so the flag is gone, but
      // Android still has their previous answer recorded. Asking here would
      // send them to system settings instead of showing them a question they
      // have already answered.
      await launch(canRequest: false);

      expect(requested, isEmpty);
    });

    test('and still records it, so it is not re-checked forever', () async {
      await launch(canRequest: false);

      expect(await hasAsked(), isTrue);
    });
  });

  group('NotificationPermission does not spend the prompt on a failure', () {
    test('a request that throws leaves the next launch free to ask', () async {
      // The user never saw a question, so recording one would burn the only
      // prompt this app ever shows on something they never had the chance to
      // respond to.
      await expectLater(
        NotificationPermission.requestOnFirstLaunch(
          canRequest: () async => true,
          request: () async => throw Exception('no plugin'),
        ),
        throwsA(isA<Exception>()),
      );

      expect(await hasAsked(), isFalse);
    });

    test('and that next launch does ask', () async {
      await expectLater(
        NotificationPermission.requestOnFirstLaunch(
          canRequest: () async => true,
          request: () async => throw Exception('no plugin'),
        ),
        throwsA(isA<Exception>()),
      );

      await launch();

      expect(requested, ['asked']);
    });
  });
}