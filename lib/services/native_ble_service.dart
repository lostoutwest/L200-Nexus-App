import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:convert';
import '../models/vehicle_state.dart';
import '../protocol/l200_protocol.dart';
import 'ble_service.dart';
import 'vehicle_service.dart';

/// Android's foreground service owns GATT, so closing Flutter does not close the truck connection.
class NativeBleVehicleService extends BleVehicleService {
  NativeBleVehicleService({required VehicleState initialState})
    : _state = initialState,
      super(initialState: initialState);
  static const channel = MethodChannel('com.l200.sport/bluetooth');
  VehicleState _state;
  bool _connected = false;
  bool _closed = false;
  String _label = 'Starting Bluetooth';
  Timer? _poll;
  bool _reading = false;
  EnginePhase _phase = EnginePhase.off;
  @override
  VehicleState get vehicleState => _state;
  @override
  bool get isConnected => _connected;
  @override
  String get connectionLabel => _label;
  @override
  EnginePhase get enginePhase => _phase;
  @override
  Future<void> initialize() async {
    try {
      if (_closed) return;
      final permissions = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();
      if (permissions[Permission.bluetoothConnect]?.isDenied == true ||
          permissions[Permission.bluetoothConnect]?.isPermanentlyDenied ==
              true) {
        _label = 'Allow Nearby devices in Settings';
        notifyListeners();
        return;
      }
      if (_closed) return;
      await Permission.notification.request();
      if (_closed) return;
      await channel.invokeMethod<void>('start');
      if (_closed) return;
      _poll?.cancel();
      _poll = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => refreshStatus(),
      );
      await refreshStatus();
    } on PlatformException catch (error) {
      _label = error.message ?? 'Bluetooth unavailable';
      if (!_closed) notifyListeners();
    }
  }

  @override
  Future<void> refreshStatus() async {
    if (_reading || _closed) return;
    _reading = true;
    try {
      final value = await channel.invokeMapMethod<String, dynamic>('status');
      if (value == null || _closed) return;
      _connected = value['connected'] == true;
      _label = value['label'] as String? ?? 'Bluetooth stopped';
      final age = value['ageMs'] as int? ?? 10000;
      final body = value['status'] as String?;
      if (_connected && age < 5000 && body != null) {
        final json = jsonDecode(body) as Map<String, dynamic>;
        _phase = json['cranking'] == true
            ? EnginePhase.cranking
            : json['engine'] == true
            ? EnginePhase.running
            : EnginePhase.off;
        _state = VehicleState.fromJson(json, fallback: _state).copyWith(
          receivedAt: DateTime.now().subtract(Duration(milliseconds: age)),
        );
      }
      notifyListeners();
    } on PlatformException catch (error) {
      _connected = false;
      _label = error.message ?? 'Bluetooth unavailable';
      if (!_closed) notifyListeners();
    } finally {
      _reading = false;
    }
  }

  @override
  Future<Map<String, dynamic>?> readDiagnostics() async {
    if (!_connected || _closed) return null;
    final response = await channel.invokeMapMethod<String, dynamic>(
      'diagnostics',
    );
    if (response == null || (response['ageMs'] as int? ?? 10000) > 3000)
      return null;
    final body = response['body'] as String?;
    if (body == null) return null;
    final decoded = jsonDecode(body);
    return decoded is Map<String, dynamic> && decoded['v'] == 1
        ? decoded
        : null;
  }

  @override
  Future<void> connectTo(BluetoothDevice device) async {
    await channel.invokeMethod<void>('connect', {
      'address': device.remoteId.str,
    });
  }

  @override
  void stopScanAndRetry() {
    unawaited(retryConnection());
  }

  Future<void> retryConnection() async {
    await initialize();
    if (_closed) return;
    try {
      await channel.invokeMethod<void>('retry');
      await refreshStatus();
    } on PlatformException catch (error) {
      _label = error.message ?? 'Bluetooth retry failed';
      if (!_closed) notifyListeners();
    }
  }

  Future<void> _command(String command) async {
    await channel.invokeMethod<void>('command', {'command': command});
    await refreshStatus();
  }

  @override
  Future<void> lockDoors() => _command(L200Protocol.lock);
  @override
  Future<void> unlockDoors() => _command(L200Protocol.unlock);
  @override
  Future<void> ignitionOn() => _command(L200Protocol.ignitionOn);
  @override
  Future<void> ignitionOff() => _command(L200Protocol.ignitionOff);
  @override
  Future<void> startEngine() => _command(L200Protocol.startEngine);
  @override
  Future<void> stopEngine() => _command(L200Protocol.stopEngine);
  @override
  Future<void> headlights(bool state) =>
      _command(state ? L200Protocol.headlightsOn : L200Protocol.headlightsOff);
  @override
  Future<void> calibrateTilt() => _command(L200Protocol.calibrateTilt);
  @override
  Future<void> silentLock() => _command(L200Protocol.silentLock);
  @override
  Future<void> horn() => _command(L200Protocol.horn);
  @override
  Future<void> armAlarm() => _command(L200Protocol.alarmArm);
  @override
  Future<void> disarmAlarm() => _command(L200Protocol.alarmDisarm);
  @override
  Future<void> rgbCommand(String command) => _command(command);
  @override
  void dispose() {
    _closed = true;
    _poll?.cancel();
    // The user-requested foreground connection remains until Stop is pressed in its notification.
    super.dispose();
  }
}
