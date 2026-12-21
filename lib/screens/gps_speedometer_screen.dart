import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import '../widgets/analog_gauge.dart';

class GpsSpeedometerScreen extends StatefulWidget {
  const GpsSpeedometerScreen({required this.location, super.key});
  final LocationService location;
  @override
  State<GpsSpeedometerScreen> createState() => _GpsSpeedometerScreenState();
}
class _GpsSpeedometerScreenState extends State<GpsSpeedometerScreen> {
  static const _display = MethodChannel('com.l200.sport/display');
  Future<void> _awake(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try { await _display.invokeMethod<void>('awake', {'enabled': enabled}); } catch (_) {}
  }
  @override
  void initState() { super.initState(); unawaited(_awake(true)); }
  @override
  void dispose() { unawaited(_awake(false)); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.black,
    appBar: AppBar(title: const Text('GPS SPEEDOMETER'), toolbarHeight: 48),
    body: SafeArea(child: AnimatedBuilder(
      animation: widget.location,
      builder: (context, _) {
        final reading = widget.location.reading;
        final speed = reading.speedKmh;
        return Column(children: [
          Expanded(child: LayoutBuilder(builder: (context, size) {
            final diameter = math.min(size.maxWidth, size.maxHeight);
            return Center(child: SizedBox(width: diameter, height: diameter, child: Stack(
              fit: StackFit.expand,
              children: [
                AnalogGauge(title: 'GPS SPEED', value: speed ?? 0, minimum: 0, maximum: 160,
                  unit: 'km/h', majorDivisions: 8, available: speed != null,
                  showUnavailableNeedle: false, showReadout: false, scaleLabelSize: diameter * .035),
                Align(alignment: const Alignment(0, .30), child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(speed?.toStringAsFixed(0) ?? '--', key: const Key('fullscreen-gps-speed'),
                    style: TextStyle(color: AppColors.paleGold, fontSize: diameter * .23,
                      fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
                  const Text('km/h', style: TextStyle(color: AppColors.gold, fontSize: 20)),
                ])),
              ],
            )));
          })),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Text(reading.status, textAlign: TextAlign.center,
              style: TextStyle(color: speed == null ? AppColors.gold : const Color(0xFFB5BEAC), fontSize: 12))),
          Padding(padding: const EdgeInsets.only(bottom: 8), child: Wrap(
            alignment: WrapAlignment.center, spacing: 8,
            children: [
              TextButton.icon(onPressed: widget.location.refresh, icon: const Icon(Icons.refresh), label: const Text('RETRY GPS')),
              TextButton.icon(onPressed: widget.location.openSettings, icon: const Icon(Icons.location_on_outlined), label: const Text('GPS SETTINGS')),
            ],
          )),
        ]);
      },
    )),
  );
}
