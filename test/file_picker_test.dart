import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyaideu/src/web/file_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.lyaideu.app/file_picker');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return <String>['content://media/external/images/media/42'];
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('asks the native picker for the types the page accepts', () async {
    final uris = await FilePicker.pick(
      acceptTypes: const ['image/png', 'image/jpeg'],
      allowMultiple: true,
    );

    expect(uris, ['content://media/external/images/media/42']);
    expect(calls, hasLength(1));
    expect(calls.single.method, 'pickFiles');
    expect(calls.single.arguments, {
      'mimeTypes': ['image/png', 'image/jpeg'],
      'allowMultiple': true,
    });
  });

  test('forwards a single selection request', () async {
    await FilePicker.pick(acceptTypes: const [], allowMultiple: false);

    expect(calls.single.arguments, {
      'mimeTypes': <String>[],
      'allowMultiple': false,
    });
  });

  test('reports a cancelled picker as no files', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);

    expect(
      await FilePicker.pick(acceptTypes: const [], allowMultiple: false),
      isEmpty,
    );
  });

  test('reports a native failure as no files instead of throwing', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          channel,
          (call) async => throw PlatformException(code: 'no_picker'),
        );

    expect(
      await FilePicker.pick(acceptTypes: const [], allowMultiple: false),
      isEmpty,
    );
  });
}
