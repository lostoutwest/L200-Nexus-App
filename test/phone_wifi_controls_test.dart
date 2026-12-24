import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/widgets/phone_wifi_controls.dart';
import 'package:l200_app/services/wifi_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(PhoneWifiControls.channel, null));
  testWidgets('one button opens normal Wi-Fi panel and never requests a temporary network', (tester) async {
    final calls = <String>[];
    var started = 0;
    messenger.setMockMethodCallHandler(PhoneWifiControls.channel, (call) async { calls.add(call.method); return null; });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: PhoneWifiControls(connected: false, onConnect: () async { started++; }))));
    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.text('Wi-Fi not connected to ute'), findsOneWidget);
    await tester.tap(find.text('Connect to ute'));
    await tester.pumpAndSettle();
    expect(started, 1);
    expect(calls, ['panel']);
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PhoneWifiControls(connected: true))));
    expect(find.text('Wi-Fi connected to ute'), findsOneWidget);
    final icon = tester.widget<Icon>(find.byKey(const Key('wifi-controller-indicator')));
    expect(icon.color, Colors.greenAccent);
  });
  testWidgets('panel failure remains disconnected and shows help', (tester) async {
    messenger.setMockMethodCallHandler(PhoneWifiControls.channel, (call) async { throw PlatformException(code: 'WIFI', message: 'Wi-Fi unavailable'); });
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PhoneWifiControls(connected: false))));
    await tester.tap(find.text('Connect to ute'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi unavailable'), findsOneWidget);
    expect(find.text('Wi-Fi not connected to ute'), findsOneWidget);
    expect(tester.widget<Icon>(find.byKey(const Key('wifi-controller-indicator'))).color, Colors.redAccent);
  });
  test('only a real L200 status can make Wi-Fi connected', () {
    expect(WifiVehicleService.isControllerStatus({'protocol': 2, 'locked': false}), isTrue);
    for (final invalid in [null, '<html>OK</html>', {}, {'protocol': 2}, {'locked': true}, {'protocol': 1, 'locked': true}]) {
      expect(WifiVehicleService.isControllerStatus(invalid), isFalse);
    }
  });
}
