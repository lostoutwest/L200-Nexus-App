import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:l200_app/models/gps_reading.dart';
import 'package:l200_app/services/location_service.dart';
import 'package:l200_app/screens/gps_speedometer_screen.dart';
import 'package:l200_app/theme/app_theme.dart';
import 'package:l200_app/widgets/phone_gps_card.dart';

Position point(DateTime now, {double speed = 10, double accuracy = 3,
    double speedAccuracy = .2, double heading = 120, bool mocked = false,
    double latitude = 0}) => Position(
  longitude: 0, latitude: latitude, timestamp: now, accuracy: accuracy,
  altitude: 0, altitudeAccuracy: 1, heading: heading, headingAccuracy: 1,
  speed: speed, speedAccuracy: speedAccuracy, isMocked: mocked,
);

class PhoneGps extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationAccuracyStatus precision = LocationAccuracyStatus.precise;
  Completer<LocationPermission>? permissionReply;
  final positions = StreamController<Position>.broadcast();
  final states = StreamController<ServiceStatus>.broadcast();
  int streams = 0;
  LocationSettings? settings;
  bool appSettingsOpened = false;
  @override Future<bool> isLocationServiceEnabled() async => enabled;
  @override Future<LocationPermission> checkPermission() async => permission;
  @override Future<LocationPermission> requestPermission() async => permissionReply == null ? permission : await permissionReply!.future;
  @override Future<LocationAccuracyStatus> getLocationAccuracy() async => precision;
  @override Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++; settings = locationSettings; return positions.stream;
  }
  @override Stream<ServiceStatus> getServiceStatusStream() => states.stream;
  @override Future<bool> openAppSettings() async { appSettingsOpened = true; return true; }
}

class ReadingLocation extends LocationService {
  ReadingLocation({required super.now});
  Position? position;
  @override Position? get lastPosition => position;
  void emit(Position? p) { position = p; notifyListeners(); }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 1, 1);
  test('GPS converts m/s to km/h and only real, fresh, accurate speeds are valid', () {
    expect(GpsReading.evaluate(point(now), now: now).speedKmh, 36);
    expect(GpsReading.evaluate(point(now, speed: 0), now: now).speedKmh, 0);
    for (final p in [null, point(now, speed: -1), point(now, speed: double.nan),
        point(now, speed: double.infinity), point(now, accuracy: 50),
        point(now, speedAccuracy: 2), point(now, speedAccuracy: -1),
        point(now, mocked: true), point(now, latitude: double.nan),
        point(now, latitude: 91), point(now.add(const Duration(seconds: 1))),
        point(now.subtract(const Duration(seconds: 6)))]) {
      expect(GpsReading.evaluate(p, now: now).speedKmh, isNull);
    }
    expect(GpsReading.evaluate(point(now), now: now, error: 'GPS disabled').speedKmh, isNull);
    expect(GpsReading.evaluate(point(now, speed: 0), now: now).heading, isNull);
    expect(GpsReading.evaluate(point(now), now: now).heading, 120);
    expect(GpsReading.evaluate(point(now, heading: double.nan), now: now).heading, isNull);
  });

  group('phone location lifecycle', () {
    late PhoneGps gps;
    late GeolocatorPlatform original;
    late LocationService location;
    late DateTime clock;
    setUp(() {
      original = GeolocatorPlatform.instance;
      gps = PhoneGps(); GeolocatorPlatform.instance = gps;
      clock = now; location = LocationService(now: () => clock);
    });
    tearDown(() async {
      location.dispose();
      await gps.positions.close(); await gps.states.close();
      GeolocatorPlatform.instance = original;
    });
    Future<void> tick() => Future<void>.delayed(Duration.zero);
    test('one stream, stale timeout and foreground resume without the controller', () async {
      await Future.wait([location.start(), location.start()]);
      expect(gps.streams, 1);
      expect(gps.settings!.distanceFilter, 0);
      if (gps.settings is AndroidSettings) {
        final settings = gps.settings as AndroidSettings;
        expect(settings.intervalDuration, const Duration(seconds: 1));
        expect(settings.forceLocationManager, isTrue);
      }
      gps.positions.add(point(clock)); await tick();
      expect(location.speedKmh, 36);
      clock = clock.add(const Duration(seconds: 6));
      expect(location.speedKmh, isNull);
      location.didChangeAppLifecycleState(AppLifecycleState.paused); await tick();
      expect(location.lastPosition, isNull);
      location.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tick(); await tick();
      expect(gps.streams, 2);
      gps.positions.add(point(clock, speed: 5)); await tick();
      expect(location.speedKmh, 18);
    });
    test('disabled GPS and late updates never retain a usable speed', () async {
      await location.start(); gps.positions.add(point(clock)); await tick();
      gps.states.add(ServiceStatus.disabled); await tick();
      gps.positions.add(point(clock)); await tick();
      expect(location.speedKmh, isNull); expect(location.lastPosition, isNull);
      gps.states.add(ServiceStatus.enabled); await tick(); await tick();
      gps.positions.add(point(clock, speed: 2)); await tick();
      expect(location.speedKmh, 7.2);
      gps.positions.addError(StateError('GPS failed')); await tick();
      expect(location.speedKmh, isNull);
    });
    test('permission refusal is explained and opens app settings', () async {
      gps.permission = LocationPermission.deniedForever;
      await location.start(); expect(gps.streams, 0);
      expect(location.error, contains('precise location'));
      await location.openSettings(); expect(gps.appSettingsOpened, isTrue);
    });
    test('disposal while permission is pending cannot start a GPS stream', () async {
      gps.permission = LocationPermission.denied;
      gps.permissionReply = Completer<LocationPermission>();
      final pending = location.start(); await tick();
      location.dispose();
      gps.permissionReply!.complete(LocationPermission.whileInUse);
      await pending; expect(gps.streams, 0);
      // Reassign so tearDown disposes a live notifier only once.
      location = LocationService(now: () => clock);
    });
  });

  for (final size in [const Size(414, 740), const Size(844, 390)]) {
    testWidgets('phone GPS opens a responsive full-screen speedometer at $size', (tester) async {
      tester.view.physicalSize = size; tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize); addTearDown(tester.view.resetDevicePixelRatio);
      final location = ReadingLocation(now: () => now)..position = point(now);
      const channel = MethodChannel('com.l200.sport/display');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);
      await tester.pumpWidget(MaterialApp(theme: AppTheme.dark,
        home: Scaffold(body: SingleChildScrollView(child: PhoneGpsCard(location: location)))));
      expect(find.text('36'), findsOneWidget);
      await tester.ensureVisible(find.text('SPEEDOMETER'));
      await tester.tap(find.text('SPEEDOMETER')); await tester.pumpAndSettle();
      expect(find.byType(GpsSpeedometerScreen), findsOneWidget);
      expect(tester.widget<Text>(find.byKey(const Key('fullscreen-gps-speed'))).data, '36');
      location.emit(point(now.subtract(const Duration(seconds: 6)))); await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('fullscreen-gps-speed'))).data, '--');
      expect(find.text('GPS signal lost'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox()); location.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });
  }
}
