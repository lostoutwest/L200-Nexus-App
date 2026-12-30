import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/models/diagnostic_snapshot.dart';

void main() {
  test('parses versioned diagnostics and filters secrets', () {
    final snapshot = DiagnosticSnapshot.parse({
      'v': 1,
      'uptimeMs': 1234,
      'bootMask': 4095,
      'oilReason': 6,
      'oilRaw': 0,
      'oilValid': false,
      'oilA2Voltage': 0.0,
      'lastOilPsi': 75.0,
      'nonce': 'never export',
      'password': 'secret',
      'boot': [
        {'stage': 'system_ready', 'ms': 1200},
      ],
    })!;
    expect(snapshot.oilReason, 'Sender voltage out of range');
    expect(snapshot.bootReached(11), isTrue);
    expect(snapshot.bootMs(11), 1200);
    expect(snapshot.safeReport, isNot(contains('secret')));
    expect(snapshot.safeReport, isNot(contains('nonce')));
    expect(snapshot.values['oilValid'], isFalse);
  });
  test('does not invent diagnostics for legacy or malformed frames', () {
    expect(
      DiagnosticSnapshot.parse({'protocol': 2, 'oilPressure': null}),
      isNull,
    );
    expect(DiagnosticSnapshot.parse('{bad'), isNull);
    expect(
      DiagnosticSnapshot.parse({
        'v': 1,
        'uptimeMs': 0,
        'bootMask': 1,
        'oilReason': 99,
      })?.oilReason,
      'Not reported',
    );
  });
}
