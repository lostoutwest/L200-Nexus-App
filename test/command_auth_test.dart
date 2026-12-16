import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/protocol/command_auth.dart';

void main() {
  test('rejects unprovisioned key and legacy or malformed challenge', () {
    expect(
      () => CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'a' * 32}),
      throwsStateError,
    );
    expect(() => CommandAuth.configure('L200Nexus'), throwsFormatException);
    CommandAuth.configure('00' * 32);
    expect(() => CommandAuth.envelope('LOCK', {}), throwsStateError);
    expect(
      () => CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'x'}),
      throwsStateError,
    );
  });
  test('matches independent HMAC vector and binds command and challenge', () {
    CommandAuth.configure('00' * 32);
    final status = {'protocol': 2, 'nonce': '0123456789abcdef0123456789abcdef'};
    final lock = CommandAuth.envelope('LOCK', status);
    expect(
      lock['mac'],
      'afb00307ab956feade98b98afadbba6ce30ce2ab193ecf80c86142c045a6ef3d',
    );
    expect(CommandAuth.envelope('UNLOCK', status)['mac'], isNot(lock['mac']));
    expect(
      CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'f' * 32})['mac'],
      isNot(lock['mac']),
    );
  });
}
