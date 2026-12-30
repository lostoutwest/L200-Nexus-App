import 'package:flutter/foundation.dart';

import '../models/vehicle_state.dart';

enum EnginePhase { off, cranking, running }

abstract class VehicleService extends ChangeNotifier {
  VehicleState get vehicleState;
  bool get isConnected;
  String get connectionLabel;
  EnginePhase get enginePhase;

  Future<void> initialize();

  Future<void> lockDoors();
  Future<void> silentLock() => Future<void>.error(
    UnsupportedError('Silent lock requires updated firmware'),
  );
  Future<void> unlockDoors();
  Future<void> ignitionOn();
  Future<void> ignitionOff();
  Future<void> startEngine();
  Future<void> stopEngine();
  Future<void> headlights(bool state);
  Future<void> horn() =>
      Future<void>.error(UnsupportedError('Horn requires updated firmware'));
  Future<void> armAlarm() =>
      Future<void>.error(UnsupportedError('Alarm requires updated firmware'));
  Future<void> disarmAlarm() =>
      Future<void>.error(UnsupportedError('Alarm requires updated firmware'));
  Future<void> calibrateTilt();
  Future<void> rgbCommand(String command);

  Future<void> refreshStatus();

  /// Read-only, optional diagnostics. Older firmware returns null.
  Future<Map<String, dynamic>?> readDiagnostics() async => null;
}
