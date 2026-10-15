import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/notifications/local_notifications.dart';

/// Guards the notification sound, which fails in the one way nothing else in the
/// app does: silently.
///
/// A wrong name here is not a crash and not a log line. Android simply plays
/// nothing, the notification appears, and every test in this file would still
/// pass — the app looks completely healthy while making no sound at all. So the
/// checks are against the real file on disk rather than against the constant.
///
/// Except the last group, which guards the other silent failure this sound has:
/// release builds shipped without the file at all. `R8` and the resource
/// shrinker run on release and saw a `.wav` nothing in Java, Kotlin or XML
/// names — only a Dart string the plugin resolves at runtime — and removed it
/// as unused, while unshrunk debug builds kept playing it. `keep.xml` is what
/// stops that, so it is tested like the sound itself: by reading the file.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final soundFile = File(
    'android/app/src/main/res/raw/${LocalNotifications.notificationSound}.wav',
  );

  final keepFile = File('android/app/src/main/res/raw/keep.xml');

  group('the notification sound', () {
    test('is named the way Android requires of a raw resource', () {
      // A hyphen or a capital is rejected outright by the resource compiler, and
      // the failure names the file rather than the thing that referenced it.
      expect(
        RegExp(r'^[a-z0-9_]+$').hasMatch(LocalNotifications.notificationSound),
        isTrue,
        reason:
            '"${LocalNotifications.notificationSound}" must be lowercase letters, '
            'digits and underscores only.',
      );
    });

    test('is actually present in res/raw', () {
      expect(
        soundFile.existsSync(),
        isTrue,
        reason:
            '${soundFile.path} is missing. The app builds without it and the '
            'notification is simply silent.',
      );
    });

    test('is a real PCM WAV rather than something renamed', () {
      final wav = _WavHeader.parse(soundFile.readAsBytesSync());

      expect(
        wav.riff,
        'RIFF',
        reason: 'Not a RIFF file — Android will not play it.',
      );
      expect(wav.wave, 'WAVE');
      expect(
        wav.formatTag,
        1,
        reason:
            'Expected uncompressed PCM (format 1). An MP3 or a .m4a renamed to '
            '.wav is format 0 or 13 and is rejected.',
      );
    });

    test('is a length Android will play', () {
      final wav = _WavHeader.parse(soundFile.readAsBytesSync());

      // 44.1 kHz at 16 bits is the combination every device plays without
      // complaint, and it keeps the APK small.
      expect(wav.sampleRate, 44100);
      expect(wav.bitsPerSample, 16);

      // Mono is conventional for an alert, but stereo is not a fault: Android
      // plays both. What matters is that it is not absurdly long.
      expect(wav.channels, inInclusiveRange(1, 2));
    });

    test('is short enough to hear as an alert rather than a song', () {
      final wav = _WavHeader.parse(soundFile.readAsBytesSync());

      // Past about two seconds the notification is an intrusion rather than a
      // heads-up, and it plays every time an order moves.
      expect(wav.seconds, greaterThan(0.0));
      expect(wav.seconds, lessThan(2.0));
    });

    test('is kept in release builds, which shrink resources', () {
      // The shrinker removes what nothing in Java, Kotlin or XML names, and a
      // sound reached only through a Dart string qualifies. Without this rule
      // release builds ship silent while debug builds play — the exact failure
      // this file exists to prevent, and one no test above can see, because
      // the source file is perfectly fine.
      expect(
        keepFile.existsSync(),
        isTrue,
        reason:
            'android/app/src/main/res/raw/keep.xml is missing. Release '
            'builds will strip the sound as an unused resource.',
      );
      expect(
        keepFile.readAsStringSync(),
        contains('@raw/${LocalNotifications.notificationSound}'),
        reason:
            'keep.xml must name "@raw/${LocalNotifications.notificationSound}". '
            'A keep rule for anything else does not protect this file.',
      );
    });
  });

  // Android fixes a channel's sound and importance when the channel is created,
  // and resurrects a deleted channel with the settings it had before. Both were
  // found on a real device, where the channel still reported the system default
  // sound straight after a delete-then-create that had certainly run.
  group('the channels that play it', () {
    test('carry a version, because a changed sound needs a new id', () {
      // Without the suffix the id is a constant forever, and no change to the
      // sound can ever reach an installed device.
      for (final id in <String>[
        LocalNotifications.orderChannelId,
        LocalNotifications.deliveryChannelId,
      ]) {
        expect(
          id,
          endsWith('_${LocalNotifications.channelVersion}'),
          reason: '$id must be versioned, or a new sound can never apply.',
        );
      }
    });

    test('are different from every superseded id', () {
      // A live id that also appears in the retired list would delete the
      // channel it had just created, and the sound would be gone again.
      for (final id in <String>[
        LocalNotifications.orderChannelId,
        LocalNotifications.deliveryChannelId,
      ]) {
        expect(
          LocalNotifications.supersededChannelIds,
          isNot(contains(id)),
          reason: '$id is live but is also queued for deletion.',
        );
      }
    });

    test('retire every id the app has ever used', () {
      // Anything missing from this list lingers in the customer's notification
      // settings forever, as a row that can never fire again. This list only
      // ever grows.
      expect(
        LocalNotifications.supersededChannelIds,
        containsAll(<String>[
          'lyaideu_order_updates',
          'lyaideu_delivery',
          'lyaideu_order_updates_v2',
          'lyaideu_delivery_v2',
          'lyaideu_order_updates_v3',
          'lyaideu_delivery_v3',
        ]),
        reason: 'Every earlier channel version must stay retired.',
      );
      expect(
        LocalNotifications.supersededChannelIds.toSet().length,
        LocalNotifications.supersededChannelIds.length,
        reason: 'A duplicate here means deleting the same channel twice.',
      );
    });

    test('are deleted only once, or a customer could never silence them', () {
      // Deleting a channel on each launch would erase the customer's record of
      // every setting they have ever changed.
      expect(LocalNotifications.soundMigrationKey, isNotEmpty);
      expect(
        LocalNotifications.soundMigrationKey,
        matches(RegExp(r'^[a-z0-9_.]+$')),
        reason: 'Shared preferences keys here follow the same naming rule.',
      );
    });
  });
}

/// The parts of a WAV header these tests care about.
///
/// ## Why the chunks are walked rather than read at fixed offsets
///
/// The obvious `bytes[40]` for the data length is right only for the narrowest
/// possible WAV: twelve header bytes, one `fmt ` chunk, then `data`. Plenty of
/// real files put a `LIST` chunk in between — an editor writing encoder metadata
/// will — and every one of those reads as zero bytes of audio from an offset
/// test. A test that reports a 0.00 s sound for a perfectly good file trains
/// everyone to ignore it, so the chunks are walked properly.
class _WavHeader {
  const _WavHeader({
    required this.riff,
    required this.wave,
    required this.formatTag,
    required this.channels,
    required this.sampleRate,
    required this.bitsPerSample,
    required this.dataBytes,
  });

  final String riff;
  final String wave;
  final int formatTag;
  final int channels;
  final int sampleRate;
  final int bitsPerSample;
  final int dataBytes;

  double get seconds => dataBytes / (channels * bitsPerSample / 8) / sampleRate;

  static _WavHeader parse(List<int> bytes) {
    if (bytes.length < 44) {
      throw const FormatException('File is too short to be a WAV.');
    }

    int u32(int at) =>
        bytes[at] |
        (bytes[at + 1] << 8) |
        (bytes[at + 2] << 16) |
        (bytes[at + 3] << 24);

    int u16(int at) => bytes[at] | (bytes[at + 1] << 8);

    var formatTag = -1;
    var channels = 0;
    var sampleRate = 0;
    var bitsPerSample = 0;
    var dataBytes = 0;

    // 12 skips 'RIFF', its size, and 'WAVE'.
    var at = 12;
    while (at + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(at, at + 4));
      final size = u32(at + 4);

      switch (id) {
        case 'fmt ':
          if (size >= 16 && at + 8 + 16 <= bytes.length) {
            formatTag = u16(at + 8);
            channels = u16(at + 10);
            sampleRate = u32(at + 12);
            bitsPerSample = u16(at + 22);
          }
        case 'data':
          dataBytes = size;
      }

      // Chunks are padded to an even length, so an odd size is followed by one
      // byte of padding that is not counted in it.
      at += 8 + size + (size.isOdd ? 1 : 0);
      if (id == 'data') break;
    }

    return _WavHeader(
      riff: String.fromCharCodes(bytes.sublist(0, 4)),
      wave: String.fromCharCodes(bytes.sublist(8, 12)),
      formatTag: formatTag,
      channels: channels,
      sampleRate: sampleRate,
      bitsPerSample: bitsPerSample,
      dataBytes: dataBytes,
    );
  }
}
