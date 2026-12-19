import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/firmware_update_service.dart';

class FirmwareUpdateScreen extends StatefulWidget {
  const FirmwareUpdateScreen({super.key});
  @override
  State<FirmwareUpdateScreen> createState() => _FirmwareUpdateScreenState();
}

class _FirmwareUpdateScreenState extends State<FirmwareUpdateScreen> {
  final _updater = FirmwareUpdateService();
  static const _channel = MethodChannel('com.l200.sport/firmware');
  Uint8List? _bytes;
  Map<String, dynamic>? _status;
  String? _name;
  String? _message;
  bool _busy = false;
  double _progress = 0;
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

  Future<void> _refresh() async {
    try {
      final value = await _updater.status();
      if (mounted)
        setState(() {
          _status = value;
          _message = null;
        });
    } catch (error) {
      if (mounted)
        setState(
          () => _message =
              'Connect your phone to L200-NEXUS Wi-Fi, then refresh. $error',
        );
    }
  }

  Future<void> _pick() async {
    try {
      final file = await _channel.invokeMapMethod<String, dynamic>(
        'pickFirmware',
      );
      if (!mounted || file == null) return;
      final bytes = file['bytes'];
      if (bytes is! Uint8List)
        throw const FormatException('Cannot read firmware bytes');
      FirmwareUpdateService.validateImage(
        bytes,
        (_status?['ota_max_size'] as int?) ?? 0x140000,
      );
      setState(() {
        _bytes = bytes;
        _name = file['name'] as String?;
        _message = null;
      });
    } catch (error) {
      if (mounted) setState(() => _message = 'File selection failed: $error');
    }
  }

  Future<void> _upload() async {
    final bytes = _bytes;
    if (_busy || bytes == null) return;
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
      _progress = 0;
      _message = 'Uploading firmware…';
    });
    try {
      await _updater.upload(bytes, (value) {
        if (mounted)
          setState(() {
            _progress = value;
            _message = value < 1
                ? 'Sending firmware…'
                : 'Waiting for controller verification…';
          });
      });
      if (mounted)
        setState(
          () => _message = 'Controller verified and activated the image. Restarting… Reconnect, then refresh to confirm the running version.',
        );
    } catch (error) {
      if (mounted)
        setState(
          () => _message =
              'Update not confirmed: $error. Reconnect and check the running version before attempting another upload.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('FIRMWARE UPDATE')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('L200 · NodeMCU-32S', style: TextStyle(fontSize: 22)),
          const SizedBox(height: 16),
          Text(
            'Installed firmware: ${_status?['firmware'] ?? 'not connected'}',
          ),
          Text(
            _status?['ota_supported'] == true
                ? (_status?['ota_ready'] == true
                      ? 'Ready for an update'
                      : 'Update interlock is closed')
                : 'An initial USB flash is required to add OTA support.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Connect to L200-NEXUS Wi-Fi. Select the L200 application firmware.bin supplied for this board. Keep the app open and power connected throughout the update.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Horn and alarm remain disabled until their wiring and engine-running detection are verified.',
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: _busy ? null : _refresh,
            child: const Text('REFRESH CONTROLLER'),
          ),
          OutlinedButton(
            onPressed: _busy ? null : _pick,
            child: const Text('SELECT FIRMWARE .BIN'),
          ),
          if (_name != null) Text('$_name · ${_bytes!.length} bytes'),
          FilledButton(
            onPressed: !_busy && _bytes != null && _status?['ota_ready'] == true
                ? _upload
                : null,
            child: const Text('UPLOAD AND RESTART'),
          ),
          if (_busy)
            LinearProgressIndicator(value: _progress < 1 ? _progress : null),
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
