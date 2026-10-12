import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/onboarding/onboarding_status.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Whether the onboarding is remembered between launches.
///
/// The in-memory store stands in for the platform one, the same way the
/// notification permission tests use it, so these run without a device.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  tearDown(() {
    SharedPreferencesAsyncPlatform.instance = null;
  });

  test('a fresh install has not been onboarded', () async {
    expect(await OnboardingStatus.isComplete(), isFalse);
  });

  test('completing is remembered', () async {
    await OnboardingStatus.markComplete();

    expect(await OnboardingStatus.isComplete(), isTrue);
  });

  test('the flag is the documented key, so a reinstall can clear exactly it', () async {
    await OnboardingStatus.markComplete();

    // Spelled out rather than only round-tripped through this class: the value
    // is data on the user's device, and a rename would silently send everyone
    // back through the onboarding.
    expect(
      await SharedPreferencesAsync().getBool('hasCompletedOnboarding'),
      isTrue,
    );
    expect(OnboardingStatus.storageKey, 'hasCompletedOnboarding');
  });

  test('completing twice is harmless', () async {
    await OnboardingStatus.markComplete();
    await OnboardingStatus.markComplete();

    expect(await OnboardingStatus.isComplete(), isTrue);
  });

  test('a store that cannot be read reads as "not yet", not as a crash', () async {
    // The direction matters. A failed read that answered "complete" would skip
    // the onboarding for good for a user who has never seen it.
    SharedPreferencesAsyncPlatform.instance = _BrokenPreferences();

    expect(await OnboardingStatus.isComplete(), isFalse);
  });

  test('a store that cannot be written to does not block finishing', () async {
    SharedPreferencesAsyncPlatform.instance = _BrokenPreferences();

    // Must not throw: the user is on their way to the website either way, and a
    // disk write that never lands is not worth holding them on this screen.
    await expectLater(OnboardingStatus.markComplete(), completes);
  });
}

/// A store where the two calls this feature makes both fail, standing in for the
/// platform channel being unavailable.
///
/// `base`, because the in-memory store it borrows from is, and only the two
/// methods being exercised are overridden: everything else it inherits works
/// normally, which is exactly the shape of a store that is present but failing.
final class _BrokenPreferences extends InMemorySharedPreferencesAsync {
  _BrokenPreferences() : super.empty();

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async =>
      throw UnimplementedError(key);

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async => throw UnimplementedError(key);
}
