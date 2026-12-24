import 'package:geolocator/geolocator.dart';

/// One validation policy for the home card, driving gauges and speedometer.
class GpsReading {
  const GpsReading({required this.hasFix, required this.status, this.speedKmh, this.heading});
  final bool hasFix;
  final double? speedKmh;
  final double? heading;
  final String status;

  factory GpsReading.evaluate(Position? position, {required DateTime now, String? error}) {
    if (error != null) return GpsReading(hasFix: false, status: error);
    if (position == null) return const GpsReading(hasFix: false, status: 'Waiting for GPS fix');
    final age = now.difference(position.timestamp);
    if (age.isNegative || age > const Duration(seconds: 5)) {
      return const GpsReading(hasFix: false, status: 'GPS signal lost');
    }
    if (position.isMocked || !position.latitude.isFinite || !position.longitude.isFinite ||
        position.latitude.abs() > 90 || position.longitude.abs() > 180 ||
        !position.accuracy.isFinite || position.accuracy < 0) {
      return const GpsReading(hasFix: false, status: 'GPS fix unavailable');
    }
    if (position.accuracy > 20) {
      return const GpsReading(hasFix: true, status: 'GPS accuracy low — move into open sky');
    }
    if (!position.speed.isFinite || position.speed < 0 ||
        !position.speedAccuracy.isFinite || position.speedAccuracy < 0 || position.speedAccuracy > 1) {
      return const GpsReading(hasFix: true, status: 'Waiting for reliable GPS speed');
    }
    final speed = position.speed * 3.6;
    final heading = speed >= 3.6 && position.heading.isFinite &&
        position.heading >= 0 && position.heading < 360 ? position.heading : null;
    return GpsReading(hasFix: true, speedKmh: speed, heading: heading, status: 'GPS speed ready');
  }
}
