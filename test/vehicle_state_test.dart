import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/models/vehicle_state.dart';

void main() {
  test('cabin readings become unavailable on disconnect and survive partial ACKs', () {
    const preview = VehicleState.preview();
    expect(preview.cabinTemperatureValid, isFalse);
    final live = VehicleState.fromJson({
      'cabinTemperature': 23.5, 'cabinTemperatureValid': true,
    });
    expect(live.cabinTemperature, 23.5);
    expect(live.cabinTemperatureValid, isTrue);
    final ack = VehicleState.fromJson({'locked': false}, fallback: live);
    expect(ack.cabinTemperatureValid, isTrue);
    expect(ack.cabinTemperature, 23.5);
    final lost = VehicleState.fromJson({
      'cabinTemperature': null, 'cabinTemperatureValid': false,
    }, fallback: live);
    expect(lost.cabinTemperatureValid, isFalse);
    expect(lost.cabinTemperature, 0);
    expect(lost.toJson()['cabinTemperature'], isNull);
    expect(VehicleState.fromJson({
      'cabinTemperature': double.nan, 'cabinTemperatureValid': true,
    }).cabinTemperatureValid, isFalse);
    expect(live.copyWith(cabinTemperatureValid: false).cabinTemperatureValid, isFalse);
  });

  test('STATUS payload (V1 BLE format) updates every supported field', () {
    final state = VehicleState.fromJson({
      'locked': false,
      'voltage': 12.4,
      'water_temperature': 87,
      'engine_temperature': 94,
      'oil_pressure': 48,
      'engine': true,
      'ignition': true,
      'headlights': true,
    });

    expect(state.locked, isFalse);
    expect(state.batteryVoltage, 12.4);
    expect(state.batteryVoltageValid, isTrue);
    expect(state.temperatureCelsius, 94);
    expect(state.waterTemperature, 87);
    expect(state.temperatureValid, isTrue);
    expect(state.waterTemperatureValid, isTrue);
    expect(state.engineRunning, isTrue);
    expect(state.headlightsOn, isTrue);
  });

  test('STATUS payload (V2 HTTP format) updates every supported field', () {
    final state = VehicleState.fromJson({
      'locked': false,
      'battery': 12.7,
      'temp': 84,
      'engine': true,
      'headlights': true,
      'signal': -52,
    });

    expect(state.locked, isFalse);
    expect(state.batteryVoltage, 12.7);
    expect(state.temperatureCelsius, 84);
    expect(state.engineRunning, isTrue);
    expect(state.headlightsOn, isTrue);
    expect(state.signalRssi, -52);
  });

  test('V1 fields fall through when V2 field names are present', () {
    final state = VehicleState.fromJson({
      'battery': 12.7,
      'temp': 84,
      'engine': true,
    });

    expect(state.batteryVoltage, 12.7);
    expect(state.temperatureCelsius, 84);
    expect(state.engineRunning, isTrue);
    expect(state.signalRssi, 0);
  });

  test('preview values used when STATUS is empty', () {
    final state = VehicleState.fromJson({});

    expect(state.locked, true);
    expect(state.batteryVoltage, 12.6);
    expect(state.temperatureCelsius, 0);
    expect(state.waterTemperature, 0);
    expect(state.temperatureValid, isFalse);
    expect(state.waterTemperatureValid, isFalse);
    expect(state.engineRunning, false);
    expect(state.headlightsOn, false);
    expect(state.signalRssi, 0);
    expect(state.tiltValid, false);
    expect(state.tiltStatus, 'unavailable');
  });

  test('tilt fields and firmware status are parsed', () {
    final state = VehicleState.fromJson({
      'tiltPitch': -4.25,
      'tiltRoll': 8.5,
      'tiltValid': true,
      'tiltStatus': 'safe',
      'tiltCalibrationStatus': 'ok',
    });

    expect(state.tiltPitch, -4.25);
    expect(state.tiltRoll, 8.5);
    expect(state.tiltValid, isTrue);
    expect(state.tiltStatus, 'safe');
    expect(state.tiltCalibrationStatus, 'ok');
  });

  test('temperature fields accept numeric strings from older firmware', () {
    final state = VehicleState.fromJson({'water_temp': '71.5', 'temp': '40.2'});

    expect(state.waterTemperature, 71.5);
    expect(state.waterTemperatureValid, isTrue);
    expect(state.temperatureCelsius, 40.2);
    expect(state.temperatureValid, isTrue);
  });

  test('oil pressure and future AFR fields are parsed', () {
    final state = VehicleState.fromJson({
      'oilPressure': 72.5,
      'oilPressureValid': true,
      'afr': 14.7,
      'afrValid': true,
    });

    expect(state.oilPressure, 72.5);
    expect(state.oilPressureValid, isTrue);
    expect(state.afrRatio, 14.7);
    expect(state.afrValid, isTrue);
  });

  test('temperatures are valid only when the sensor reports them', () {
    final valid = VehicleState.fromJson({
      'water_temp': 71.5,
      'temp': 40.2,
      'waterPumpValid': true,
      'intakeValid': true,
    });
    expect(valid.waterTemperature, 71.5);
    expect(valid.waterTemperatureValid, isTrue);
    expect(valid.temperatureCelsius, 40.2);
    expect(valid.temperatureValid, isTrue);

    final missing = VehicleState.fromJson({'battery': 12.4});
    expect(missing.waterTemperatureValid, isFalse);
    expect(missing.temperatureValid, isFalse);

    final flagged = VehicleState.fromJson({
      'water_temp': 71.5,
      'waterPumpValid': false,
    });
    expect(flagged.waterTemperatureValid, isFalse);
  });

  test('live telemetry preserves validity across split BLE notifications', () {
    var state = VehicleState.fromJson({
      'battery': 13.8,
      'batteryValid': true,
      'water_temp': 92.5,
      'waterPumpValid': true,
      'waterPumpCalibrated': false,
      'temp': 89.0,
      'intakeValid': true,
      'coolantReference': 90.25,
      'coolantReferenceValid': true,
      'oilPressure': 54.0,
      'oilPressureValid': true,
    });

    state = VehicleState.fromJson({
      'locked': false,
      'engine': true,
      'tiltPitch': 1.0,
      'tiltRoll': 2.0,
      'tiltValid': true,
      'tiltStatus': 'safe',
    }, fallback: state);

    expect(state.batteryVoltage, 13.8);
    expect(state.batteryVoltageValid, isTrue);
    expect(state.waterTemperature, 92.5);
    expect(state.waterTemperatureValid, isTrue);
    expect(state.waterTemperatureCalibrated, isFalse);
    expect(state.temperatureCelsius, 89.0);
    expect(state.temperatureValid, isTrue);
    expect(state.coolantReference, 90.25);
    expect(state.coolantReferenceValid, isTrue);
    expect(state.oilPressure, 54.0);
    expect(state.oilPressureValid, isTrue);
  });

  test('individual BLE sensor groups merge without losing other readings', () {
    var state = const VehicleState.preview();
    for (final frame in <Map<String, dynamic>>[
      {
        'battery': 13.8,
        'batteryValid': true,
        'temp': 89.0,
        'intakeValid': true,
      },
      {
        'water_temp': 92.5,
        'waterPumpValid': true,
        'waterPumpCalibrated': false,
      },
      {'oilPressure': 54.0, 'oilPressureValid': true},
      {'coolantReference': 90.25, 'coolantReferenceValid': true},
    ]) {
      state = VehicleState.fromJson(frame, fallback: state);
    }

    expect(state.batteryVoltageValid, isTrue);
    expect(state.temperatureValid, isTrue);
    expect(state.waterTemperatureValid, isTrue);
    expect(state.waterTemperatureCalibrated, isFalse);
    expect(state.oilPressureValid, isTrue);
    expect(state.coolantReferenceValid, isTrue);
    expect(state.coolantReference, 90.25);
  });

  test(
    'explicit invalid sensor readings are unavailable, not stale values',
    () {
      final previous = VehicleState.fromJson({
        'battery': 13.8,
        'batteryValid': true,
        'water_temp': 92.5,
        'waterPumpValid': true,
        'temp': 89.0,
        'intakeValid': true,
        'coolantReference': 90.25,
        'coolantReferenceValid': true,
      });

      final state = VehicleState.fromJson({
        'battery': null,
        'batteryValid': false,
        'water_temp': null,
        'waterPumpValid': false,
        'temp': null,
        'intakeValid': false,
        'coolantReference': null,
        'coolantReferenceValid': false,
      }, fallback: previous);

      expect(state.batteryVoltageValid, isFalse);
      expect(state.waterTemperatureValid, isFalse);
      expect(state.temperatureValid, isFalse);
      expect(state.coolantReferenceValid, isFalse);
    },
  );
}
