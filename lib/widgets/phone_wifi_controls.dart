import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

class PhoneWifiControls extends StatefulWidget {
  const PhoneWifiControls({super.key});
  static const channel = MethodChannel('com.l200.sport/wifi');
  @override
  State<PhoneWifiControls> createState() => _PhoneWifiControlsState();
}

class _PhoneWifiControlsState extends State<PhoneWifiControls> {
  Timer? _timer;
  bool _enabled = false;
  bool _scanning = false;
  bool _joining = false;
  String? _joined;
  String _message = '';
  String _scanMessage = '';
  List<Map<String, dynamic>> _networks = [];
  @override
  void initState() {
    super.initState();
    unawaited(_status());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _status());
  }
  @override
  void dispose() { _timer?.cancel(); super.dispose(); }
  Future<void> _status() async {
    try {
      final status = await PhoneWifiControls.channel.invokeMapMethod<String, dynamic>('status');
      if (!mounted || status == null) return;
      setState(() {
        _enabled = status['enabled'] == true;
        _joined = status['joined'] as String?;
        _message = status['message'] as String? ?? '';
      });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _message = e.message ?? 'Wi-Fi unavailable');
    } on MissingPluginException {
      if (mounted) setState(() => _message = 'Wi-Fi selection is available on Android');
    }
  }
  Future<void> _panel() async {
    try { await PhoneWifiControls.channel.invokeMethod<void>('panel'); }
    on PlatformException catch (e) { if (mounted) setState(() => _message = e.message ?? 'Open phone Wi-Fi settings'); }
    on MissingPluginException { if (mounted) setState(() => _message = 'Open phone Wi-Fi settings'); }
  }
  Future<void> _scan() async {
    setState(() { _scanning = true; _scanMessage = ''; });
    try {
      await [Permission.locationWhenInUse, Permission.nearbyWifiDevices].request();
      final result = await PhoneWifiControls.channel.invokeMapMethod<String, dynamic>('scan');
      if (!mounted) return;
      setState(() {
        _networks = (result?['networks'] as List? ?? []).map((n) => Map<String, dynamic>.from(n as Map)).toList();
        _scanMessage = result?['fresh'] == true
            ? (_networks.isEmpty ? 'No networks found. Move closer and scan again.' : '')
            : 'Android limited this scan. Showing cached results; wait before scanning again.';
      });
    } on PlatformException catch (e) {
      if (mounted) setState(() => _scanMessage = e.message ?? 'Wi-Fi scan failed');
    } on MissingPluginException {
      if (mounted) setState(() => _scanMessage = 'Wi-Fi scanning is available on Android');
    } finally { if (mounted) setState(() => _scanning = false); }
  }
  Future<void> _join(Map<String, dynamic> network) async {
    final ssid = network['ssid'] as String;
    final security = network['security'] as String;
    if (security == 'OTHER') { await _panel(); return; }
    String? password = '';
    if (security != 'OPEN') {
      password = await showDialog<String>(context: context, builder: (_) => _WifiPasswordDialog(ssid: ssid));
      if (password == null || !mounted) return;
    }
    setState(() => _joining = true);
    try {
      await [Permission.locationWhenInUse, Permission.nearbyWifiDevices].request();
      await PhoneWifiControls.channel.invokeMethod<void>('join', {'ssid': ssid, 'security': security, 'password': password});
      await _status();
    } on PlatformException catch (e) {
      if (mounted) setState(() => _message = e.message ?? 'Wi-Fi connection failed');
    } finally { if (mounted) setState(() => _joining = false); }
  }
  Future<void> _disconnect() async {
    try { await PhoneWifiControls.channel.invokeMethod<void>('disconnect'); await _status(); }
    on PlatformException catch (e) { if (mounted) setState(() => _message = e.message ?? 'Disconnect failed'); }
  }
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 6, children: [
        OutlinedButton.icon(onPressed: _panel, icon: Icon(_enabled ? Icons.wifi : Icons.wifi_off), label: Text(_enabled ? 'Wi-Fi on / off' : 'Turn Wi-Fi on')),
        OutlinedButton.icon(onPressed: _scanning || !_enabled ? null : _scan, icon: const Icon(Icons.search), label: Text(_scanning ? 'Scanning…' : 'Scan networks')),
        if (_joined != null) OutlinedButton.icon(onPressed: _disconnect, icon: const Icon(Icons.link_off), label: const Text('Disconnect')),
      ]),
      const SizedBox(height: 8),
      const Text('Select L200-NEXUS to connect this app to the ute. Android will ask you to confirm. Wi-Fi on/off opens the phone’s Wi-Fi panel.', style: TextStyle(fontSize: 12)),
      if (_message.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_message, key: const Key('wifi-message'))),
      if (_scanMessage.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_scanMessage)),
      ..._networks.map((n) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(n['security'] == 'OPEN' ? Icons.wifi : Icons.wifi_lock),
        title: Text(n['ssid'] as String),
        subtitle: Text('${n['rssi']} dBm · ${n['security']} · ${n['ageSeconds']}s ago'),
        trailing: _joined == n['ssid'] ? const Icon(Icons.check_circle) : const Icon(Icons.chevron_right),
        onTap: _joining ? null : () => _join(n),
      )),
    ]);
  }
}

class _WifiPasswordDialog extends StatefulWidget {
  const _WifiPasswordDialog({required this.ssid});
  final String ssid;
  @override
  State<_WifiPasswordDialog> createState() => _WifiPasswordDialogState();
}
class _WifiPasswordDialogState extends State<_WifiPasswordDialog> {
  final _password = TextEditingController();
  @override
  void dispose() { _password.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.ssid),
    content: TextField(controller: _password, obscureText: true, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(labelText: 'Wi-Fi password')),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(context, _password.text), child: const Text('Connect'))],
  );
}
