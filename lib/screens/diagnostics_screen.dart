import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../models/diagnostic_snapshot.dart';
import '../protocol/l200_protocol.dart';
import '../services/service_provider.dart';
import '../services/vehicle_service.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key, required this.service});
  final VehicleService service;
  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  WebSocketChannel? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _timer;
  DiagnosticSnapshot? _snapshot;
  DateTime? _lastFrame;
  DateTime? _socketOpenedAt;
  DateTime _retrySocketAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  String _transport = 'Waiting for controller';
  final List<String> _events = [];
  String? _lastReason;
  int? _lastUptime;

  bool get _wifi =>
      widget.service is VehicleServiceProvider &&
      (widget.service as VehicleServiceProvider).wifiService?.isConnected ==
          true;
  bool get _fresh =>
      _lastFrame != null &&
      DateTime.now().difference(_lastFrame!) < const Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(_tick()),
    );
    unawaited(_tick());
  }

  void _event(String message) {
    _events.insert(0, '${TimeOfDay.now().format(context)}  $message');
    if (_events.length > 30) _events.removeLast();
  }

  void _accept(Object? body, String transport) {
    final value = DiagnosticSnapshot.parse(body);
    if (!mounted || value == null) return;
    // A successful BLE read can still be the same cached snapshot.
    if (_transport == transport && _lastUptime == value.uptimeMs) return;
    setState(() {
      if (_lastUptime != null && value.uptimeMs < _lastUptime!)
        _event('Controller reboot detected');
      if (_lastReason != value.oilReason) _event('Oil: ${value.oilReason}');
      _lastUptime = value.uptimeMs;
      _lastReason = value.oilReason;
      _snapshot = value;
      _lastFrame = DateTime.now();
      _transport = transport;
    });
  }

  void _closeSocket() {
    final sub = _subscription;
    _subscription = null;
    final sock = _socket;
    _socket = null;
    _socketOpenedAt = null;
    if (sub != null) unawaited(sub.cancel());
    if (sock != null) unawaited(sock.sink.close());
  }

  void _openSocket() {
    if (_socket != null || DateTime.now().isBefore(_retrySocketAt)) return;
    _retrySocketAt = DateTime.now().add(const Duration(seconds: 5));
    final channel = WebSocketChannel.connect(
      Uri.parse(L200Protocol.diagnosticsSocket),
    );
    _socket = channel;
    _socketOpenedAt = DateTime.now();
    void lost() {
      if (_socket == channel) _closeSocket();
    }

    _subscription = channel.stream.listen(
      (body) {
        if (_socket == channel) _accept(body, 'Wi-Fi WebSocket');
      },
      onError: (Object _) => lost(),
      onDone: lost,
    );
    unawaited(
      channel.ready.catchError((Object _) {
        lost();
      }),
    );
  }

  Future<void> _tick() async {
    if (!mounted || _busy) return;
    _busy = true;
    try {
      if (_wifi) {
        if (_socket != null &&
            ((_transport == 'Wi-Fi WebSocket' && !_fresh) ||
                (_transport != 'Wi-Fi WebSocket' &&
                    _socketOpenedAt != null &&
                    DateTime.now().difference(_socketOpenedAt!) >
                        const Duration(seconds: 5)))) {
          _closeSocket();
        }
        _openSocket();
      } else if (_socket != null) {
        _closeSocket();
      }
      if (!_wifi || !_fresh || _transport != 'Wi-Fi WebSocket') {
        final provider = widget.service is VehicleServiceProvider
            ? widget.service as VehicleServiceProvider
            : null;
        Map<String, dynamic>? data;
        String transport = 'Bluetooth';
        if (_wifi) {
          try {
            data = await provider?.wifiService?.readDiagnostics();
            transport = 'Wi-Fi HTTP';
          } catch (_) {}
        }
        if (data == null) {
          try {
            data = await (provider?.bleService ?? widget.service)
                .readDiagnostics();
            transport = 'Bluetooth';
          } catch (_) {}
        }
        if (data != null && (!_fresh || _transport != 'Wi-Fi WebSocket'))
          _accept(data, transport);
      }
    } catch (_) {
      // Legacy firmware or transport unavailable: show an explicit missing state.
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _closeSocket();
    super.dispose();
  }

  String _display(Object? value, [String unit = '']) => value == null
      ? 'N/A'
      : '${value is double ? value.toStringAsFixed(2) : value}$unit';
  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Flexible(child: Text(value, textAlign: TextAlign.end)),
      ],
    ),
  );
  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const Divider(),
          ...children,
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final d = _fresh ? _snapshot : null;
    final v = d?.values ?? const <String, dynamic>{};
    final state = widget.service.vehicleState;
    final actualOil =
        widget.service.isConnected &&
        state.receivedAt != null &&
        DateTime.now().difference(state.receivedAt!) <
            const Duration(seconds: 5) &&
        state.oilPressureValid;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live diagnostics'),
        actions: [
          IconButton(
            tooltip: 'Copy diagnostic report',
            onPressed: d == null
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: d.safeReport));
                    if (mounted)
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Read-only report copied'),
                        ),
                      );
                  },
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _section('Connection', [
            _row('Controller', widget.service.connectionLabel),
            _row('Diagnostics', d == null ? 'No fresh snapshot' : _transport),
            _row('Firmware', _display(v['firmware'])),
            _row(
              'Uptime',
              d == null ? 'N/A' : '${(d.uptimeMs / 1000).toStringAsFixed(1)} s',
            ),
            _row('Reset reason', d?.resetReason ?? 'N/A'),
            _row('Free heap', _display(v['freeHeap'], ' bytes')),
            _row('Security initialised', _display(v['securityReady'])),
            _row('Bluetooth linked', _display(v['bleConnected'])),
            _row('Wi-Fi clients', _display(v['wifiClients'])),
            if (d == null)
              const Text(
                'Older firmware does not expose this monitor. Connect to the truck or install a compatible diagnostics build. No readings are simulated.',
              ),
          ]),
          _section('Oil pressure • ADS1115 A2', [
            _row(
              'Gauge',
              actualOil ? '${state.oilPressure.toStringAsFixed(1)} PSI' : 'N/A',
            ),
            _row(
              'ADC response',
              v['adsResponded'] == null
                  ? 'Unknown'
                  : v['adsResponded'] == true
                  ? 'ACK at 0x48'
                  : 'No ACK',
            ),
            _row('Reason', d?.oilReason ?? 'Not reported by firmware'),
            _row('Last raw counts', _display(v['oilRaw'])),
            _row('Last A2 voltage', _display(v['oilA2Voltage'], ' V')),
            _row('Raw reading age', _display(v['oilRawAgeMs'], ' ms')),
            _row('Last valid pressure', _display(v['lastOilPsi'], ' PSI')),
            _row('Valid reading age', _display(v['lastOilAgeMs'], ' ms')),
            const Text(
              'A2 is normally about 0.30 V at atmospheric pressure with the specified sender/divider. Do not start the engine solely to test this gauge.',
            ),
          ]),
          _section('I²C tilt • SDA25 / SCL26', [
            _row('Detected at boot', _display(v['tiltDetected'])),
            _row('Live sample', _display(v['tiltFresh'])),
            _row('Pitch', _display(v['pitch'], '°')),
            _row('Roll', _display(v['roll'], '°')),
          ]),
          _section('Boot sequence', [
            for (var i = 0; i < DiagnosticSnapshot.stages.length; i++)
              _row(
                DiagnosticSnapshot.stages[i],
                d == null
                    ? 'Unknown'
                    : d.bootReached(i)
                    ? (d.bootMs(i) == null ? 'Reached' : '${d.bootMs(i)} ms')
                    : 'Not reached',
              ),
            const Text(
              'Initialisation reached does not prove the hardware is connected. Check the live sensor fields above.',
            ),
          ]),
          _section('Session events', [
            if (_events.isEmpty) const Text('Waiting for live diagnostics'),
            for (final event in _events) Text(event),
            const SizedBox(height: 8),
            const Text(
              'USB console remains at 115200 baud. Wireless monitoring is read-only and excludes provisioning secrets.',
            ),
          ]),
        ],
      ),
    );
  }
}
