import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Phone-measured RSSI. Connection evidence and freshness are required independently per link.
class LinkSignalService extends ChangeNotifier with WidgetsBindingObserver {
  LinkSignalService({required this.bluetoothConnected, required this.wifiConnected, DateTime Function()? now}) : _now = now ?? DateTime.now;
  static const channel = MethodChannel('com.l200.sport/wifi');
  final bool Function() bluetoothConnected;
  final bool Function() wifiConnected;
  final DateTime Function() _now;
  Timer? _timer;
  bool _started = false;
  bool _closed = false;
  bool _reading = false;
  int _generation = 0;
  int? _bluetooth;
  int? _wifi;
  DateTime? _sampled;
  bool get _fresh => _sampled != null && _now().difference(_sampled!).inMilliseconds >= 0 && _now().difference(_sampled!).inSeconds < 6;
  int? get bluetooth => bluetoothConnected() && _fresh ? _bluetooth : null;
  int? get wifi => wifiConnected() && _fresh ? _wifi : null;
  static int? validRssi(Object? value) => value is int && value >= -126 && value < 0 ? value : null;
  void start() {
    if (_started || _closed) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) _resume();
  }
  void _resume() {
    _timer?.cancel();
    unawaited(refresh());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) { unawaited(refresh()); });
  }
  Future<void> refresh() async {
    if (_closed) return;
    notifyListeners(); // Age out a reading even if another request is still pending.
    if (_reading) return;
    _reading = true;
    final generation = _generation;
    try {
      final value = await channel.invokeMapMethod<String, dynamic>('signals').timeout(const Duration(seconds: 2));
      if (_closed || generation != _generation) return;
      _bluetooth = bluetoothConnected() ? validRssi(value?['bluetooth']) : null;
      _wifi = wifiConnected() ? validRssi(value?['wifi']) : null;
      _sampled = _now();
    } on PlatformException catch (_) {
      if (!_closed && generation == _generation) _clear();
    } on MissingPluginException catch (_) {
      if (!_closed && generation == _generation) _clear();
    } on TimeoutException catch (_) {
      if (!_closed && generation == _generation) _clear();
    } finally {
      _reading = false;
      if (!_closed) notifyListeners();
    }
  }
  void _clear() { _bluetooth = null; _wifi = null; _sampled = null; }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed || !_started) return;
    _generation++;
    if (state == AppLifecycleState.resumed) { _resume(); }
    else { _timer?.cancel(); _clear(); notifyListeners(); }
  }
  @override
  void dispose() {
    _closed = true;
    _generation++;
    _timer?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
