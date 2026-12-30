import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../models/vehicle_state.dart';
import '../protocol/l200_protocol.dart';
import '../protocol/command_auth.dart';
import 'vehicle_service.dart';

class WifiVehicleService extends ChangeNotifier implements VehicleService {
  WifiVehicleService({VehicleState initialState = const VehicleState.preview()})
    : _vehicleState = initialState;

  static const String _baseUrl = L200Protocol.wifiBaseUrl;
  static const Duration _timeout = Duration(seconds: 3);

  bool _connected = false;
  bool _disposed = false;
  bool _connecting = false;
  VehicleState _vehicleState;
  EnginePhase _enginePhase = EnginePhase.off;
  Timer? _statusTimer;
  Timer? _retryTimer;
  bool _commandBusy = false;

  @override
  bool get isConnected => _connected;

  @override
  VehicleState get vehicleState => _vehicleState;

  @override
  EnginePhase get enginePhase => _enginePhase;

  @override
  String get connectionLabel => _connected ? 'WiFi' : 'WiFi...';

  @override
  Future<void> initialize() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await const MethodChannel(
          'com.l200.sport/wifi',
        ).invokeMethod<void>('route');
      } on PlatformException catch (_) {
        // Normal routing may still work; the controller response decides connection state.
      } on MissingPluginException catch (_) {}
    }
    _tryConnect();
  }

  void _tryConnect() {
    if (_disposed || _connecting || _connected) return;
    _connecting = true;
    _checkConnection().then((ok) {
      _connecting = false;
      if (ok) {
        _connected = true;
        _startStatusPolling();
        unawaited(refreshStatus());
        _retryTimer?.cancel();
      } else {
        _scheduleRetry();
      }
      _notify();
    });
  }

  Future<bool> _checkConnection() async {
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/api/status'))
          .timeout(_timeout);
      if (response.statusCode != 200) return false;
      return isControllerStatus(jsonDecode(response.body));
    } catch (_) {
      return false;
    }
  }

  static bool isControllerStatus(Object? value) =>
      value is Map<String, dynamic> &&
      value['protocol'] == 2 &&
      value['locked'] is bool;

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(const Duration(seconds: 3), _tryConnect);
  }

  void _startStatusPolling() {
    _statusTimer?.cancel();
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(refreshStatus());
    });
  }

  @override
  Future<void> refreshStatus() async {
    if (_disposed) return;
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/api/status'))
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (!isControllerStatus(decoded)) {
          _handleLostConnection();
          return;
        }
        final json = decoded as Map<String, dynamic>;
        _vehicleState = VehicleState.fromJson(json, fallback: _vehicleState);
        if (!_connected) {
          _connected = true;
          _startStatusPolling();
          _retryTimer?.cancel();
        }
        _updateEnginePhase();
        if (json['cranking'] == true) _enginePhase = EnginePhase.cranking;
        _notify();
      } else {
        _handleLostConnection();
      }
    } catch (_) {
      _handleLostConnection();
    }
  }

  @override
  Future<Map<String, dynamic>?> readDiagnostics() async {
    if (!_connected || _disposed) return null;
    final response = await http
        .get(Uri.parse('$_baseUrl/api/diagnostics'))
        .timeout(_timeout);
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> && decoded['v'] == 1
        ? decoded
        : null;
  }

  void _handleLostConnection() {
    if (_connected) {
      _connected = false;
      _statusTimer?.cancel();
      _scheduleRetry();
      _notify();
    }
  }

  void _updateEnginePhase() {
    if (_vehicleState.engineRunning) {
      _enginePhase = EnginePhase.running;
    } else {
      _enginePhase = EnginePhase.off;
    }
  }

  Future<void> _postCommand(String command) async {
    if (_disposed) throw StateError('WiFi service is disposed');
    if (_commandBusy) throw StateError('Wait for the current command');
    _commandBusy = true;
    try {
      await CommandAuth.ensureConfigured();
      final snapshot = await http
          .get(Uri.parse('$_baseUrl/api/status'))
          .timeout(_timeout);
      if (snapshot.statusCode != 200) {
        throw StateError('Cannot read controller challenge');
      }
      final envelope = CommandAuth.envelope(
        command,
        jsonDecode(snapshot.body) as Map<String, dynamic>,
      );
      late final http.Response response;
      try {
        response = await http
            .post(
              Uri.parse('$_baseUrl/api/command'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode(envelope),
            )
            .timeout(_timeout);
      } catch (error) {
        _handleLostConnection();
        rethrow;
      }
      if (response.statusCode != 200) {
        throw StateError(
          'Command rejected (${response.statusCode}): ${response.body}',
        );
      }
      _connected = true;
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      _vehicleState = VehicleState.fromJson(json, fallback: _vehicleState);
      _updateEnginePhase();
      if (json['cranking'] == true) _enginePhase = EnginePhase.cranking;
      _notify();
    } finally {
      _commandBusy = false;
    }
  }

  @override
  Future<void> lockDoors() async {
    await _postCommand(L200Protocol.lock);
    _notify();
  }

  @override
  Future<void> unlockDoors() async {
    await _postCommand(L200Protocol.unlock);
    _notify();
  }

  @override
  Future<void> ignitionOn() async {
    await _postCommand(L200Protocol.ignitionOn);
    _notify();
  }

  @override
  Future<void> ignitionOff() async {
    await _postCommand(L200Protocol.ignitionOff);
    _notify();
  }

  @override
  Future<void> startEngine() async {
    _notify();
    await _postCommand(L200Protocol.startEngine);
  }

  @override
  Future<void> stopEngine() async {
    await _postCommand(L200Protocol.stopEngine);
  }

  @override
  Future<void> headlights(bool state) async {
    await _postCommand(
      state ? L200Protocol.headlightsOn : L200Protocol.headlightsOff,
    );
    _notify();
  }

  @override
  Future<void> calibrateTilt() async {
    await _postCommand(L200Protocol.calibrateTilt);
    await refreshStatus();
  }

  @override
  Future<void> silentLock() => _postCommand(L200Protocol.silentLock);
  @override
  Future<void> horn() => _postCommand(L200Protocol.horn);
  @override
  Future<void> armAlarm() => _postCommand(L200Protocol.alarmArm);
  @override
  Future<void> disarmAlarm() => _postCommand(L200Protocol.alarmDisarm);
  @override
  Future<void> rgbCommand(String command) => _postCommand(command);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _statusTimer?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }
}
