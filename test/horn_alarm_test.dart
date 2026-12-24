import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/models/vehicle_state.dart';
import 'package:l200_app/services/service_provider.dart';

void main() {
  test('older firmware never inherits horn or alarm capabilities', () {
    final updated = VehicleState.fromJson({
      'horn_available': true,
      'alarm_available': true,
      'alarm_armed': true,
      'alarm_active': true,
    });
    final old = VehicleState.fromJson({'locked': true}, fallback: updated);
    expect(old.hornAvailable, isFalse);
    expect(old.alarmAvailable, isFalse);
    expect(old.alarmArmed, isFalse);
    expect(old.alarmActive, isFalse);
  });
  test('transport copies preserve alarm status', () {
    final state = VehicleState.fromJson({
      'horn_available': true,
      'alarm_available': false,
      'alarm_armed': false,
    }).copyWith(signalRssi: -60);
    expect(state.hornAvailable, isTrue);
    expect(state.alarmAvailable, isFalse);
    expect(VehicleState.fromJson(state.toJson()).hornAvailable, isTrue);
  });
  test('disconnected controls fail instead of queuing commands', () async {
    final service = VehicleServiceProvider();
    await expectLater(service.horn(), throwsStateError);
    await expectLater(service.armAlarm(), throwsStateError);
    await expectLater(service.disarmAlarm(), throwsStateError);
    await expectLater(service.silentLock(), throwsStateError);
    service.dispose();
  });
}
