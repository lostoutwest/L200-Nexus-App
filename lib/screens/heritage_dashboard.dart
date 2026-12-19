import 'dart:async';
import 'package:flutter/material.dart';
import '../models/heritage_layout.dart';
import '../services/location_service.dart';
import '../services/vehicle_service.dart';
import '../theme/app_theme.dart';
import '../widgets/analog_gauge.dart';
import '../widgets/heritage_gauge.dart';

class HeritageDashboard extends StatefulWidget {
  const HeritageDashboard({
    required this.service,
    required this.location,
    required this.onControls,
    this.autoStart = true,
    super.key,
  });

  final VehicleService service;
  final LocationService location;
  final VoidCallback onControls;
  final bool autoStart;

  @override
  State<HeritageDashboard> createState() => _HeritageDashboardState();
}

class _HeritageDashboardState extends State<HeritageDashboard> {
  final _preferences = HeritagePreferences();
  Timer? _clock;
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.service.addListener(_update);
    widget.location.addListener(_update);
    if (widget.autoStart) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) => _update());
    }
  }

  Future<void> _load() async {
    try {
      await _preferences.load();
    } catch (_) {
      if (mounted) {
        _message('Saved dashboard could not be loaded. Using defaults.');
      }
    }
    if (mounted) setState(() => _loaded = true);
  }

  void _update() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clock?.cancel();
    widget.service.removeListener(_update);
    widget.location.removeListener(_update);
    super.dispose();
  }

  bool get _telemetryFresh {
    final received = widget.service.vehicleState.receivedAt;
    if (!widget.service.isConnected || received == null) return false;
    final age = DateTime.now().difference(received);
    return !age.isNegative && age < const Duration(seconds: 5);
  }

  double? get _speed {
    final position = widget.location.lastPosition;
    if (position == null || widget.location.error != null) return null;
    final age = DateTime.now().difference(position.timestamp);
    if (age.isNegative ||
        age > const Duration(seconds: 5) ||
        !position.speed.isFinite ||
        position.speed < 0 ||
        !position.accuracy.isFinite ||
        position.accuracy < 0 ||
        position.accuracy > 20 ||
        !position.speedAccuracy.isFinite ||
        position.speedAccuracy < 0 ||
        position.speedAccuracy > 1 ||
        position.isMocked) {
      return null;
    }
    return position.speed * 3.6;
  }

  bool get _stationary {
    final speed = _speed;
    return speed != null &&
        speed < 1 &&
        _telemetryFresh &&
        !widget.service.vehicleState.ignition &&
        !widget.service.vehicleState.engineRunning &&
        widget.service.enginePhase == EnginePhase.off;
  }

  double? _reading(GaugeKind kind) {
    if (kind == GaugeKind.speed) return _speed;
    if (!_telemetryFresh) return null;
    final vehicle = widget.service.vehicleState;
    return switch (kind) {
      GaugeKind.coolant =>
        vehicle.waterTemperatureValid ? vehicle.waterTemperature : null,
      GaugeKind.intake =>
        vehicle.temperatureValid ? vehicle.temperatureCelsius : null,
      GaugeKind.coolantReference =>
        vehicle.coolantReferenceValid ? vehicle.coolantReference : null,
      GaugeKind.cabin =>
        vehicle.cabinTemperatureValid ? vehicle.cabinTemperature : null,
      GaugeKind.oil => vehicle.oilPressureValid ? vehicle.oilPressure : null,
      GaugeKind.volts =>
        vehicle.batteryVoltageValid ? vehicle.batteryVoltage : null,
      GaugeKind.afr => vehicle.afrValid ? vehicle.afrRatio : null,
      _ => null,
    };
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _preferences.save();
    } catch (_) {
      if (mounted) {
        _message('Dashboard storage failed. Changes apply for this session.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _configure(int index) async {
    if (!_loaded || _saving) return;
    if (!_stationary) {
      _message(
        'Park, switch ignition off and obtain a fresh GPS fix to edit gauges.',
      );
      return;
    }
    final layout = _preferences.layout;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vehicle parked?'),
        content: const Text(
          'Confirm the vehicle is safely parked with the parking brake applied.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('PARKED'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    if (!_stationary) {
      _message('Stationary evidence expired. Gauge editing is locked.');
      return;
    }
    final selected = await showModalBottomSheet<GaugeKind>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF071021),
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .85,
          child: ListView(
            children: [
              const ListTile(title: Text('ASSIGN INSTRUMENT')),
              for (final kind in GaugeKind.values)
                ListTile(
                  title: Text(kind.label),
                  subtitle: Text(
                    _reading(kind) == null
                        ? 'Source currently unavailable'
                        : kind.unit,
                  ),
                  trailing: _preferences.assignments[layout]![index] == kind
                      ? const Icon(Icons.check, color: heritageIce)
                      : null,
                  onTap: () => Navigator.pop(context, kind),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (!_stationary) {
      _message('Vehicle state changed. Gauge assignment was not saved.');
      return;
    }
    setState(() => _preferences.assignments[layout]![index] = selected);
    await _save();
  }

  Widget _gauge(int index) {
    final kind = _preferences.assignments[_preferences.layout]![index];
    final key = ValueKey('heritage-slot-${_preferences.layout.name}-$index');
    if (_preferences.layout.isClassic) {
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onLongPress: () => _configure(index),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: _classicGauge(kind),
        ),
      );
    }
    return HeritageGauge(
      key: key,
      kind: kind,
      value: _reading(kind),
      provisional:
          kind == GaugeKind.coolant &&
          !widget.service.vehicleState.waterTemperatureCalibrated,
      onLongPress: () => _configure(index),
    );
  }

  Widget _classicGauge(GaugeKind kind, {bool showReadout = true}) {
    final reading = _reading(kind);
    final provisional =
        kind == GaugeKind.coolant &&
        !widget.service.vehicleState.waterTemperatureCalibrated;
    return Center(
      child: AnalogGauge(
        title: '${kind.label}${provisional ? '*' : ''}',
        value: reading ?? kind.minimum,
        available: reading != null && reading.isFinite,
        showUnavailableNeedle: false,
        showReadout: showReadout,
        scaleLabelSize: showReadout ? 8 : 27,
        minimum: kind.minimum,
        maximum: kind.maximum,
        unit: ' ${kind.unit}',
        majorDivisions: kind.divisions,
        decimalPlaces: kind == GaugeKind.volts || kind == GaugeKind.afr ? 1 : 0,
      ),
    );
  }

  Widget _classicCenter() => Stack(
    fit: StackFit.expand,
    children: [
      LayoutBuilder(
        builder: (context, constraints) {
          final diameter = (constraints.maxHeight + 34).clamp(
            0.0,
            constraints.maxWidth,
          );
          return OverflowBox(
            alignment: Alignment.bottomCenter,
            minWidth: diameter,
            maxWidth: diameter,
            minHeight: diameter,
            maxHeight: diameter,
            child: _classicGauge(GaugeKind.rpm, showReadout: false),
          );
        },
      ),
      Align(
        alignment: const Alignment(0, -.43),
        child: Image.asset(
          'assets/Logos/Mitsubishi logo.png',
          width: 44,
          height: 37,
          cacheWidth: 176,
          fit: BoxFit.contain,
          color: AppColors.gold,
          colorBlendMode: BlendMode.srcIn,
          semanticLabel: 'Mitsubishi',
        ),
      ),
      Center(
        child: FractionallySizedBox(
          heightFactor: .35,
          widthFactor: .46,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _classicWarning(Icons.error_outline, 'Brake'),
                _classicWarning(Icons.highlight_outlined, 'High beam'),
                _classicWarning(Icons.battery_std_outlined, 'Charge'),
                _classicWarning(Icons.opacity_outlined, 'Oil'),
              ],
            ),
          ),
        ),
      ),
      const Align(
        alignment: Alignment(0, .32),
        child: Text(
          'RPM ×1000',
          style: TextStyle(color: AppColors.gold, fontSize: 9),
        ),
      ),
      Align(
        alignment: const Alignment(0, .72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                text: _speed?.toStringAsFixed(0) ?? '--',
                children: const [
                  TextSpan(text: ' km/h', style: TextStyle(fontSize: 12)),
                ],
              ),
              style: const TextStyle(
                color: AppColors.paleGold,
                fontSize: 42,
                fontWeight: FontWeight.w700,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const Text(
              'ODO  -- km',
              style: TextStyle(color: AppColors.gold, fontSize: 9),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _classicWarning(
    IconData icon,
    String label, {
    bool inHeader = false,
  }) => Tooltip(
    message: '$label signal unavailable',
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: inHeader ? 14 : 4),
      child: Icon(
        icon,
        size: inHeader ? 24 : 32.3,
        color: inHeader ? AppColors.gold : AppColors.deepGold,
      ),
    ),
  );

  Widget _layoutA() => Row(
    children: [
      Expanded(
        flex: 3,
        child: Column(
          children: [
            for (var index = 0; index < 2; index++)
              Expanded(child: _gauge(index)),
          ],
        ),
      ),
      Expanded(
        flex: 5,
        child: _preferences.layout.isClassic
            ? _classicCenter()
            : HeritageGauge(
                kind: GaugeKind.rpm,
                value: _reading(GaugeKind.rpm),
                footer: Column(
                  children: [
                    Text(
                      _speed?.toStringAsFixed(0) ?? '--',
                      style: const TextStyle(
                        fontFamily: 'Michroma',
                        color: heritageIce,
                        fontSize: 40,
                        fontWeight: FontWeight.w400,
                        fontFeatures: [FontFeature.tabularFigures()],
                        shadows: [Shadow(color: heritageBlue, blurRadius: 12)],
                      ),
                    ),
                    const Text(
                      'km/h',
                      style: TextStyle(
                        fontFamily: 'Michroma',
                        color: heritageIce,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'ODO  -- km',
                      style: TextStyle(
                        fontFamily: 'Michroma',
                        color: heritageIce,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
      ),
      Expanded(
        flex: 3,
        child: Column(
          children: [
            for (var index = 3; index < 5; index++)
              Expanded(child: _gauge(index)),
          ],
        ),
      ),
    ],
  );

  Widget _layoutB() => Column(
    children: [
      for (var row = 0; row < 2; row++)
        Expanded(
          child: Row(
            children: [
              for (var column = 0; column < 4; column++)
                Expanded(child: _gauge(row * 4 + column)),
            ],
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: _preferences.layout.isClassic
          ? AppColors.blackShimmer
          : const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF101827), Colors.black, Color(0xFF050B18)],
            ),
    ),
    child: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < constraints.maxHeight) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.screen_rotation,
                    color: heritageIce,
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Rotate to landscape for the driving dashboard',
                    style: TextStyle(
                      fontFamily: 'Michroma',
                      color: heritageIce,
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onControls,
                    child: const Text('VEHICLE CONTROLS'),
                  ),
                ],
              ),
            );
          }
          final layoutSelector = DropdownButton<HeritageLayout>(
            value: _preferences.layout,
            dropdownColor: _preferences.layout.isClassic
                ? AppColors.charcoal
                : const Color(0xFF071021),
            underline: const SizedBox.shrink(),
            style: TextStyle(
              color: _preferences.layout.isClassic
                  ? AppColors.paleGold
                  : heritageIce,
              fontFamily: 'Michroma',
              fontSize: 8,
            ),
            items: [
              for (final layout in HeritageLayout.values)
                DropdownMenuItem(value: layout, child: Text(layout.label)),
            ],
            onChanged: !_loaded || _saving
                ? null
                : (layout) async {
                    if (layout == null) return;
                    setState(() => _preferences.layout = layout);
                    await _save();
                  },
          );
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Column(
              children: [
                SizedBox(
                  height: _preferences.layout == HeritageLayout.classicA
                      ? 40
                      : 44,
                  child: Row(
                    children: [
                      _HeritageBadge(
                        tint: _preferences.layout.isClassic
                            ? AppColors.gold
                            : _preferences.layout == HeritageLayout.a
                            ? heritageIce
                            : const Color(0xFF91ADFF),
                      ),
                      const SizedBox(width: 10),
                      if (_preferences.layout == HeritageLayout.classicA)
                        const Spacer()
                      else if (_preferences.layout == HeritageLayout.classicB)
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _classicWarning(
                                  Icons.error_outline,
                                  'Brake',
                                  inHeader: true,
                                ),
                                _classicWarning(
                                  Icons.highlight_outlined,
                                  'High beam',
                                  inHeader: true,
                                ),
                                _classicWarning(
                                  Icons.battery_std_outlined,
                                  'Charge',
                                  inHeader: true,
                                ),
                                _classicWarning(
                                  Icons.opacity_outlined,
                                  'Oil',
                                  inHeader: true,
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        const Expanded(
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'BRAKE --   BEAM --   CHG --   OIL --',
                                style: TextStyle(
                                  fontFamily: 'Michroma',
                                  color: Colors.blueGrey,
                                  fontSize: 8,
                                ),
                              ),
                            ),
                          ),
                        ),
                      layoutSelector,
                      IconButton(
                        tooltip: 'Vehicle controls',
                        onPressed: widget.onControls,
                        icon: const Icon(Icons.tune, color: heritageIce),
                      ),
                      SizedBox(
                        width: 116,
                        child: Row(
                          children: [
                            Icon(
                              widget.service.isConnected
                                  ? Icons.sensors
                                  : Icons.sensors_off,
                              size: 17,
                              color: widget.service.isConnected
                                  ? Colors.greenAccent
                                  : Colors.blueGrey,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                _telemetryFresh
                                    ? widget.service.connectionLabel
                                    : 'NO FRESH DATA',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Michroma',
                                  color: _telemetryFresh
                                      ? Colors.greenAccent
                                      : Colors.blueGrey,
                                  fontSize: 9,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _preferences.layout.hasCenterTach
                      ? _layoutA()
                      : _layoutB(),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

class _HeritageBadge extends StatelessWidget {
  const _HeritageBadge({required this.tint});

  final Color tint;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/Logos/2000 sport.png',
    width: 224,
    height: 32,
    alignment: Alignment.centerLeft,
    fit: BoxFit.contain,
    cacheWidth: 768,
    color: tint,
    colorBlendMode: BlendMode.srcIn,
    semanticLabel: '2000 Sport',
  );
}
