import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Device key stays in memory for this app session, never preferences or logs.
/// A fresh server challenge is fetched for every command; commands are never retried.
class CommandAuth {
  static String? _keyHex;
  static Future<String?> Function()? keyLoader;
  static Future<void>? _restoring;
  static int _revision = 0;

  static void clear() { _revision++; _keyHex = null; }

  /// Restores the same app-private key used by native Bluetooth and widgets.
  static Future<void> ensureConfigured() async {
    if (_keyHex != null) return;
    final pending = _restoring;
    if (pending != null) { await pending; }
    else {
      final revision = _revision;
      final task = () async {
        final saved = await keyLoader?.call();
        if (_revision == revision && _keyHex == null && saved != null) configure(saved);
      }();
      _restoring = task;
      try { await task; } finally { if (identical(_restoring, task)) _restoring = null; }
    }
    if (_keyHex == null) throw StateError('Pair this phone in Connection first');
  }

  static void configure(String key) {
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(key.trim())) {
      throw const FormatException('Enter the 64-character device command key');
    }
    _revision++;
    _keyHex = key.trim().toLowerCase();
  }

  static Map<String, dynamic> envelope(
    String command,
    Map<String, dynamic> status,
  ) {
    final key = _keyHex;
    if (key == null) {
      throw StateError('Enter your device command key in Connection');
    }
    final nonce = status['nonce'];
    if (status['protocol'] != 2 ||
        nonce is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(nonce)) {
      throw StateError('Controller does not support secure protocol v2');
    }
    final bytes = List<int>.generate(
      32,
      (i) => int.parse(key.substring(i * 2, i * 2 + 2), radix: 16),
    );
    final mac = Hmac(
      sha256,
      bytes,
    ).convert(utf8.encode('L200-CMD-V2\n$nonce\n$command'));
    return {'command': command, 'nonce': nonce, 'mac': mac.toString()};
  }

  static Map<String, dynamic> otaEnvelope({
    required int size,
    required String digest,
    required Map<String, dynamic> status,
  }) {
    final key = _keyHex;
    if (key == null)
      throw StateError('Enter your device command key in Connection');
    final nonce = status['nonce'];
    if (status['protocol'] != 2 ||
        nonce is! String ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(nonce) ||
        status['ota_target'] != 'nodemcu32s' ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) ||
        size < 24) {
      throw StateError('Invalid OTA target, manifest or controller challenge');
    }
    final bytes = List<int>.generate(
      32,
      (i) => int.parse(key.substring(i * 2, i * 2 + 2), radix: 16),
    );
    final payload = 'L200-OTA-V1\n$nonce\nnodemcu32s\n$size\n$digest';
    return {
      'nonce': nonce,
      'target': 'nodemcu32s',
      'size': size,
      'sha256': digest,
      'mac': Hmac(sha256, bytes).convert(utf8.encode(payload)).toString(),
    };
  }
}
