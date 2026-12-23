import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PhoneWifiControls extends StatefulWidget {
  const PhoneWifiControls({required this.connected, this.onConnect, super.key});
  final bool connected;
  final Future<void> Function()? onConnect;
  static const channel = MethodChannel('com.l200.sport/wifi');
  @override
  State<PhoneWifiControls> createState() => _PhoneWifiControlsState();
}

class _PhoneWifiControlsState extends State<PhoneWifiControls> {
  bool _opening = false;
  String? _error;
  Future<void> _connect() async {
    setState(() { _opening = true; _error = null; });
    try {
      await widget.onConnect?.call();
      if (!mounted) return;
      await PhoneWifiControls.channel.invokeMethod<void>('panel');
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Open phone Wi-Fi settings and select L200-NEXUS');
    } on MissingPluginException {
      if (mounted) setState(() => _error = 'Open phone Wi-Fi settings and select L200-NEXUS');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        Icon(Icons.circle, size: 10, color: widget.connected ? Colors.greenAccent : Colors.redAccent, key: const Key('wifi-controller-indicator')),
        const SizedBox(width: 8),
        Expanded(child: Text(widget.connected ? 'Wi-Fi connected to ute' : 'Wi-Fi not connected to ute', key: const Key('wifi-controller-status'))),
      ]),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _opening ? null : _connect,
        icon: const Icon(Icons.wifi),
        label: Text(_opening ? 'Opening Wi-Fi…' : 'Connect to ute'),
      ),
      const SizedBox(height: 4),
      const Text('Choose L200-NEXUS. If Android says there is no internet, stay connected.', style: TextStyle(fontSize: 12)),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!)),
    ],
  );
}
