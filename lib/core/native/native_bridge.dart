import 'package:flutter/services.dart';

import 'device_profile.dart';

/// The work that belongs to the platform: OCR and hardware facts.
///
/// OCR runs on ML Kit's bundled Latin model on Android and on the Vision
/// framework on iOS, both fully on-device. The Dart side never sees a pixel
/// pipeline; it hands over an image file and gets text back.
abstract interface class NativeBridge {
  /// Recognises the text in the image at [imagePath].
  Future<String> recognizeText(String imagePath);

  /// Model, chipset, RAM, cores and thermal state of this device.
  Future<DeviceProfile> deviceProfile();
}

/// Thrown when the platform side reports a failure.
class NativeBridgeException implements Exception {
  const NativeBridgeException(this.code, this.message);

  final String code;
  final String? message;

  @override
  String toString() => 'NativeBridgeException($code): ${message ?? ''}';
}

class MethodChannelNativeBridge implements NativeBridge {
  MethodChannelNativeBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'dev.amodh.papermind/native';

  final MethodChannel _channel;

  @override
  Future<String> recognizeText(String imagePath) async {
    try {
      final text = await _channel.invokeMethod<String>('recognizeText', {
        'path': imagePath,
      });
      return text ?? '';
    } on PlatformException catch (e) {
      throw NativeBridgeException(e.code, e.message);
    }
  }

  @override
  Future<DeviceProfile> deviceProfile() async {
    try {
      final map = await _channel.invokeMapMethod<Object?, Object?>(
        'deviceProfile',
      );
      return map == null ? DeviceProfile.unknown : DeviceProfile.fromMap(map);
    } on PlatformException catch (e) {
      throw NativeBridgeException(e.code, e.message);
    } on MissingPluginException {
      return DeviceProfile.unknown;
    }
  }
}
