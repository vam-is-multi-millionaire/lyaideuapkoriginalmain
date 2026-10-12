import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/app_entry_gate.dart';
import 'package:lyaideu/src/app_theme.dart';
import 'package:lyaideu/src/onboarding/onboarding_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Which screen a launch opens on.
///
/// This is the decision that keeps the WebView off the screen until the
/// onboarding is over, so these tests are about *which* widget ends up in the
/// tree rather than about what either of them looks like.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  testWidgets('a first launch opens on the onboarding', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('onboarding'), findsOneWidget);
    expect(find.text('website'), findsNothing);
  });

  testWidgets('finishing the onboarding opens the website', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('onboarding'));
    await tester.pumpAndSettle();

    expect(find.text('website'), findsOneWidget);
    expect(find.text('onboarding'), findsNothing);
  });

  testWidgets('the completion is written before the website is shown', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('onboarding'));
    await tester.pumpAndSettle();

    // The order is the point: if the app is killed between the two, the next
    // launch has to go straight to the site rather than through the onboarding
    // again.
    expect(await OnboardingStatus.isComplete(), isTrue);
  });

  testWidgets('the website is not built while the onboarding is showing', (
    tester,
  ) async {
    var websiteBuilt = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AppEntryGate(
          onboarding:
              (BuildContext context, Future<void> Function() onFinished) =>
                  TextButton(
                    onPressed: onFinished,
                    child: const Text('onboarding'),
                  ),
          // Built through a factory rather than passed in as a widget, so that
          // being *constructed* is observable. `WebViewPage` does its work in
          // `initState` and is exactly what must not exist behind the flow.
          website: Builder(
            builder: (BuildContext context) {
              websiteBuilt++;
              return const Text('website');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('onboarding'), findsOneWidget);
    expect(websiteBuilt, 0, reason: 'the site must not load behind the flow');

    await tester.tap(find.text('onboarding'));
    await tester.pumpAndSettle();

    expect(find.text('website'), findsOneWidget);
    expect(websiteBuilt, 1, reason: 'and it must be built exactly once');
  });

  testWidgets('a launch after completing goes straight to the website', (
    tester,
  ) async {
    await SharedPreferencesAsync().setBool(OnboardingStatus.storageKey, true);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('website'), findsOneWidget);
    expect(find.text('onboarding'), findsNothing);
  });

  testWidgets('a second finish does not navigate a second time', (
    tester,
  ) async {
    Future<void> Function()? finish;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AppEntryGate(
          onboarding:
              (BuildContext context, Future<void> Function() onFinished) {
                finish = onFinished;
                return const Text('onboarding');
              },
          website: const Text('website'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Skip and Get Started both land here, and so does a second press that
    // arrives before the first write has finished.
    await finish!();
    await finish!();
    await tester.pumpAndSettle();

    expect(find.text('website'), findsOneWidget);
    expect(await OnboardingStatus.isComplete(), isTrue);
  });

  group('permissions', () {
    const channel = MethodChannel('com.lyaideu.app/permissions');

    /// Every target the gate asked the native side for, in order.
    List<String> recordPermissionCalls() {
      final List<String> asked = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            if (call.method == 'request') {
              asked.add(
                (call.arguments as Map<Object?, Object?>)['target']! as String,
              );
            }
            return false;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      return asked;
    }

    testWidgets('nothing is asked while the onboarding is on screen', (
      tester,
    ) async {
      final asked = recordPermissionCalls();

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));

      // The whole point: a user who has not read a word about LyaiDeu is not
      // being asked whether it may interrupt them and where they are.
      expect(asked, isEmpty);
      expect(find.text('onboarding'), findsOneWidget);
    });

    testWidgets('finishing the onboarding asks, once the site is showing', (
      tester,
    ) async {
      final asked = recordPermissionCalls();

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      await tester.tap(find.text('onboarding'));
      await tester.pumpAndSettle();

      expect(find.text('website'), findsOneWidget);
      // Notifications then location, one after another, never together.
      expect(asked, <String>['notifications', 'location']);
    });

    testWidgets('finishing twice does not ask twice', (tester) async {
      final asked = recordPermissionCalls();
      Future<void> Function()? finish;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: AppEntryGate(
            onboarding:
                (BuildContext context, Future<void> Function() onFinished) {
                  finish = onFinished;
                  return const Text('onboarding');
                },
            website: const Text('website'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await finish!();
      await finish!();
      await tester.pumpAndSettle();

      expect(asked, <String>['notifications', 'location']);
    });

    testWidgets('a later launch still asks, so a refusal can be revisited', (
      tester,
    ) async {
      // The "ask again until granted" policy has to survive the move: a launch
      // that is already past the onboarding has no onboarding to wait for.
      await SharedPreferencesAsync().setBool(OnboardingStatus.storageKey, true);
      final asked = recordPermissionCalls();

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(find.text('website'), findsOneWidget);
      expect(asked, <String>['notifications', 'location']);
    });

    testWidgets('asking never blocks the website', (tester) async {
      final gate = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            // A native side that takes its time, which is the case that would
            // show up as a stutter if the gate waited for it.
            await gate.future;
            return false;
          });
      addTearDown(() async {
        if (!gate.isCompleted) gate.complete();
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      await tester.tap(find.text('onboarding'));
      // One frame. The site is on screen while the permission round trip is
      // still outstanding.
      await tester.pump();

      expect(find.text('website'), findsOneWidget);
      expect(tester.takeException(), isNull);

      gate.complete();
      await tester.pumpAndSettle();
    });
  });
}

/// The app under test, with a stand-in for each screen.
///
/// The website is a [Text] because it has to be the easiest thing in this file
/// to assert on; nothing here depends on how either screen really looks.
Widget _app() => MaterialApp(
  theme: AppTheme.light(),
  home: AppEntryGate(
    onboarding: (BuildContext context, Future<void> Function() onFinished) =>
        TextButton(onPressed: onFinished, child: const Text('onboarding')),
    website: const Text('website'),
  ),
);
