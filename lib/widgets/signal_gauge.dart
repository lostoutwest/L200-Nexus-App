import 'package:flutter/material.dart';
import 'analog_gauge.dart';

class SignalGauge extends StatelessWidget {
  const SignalGauge({this.bluetooth, this.wifi, super.key});
  final int? bluetooth;
  final int? wifi;
  static const bluetoothColor = Colors.lightBlueAccent;
  static const wifiColor = Colors.orangeAccent;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Bluetooth ${bluetooth == null ? "unavailable" : "$bluetooth dBm"}, Wi-Fi ${wifi == null ? "unavailable" : "$wifi dBm"}',
    child: AspectRatio(aspectRatio: 1, child: Stack(fit: StackFit.expand, children: [
      AnalogGauge(title: 'Signal', value: (bluetooth ?? -100).toDouble(), minimum: -100, maximum: -20, unit: ' dBm', majorDivisions: 4,
        available: bluetooth != null, showUnavailableNeedle: false, showReadout: false,
        secondaryValue: wifi?.toDouble(), needleColor: bluetoothColor, secondaryNeedleColor: wifiColor, warningUntil: -80),
      const Align(alignment: Alignment(0, -0.42), child: Text('SIGNAL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
      Align(alignment: const Alignment(0, 0.52), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('BT ${bluetooth == null ? "—" : "$bluetooth dBm"}', style: const TextStyle(color: bluetoothColor, fontSize: 12, fontWeight: FontWeight.bold)),
        Text('Wi-Fi ${wifi == null ? "—" : "$wifi dBm"}', style: const TextStyle(color: wifiColor, fontSize: 12, fontWeight: FontWeight.bold)),
      ])),
    ])),
  );
}
