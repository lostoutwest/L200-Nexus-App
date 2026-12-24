import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/models/vehicle_state.dart';
import 'package:l200_app/screens/dashboard_screen.dart';
import 'package:l200_app/services/ble_service.dart';
import 'package:l200_app/services/service_provider.dart';
import 'package:l200_app/widgets/connection_sheet.dart';
import 'package:l200_app/services/vehicle_service.dart' as app;

void main() {
  testWidgets('connection setup scrolls in a short keyboard-sized viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(414, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const keyChannel = MethodChannel('com.l200.sport/bluetooth');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(keyChannel, (call) async => {'ready': false, 'saved': false});
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(keyChannel, null));
    final provider = VehicleServiceProvider();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ConnectionSheet(provider: provider)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('PAIR THIS PHONE'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('PAIR THIS PHONE').hitTestable(), findsOneWidget);
    provider.dispose();
  });
  testWidgets('dashboard shows the prepared vehicle controls', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = BleVehicleService();
    await tester.pumpWidget(
      MaterialApp(home: DashboardScreen(service: service, autoStart: false)),
    );

    expect(find.byKey(const Key('header-stripe')), findsOneWidget);
    expect(tester.widget<AppBar>(find.byType(AppBar)).toolbarHeight, 92);
    expect(
      tester.getTopLeft(find.byTooltip('Firmware update')).dx,
      greaterThan(
        tester.getBottomRight(find.byKey(const Key('header-stripe'))).dx,
      ),
    );
    expect(find.text('VOLTAGE'), findsOneWidget);
    expect(find.text('N/A'), findsWidgets);
    expect(find.text('12.6V'), findsNothing);
    expect(find.text('COOLANT B*'), findsOneWidget);
    expect(find.text('COOLANT A'), findsOneWidget);
    expect(find.text('82°C'), findsNothing);
    expect(find.text('88°C'), findsNothing);
    expect(find.text('SIGNAL'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('RGB LIGHTING'),
      500,
      scrollable: find.byType(Scrollable),
    );
    expect(
      find.text('Connect to the controller to change lighting.'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('BRIGHTNESS 40'),
      500,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('SPEED 5'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('UNLOCK'),
      500,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('UNLOCK'), findsOneWidget);
    expect(find.text('LIGHTS ON'), findsOneWidget);
    expect(find.text('IGNITION ON'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('ENGINE STATE UNKNOWN'),
      500,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('ENGINE STATE UNKNOWN'), findsOneWidget);

    service.dispose();
  });

  testWidgets('start requires confirmation and reports controller rejection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _ConnectedVehicleService(
      state: const VehicleState.preview().copyWith(
        engineRunningValid: true,
        remoteStartEnabled: true,
      ),
      failStart: true,
    );
    await tester.pumpWidget(
      MaterialApp(home: DashboardScreen(service: service, autoStart: false)),
    );
    await tester.scrollUntilVisible(
      find.text('START ENGINE'),
      500,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.text('START ENGINE'));
    // GPS has an indeterminate spinner; wait only for the dialog transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Start engine?'), findsOneWidget);
    expect(service.startCalls, 0);
    await tester.tap(find.text('CANCEL'));
    // GPS has an indeterminate spinner; wait only for the dialog transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(service.startCalls, 0);
    await tester.tap(find.text('START ENGINE'));
    // GPS has an indeterminate spinner; wait only for the dialog transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('START'));
    // GPS has an indeterminate spinner; wait only for the dialog transition.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(service.startCalls, 1);
    expect(find.textContaining('test start rejection'), findsOneWidget);
    service.dispose();
  });

  testWidgets('RGB buttons and effects send commands while connected', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _ConnectedVehicleService();
    await tester.pumpWidget(
      MaterialApp(home: DashboardScreen(service: service, autoStart: false)),
    );
    await tester.scrollUntilVisible(
      find.text('RGB LIGHTING'),
      500,
      scrollable: find.byType(Scrollable),
    );

    await tester.tap(find.text('RED'));
    await tester.pump();
    expect(service.rgbCommands, ['RGB COLOR 255 0 0']);

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Breathe').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(service.rgbCommands, ['RGB COLOR 255 0 0', 'RGB EFFECT breathe']);

    service.dispose();
  });
}

class _ConnectedVehicleService extends app.VehicleService {
  _ConnectedVehicleService({
    this.state = const VehicleState.preview(),
    this.failStart = false,
  });
  final VehicleState state;
  final bool failStart;
  int startCalls = 0;
  final List<String> rgbCommands = [];

  @override
  VehicleState get vehicleState => state;

  @override
  bool get isConnected => true;

  @override
  String get connectionLabel => 'Connected';

  @override
  app.EnginePhase get enginePhase => app.EnginePhase.off;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> lockDoors() async {}

  @override
  Future<void> unlockDoors() async {}

  @override
  Future<void> ignitionOn() async {}

  @override
  Future<void> ignitionOff() async {}

  @override
  Future<void> startEngine() async {
    startCalls++;
    if (failStart) throw StateError('test start rejection');
  }

  @override
  Future<void> stopEngine() async {}

  @override
  Future<void> headlights(bool state) async {}

  @override
  Future<void> calibrateTilt() async {}

  @override
  Future<void> rgbCommand(String command) async {
    rgbCommands.add(command);
  }

  @override
  Future<void> refreshStatus() async {}
}
