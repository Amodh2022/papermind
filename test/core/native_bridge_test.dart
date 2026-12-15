import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:papermind/core/native/device_profile.dart';
import 'package:papermind/core/native/native_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(MethodChannelNativeBridge.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final bridge = MethodChannelNativeBridge();

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('recognizeText sends the path and returns the text', () async {
    MethodCall? seen;
    messenger.setMockMethodCallHandler(channel, (call) async {
      seen = call;
      return 'Hello from OCR';
    });
    expect(await bridge.recognizeText('/tmp/page.png'), 'Hello from OCR');
    expect(seen?.method, 'recognizeText');
    expect(seen?.arguments, {'path': '/tmp/page.png'});
  });

  test('platform errors become NativeBridgeException', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async =>
          throw PlatformException(code: 'ocr_failed', message: 'blurry'),
    );
    expect(
      () => bridge.recognizeText('/x.png'),
      throwsA(
        isA<NativeBridgeException>().having(
          (e) => e.code,
          'code',
          'ocr_failed',
        ),
      ),
    );
  });

  test('deviceProfile parses what the platform sends', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'model': 'Pixel 9',
        'manufacturer': 'Google',
        'os': 'Android 16 (API 36)',
        'cpuCores': 8,
        'totalRamBytes': 12 * (1 << 30),
        'thermalState': 'nominal',
        'lowPowerMode': false,
      },
    );
    final profile = await bridge.deviceProfile();
    expect(profile.displayName, 'Google Pixel 9');
    expect(profile.ramLabel, '12.0 GB RAM');
    expect(profile.cpuCores, 8);
    expect(profile.lowPowerMode, isFalse);
    expect(DeviceProfile.fromMap(profile.toMap()), profile);
  });

  test('deviceProfile is unknown when the platform side is missing', () async {
    expect(await bridge.deviceProfile(), DeviceProfile.unknown);
  });
}
