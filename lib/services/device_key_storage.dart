import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../protocol/command_auth.dart';

class DeviceKeyStorage {
  static const _channel = MethodChannel('com.l200.sport/bluetooth');
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static void initialize() {
    if (supported) {
      CommandAuth.keyLoader = () => _channel.invokeMethod<String>('loadKey');
    }
  }
  static Future<bool> paired() async {
    if (!supported) return false;
    final status = await _channel.invokeMapMethod<String, dynamic>('keyStatus');
    return status?['ready'] == true && status?['saved'] == true;
  }
  static Future<void> pair(String key) async {
    final value = key.trim();
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(value)) {
      throw const FormatException('Enter the 64-character device command key');
    }
    if (supported) await _channel.invokeMethod<void>('key', {'key': value, 'remember': true});
    CommandAuth.configure(value);
  }
  static Future<void> reset() async {
    if (supported) await _channel.invokeMethod<void>('forgetKey');
    CommandAuth.clear();
  }
}
