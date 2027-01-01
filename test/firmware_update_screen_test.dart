import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:l200_app/screens/firmware_update_screen.dart';
import 'package:l200_app/services/firmware_update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const firmware = MethodChannel('com.l200.sport/firmware');
  const wifi = MethodChannel('com.l200.sport/wifi');
  tearDown(() {
    messenger.setMockMethodCallHandler(firmware, null);
    messenger.setMockMethodCallHandler(wifi, null);
  });

  testWidgets(
    'selection remains visible with a closed interlock; update rechecks readiness',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var ready = false;
      var statusCalls = 0;
      var routeCalls = 0;
      final image = Uint8List(256)..[0] = 0xe9;
      messenger.setMockMethodCallHandler(wifi, (call) async {
        expect(call.method, 'route');
        routeCalls++;
        return null;
      });
      messenger.setMockMethodCallHandler(
        firmware,
        (_) async => {'name': 'downloaded firmware', 'bytes': image},
      );
      final updater = FirmwareUpdateService(
        client: MockClient((request) async {
          // Nothing may authorize or upload until the current controller is ready
          // and the user explicitly confirms the dialog.
          expect(request.url.path, '/api/status');
          statusCalls++;
          return http.Response(
            jsonEncode({
              'firmware': '2.4.0-rc3',
              'ota_supported': true,
              'ota_target': 'nodemcu32s',
              'ota_ready': ready,
              'ota_max_size': 0x140000,
            }),
            200,
          );
        }),
      );
      await tester.pumpWidget(
        MaterialApp(home: FirmwareUpdateScreen(updater: updater)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Safety interlock closed'), findsOneWidget);
      final pick = find.text('SELECT FIRMWARE .BIN');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      final button = find.text('CHECK & UPDATE');
      await tester.ensureVisible(button);
      expect(find.text('FILE SELECTED'), findsOneWidget);
      expect(find.textContaining('downloaded firmware'), findsOneWidget);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Update L200 firmware?'), findsNothing);
      expect(find.textContaining('update has not started'), findsOneWidget);
      expect(statusCalls, 3);
      expect(routeCalls, 3);
      ready = true;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Update L200 firmware?'), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(statusCalls, 4);
    },
  );

  testWidgets(
    'cancel or invalid replacement clears prior selection with explanation',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var pickCount = 0;
      messenger.setMockMethodCallHandler(wifi, (_) async => null);
      messenger.setMockMethodCallHandler(firmware, (_) async {
        pickCount++;
        if (pickCount == 1)
          return {'name': 'firmware.bin', 'bytes': Uint8List(256)..[0] = 0xe9};
        if (pickCount == 2) return null;
        return {'name': 'wrong.zip', 'bytes': Uint8List(256)..[0] = 0x50};
      });
      final updater = FirmwareUpdateService(
        client: MockClient((_) async => http.Response('{}', 503)),
      );
      await tester.pumpWidget(
        MaterialApp(home: FirmwareUpdateScreen(updater: updater)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Controller not reachable'), findsOneWidget);
      final pick = find.text('SELECT FIRMWARE .BIN');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(find.text('FILE SELECTED'), findsOneWidget);
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(find.text('FILE SELECTED'), findsNothing);
      expect(find.textContaining('No firmware selected'), findsOneWidget);
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(find.textContaining('File selection failed'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'CHECK & UPDATE'),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'slow status does not block file selection or permanently disable update',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final pending = Completer<http.Response>();
      var calls = 0;
      messenger.setMockMethodCallHandler(wifi, (_) async => null);
      messenger.setMockMethodCallHandler(
        firmware,
        (_) async => {'name': 'rc5.bin', 'bytes': Uint8List(256)..[0] = 0xe9},
      );
      final updater = FirmwareUpdateService(
        client: MockClient((request) async {
          expect(request.url.path, '/api/status');
          calls++;
          return pending.future;
        }),
      );
      await tester.pumpWidget(
        MaterialApp(home: FirmwareUpdateScreen(updater: updater)),
      );
      await tester.pump();
      expect(find.text('Checking controller…'), findsOneWidget);
      final pick = find.text('SELECT FIRMWARE .BIN');
      await tester.ensureVisible(pick);
      await tester.tap(pick);
      await tester.pump();
      await tester.pump();
      expect(find.text('FILE SELECTED'), findsOneWidget);
      final check = find.widgetWithText(FilledButton, 'CHECK & UPDATE');
      expect(tester.widget<FilledButton>(check).onPressed, isNotNull);
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pump();
      expect(find.text('CHECKING…'), findsOneWidget);
      expect(calls, 1);
      pending.complete(
        http.Response(
          jsonEncode({
            'ota_supported': true,
            'ota_target': 'nodemcu32s',
            'ota_ready': false,
            'ota_max_size': 0x140000,
          }),
          200,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('FILE SELECTED'), findsOneWidget);
      expect(find.textContaining('update has not started'), findsOneWidget);
      expect(tester.widget<FilledButton>(check).onPressed, isNotNull);
    },
  );

  testWidgets(
    'missing Android file callback times out and permits a fresh pick',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var picks = 0;
      var cancels = 0;
      final missing = Completer<Object?>();
      messenger.setMockMethodCallHandler(wifi, (_) async => null);
      messenger.setMockMethodCallHandler(firmware, (call) async {
        if (call.method == 'cancelFirmwarePick') {
          cancels++;
          missing.complete(null);
          return null;
        }
        picks++;
        if (picks == 1) return missing.future;
        return {'name': 'rc5.bin', 'bytes': Uint8List(256)..[0] = 0xe9};
      });
      final updater = FirmwareUpdateService(
        client: MockClient((_) async => http.Response('{}', 503)),
      );
      await tester.pumpWidget(
        MaterialApp(home: FirmwareUpdateScreen(updater: updater)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('SELECT FIRMWARE .BIN'));
      await tester.pump();
      expect(find.text('READING FILE…'), findsOneWidget);
      await tester.pump(const Duration(minutes: 2, seconds: 1));
      await tester.pumpAndSettle();
      expect(cancels, 1);
      expect(find.textContaining('File picker timed out'), findsOneWidget);
      await tester.tap(find.text('SELECT FIRMWARE .BIN'));
      await tester.pumpAndSettle();
      expect(find.text('FILE SELECTED'), findsOneWidget);
    },
  );
}
