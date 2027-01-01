import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firmware_update_service.dart';

class FirmwareUpdateScreen extends StatefulWidget {
  const FirmwareUpdateScreen({super.key, this.updater});
  final FirmwareUpdateService? updater;
  @override
  State<FirmwareUpdateScreen> createState() => _FirmwareUpdateScreenState();
}

class _FirmwareUpdateScreenState extends State<FirmwareUpdateScreen> {
  late final _updater = widget.updater ?? FirmwareUpdateService();
  static const _channel = MethodChannel('com.l200.sport/firmware');
  static const _wifi = MethodChannel('com.l200.sport/wifi');
  Uint8List? _bytes;
  Map<String, dynamic>? _status;
  String? _name;
  String? _message;
  String? _connectionError;
  bool _busy = false;
  bool _checking = false;
  bool _picking = false;
  bool _confirming = false;
  Future<bool>? _refreshInFlight;
  double _progress = 0;

  // Network discovery must never block the document picker. A selected file
  // can be checked even while a status request is pending.
  bool get _working => _busy || _picking || _confirming;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _updater.close();
    super.dispose();
  }

  Future<bool> _refresh() {
    if (_busy || !mounted) return Future.value(false);
    final current = _refreshInFlight;
    if (current != null) return current;
    final task = _readStatus();
    _refreshInFlight = task;
    return task.whenComplete(() {
      if (identical(_refreshInFlight, task)) _refreshInFlight = null;
    });
  }

  Future<bool> _readStatus() async {
    setState(() {
      _checking = true;
      _status = null;
      _connectionError = null;
    });
    try {
      // Android can prefer cellular for Wi-Fi networks without internet. Use
      // the same local-network routing as the rest of the L200 app.
      await _wifi
          .invokeMethod<void>('route')
          .timeout(const Duration(seconds: 3));
      final value = await _updater.status();
      if (!mounted) return false;
      setState(() => _status = value);
      return true;
    } catch (error) {
      if (mounted) {
        setState(
          () => _connectionError =
              'Controller not reachable. Connect to L200-NEXUS Wi-Fi and tap REFRESH CONTROLLER.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  String _readiness() {
    if (_checking) return 'Checking controller…';
    if (_connectionError != null) return _connectionError!;
    final status = _status;
    if (status == null) return 'Controller status has not been checked.';
    if (status['ota_supported'] != true)
      return 'This installed firmware does not report OTA support. A compatible USB firmware/partition installation may be required.';
    if (status['ota_target'] != 'nodemcu32s')
      return 'Incorrect controller target. Do not upload this L200 image.';
    if (status['ota_busy'] == true)
      return 'Controller is already updating. Refresh after it finishes.';
    if (status['ota_ready'] != true)
      return 'Safety interlock closed. With vehicle loads disconnected, power the controller by USB and enable its physical bench update window before refreshing.';
    final bytes = _bytes;
    final limit = status['ota_max_size'];
    if (limit is! int || limit <= 0)
      return 'Controller has not supplied a valid update size limit.';
    if (bytes != null && bytes.length > limit)
      return 'Selected file exceeds this controller’s update slot.';
    return 'Controller ready for an update.';
  }

  bool get _canUpload {
    final status = _status;
    final limit = status?['ota_max_size'];
    return status?['ota_supported'] == true &&
        status?['ota_target'] == 'nodemcu32s' &&
        status?['ota_ready'] == true &&
        status?['ota_busy'] != true &&
        limit is int &&
        _bytes != null &&
        _bytes!.length <= limit;
  }

  Future<void> _pick() async {
    if (_working) return;
    setState(() {
      // Never leave a previously selected image armed after a failed pick.
      _bytes = null;
      _name = null;
      _message = 'Opening file picker…';
      _picking = true;
    });
    try {
      final file = await _channel
          .invokeMapMethod<String, dynamic>('pickFirmware')
          .timeout(const Duration(minutes: 2));
      if (!mounted) return;
      if (file == null) {
        setState(
          () => _message =
              'No firmware selected. Download the .bin file to Downloads and try again.',
        );
        return;
      }
      final bytes = file['bytes'];
      if (bytes is! Uint8List)
        throw const FormatException('Cannot read firmware bytes');
      // Check image type independently of an unavailable/stale controller.
      // Recheck the actual controller's slot capacity before any upload.
      FirmwareUpdateService.validateImage(bytes, 0x140000);
      setState(() {
        _bytes = bytes;
        _name = (file['name'] as String?) ?? 'firmware.bin';
        _message = 'Firmware file selected successfully.';
      });
    } on TimeoutException {
      // A lost Android activity result must not leave the UI disabled forever.
      try {
        await _channel
            .invokeMethod<void>('cancelFirmwarePick')
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        /* Old native bridge or activity already gone. */
      }
      if (mounted)
        setState(
          () => _message =
              'File picker timed out. Tap SELECT FIRMWARE .BIN to try again.',
        );
    } catch (error) {
      if (mounted) setState(() => _message = 'File selection failed: $error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    if (mounted && _bytes != null) unawaited(_refresh());
  }

  Future<void> _upload() async {
    final bytes = _bytes;
    if (_working || bytes == null) return;
    // Coalesce any pending connection check; prevent duplicate dialogs.
    setState(() => _confirming = true);
    try {
      if (!await _refresh() || !_canUpload) {
        if (mounted)
          setState(
            () => _message =
                'Firmware selected; update has not started. Resolve the controller status above and try again.',
          );
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Update L200 firmware?'),
          content: const Text(
            'Park the ute, switch ignition off and keep controller power stable. In USB bench mode, vehicle loads must remain disconnected. Stay connected to L200-NEXUS Wi-Fi until verification finishes.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('CANCEL'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('UPLOAD'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      setState(() {
        _busy = true;
        _confirming = false;
        _progress = 0;
        _message = 'Uploading firmware…';
      });
      try {
        // FirmwareUpdateService independently rechecks status, target, size and
        // authorization. Nothing here opens the physical safety interlock.
        await _updater.upload(bytes, (value) {
          if (mounted) {
            setState(() {
              _progress = value;
              _message = value < 1
                  ? 'Sending firmware…'
                  : 'Waiting for controller verification…';
            });
          }
        });
        if (mounted) {
          setState(() {
            _status = null;
            _bytes = null;
            _name = null;
            _message =
                'Controller verified and activated the image. Restarting… Reconnect, then refresh to confirm the running version.';
          });
        }
      } catch (error) {
        if (mounted) {
          setState(() {
            _status = null;
            _message =
                'Update not confirmed: $error. Reconnect and check the running version before attempting another upload.';
          });
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    } finally {
      if (mounted && _confirming) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_working,
    child: Scaffold(
      appBar: AppBar(title: const Text('FIRMWARE UPDATE')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('L200 · NodeMCU-32S', style: TextStyle(fontSize: 22)),
          const SizedBox(height: 16),
          Text('Installed firmware: ${_status?['firmware'] ?? 'not verified'}'),
          const SizedBox(height: 8),
          Text(_readiness(), key: const Key('ota-readiness')),
          if (_status?['ota_supported'] == true &&
              _status?['ota_ready'] != true &&
              _status?['ota_busy'] != true) ...[
            const SizedBox(height: 8),
            const Text(
              'USB serial (115200 baud), only with vehicle relay loads disconnected:',
            ),
            const SelectableText('ENABLE_OTA_BENCH_LOADS_DISCONNECTED'),
          ],
          const SizedBox(height: 12),
          const Text(
            'Connect to L200-NEXUS Wi-Fi. Download the L200 application .bin to your phone first. Keep the app open and power connected throughout the update.',
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _working || _checking ? null : _refresh,
            child: const Text('REFRESH CONTROLLER'),
          ),
          OutlinedButton(
            onPressed: _working ? null : _pick,
            child: Text(_picking ? 'READING FILE…' : 'SELECT FIRMWARE .BIN'),
          ),
          if (_name != null && _bytes != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'FILE SELECTED',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('$_name · ${_bytes!.length} bytes'),
                  ],
                ),
              ),
            ),
          FilledButton(
            onPressed: !_working && _bytes != null ? _upload : null,
            child: Text(_confirming ? 'CHECKING…' : 'CHECK & UPDATE'),
          ),
          if (_busy)
            LinearProgressIndicator(value: _progress < 1 ? _progress : null),
          if (_checking || _picking) const LinearProgressIndicator(),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(_message!),
            ),
        ],
      ),
    ),
  );
}
