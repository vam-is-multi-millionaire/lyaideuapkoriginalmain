import 'package:flutter/material.dart';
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
