import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/protocol/command_auth.dart';
import 'package:l200_app/services/device_key_storage.dart';
import 'package:l200_app/services/service_provider.dart';
import 'package:l200_app/widgets/connection_sheet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.l200.sport/bluetooth');
  final calls = <MethodCall>[];
  String? saved;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    CommandAuth.clear();
    CommandAuth.keyLoader = null;
    saved = null;
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'keyStatus': return {'ready': saved != null, 'saved': saved != null};
        case 'loadKey': return saved;
        case 'key':
          expect(call.arguments['remember'], isTrue);
          saved = call.arguments['key'] as String;
          return null;
        case 'forgetKey': saved = null; return null;
        default: throw StateError('Unexpected Bluetooth-dependent method: ${call.method}');
      }
    });
    DeviceKeyStorage.initialize();
  });
  tearDown(() {
    CommandAuth.clear();
    CommandAuth.keyLoader = null;
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('one setup persists independently of Bluetooth and restores for HTTP/OTA', () async {
    await DeviceKeyStorage.pair('ab' * 32);
    expect(await DeviceKeyStorage.paired(), isTrue);
    CommandAuth.clear(); // Dart process restarted; native encrypted key remains.
    await CommandAuth.ensureConfigured();
    expect(CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'a' * 32})['mac'], isNotEmpty);
    expect(CommandAuth.otaEnvelope(size: 24, digest: 'b' * 64,
        status: {'protocol': 2, 'nonce': 'a' * 32, 'ota_target': 'nodemcu32s'})['mac'], isNotEmpty);
    expect(calls.where((c) => c.method == 'key'), hasLength(1));
    expect(calls.where((c) => c.method == 'loadKey'), hasLength(1));
    await DeviceKeyStorage.reset();
    expect(await DeviceKeyStorage.paired(), isFalse);
    await expectLater(CommandAuth.ensureConfigured(), throwsStateError);
  });

  test('concurrent consumers share restoration and reset cannot restore an old key', () async {
    final pending = Completer<String?>();
    var reads = 0;
    CommandAuth.keyLoader = () { reads++; return pending.future; };
    final first = CommandAuth.ensureConfigured();
    final second = CommandAuth.ensureConfigured();
    final firstFailure = expectLater(first, throwsStateError);
    final secondFailure = expectLater(second, throwsStateError);
    CommandAuth.clear();
    pending.complete('ab' * 32);
    await Future.wait([firstFailure, secondFailure]);
    expect(reads, 1);
    expect(() => CommandAuth.envelope('LOCK', {'protocol': 2, 'nonce': 'a' * 32}), throwsStateError);
  });

  testWidgets('key entry disappears after setup and stays hidden on reopening', (tester) async {
    try {
    final provider = VehicleServiceProvider();
    Widget screen() => MaterialApp(home: Scaffold(body: ConnectionSheet(provider: provider)));
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'ab' * 32);
    await tester.ensureVisible(find.text('PAIR THIS PHONE'));
    await tester.tap(find.text('PAIR THIS PHONE'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('ONE-TIME PHONE SETUP'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('PAIR THIS PHONE'), findsNothing);
    await tester.tap(find.byTooltip('Connection options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset phone pairing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RESET'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(saved, isNull);
    await tester.pumpWidget(const SizedBox());
    provider.dispose();
    } finally { debugDefaultTargetPlatformOverride = null; }
  });
}
