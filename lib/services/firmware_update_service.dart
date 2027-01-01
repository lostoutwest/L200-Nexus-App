import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../protocol/command_auth.dart';
import '../protocol/l200_protocol.dart';

class FirmwareUpdateService {
  FirmwareUpdateService({http.Client? client})
    : _client = client ?? http.Client();
  final http.Client _client;
  static final _base = Uri.parse(L200Protocol.wifiBaseUrl);
  void close() => _client.close();

  Future<Map<String, dynamic>> status() async {
    final response = await _client
        .get(_base.resolve('/api/status'), headers: {'Connection': 'close'})
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200)
      throw StateError('Cannot read L200 controller status');
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  static void validateImage(Uint8List bytes, int maxSize) {
    if (bytes.length < 24 || bytes.length > maxSize || bytes[0] != 0xe9) {
      throw const FormatException(
        'Select the NodeMCU-32S application firmware.bin within the controller size limit.',
      );
    }
    // esp_image_header_t: 16-bit chip_id at byte 12; classic ESP32 = 0.
    if (bytes[12] != 0 || bytes[13] != 0) {
      throw const FormatException(
        'Wrong ESP32 chip. ATEA / ESP32-C6 images cannot be installed on the L200.',
      );
    }
  }

  Future<void> upload(Uint8List bytes, void Function(double) progress) async {
    await CommandAuth.ensureConfigured();
    final snapshot = await status();
    if (snapshot['ota_supported'] != true ||
        snapshot['ota_ready'] != true ||
        snapshot['ota_busy'] == true ||
        snapshot['ota_target'] != 'nodemcu32s') {
      throw StateError(
        'OTA is unavailable or disabled. Until engine feedback is verified, enable the USB bench update window with loads disconnected.',
      );
    }
    final maxSize = snapshot['ota_max_size'];
    if (maxSize is! int || maxSize <= 0)
      throw StateError('Controller did not provide an update size limit');
    validateImage(bytes, maxSize);
    final envelope = CommandAuth.otaEnvelope(
      size: bytes.length,
      digest: sha256.convert(bytes).toString(),
      status: snapshot,
    );
    final authorization = await _client
        .post(
          _base.resolve('/api/ota/authorize'),
          headers: {'Content-Type': 'application/json', 'Connection': 'close'},
          body: jsonEncode(envelope),
        )
        .timeout(const Duration(seconds: 5));
    if (authorization.statusCode != 200)
      throw StateError(
        'Update authorization refused (${authorization.statusCode})',
      );
    final ticket =
        (jsonDecode(authorization.body) as Map<String, dynamic>)['ticket'];
    if (ticket is! String || !RegExp(r'^[0-9a-f]{32}$').hasMatch(ticket))
      throw StateError('Invalid upload ticket');
    final request =
        _ProgressUpload('POST', _base.resolve('/api/ota/upload'), progress)
          ..headers['Connection'] = 'close'
          ..headers['X-L200-OTA-Token'] = ticket
          ..files.add(
            http.MultipartFile.fromBytes(
              'firmware',
              bytes,
              filename: 'firmware.bin',
            ),
          );
    // Never retry an upload. If the response is lost, reconnect and inspect firmware version.
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(const Duration(seconds: 125)),
    ).timeout(const Duration(seconds: 125));
    if (response.statusCode != 200)
      throw StateError(
        'Firmware rejected (${response.statusCode}): ${response.body}',
      );
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    if (result['ok'] != true || result['rebooting'] != true)
      throw StateError('Controller did not confirm update activation');
  }
}

class _ProgressUpload extends http.MultipartRequest {
  _ProgressUpload(super.method, super.url, this.onProgress);
  final void Function(double) onProgress;
  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var sent = 0;
    return http.ByteStream(
      super.finalize().transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (data, sink) {
            sent += data.length;
            onProgress((sent / total).clamp(0.0, 1.0));
            sink.add(data);
          },
        ),
      ),
    );
  }
}
