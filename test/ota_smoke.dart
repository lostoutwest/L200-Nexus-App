// Standalone transport checks: dart --enable-asserts test/ota_smoke.dart
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../lib/protocol/command_auth.dart';
import '../lib/services/firmware_update_service.dart';

Future<void> mustFail(Future<void> Function() action) async {
  var failed = false;
  try {
    await action();
  } catch (_) {
    failed = true;
  }
  assert(failed, 'Expected operation to be rejected');
}

Future<void> main() async {
  CommandAuth.configure('00' * 32);
  final status = <String, dynamic>{
    'protocol': 2,
    'nonce': '0123456789abcdef0123456789abcdef',
    'ota_target': 'nodemcu32s',
    'ota_supported': true,
    'ota_ready': true,
    'ota_max_size': 0x140000,
  };
  final envelope = CommandAuth.otaEnvelope(
    size: 256,
    digest: 'ab' * 32,
    status: status,
  );
  assert(
    envelope['mac'] ==
        'eeb34790339daff78b22d8a9d522d79cbfbfb83fa489494e3b29cb1424dd129d',
  );
  final changed = CommandAuth.otaEnvelope(
    size: 257,
    digest: 'ab' * 32,
    status: status,
  );
  assert(changed['mac'] != envelope['mac']);
  final image = Uint8List(256)..[0] = 0xe9;
  var calls = 0;
  double progress = 0;
  final updater = FirmwareUpdateService(
    client: MockClient((request) async {
      calls++;
      if (request.url.path == '/api/status')
        return http.Response(jsonEncode(status), 200);
      if (request.url.path == '/api/ota/authorize') {
        final manifest = jsonDecode(request.body) as Map<String, dynamic>;
        assert(
          manifest['size'] == image.length && manifest['sha256'].length == 64,
        );
        assert(
          !request.body.contains(
            '0000000000000000000000000000000000000000000000000000000000000000',
          ),
        );
        return http.Response(jsonEncode({'ticket': 'cd' * 16}), 200);
      }
      assert(request.url.path == '/api/ota/upload');
      assert(request.headers['X-L200-OTA-Token'] == 'cd' * 16);
      assert(
        request.headers['content-type']!.startsWith('multipart/form-data'),
      );
      assert(request.bodyBytes.length > image.length);
      return http.Response('{"ok":true,"rebooting":true}', 200);
    }),
  );
  await updater.upload(image, (value) => progress = value);
  assert(calls == 3 && progress == 1);
  updater.close();
  for (final bad in [
    {...status, 'ota_ready': false},
    {...status, 'ota_busy': true},
    {...status, 'ota_target': 'esp32c6'},
    {...status, 'ota_max_size': 100},
  ]) {
    var requests = 0;
    final blocked = FirmwareUpdateService(
      client: MockClient((_) async {
        requests++;
        return http.Response(jsonEncode(bad), 200);
      }),
    );
    await mustFail(() => blocked.upload(image, (_) {}));
    assert(requests == 1);
    blocked.close();
  }
  final c6 = Uint8List.fromList(image)..[12] = 13;
  await mustFail(() async => FirmwareUpdateService.validateImage(c6, 0x140000));
  await mustFail(
    () async => FirmwareUpdateService.validateImage(Uint8List(10), 0x140000),
  );
  var rejectedCalls = 0;
  final rejected = FirmwareUpdateService(
    client: MockClient((request) async {
      rejectedCalls++;
      if (request.url.path == '/api/status')
        return http.Response(jsonEncode(status), 200);
      if (request.url.path == '/api/ota/authorize')
        return http.Response(jsonEncode({'ticket': 'ef' * 16}), 200);
      return http.Response('{"ok":false,"error":"digest mismatch"}', 409);
    }),
  );
  await mustFail(() => rejected.upload(image, (_) {}));
  assert(rejectedCalls == 3); // No retry on a failed upload.
  rejected.close();
  print(
    'OTA signing, image validation, multipart upload/progress, refusal and no-retry checks passed.',
  );
}
