import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps the device screen on. Answered by MainActivity.kt.
class ScreenAwake {
  static const MethodChannel channel = MethodChannel('hymn/screen');

  /// Never throws: web and tests have no such channel.
  static Future<void> keepOn(bool on) async {
    try {
      await channel.invokeMethod<void>('keepOn', on);
    } catch (e) {
      debugPrint('keeping the screen on failed: ${e.runtimeType}');
    }
  }
}
