import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart' hide EnginePhase;
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:l200_app/models/heritage_layout.dart';
import 'package:l200_app/models/vehicle_state.dart';
import 'package:l200_app/screens/heritage_dashboard.dart';
import 'package:l200_app/services/location_service.dart';
import 'package:l200_app/services/vehicle_service.dart';
import 'package:l200_app/widgets/analog_gauge.dart';
import 'package:l200_app/widgets/heritage_gauge.dart';

class _Vehicle extends VehicleService {
  VehicleState state = VehicleState.fromJson({
    'battery': 13.8,
    'batteryValid': true,
    'water_temp': 82,
    'waterPumpValid': true,
    'waterPumpCalibrated': false,
    'oilPressure': 55,
    'oilPressureValid': true,
  });
  bool connected = true;
  @override
  VehicleState get vehicleState => state;
  @override
  bool get isConnected => connected;
  @override
  String get connectionLabel => 'BLE';
  @override
  EnginePhase get enginePhase => EnginePhase.off;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Location extends LocationService {
  Position? position;
  @override
  Position? get lastPosition => position;
}

Position _position(double speed, {DateTime? timestamp}) => Position(
  longitude: 0,
  latitude: 0,
  timestamp: timestamp ?? DateTime.now(),
  accuracy: 3,
  altitude: 0,
  altitudeAccuracy: 1,
  heading: 0,
  headingAccuracy: 1,
  speed: speed,
  speedAccuracy: .2,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (Platform.environment['NEXUS_CAPTURE'] == null) return;
    await (FontLoader(
      'Michroma',
    )..addFont(rootBundle.load('assets/fonts/Michroma-Regular.ttf'))).load();
    final windows = Platform.environment['WINDIR'];
    if (windows == null) return;
    final loader = FontLoader('Roboto');
    loader.addFont(
      File(
        '$windows/Fonts/arial.ttf',
      ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
    );
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'layout assignments persist and malformed saved data preserves defaults',
    () async {
      final preferences = HeritagePreferences();
      preferences.layout = HeritageLayout.b;
      preferences.assignments[HeritageLayout.a]![0] = GaugeKind.volts;
      await preferences.save();
      final restored = HeritagePreferences();
      await restored.load();
      expect(restored.layout, HeritageLayout.b);
      expect(restored.assignments[HeritageLayout.a]!.first, GaugeKind.volts);
      SharedPreferences.setMockInitialValues({
        'heritage.v1.layout': 'future',
        'heritage.v1.a': ['invalid'],
      });
      final fallback = HeritagePreferences();
      await fallback.load();
      expect(fallback.layout, HeritageLayout.a);
      expect(fallback.assignments[HeritageLayout.a]!.first, GaugeKind.coolant);
    },
  );

  Future<GlobalKey> mount(
    WidgetTester tester,
    _Vehicle vehicle,
    _Location location, {
    Size size = const Size(1280, 720),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Roboto'),
        ),
        home: Scaffold(
          body: RepaintBoundary(
            key: boundary,
            child: HeritageDashboard(
              service: vehicle,
              location: location,
              autoStart: false,
              onControls: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return boundary;
  }

  Future<void> capture(
    WidgetTester tester,
    GlobalKey boundary,
    String name,
  ) async {
    final directory = Platform.environment['NEXUS_CAPTURE'];
    if (directory == null) return;
    await tester.runAsync(() async {
      await Future.wait([
        for (final image in tester.widgetList<Image>(find.byType(Image)))
          precacheImage(image.image, boundary.currentContext!),
      ]);
    });
    await tester.pumpAndSettle();
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await render.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File(
        '$directory/$name.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets(
    'both layouts render, speed converts and absent channels stay unavailable',
    (tester) async {
      final vehicle = _Vehicle();
      final location = _Location()..position = _position(10);
      final boundary = await mount(
        tester,
        vehicle,
        location,
        size: const Size(844, 390),
      );
      expect(find.byType(HeritageGauge), findsNWidgets(5));
      expect(find.text('36'), findsOneWidget);
      expect(find.text('N/A x1000'), findsOneWidget);
      expect(find.text('COOLANT B*'), findsOneWidget);
      await capture(tester, boundary, 'heritage-a');
      await tester.tap(find.byType(DropdownButton<HeritageLayout>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('HERITAGE B').last);
      await tester.pumpAndSettle();
      expect(find.byType(HeritageGauge), findsNWidgets(8));
      final topLeft = tester.getRect(
        find.byKey(const ValueKey('heritage-slot-b-0')),
      );
      final bottomRight = tester.getRect(
        find.byKey(const ValueKey('heritage-slot-b-7')),
      );
      expect(bottomRight.size, topLeft.size);
      expect(bottomRight.bottom - topLeft.top, greaterThan(300));
      expect(find.text('36 km/h'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await capture(tester, boundary, 'heritage-b');
      for (final layout in [HeritageLayout.classicA, HeritageLayout.classicB]) {
        await tester.tap(find.byType(DropdownButton<HeritageLayout>));
        await tester.pumpAndSettle();
        await tester.tap(find.text(layout.label).last);
        await tester.pumpAndSettle();
        expect(
          find.byType(AnalogGauge),
          findsNWidgets(layout.hasCenterTach ? 5 : 8),
        );
        expect(find.text('36 km/h'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await capture(tester, boundary, layout.name);
      }
      final restored = HeritagePreferences();
      await restored.load();
      expect(restored.layout, HeritageLayout.classicB);
    },
  );

  testWidgets(
    'unknown or stale GPS blocks editing and connected stale data is unavailable',
    (tester) async {
      final vehicle = _Vehicle();
      final location = _Location();
      await mount(tester, vehicle, location, size: const Size(844, 390));
      await tester.longPress(find.byKey(const ValueKey('heritage-slot-a-0')));
      await tester.pumpAndSettle();
      expect(find.text('Vehicle parked?'), findsNothing);
      expect(find.textContaining('fresh GPS fix'), findsOneWidget);
      vehicle.state = const VehicleState.preview();
      vehicle.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.text('N/A °C'), findsOneWidget);
      location.position = _position(
        0,
        timestamp: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      location.notifyListeners();
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const ValueKey('heritage-slot-a-0')));
      await tester.pumpAndSettle();
      expect(find.text('Vehicle parked?'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('parked edits persist and movement while editing prevents save', (
    tester,
  ) async {
    final vehicle = _Vehicle();
    final location = _Location()..position = _position(0);
    await mount(tester, vehicle, location);
    await tester.longPress(find.byKey(const ValueKey('heritage-slot-a-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PARKED'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('VOLTS'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('VOLTS').last);
    await tester.pumpAndSettle();
    expect(find.text('13.8 V'), findsOneWidget);
    final saved = HeritagePreferences();
    await saved.load();
    expect(saved.assignments[HeritageLayout.a]!.first, GaugeKind.volts);
    location.position = _position(0);
    vehicle.state = VehicleState.fromJson({'ignition': false, 'engine': false});
    await tester.longPress(find.byKey(const ValueKey('heritage-slot-a-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PARKED'));
    await tester.pumpAndSettle();
    location.position = _position(5);
    location.notifyListeners();
    await tester.tap(find.text('COOLANT A').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('was not saved'), findsOneWidget);
    expect(find.text('OIL PRESS'), findsOneWidget);
  });
}
