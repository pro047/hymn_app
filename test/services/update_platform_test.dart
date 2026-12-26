import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/services/update_platform.dart';

void main() {
  const platform = ChannelUpdatePlatform();
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  final calls = <MethodCall>[];

  void answer(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(ChannelUpdatePlatform.channel, (call) {
      calls.add(call);
      return handler(call);
    });
  }

  setUp(calls.clear);
  tearDown(() => messenger.setMockMethodCallHandler(
      ChannelUpdatePlatform.channel, null));

  // The names MainActivity.kt answers to.
  test('FR-3 FR-6 the build and the path come from the channel', () async {
    answer((call) async => call.method == 'installedBuild' ? 4 : '/c/a.apk');

    expect(await platform.installedBuild(), 4);
    expect(await platform.apkPath(), '/c/a.apk');
    expect(calls.map((c) => c.method), ['installedBuild', 'apkPath']);
  });

  test('AC-8 install sends the path', () async {
    answer((_) async => null);

    await platform.install('/c/a.apk');

    expect(calls.single.method, 'install');
    expect(calls.single.arguments, '/c/a.apk');
  });

  test('AC-11 a native install error is thrown', () async {
    answer((_) async => throw PlatformException(code: 'app_update'));

    await expectLater(
        platform.install('/c/a.apk'), throwsA(isA<PlatformException>()));
  });
}
