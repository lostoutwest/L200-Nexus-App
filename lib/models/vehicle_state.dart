class VehicleState {
  const VehicleState({
    required this.locked,
    required this.batteryVoltage,
    required this.temperatureCelsius,
    required this.waterTemperature,
    required this.engineRunning,
    required this.ignition,
    required this.headlightsOn,
    required this.signalRssi,
    required this.tiltPitch,
    required this.tiltRoll,
    required this.tiltValid,
    required this.tiltStatus,
    required this.tiltCalibrationStatus,
    required this.cabinTemperature,
    this.cabinTemperatureValid = false,
    required this.oilPressure,
    required this.oilPressureValid,
    required this.afrRatio,
    required this.afrValid,
    required this.diagnostics,
    this.waterTemperatureValid = false,
    this.temperatureValid = false,
    this.waterTemperatureCalibrated = false,
    this.coolantReference = 0,
    this.coolantReferenceValid = false,
    this.batteryVoltageValid = false,
    this.engineRunningValid = false,
    this.remoteStartEnabled = false,
    this.alarmAvailable = false,
    this.alarmArmed = false,
    this.alarmActive = false,
    this.hornAvailable = false,
    this.receivedAt,
  });

  const VehicleState.preview()
    : alarmAvailable = false,
      alarmArmed = false,
      alarmActive = false,
      hornAvailable = false,
      locked = true,
      batteryVoltage = 12.6,
      temperatureCelsius = 0,
      waterTemperature = 0,
      engineRunning = false,
      engineRunningValid = false,
      remoteStartEnabled = false,
      ignition = false,
      headlightsOn = false,
      signalRssi = 0,
      tiltPitch = 0,
      tiltRoll = 0,
      tiltValid = false,
      tiltStatus = 'unavailable',
      tiltCalibrationStatus = 'not_attempted',
      cabinTemperature = 0,
      cabinTemperatureValid = false,
      oilPressure = 0,
      oilPressureValid = false,
      afrRatio = 0,
      afrValid = false,
      diagnostics = const <String, dynamic>{},
      waterTemperatureValid = false,
      temperatureValid = false,
      waterTemperatureCalibrated = false,
      coolantReference = 0,
      coolantReferenceValid = false,
      batteryVoltageValid = false,
      receivedAt = null;

  final DateTime? receivedAt;

  final bool alarmAvailable;
  final bool alarmArmed;
  final bool alarmActive;
  final bool hornAvailable;
  final bool locked;
  final double batteryVoltage;
  final double temperatureCelsius;
  final double waterTemperature;
  final bool engineRunning;
  final bool engineRunningValid;
  final bool remoteStartEnabled;
  final bool ignition;
  final bool headlightsOn;
  final int signalRssi;
  final double tiltPitch;
  final double tiltRoll;
  final bool tiltValid;
  final String tiltStatus;
  final String tiltCalibrationStatus;
  final double cabinTemperature;
  final bool cabinTemperatureValid;
  final double oilPressure;
  final bool oilPressureValid;
  final double afrRatio;
  final bool afrValid;
  final Map<String, dynamic> diagnostics;
  final bool waterTemperatureValid;
  final bool temperatureValid;
  final bool waterTemperatureCalibrated;
  final double coolantReference;
  final bool coolantReferenceValid;
  final bool batteryVoltageValid;

  bool get ignitionOn => ignition;

  factory VehicleState.fromJson(
    Map<String, dynamic> json, {
    VehicleState fallback = const VehicleState.preview(),
  }) {
    final batteryValue = _number(json['battery']) ?? _number(json['voltage']);
    final battery = batteryValue ?? fallback.batteryVoltage;
    final waterTemperature =
        _number(json['coolant']) ??
        _number(json['water_temp']) ??
        _number(json['water_temperature']);
    final intakeTemperature =
        _number(json['coolant']) ??
        _number(json['temp']) ??
        _number(json['engine_temp']) ??
        _number(json['engine_temperature']) ??
        _number(json['water_temperature']);
    final waterPressure = _number(json['oilPressure']);
    final coolantReference = _number(json['coolantReference']);
    final diagnostics = json['diagnostics'] is Map<String, dynamic>
        ? json['diagnostics'] as Map<String, dynamic>
        : fallback.diagnostics;
    return VehicleState(
      receivedAt: DateTime.now(),
      locked: json['locked'] as bool? ?? fallback.locked,
      batteryVoltage: battery,
      batteryVoltageValid: json['battery_valid'] == false
          ? false
          : json.containsKey('batteryValid')
          ? json['batteryValid'] as bool? ?? false
          : batteryValue != null || fallback.batteryVoltageValid,
      waterTemperature: waterTemperature ?? fallback.waterTemperature,
      temperatureCelsius: intakeTemperature ?? fallback.temperatureCelsius,
      engineRunning: json['engine'] as bool? ?? fallback.engineRunning,
      engineRunningValid: json['engine_valid'] as bool? ?? false,
      remoteStartEnabled: json['remote_start_enabled'] as bool? ?? false,
      ignition: json['ignition'] as bool? ?? fallback.ignition,
      headlightsOn: json['headlights'] as bool? ?? fallback.headlightsOn,
      alarmAvailable: json['alarm_available'] == true,
      alarmArmed: json['alarm_armed'] == true,
      alarmActive: json['alarm_active'] == true,
      hornAvailable: json['horn_available'] == true,
      signalRssi: json['signal'] as int? ?? fallback.signalRssi,
      tiltPitch:
          (json['tiltPitch'] as num? ?? json['pitch'] as num?)?.toDouble() ??
          fallback.tiltPitch,
      tiltRoll:
          (json['tiltRoll'] as num? ?? json['roll'] as num?)?.toDouble() ??
          fallback.tiltRoll,
      tiltValid:
          json['tiltValid'] as bool? ??
          json['mma8452qAvailable'] as bool? ??
          fallback.tiltValid,
      tiltStatus:
          (json['tiltStatus'] as String?) ??
          ((json['tiltDetected'] as bool? ?? false)
              ? 'warning'
              : (json['mma8452qAvailable'] as bool? ?? false)
              ? 'safe'
              : 'unavailable'),
      tiltCalibrationStatus:
          json['tiltCalibrationStatus'] as String? ??
          fallback.tiltCalibrationStatus,
      cabinTemperature: json.containsKey('cabinTemperature')
          ? (_number(json['cabinTemperature']) ?? 0)
          : fallback.cabinTemperature,
      cabinTemperatureValid: json.containsKey('cabinTemperatureValid')
          ? json['cabinTemperatureValid'] == true &&
              (_number(json['cabinTemperature'])?.isFinite ?? false)
          : json.containsKey('cabinTemperature')
          ? (_number(json['cabinTemperature'])?.isFinite ?? false)
          : fallback.cabinTemperatureValid,
      oilPressure: waterPressure ?? fallback.oilPressure,
      oilPressureValid:
          json['oilPressureValid'] as bool? ??
          diagnostics['oilPressureValid'] as bool? ??
          fallback.oilPressureValid,
      afrRatio:
          (json['afr'] as num?)?.toDouble() ??
          (json['afrRatio'] as num?)?.toDouble() ??
          (json['airFuelRatio'] as num?)?.toDouble() ??
          fallback.afrRatio,
      afrValid:
          json['afrValid'] as bool? ??
          diagnostics['afrValid'] as bool? ??
          fallback.afrValid,
      diagnostics: diagnostics,
      waterTemperatureValid: json['coolant_valid'] == false
          ? false
          : json.containsKey('waterPumpValid')
          ? json['waterPumpValid'] as bool? ?? false
          : waterTemperature != null || fallback.waterTemperatureValid,
      temperatureValid: json['coolant_valid'] == false
          ? false
          : json.containsKey('intakeValid')
          ? json['intakeValid'] as bool? ?? false
          : intakeTemperature != null || fallback.temperatureValid,
      waterTemperatureCalibrated:
          json['waterPumpCalibrated'] as bool? ??
          fallback.waterTemperatureCalibrated,
      coolantReference: coolantReference ?? fallback.coolantReference,
      coolantReferenceValid: json.containsKey('coolantReferenceValid')
          ? json['coolantReferenceValid'] as bool? ?? false
          : coolantReference != null || fallback.coolantReferenceValid,
    );
  }

  Map<String, dynamic> toJson() => {
    'locked': locked,
    'battery': batteryVoltage,
    'batteryValid': batteryVoltageValid,
    'temp': temperatureCelsius,
    'water_temp': waterTemperature,
    'waterPumpValid': waterTemperatureValid,
    'waterPumpCalibrated': waterTemperatureCalibrated,
    'intakeValid': temperatureValid,
    'coolantReference': coolantReference,
    'coolantReferenceValid': coolantReferenceValid,
    'engine': engineRunning,
    'engine_valid': engineRunningValid,
    'remote_start_enabled': remoteStartEnabled,
    'ignition': ignition,
    'headlights': headlightsOn,
    'horn_available': hornAvailable,
    'alarm_available': alarmAvailable,
    'alarm_armed': alarmArmed,
    'alarm_active': alarmActive,
    'signal': signalRssi,
    'tiltPitch': tiltPitch,
    'tiltRoll': tiltRoll,
    'tiltValid': tiltValid,
    'tiltStatus': tiltStatus,
    'tiltCalibrationStatus': tiltCalibrationStatus,
    'cabinTemperature': cabinTemperatureValid ? cabinTemperature : null,
    'cabinTemperatureValid': cabinTemperatureValid,
    'oilPressure': oilPressure,
    'oilPressureValid': oilPressureValid,
    'afr': afrRatio,
    'afrValid': afrValid,
    'diagnostics': diagnostics,
  };

  VehicleState copyWith({
    DateTime? receivedAt,
    bool? locked,
    double? batteryVoltage,
    double? temperatureCelsius,
    double? waterTemperature,
    bool? engineRunning,
    bool? engineRunningValid,
    bool? remoteStartEnabled,
    bool? ignition,
    bool? headlightsOn,
    int? signalRssi,
    double? tiltPitch,
    double? tiltRoll,
    bool? tiltValid,
    String? tiltStatus,
    String? tiltCalibrationStatus,
    double? cabinTemperature,
    bool? cabinTemperatureValid,
    double? oilPressure,
    bool? oilPressureValid,
    double? afrRatio,
    bool? afrValid,
    Map<String, dynamic>? diagnostics,
    bool? waterTemperatureValid,
    bool? temperatureValid,
    bool? waterTemperatureCalibrated,
    double? coolantReference,
    bool? coolantReferenceValid,
    bool? batteryVoltageValid,
  }) {
    return VehicleState(
      receivedAt: receivedAt ?? this.receivedAt,
      locked: locked ?? this.locked,
      batteryVoltage: batteryVoltage ?? this.batteryVoltage,
      batteryVoltageValid: batteryVoltageValid ?? this.batteryVoltageValid,
      temperatureCelsius: temperatureCelsius ?? this.temperatureCelsius,
      waterTemperature: waterTemperature ?? this.waterTemperature,
      engineRunning: engineRunning ?? this.engineRunning,
      engineRunningValid: engineRunningValid ?? this.engineRunningValid,
      remoteStartEnabled: remoteStartEnabled ?? this.remoteStartEnabled,
      ignition: ignition ?? this.ignition,
      headlightsOn: headlightsOn ?? this.headlightsOn,
      alarmAvailable: alarmAvailable,
      alarmArmed: alarmArmed,
      alarmActive: alarmActive,
      hornAvailable: hornAvailable,
      signalRssi: signalRssi ?? this.signalRssi,
      tiltPitch: tiltPitch ?? this.tiltPitch,
      tiltRoll: tiltRoll ?? this.tiltRoll,
      tiltValid: tiltValid ?? this.tiltValid,
      tiltStatus: tiltStatus ?? this.tiltStatus,
      tiltCalibrationStatus:
          tiltCalibrationStatus ?? this.tiltCalibrationStatus,
      cabinTemperature: cabinTemperature ?? this.cabinTemperature,
      cabinTemperatureValid: cabinTemperatureValid ?? this.cabinTemperatureValid,
      oilPressure: oilPressure ?? this.oilPressure,
      oilPressureValid: oilPressureValid ?? this.oilPressureValid,
      afrRatio: afrRatio ?? this.afrRatio,
      afrValid: afrValid ?? this.afrValid,
      diagnostics: diagnostics ?? this.diagnostics,
      waterTemperatureValid:
          waterTemperatureValid ?? this.waterTemperatureValid,
      temperatureValid: temperatureValid ?? this.temperatureValid,
      waterTemperatureCalibrated:
          waterTemperatureCalibrated ?? this.waterTemperatureCalibrated,
      coolantReference: coolantReference ?? this.coolantReference,
      coolantReferenceValid:
          coolantReferenceValid ?? this.coolantReferenceValid,
    );
  }
}

double? _number(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
