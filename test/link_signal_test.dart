import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/services/link_signal_service.dart';
import 'package:l200_app/widgets/signal_gauge.dart';
import 'package:l200_app/widgets/analog_gauge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(LinkSignalService.channel, null));
  test('independent real link readings expire and disconnect without fake full strength', () async {
    var now = DateTime(2026);
    var ble = true;
    var wifi = true;
    messenger.setMockMethodCallHandler(LinkSignalService.channel, (_) async => {'bluetooth': -78, 'wifi': -43});
    final service = LinkSignalService(bluetoothConnected: () => ble, wifiConnected: () => wifi, now: () => now);
    expect(service.bluetooth, isNull);
    expect(service.wifi, isNull);
    await service.refresh();
    expect(service.bluetooth, -78);
    expect(service.wifi, -43);
    ble = false;
    expect(service.bluetooth, isNull);
    expect(service.wifi, -43);
    now = now.add(const Duration(seconds: 6));
    expect(service.wifi, isNull);
    ble = true;
    await service.refresh();
    expect(service.bluetooth, -78);
    wifi = false;
    expect(service.wifi, isNull);
    service.dispose();
  });
  test('invalid OS values and errors stay unavailable', () async {
    for (final invalid in [null, 0, 127, -127, -200, '-50']) {
      expect(LinkSignalService.validRssi(invalid), isNull);
    }
    expect(LinkSignalService.validRssi(-95), -95);
    messenger.setMockMethodCallHandler(LinkSignalService.channel, (_) async { throw PlatformException(code: 'SIGNAL'); });
    final service = LinkSignalService(bluetoothConnected: () => true, wifiConnected: () => true);
    await service.refresh();
    expect(service.bluetooth, isNull);
    expect(service.wifi, isNull);
    service.dispose();
  });
  testWidgets('two labelled readings use separate needles and hide a missing link', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(width: 180, child: SignalGauge(bluetooth: -80, wifi: -45)))));
    await tester.pumpAndSettle();
    expect(find.text('BT -80 dBm'), findsOneWidget);
    expect(find.text('Wi-Fi -45 dBm'), findsOneWidget);
    var gauge = tester.widget<AnalogGauge>(find.byType(AnalogGauge));
    expect(gauge.needleColor, SignalGauge.bluetoothColor);
    expect(gauge.secondaryValue, -45);
    expect(gauge.secondaryNeedleColor, SignalGauge.wifiColor);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(width: 180, child: SignalGauge(wifi: -90)))));
    await tester.pumpAndSettle();
    expect(find.text('BT —'), findsOneWidget);
    gauge = tester.widget<AnalogGauge>(find.byType(AnalogGauge));
    expect(gauge.available, isFalse);
    expect(gauge.showUnavailableNeedle, isFalse);
    expect(gauge.secondaryValue, -90);
    expect(tester.takeException(), isNull);
  });
}
