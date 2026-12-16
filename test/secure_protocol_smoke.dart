// ignore_for_file: avoid_print
// Run with: dart run test/secure_protocol_smoke.dart (after resolving crypto).
import 'package:l200_app/protocol/command_auth.dart';
import 'package:l200_app/models/vehicle_state.dart';

void check(bool condition, String label) {
  if (!condition) throw StateError(label);
}

void mustReject(void Function() action) {
  var rejected = false;
  try {
    action();
  } catch (_) {
    rejected = true;
  }
  check(rejected, 'Invalid authentication input accepted');
}

void main() {
  mustReject(
    () => CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'a' * 32}),
  );
  mustReject(() => CommandAuth.configure('not-a-device-key'));
  CommandAuth.configure('00' * 32);
  mustReject(() => CommandAuth.envelope('LOCK', {}));
  mustReject(() => CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'x'}));
  final status = {'protocol': 2, 'nonce': '0123456789abcdef0123456789abcdef'};
  final envelope = CommandAuth.envelope('LOCK', status);
  check(
    envelope['mac'] ==
        'afb00307ab956feade98b98afadbba6ce30ce2ab193ecf80c86142c045a6ef3d',
    'HMAC mismatch',
  );
  check(
    CommandAuth.envelope('UNLOCK', status)['mac'] != envelope['mac'],
    'Command not bound',
  );
  check(
    CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'f' * 32})['mac'] !=
        envelope['mac'],
    'Nonce not bound',
  );
  final previous = VehicleState.fromJson({'battery': 12.8, 'coolant': 90});
  check(
    previous.batteryVoltageValid && previous.waterTemperatureValid,
    'Coolant mapping failed',
  );
  final invalid = VehicleState.fromJson({
    'battery': null,
    'coolant': null,
    'battery_valid': false,
    'coolant_valid': false,
  }, fallback: previous);
  check(
    !invalid.batteryVoltageValid &&
        !invalid.waterTemperatureValid &&
        !invalid.temperatureValid,
    'Stale values remain valid',
  );
  print(
    'Secure protocol signing, input rejection and telemetry validity checks passed.',
  );
}
