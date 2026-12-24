import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import '../models/gps_reading.dart';

/// Foreground phone GPS only; no controller connection or internet is required.
class LocationService extends ChangeNotifier with WidgetsBindingObserver {
  LocationService({DateTime Function()? now}) : _now = now ?? DateTime.now;
  final DateTime Function() _now;
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<ServiceStatus>? _serviceSubscription;
  Timer? _freshness;
  Future<void>? _starting;
  Future<void> _stopping = Future<void>.value();
  bool _disposed = false, _observing = false, _foreground = true, _wanted = false;
  int _generation = 0;
  bool _gpsEnabled = true;
  Position? _lastPosition;
  String? _error;
  bool _needsAppSettings = false;

  Position? get lastPosition => _lastPosition;
  String? get error => _error;
  GpsReading get reading => GpsReading.evaluate(lastPosition, now: _now(), error: error);
  bool get hasLocation => reading.hasFix;
  double? get speedKmh => reading.speedKmh;
  String? get coordinateLabel {
    final p = lastPosition;
    if (p == null || !hasLocation) return null;
    return '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';
  }

  static LocationSettings get navigationSettings => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? AndroidSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 0,
          intervalDuration: const Duration(seconds: 1), forceLocationManager: true)
      : const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 0);

  bool _live(int generation) => !_disposed && _foreground && generation == _generation;
  Future<void> start() {
    if (_disposed) return Future<void>.value();
    _wanted = true;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
      final state = WidgetsBinding.instance.lifecycleState;
      _foreground = state == null || state == AppLifecycleState.resumed;
    }
    if (!_foreground || _positionSubscription != null) return Future<void>.value();
    if (_starting != null) return _starting!;
    final task = _begin(++_generation);
    _starting = task;
    return task.whenComplete(() { if (identical(_starting, task)) _starting = null; });
  }

  Future<void> _begin(int generation) async {
    try {
      await _stopping;
      if (!_live(generation)) return;
      _error = null;
      _needsAppSettings = false;
      _notify();
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!_live(generation)) return;
      _gpsEnabled = enabled;
      if (!enabled) { _error = 'Turn on phone location'; _notify(); return; }
      var permission = await Geolocator.checkPermission();
      if (!_live(generation)) return;
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (!_live(generation)) return;
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        _needsAppSettings = true;
        _error = 'Allow precise location in app settings'; _notify(); return;
      }
      if (permission != LocationPermission.always && permission != LocationPermission.whileInUse) {
        _error = 'Location permission unavailable'; _notify(); return;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final precision = await Geolocator.getLocationAccuracy();
        if (!_live(generation)) return;
        if (precision == LocationAccuracyStatus.reduced) {
          _needsAppSettings = true;
          _error = 'Allow precise location in app settings'; _notify(); return;
        }
      }
      _serviceSubscription = Geolocator.getServiceStatusStream().listen((state) {
        if (!_live(generation)) return;
        final wasEnabled = _gpsEnabled;
        _gpsEnabled = state == ServiceStatus.enabled;
        if (state == ServiceStatus.disabled) {
          _lastPosition = null; _error = 'Turn on phone location'; _notify();
        } else if (!wasEnabled) { unawaited(refresh()); }
      }, onError: (Object _) {});
      _positionSubscription = Geolocator.getPositionStream(locationSettings: navigationSettings).listen((p) {
        if (!_live(generation) || !_gpsEnabled) return;
        _lastPosition = p; _error = null; _notify();
      }, onError: (Object _) {
        if (!_live(generation)) return;
        _lastPosition = null; _error = 'GPS unavailable — retry GPS'; _notify();
      }, onDone: () {
        if (!_live(generation)) return;
        _positionSubscription = null; _lastPosition = null;
        _error = 'GPS stopped — retry GPS'; _notify();
      });
      _freshness = Timer.periodic(const Duration(seconds: 1), (_) => _notify());
    } catch (_) {
      if (_live(generation)) { _lastPosition = null; _error = 'GPS unavailable — retry GPS'; _notify(); }
    }
  }

  Future<void> _cancelStreams() async {
    final position = _positionSubscription; _positionSubscription = null;
    final service = _serviceSubscription; _serviceSubscription = null;
    _freshness?.cancel(); _freshness = null;
    await Future.wait<void>([if (position != null) position.cancel(), if (service != null) service.cancel()]);
  }
  Future<void> refresh() async {
    if (_disposed) return;
    final pending = _starting;
    ++_generation;
    _lastPosition = null; _error = null;
    _stopping = _cancelStreams();
    await _stopping;
    await pending;
    if (!_disposed) { _notify(); await start(); }
  }
  Future<void> openSettings() async {
    if (_needsAppSettings) await Geolocator.openAppSettings();
    else await Geolocator.openLocationSettings();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) {
      if (_wanted) unawaited(_resume());
    } else {
      ++_generation;
      _lastPosition = null; _error = 'GPS paused';
      _stopping = _cancelStreams();
      _notify();
    }
  }
  Future<void> _resume() async {
    await _starting;
    if (!_disposed && _foreground && _wanted) await start();
  }
  @override
  void dispose() {
    _disposed = true; ++_generation;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    unawaited(_cancelStreams());
    super.dispose();
  }
  void _notify() { if (!_disposed) notifyListeners(); }
}
