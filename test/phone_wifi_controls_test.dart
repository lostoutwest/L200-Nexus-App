import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/widgets/phone_wifi_controls.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(PhoneWifiControls.channel, null);
    messenger.setMockMethodCallHandler(permissions, null);
  });
  testWidgets('scan shows actual returned networks and waits for explicit selection', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(permissions, (call) async {
      if (call.method == 'requestPermissions') return {for (final p in call.arguments as List) p: 1};
      return 1;
    });
    messenger.setMockMethodCallHandler(PhoneWifiControls.channel, (call) async {
      calls.add(call.method);
      if (call.method == 'status') return {'enabled': true, 'message': '', 'joined': null};
      if (call.method == 'scan') return {'fresh': false, 'networks': [
        {'ssid': 'L200-NEXUS', 'security': 'WPA2', 'rssi': -42, 'ageSeconds': 5},
      ]};
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: PhoneWifiControls()))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan networks'));
    await tester.pumpAndSettle();
    expect(find.text('L200-NEXUS'), findsOneWidget);
    expect(find.textContaining('cached results'), findsOneWidget);
    expect(calls.where((c) => c == 'join'), isEmpty);
    await tester.tap(find.text('L200-NEXUS'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'temporary-password');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c == 'join').length, 1);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('wifi off disables scan and opens the system panel', (tester) async {
    var panels = 0;
    messenger.setMockMethodCallHandler(PhoneWifiControls.channel, (call) async {
      if (call.method == 'status') return {'enabled': false, 'message': ''};
      if (call.method == 'panel') panels++;
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PhoneWifiControls())));
    await tester.pumpAndSettle();
    final button = tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Scan networks'));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Turn Wi-Fi on'));
    await tester.pumpAndSettle();
    expect(panels, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
