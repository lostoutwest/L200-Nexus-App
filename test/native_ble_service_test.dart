import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/models/vehicle_state.dart';
import 'package:l200_app/services/native_ble_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = NativeBleVehicleService.channel;
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
  test(
    'native snapshot preserves real freshness instead of refreshing stale status',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return {
              'connected': true,
              'label': 'Bluetooth ready',
              'ageMs': 4000,
              'status': jsonEncode({'locked': false, 'protocol': 2}),
            };
          });
      final service = NativeBleVehicleService(
        initialState: const VehicleState.preview(),
      );
      await service.refreshStatus();
      expect(service.isConnected, isTrue);
      expect(service.vehicleState.locked, isFalse);
      expect(
        DateTime.now()
            .difference(service.vehicleState.receivedAt!)
            .inMilliseconds,
        greaterThanOrEqualTo(4000),
      );
      service.dispose();
    },
  );
  test(
    'rejected native command is not retried or sent by another transport',
    () async {
      var calls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'command') {
              calls++;
              throw PlatformException(code: 'COMMAND', message: 'Disconnected');
            }
            return null;
          });
      final service = NativeBleVehicleService(
        initialState: const VehicleState.preview(),
      );
      await expectLater(
        service.unlockDoors(),
        throwsA(isA<PlatformException>()),
      );
      expect(calls, 1);
      service.dispose();
    },
  );
}
