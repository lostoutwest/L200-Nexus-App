import 'dart:convert';

/// Only these explicitly non-secret firmware fields can be displayed/exported.
class DiagnosticSnapshot {
  DiagnosticSnapshot._(this.values);
  final Map<String, dynamic> values;
  static const stages = [
    'Outputs set inactive',
    'Lighting initialised',
    'Vehicle initialised',
    'Tilt probe completed',
    'Cabin probe initialised',
    'Oil sampler initialised',
    'Security initialised',
    'Bluetooth initialised',
    'Wi-Fi initialised',
    'Fault manager initialised',
    'OTA initialised',
    'System ready',
  ];
  static const stageIds = [
    'outputs_inactive',
    'lighting_initialised',
    'vehicle_initialised',
    'tilt_probe_complete',
    'cabin_initialised',
    'oil_sampler_initialised',
    'security_initialised',
    'ble_initialised',
    'wifi_initialised',
    'faults_initialised',
    'ota_initialised',
    'system_ready',
  ];
  static const reasons = [
    'Waiting for first sample',
    'ADS1115 did not acknowledge (0x48)',
    'ADC config read failed',
    'ADC configuration mismatch',
    'ADC conversion timed out',
    'ADC conversion read failed',
    'Sender voltage out of range',
    'Valid',
    'Reading stale',
    'Sampling paused for timed output / OTA',
  ];
  static const resetReasons = [
    'Unknown',
    'Power on',
    'External reset',
    'Software reset',
    'Panic',
    'Interrupt watchdog',
    'Task watchdog',
    'Other watchdog',
    'Deep sleep',
    'Brownout',
    'SDIO',
  ];
  static const _fields = <String>{
    'v',
    'firmware',
    'uptimeMs',
    'resetReason',
    'bootMask',
    'freeHeap',
    'securityReady',
    'bleConnected',
    'wifiClients',
    'tiltDetected',
    'tiltFresh',
    'pitch',
    'roll',
    'adsResponded',
    'oilReason',
    'oilValid',
    'oilRaw',
    'oilA2Voltage',
    'oilRawAgeMs',
    'lastOilPsi',
    'lastOilAgeMs',
  };
  static DiagnosticSnapshot? parse(Object? data) {
    if (data is String) {
      try {
        data = jsonDecode(data);
      } catch (_) {
        return null;
      }
    }
    if (data is! Map ||
        data['v'] != 1 ||
        data['uptimeMs'] is! int ||
        (data['uptimeMs'] as int) < 0 ||
        data['bootMask'] is! int)
      return null;
    final values = <String, dynamic>{};
    for (final key in _fields) {
      final value = data[key];
      if (value == null ||
          value is bool ||
          value is num && value.isFinite ||
          key == 'firmware' &&
              value is String &&
              RegExp(r'^[0-9A-Za-z.\-]{1,32}$').hasMatch(value)) {
        values[key] = value;
      }
    }
    final rows = <Map<String, dynamic>>[];
    final boot = data['boot'];
    if (boot is List) {
      for (final row in boot.take(stages.length)) {
        if (row is Map && stageIds.contains(row['stage']) && row['ms'] is int)
          rows.add({'stage': row['stage'], 'ms': row['ms']});
      }
    }
    values['boot'] = rows;
    return DiagnosticSnapshot._(values);
  }

  String get oilReason {
    final code = values['oilReason'];
    return code is int && code >= 0 && code < reasons.length
        ? reasons[code]
        : 'Not reported';
  }

  String get resetReason {
    final code = values['resetReason'];
    return code is int && code >= 0 && code < resetReasons.length
        ? resetReasons[code]
        : 'Not reported';
  }

  int get bootMask => values['bootMask'] as int;
  int get uptimeMs => (values['uptimeMs'] as num).toInt();
  String get safeReport => const JsonEncoder.withIndent('  ').convert(values);
  bool bootReached(int stage) => (bootMask & (1 << stage)) != 0;
  int? bootMs(int stage) {
    for (final row in values['boot'] as List) {
      if (row['stage'] == stageIds[stage]) return row['ms'] as int;
    }
    return null;
  }
}
