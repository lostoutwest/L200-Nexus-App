import 'package:flutter/material.dart';
import '../screens/gps_speedometer_screen.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';

class PhoneGpsCard extends StatelessWidget {
  const PhoneGpsCard({required this.location, super.key});
  final LocationService location;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: location,
    builder: (context, _) {
      final reading = location.reading;
      final speed = reading.speedKmh;
      final coordinates = location.coordinateLabel;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(gradient: AppColors.blackShimmer,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.gold.withValues(alpha: .45))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.gps_fixed, size: 18, color: AppColors.gold),
            const SizedBox(width: 8),
            const Expanded(child: Text('PHONE GPS', style: TextStyle(color: AppColors.paleGold,
              fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.4))),
            if (reading.hasFix) Text('±${location.lastPosition!.accuracy.toStringAsFixed(0)}m',
              style: const TextStyle(color: Color(0xFF9E967D), fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text(speed?.toStringAsFixed(0) ?? '--', key: const Key('phone-gps-speed'),
              style: const TextStyle(color: AppColors.paleGold, fontSize: 48,
                fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            const SizedBox(width: 8),
            const Text('km/h', style: TextStyle(color: AppColors.gold, fontSize: 18)),
          ]),
          Text(reading.status, style: const TextStyle(color: Color(0xFFD8CFB4), fontSize: 12)),
          if (coordinates != null) ...[
            const SizedBox(height: 8),
            Text(coordinates, style: const TextStyle(color: Color(0xFFF2E9CD), fontSize: 13)),
            if (reading.heading != null) Text('${reading.heading!.toStringAsFixed(0)}° heading',
              style: const TextStyle(color: Color(0xFF9E967D), fontSize: 12)),
          ],
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.icon(icon: const Icon(Icons.speed), label: const Text('SPEEDOMETER'),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => GpsSpeedometerScreen(location: location)))),
            OutlinedButton.icon(icon: const Icon(Icons.refresh), label: const Text('RETRY GPS'), onPressed: location.refresh),
            if (speed == null) TextButton(onPressed: location.openSettings, child: const Text('GPS SETTINGS')),
          ]),
        ]),
      );
    },
  );
}
