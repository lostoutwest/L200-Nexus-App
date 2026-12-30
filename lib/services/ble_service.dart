import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/vehicle_state.dart';
import '../protocol/l200_protocol.dart';
import '../protocol/command_auth.dart';
import 'vehicle_service.dart';

enum BleConnectionPhase {
  starting,
  scanning,
  connecting,
  connected,
  reconnecting,
  disconnected,
}

class BleVehicleService extends ChangeNotifier implements VehicleService {
  BleVehicleService({VehicleState initialState = const VehicleState.preview()})
    : _vehicleState = initialState;

  static const String deviceName = L200Protocol.deviceName;
  static const String serviceUuid = L200Protocol.serviceUuid;
  static const String commandUuid = L200Protocol.commandUuid;
  static const String statusUuid = L200Protocol.statusUuid;

  BluetoothCharacteristic? _commandCharacteristic;
  BluetoothCharacteristic? _statusCharacteristic;
  BluetoothCharacteristic? _diagnosticsCharacteristic;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<List<int>>? _notificationSubscription;
  Timer? _reconnectTimer;
  Completer<Map<String, dynamic>>? _commandReply;
  String? _requestNonce;
  bool _commandBusy = false;
  bool _connecting = false;
  bool _disposed = false;
  bool _hasConnected = false;
  VehicleState _vehicleState;
  EnginePhase _enginePhase = EnginePhase.off;

  BleConnectionPhase phase = BleConnectionPhase.starting;

  @override
  bool get isConnected => phase == BleConnectionPhase.connected;

  @override
  VehicleState get vehicleState => _vehicleState;

  @override
  EnginePhase get enginePhase => _enginePhase;

  @override
  String get connectionLabel => switch (phase) {
    BleConnectionPhase.starting => 'Starting...',
    BleConnectionPhase.scanning => 'Scanning...',
    BleConnectionPhase.connecting => 'Connecting...',
    BleConnectionPhase.connected => 'BLE',
    BleConnectionPhase.reconnecting => 'Reconnecting...',
    BleConnectionPhase.disconnected => 'Disconnected',
  };

  @override
  Future<void> initialize() async {
    try {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();
      await _scanAndConnect();
    } catch (_) {
      _setPhase(BleConnectionPhase.disconnected);
      _scheduleReconnect();
    }
  }

  Future<void> _scanAndConnect() async {
    if (_disposed || _connecting || isConnected) return;

    _setPhase(
      _hasConnected
          ? BleConnectionPhase.reconnecting
          : BleConnectionPhase.scanning,
    );

    await _scanSubscription?.cancel();
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (final result in results) {
        final name = result.device.platformName.isNotEmpty
            ? result.device.platformName
            : result.advertisementData.advName;
        if (name == deviceName) {
          unawaited(_connect(result.device));
          break;
        }
      }
    });

    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(const Duration(seconds: 17), () {
        if (!isConnected && !_connecting) _scheduleReconnect();
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  Future<void> connectTo(BluetoothDevice device) async {
    _reconnectTimer?.cancel();
    await _scanSubscription?.cancel();
    if (!_disposed) {
      await FlutterBluePlus.stopScan();
      await _connect(device);
    }
  }

  Future<void> _connect(BluetoothDevice device) async {
    if (_connecting || isConnected || _disposed) return;
    _connecting = true;
    _reconnectTimer?.cancel();
    await FlutterBluePlus.stopScan();
    _setPhase(BleConnectionPhase.connecting);

    try {
      try {
        await device.connect(license: License.nonprofit, autoConnect: false);
      } catch (_) {}

      final services = await device.discoverServices();
      _commandCharacteristic = _findCharacteristic(services, commandUuid);
      _statusCharacteristic = _findCharacteristic(services, statusUuid);
      _diagnosticsCharacteristic = _findCharacteristic(
        services,
        L200Protocol.diagnosticsUuid,
      );
      if (_commandCharacteristic == null || _statusCharacteristic == null) {
        throw StateError('L200 command or status characteristic was not found');
      }

      if (defaultTargetPlatform == TargetPlatform.android) {
        await device.createBond();
        await device.requestMtu(517);
      }
      await _setupNotifications();

      await _connectionSubscription?.cancel();
      _connectionSubscription = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected && _hasConnected) {
          _handleDisconnect();
        }
        if (state == BluetoothConnectionState.connected && _hasConnected) {
          unawaited(_redicoverServices(device));
        }
      });

      _hasConnected = true;
      _setPhase(BleConnectionPhase.connected);
      unawaited(refreshStatus());
    } catch (_) {
      _handleDisconnect();
    } finally {
      _connecting = false;
    }
  }

  Future<void> _redicoverServices(BluetoothDevice device) async {
    try {
      final services = await device.discoverServices();
      _commandCharacteristic = _findCharacteristic(services, commandUuid);
      _statusCharacteristic = _findCharacteristic(services, statusUuid);
      _diagnosticsCharacteristic = _findCharacteristic(
        services,
        L200Protocol.diagnosticsUuid,
      );
      if (_commandCharacteristic != null && _statusCharacteristic != null) {
        await _setupNotifications();
        _setPhase(BleConnectionPhase.connected);
        unawaited(refreshStatus());
      }
    } catch (_) {
      _handleDisconnect();
    }
  }

  BluetoothCharacteristic? _findCharacteristic(
    List<BluetoothService> services,
    String uuid,
  ) {
    for (final service in services) {
      if (service.uuid.toString().toLowerCase() != serviceUuid.toLowerCase()) {
        continue;
      }
      for (final characteristic in service.characteristics) {
        if (characteristic.uuid.toString().toLowerCase() ==
            uuid.toLowerCase()) {
          return characteristic;
        }
      }
    }
    return null;
  }

  Future<void> _setupNotifications() async {
    final characteristic = _statusCharacteristic;
    if (characteristic == null) return;

    await _notificationSubscription?.cancel();
    _notificationSubscription = null;

    if (characteristic.properties.notify) {
      await characteristic.setNotifyValue(true);
      _notificationSubscription = characteristic.onValueReceived.listen(
        _onNotificationReceived,
        onError: (_) {},
      );
    }
  }

  void _onNotificationReceived(List<int> data) {
    try {
      final json = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
      if (json['request_nonce'] == _requestNonce &&
          _commandReply != null &&
          !_commandReply!.isCompleted) {
        _commandReply!.complete(json);
      }
      _vehicleState = VehicleState.fromJson(json, fallback: _vehicleState);
      _updateEnginePhase();
      if (json['cranking'] == true) _enginePhase = EnginePhase.cranking;
      _notify();
    } catch (_) {}
  }

  void _handleDisconnect() {
    _commandCharacteristic = null;
    _statusCharacteristic = null;
    _diagnosticsCharacteristic = null;
    unawaited(_notificationSubscription?.cancel());
    _notificationSubscription = null;
    if (!_disposed) {
      _setPhase(BleConnectionPhase.reconnecting);
      _scheduleReconnect();
    }
  }

  void stopScanAndRetry() {
    _reconnectTimer?.cancel();
    unawaited(_scanSubscription?.cancel());
    _scanAndConnect();
  }

  void _scheduleReconnect() {
    if (_disposed || isConnected) return;
    _setPhase(BleConnectionPhase.reconnecting);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), _scanAndConnect);
  }

  Future<void> _sendCommand(String command) async {
    final characteristic = _commandCharacteristic;
    final status = _statusCharacteristic;
    if (!isConnected || characteristic == null || status == null) {
      throw StateError('Truck is disconnected');
    }
    if (_commandBusy) throw StateError('Wait for the current command');
    _commandBusy = true;
    try {
      final snapshot =
          jsonDecode(utf8.decode(await status.read())) as Map<String, dynamic>;
      final envelope = CommandAuth.envelope(command, snapshot);
      _requestNonce = envelope['nonce'] as String;
      _commandReply = Completer<Map<String, dynamic>>();
      await characteristic.write(
        utf8.encode(jsonEncode(envelope)),
        withoutResponse: false,
      );
      final reply = await _commandReply!.future.timeout(
        const Duration(seconds: 4),
      );
      if (reply['ok'] != true) {
        throw StateError(
          'Controller rejected $command: unsupported command or safety interlock',
        );
      }
    } finally {
      _commandReply = null;
      _requestNonce = null;
      _commandBusy = false;
    }
  }

  @override
  Future<void> refreshStatus() async {
    final status = _statusCharacteristic;
    if (!isConnected || status == null) return;
    _onNotificationReceived(await status.read());
  }

  @override
  Future<Map<String, dynamic>?> readDiagnostics() async {
    final characteristic = _diagnosticsCharacteristic;
    if (!isConnected || characteristic == null || _commandBusy) return null;
    final response = jsonDecode(
      utf8.decode(
        await characteristic.read().timeout(const Duration(seconds: 3)),
      ),
    );
    return response is Map<String, dynamic> && response['v'] == 1
        ? response
        : null;
  }

  void _updateEnginePhase() {
    if (_vehicleState.engineRunning) {
      _enginePhase = EnginePhase.running;
    } else {
      _enginePhase = EnginePhase.off;
    }
  }

  @override
  Future<void> lockDoors() => _sendCommand(L200Protocol.lock);
  @override
  Future<void> unlockDoors() => _sendCommand(L200Protocol.unlock);
  @override
  Future<void> ignitionOn() => _sendCommand(L200Protocol.ignitionOn);
  @override
  Future<void> ignitionOff() => _sendCommand(L200Protocol.ignitionOff);
  @override
  Future<void> startEngine() => _sendCommand(L200Protocol.startEngine);
  @override
  Future<void> stopEngine() => _sendCommand(L200Protocol.stopEngine);
  @override
  Future<void> headlights(bool state) => _sendCommand(
    state ? L200Protocol.headlightsOn : L200Protocol.headlightsOff,
  );
  @override
  Future<void> calibrateTilt() => _sendCommand(L200Protocol.calibrateTilt);
  @override
  Future<void> silentLock() => _sendCommand(L200Protocol.silentLock);
  @override
  Future<void> horn() => _sendCommand(L200Protocol.horn);
  @override
  Future<void> armAlarm() => _sendCommand(L200Protocol.alarmArm);
  @override
  Future<void> disarmAlarm() => _sendCommand(L200Protocol.alarmDisarm);
  @override
  Future<void> rgbCommand(String command) => _sendCommand(command);

  void _setPhase(BleConnectionPhase value) {
    phase = value;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    unawaited(_scanSubscription?.cancel());
    unawaited(_connectionSubscription?.cancel());
    unawaited(_notificationSubscription?.cancel());
    super.dispose();
  }
}
