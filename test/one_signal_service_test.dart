import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/notifications/one_signal_service.dart';

void main() {
  group('OneSignalService.isRegistered accepts only a server-assigned id', () {
    test('for the id OneSignal hands back once the device has registered', () {
      expect(
        OneSignalService.isRegistered('0e4a1f6c-3b5d-4a7e-9c21-8f0b2d6e5a13'),
        isTrue,
      );
    });

    test('but not for the placeholder the SDK invents locally', () {
      // This is the whole reason the helper exists. During initialization the
      // SDK hands out a `local-` id so that code reading it always has
      // something; treating that as a registration would raise the
      // integration dialog on a device that is not registered at all — and
      // worse, raise it once and then never again, because the real id that
      // arrives moments later would find the "already shown" flag set.
      expect(OneSignalService.isRegistered('local-0e4a1f6c'), isFalse);
      expect(OneSignalService.isRegistered('local-'), isFalse);
    });

    test('but not for an id that has not arrived yet', () {
      // What `OneSignal.User.pushSubscription.id` returns before the SDK has
      // been initialized at all.
      expect(OneSignalService.isRegistered(null), isFalse);
      expect(OneSignalService.isRegistered(''), isFalse);
    });
  });
}
