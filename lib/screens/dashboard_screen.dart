import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/vehicle_quick_controls.dart';

import '../models/vehicle_state.dart';
import '../services/vehicle_service.dart';
import '../services/service_provider.dart';
import '../services/location_service.dart';
import '../protocol/l200_protocol.dart';
import '../theme/app_theme.dart';
import '../widgets/analog_gauge.dart';
import '../widgets/dash_switch_button.dart';
import '../widgets/connection_sheet.dart';
import 'heritage_dashboard.dart';
import 'firmware_update_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({this.service, this.autoStart = true, super.key});

  final VehicleService? service;
  final bool autoStart;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  static const _widgetChannel = MethodChannel('com.l200.sport/widgets');
  bool _quickControlsOpen = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _takeWidgetAction();
  }

  Future<void> _takeWidgetAction() async {
    if (_quickControlsOpen) return;
    try {
      final action = await _widgetChannel.invokeMethod<String>('takeAction');
      if (!mounted || action == null) return;
      _quickControlsOpen = true;
      await showVehicleQuickControls(context, _service, action: action);
      _quickControlsOpen = false;
    } on MissingPluginException {
      // Home-screen widgets are Android-only.
    } on PlatformException {
      // A failed handoff never sends a command.
    }
  }

  late final VehicleService _service;
  late final bool _ownsService;
  final LocationService _locationService = LocationService();
  AnimationController? _crankAnimation;
  String _rgbEffect = 'solid';
  double _rgbBrightness = 40;
  double _rgbSpeed = 5;
  bool _showHeritage = true;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? VehicleServiceProvider();
    if (widget.autoStart) _service.initialize();
    _service.addListener(_onServiceUpdate);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeWidgetAction());
    _locationService.addListener(_onLocationChanged);
    if (widget.autoStart) _locationService.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _service.removeListener(_onServiceUpdate);
    if (_ownsService) _service.dispose();
    _locationService.removeListener(_onLocationChanged);
    _locationService.dispose();
    _crankAnimation?.dispose();
    super.dispose();
  }

  void _onServiceUpdate() {
    if (!mounted) return;
    setState(() {
      _handleEnginePhase();
    });
  }

  void _handleEnginePhase() {
    if (_service.enginePhase == EnginePhase.cranking) {
      _crankAnimation ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 400),
      );
      if (!_crankAnimation!.isAnimating) {
        _crankAnimation!.repeat(reverse: true);
      }
    } else {
      _crankAnimation?.stop();
      _crankAnimation?.reset();
    }
  }

  void _onLocationChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _sendRgbCommand(String command) async {
    if (!_service.isConnected) return;
    try {
      await _service.rgbCommand(command);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('RGB command failed: $error')));
    }
  }

  void _setRgbColor(int red, int green, int blue) {
    setState(() => _rgbEffect = 'solid');
    _sendRgbCommand(L200Protocol.rgbColor(red, green, blue));
  }

  void _setRgbEffect(String effect) {
    setState(() => _rgbEffect = effect);
    _sendRgbCommand(L200Protocol.rgbEffect(effect));
  }

  @override
  Widget build(BuildContext context) {
    if (_showHeritage &&
        MediaQuery.orientationOf(context) == Orientation.landscape) {
      return Scaffold(
        body: HeritageDashboard(
          service: _service,
          location: _locationService,
          autoStart: widget.autoStart,
          onControls: () => setState(() => _showHeritage = false),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: 'Firmware update',
            icon: const Icon(Icons.system_update),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const FirmwareUpdateScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Horn, alarm and quick controls',
            icon: const Icon(Icons.campaign),
            onPressed: () => showVehicleQuickControls(context, _service),
          ),
          IconButton(
            tooltip: 'Heritage driving dashboard',
            icon: const Icon(Icons.speed),
            onPressed: () {
              if (MediaQuery.orientationOf(context) == Orientation.landscape) {
                setState(() => _showHeritage = true);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Rotate to landscape for the Heritage dashboard.',
                    ),
                  ),
                );
                setState(() => _showHeritage = true);
              }
            },
          ),
        ],
        toolbarHeight: 92,
        automaticallyImplyLeading: false,
        flexibleSpace: const SafeArea(
          bottom: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: _HeaderStripe(),
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF17150F), AppColors.black, Color(0xFF100D07)],
            stops: [0, 0.42, 1],
          ),
        ),
        child: AnimatedBuilder(
          animation: _service,
          builder: (context, _) {
            final vehicle = _service.vehicleState;
            final controlsEnabled = _service.isConnected;
            final phase = _service.enginePhase;

            return SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  _vehicleImage(),
                  const SizedBox(height: 16),
                  _gaugesCard(vehicle),
                  const SizedBox(height: 12),
                  _tiltCard(vehicle, controlsEnabled),
                  const SizedBox(height: 12),
                  _rgbCard(vehicle, controlsEnabled),
                  const SizedBox(height: 12),
                  _controlButtons(vehicle, controlsEnabled, phase),
                  const SizedBox(height: 12),
                  _engineControl(controlsEnabled, phase),
                  const SizedBox(height: 12),
                  _LocationCard(locationService: _locationService),
                  const SizedBox(height: 22),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _vehicleImage() {
    final provider = _service is VehicleServiceProvider ? _service : null;
    final bleConnected = provider?.bleService?.isConnected ?? false;
    final wifiConnected = provider?.wifiService?.isConnected ?? false;

    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        gradient: AppColors.metallicGold,
        borderRadius: BorderRadius.circular(21),
        boxShadow: [
          BoxShadow(
            color: AppColors.gold.withValues(alpha: 0.16),
            blurRadius: 18,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Image.asset(
              'assets/images/l200.png',
              width: double.infinity,
              height: 220,
              fit: BoxFit.cover,
              alignment: const Alignment(0, 0.42),
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: GestureDetector(
                onTap: () {
                  if (provider is VehicleServiceProvider) {
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => ConnectionSheet(provider: provider),
                    );
                  }
                },
                child: _ConnectionStatus(
                  bleConnected: bleConnected,
                  wifiConnected: wifiConnected,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gaugesCard(VehicleState vehicle) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
      decoration: BoxDecoration(
        gradient: AppColors.blackShimmer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: AnalogGauge(
                  title: vehicle.waterTemperatureCalibrated
                      ? 'Coolant B'
                      : 'Coolant B*',
                  value: vehicle.waterTemperature,
                  minimum: 40,
                  maximum: 120,
                  unit: '°C',
                  majorDivisions: 4,
                  warningFrom: 100,
                  available: vehicle.waterTemperatureValid,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnalogGauge(
                  title: 'Coolant A',
                  value: vehicle.temperatureCelsius,
                  minimum: 40,
                  maximum: 120,
                  unit: '°C',
                  majorDivisions: 4,
                  warningFrom: 100,
                  available: vehicle.temperatureValid,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AnalogGauge(
                  title: 'Voltage',
                  value: vehicle.batteryVoltage,
                  minimum: 8,
                  maximum: 16,
                  unit: 'V',
                  majorDivisions: 4,
                  decimalPlaces: 1,
                  warningFrom: 15,
                  warningUntil: 10,
                  available: vehicle.batteryVoltageValid,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnalogGauge(
                  title: 'Signal',
                  value: vehicle.signalRssi.toDouble(),
                  minimum: -100,
                  maximum: 0,
                  unit: ' dBm',
                  majorDivisions: 5,
                  decimalPlaces: 0,
                  warningUntil: -80,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AnalogGauge(
                  title: 'Oil Pressure',
                  value: vehicle.oilPressure,
                  minimum: 0,
                  maximum: 150,
                  unit: ' PSI',
                  majorDivisions: 5,
                  decimalPlaces: 0,
                  warningFrom: 120,
                  available: vehicle.oilPressureValid,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AnalogGauge(
                  title: 'AFR',
                  value: vehicle.afrRatio,
                  minimum: 8,
                  maximum: 22,
                  unit: '',
                  majorDivisions: 7,
                  decimalPlaces: 1,
                  warningUntil: 10,
                  warningFrom: 16,
                  available: vehicle.afrValid,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AnalogGauge(
                  title: 'Coolant C',
                  value: vehicle.coolantReference,
                  minimum: -20,
                  maximum: 120,
                  unit: '°C',
                  majorDivisions: 7,
                  available: vehicle.coolantReferenceValid,
                ),
              ),
              const SizedBox(width: 8),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
          if (!vehicle.waterTemperatureCalibrated)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '* Water-pump sender curve is provisional',
                style: TextStyle(color: Color(0xFFD8CFB4), fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tiltCard(VehicleState vehicle, bool controlsEnabled) {
    final status = vehicle.tiltStatus.toLowerCase();
    final statusColor = switch (status) {
      'safe' => const Color(0xFF6FA35C),
      'warning' => Colors.amber,
      'danger' => Colors.redAccent,
      _ => const Color(0xFF9E967D),
    };
    final statusLabel = status == 'unavailable'
        ? 'SENSOR UNAVAILABLE'
        : status.toUpperCase();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.blackShimmer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: statusColor.withValues(alpha: 0.58)),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.screen_rotation_alt, size: 20, color: statusColor),
              const SizedBox(width: 8),
              const Text(
                'VEHICLE TILT',
                style: TextStyle(
                  color: AppColors.paleGold,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
              const Spacer(),
              Text(
                statusLabel,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _tiltValue('PITCH', vehicle.tiltPitch)),
              Transform.rotate(
                angle: vehicle.tiltRoll * 3.1415926535 / 180,
                child: Icon(Icons.directions_car, size: 46, color: statusColor),
              ),
              Expanded(child: _tiltValue('ROLL', vehicle.tiltRoll)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed:
                  controlsEnabled &&
                      vehicle.tiltValid &&
                      !vehicle.ignition &&
                      !vehicle.engineRunning
                  ? _calibrateTilt
                  : null,
              icon: const Icon(Icons.tune, size: 18),
              label: const Text('CALIBRATE LEVEL POSITION'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            !vehicle.tiltValid
                ? 'Tilt sensor unavailable. Check MMA8452Q power and SDA 6 / SCL 7.'
                : vehicle.ignition || vehicle.engineRunning
                ? 'Calibration is available only with ignition and engine off.'
                : 'Park level, keep still, then calibrate.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF9E967D), fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _rgbCard(VehicleState vehicle, bool controlsEnabled) {
    final idle = !vehicle.ignition && !vehicle.engineRunning;
    final enabled = controlsEnabled && idle;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.blackShimmer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'RGB LIGHTING',
            style: TextStyle(
              color: AppColors.paleGold,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            !controlsEnabled
                ? 'Connect to the controller to change lighting.'
                : idle
                ? 'Manual controls available while ignition and engine are off.'
                : 'Manual controls are disabled while the vehicle is active.',
            style: const TextStyle(color: Color(0xFF9E967D), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final color in const [
                (255, 0, 0),
                (0, 180, 40),
                (0, 80, 255),
                (255, 150, 0),
              ])
                OutlinedButton(
                  onPressed: enabled
                      ? () => _setRgbColor(color.$1, color.$2, color.$3)
                      : null,
                  child: Text(
                    color.$1 == 255 && color.$2 == 0
                        ? 'RED'
                        : color.$3 > 200
                        ? 'BLUE'
                        : color.$2 > 100
                        ? 'GREEN'
                        : 'AMBER',
                  ),
                ),
              OutlinedButton(
                onPressed: enabled
                    ? () {
                        setState(() => _rgbEffect = 'solid');
                        _sendRgbCommand(L200Protocol.rgbAuto);
                      }
                    : null,
                child: const Text('AUTO'),
              ),
              OutlinedButton(
                onPressed: enabled
                    ? () => _sendRgbCommand(L200Protocol.rgbOff)
                    : null,
                child: const Text('OFF'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          DropdownButton<String>(
            value: _rgbEffect,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: 'solid', child: Text('Solid')),
              DropdownMenuItem(value: 'breathe', child: Text('Breathe')),
              DropdownMenuItem(value: 'pulse', child: Text('Pulse')),
              DropdownMenuItem(value: 'chase', child: Text('Chase')),
            ],
            onChanged: enabled
                ? (value) => value == null ? null : _setRgbEffect(value)
                : null,
          ),
          const SizedBox(height: 4),
          Text(
            'BRIGHTNESS ${_rgbBrightness.round()}',
            style: const TextStyle(color: Color(0xFF9E967D), fontSize: 11),
          ),
          Slider(
            value: _rgbBrightness,
            min: 0,
            max: 80,
            divisions: 16,
            activeColor: AppColors.gold,
            onChanged: enabled
                ? (value) => setState(() => _rgbBrightness = value)
                : null,
            onChangeEnd: enabled
                ? (value) =>
                      _sendRgbCommand(L200Protocol.rgbBrightness(value.round()))
                : null,
          ),
          Text(
            'SPEED ${_rgbSpeed.round()}',
            style: const TextStyle(color: Color(0xFF9E967D), fontSize: 11),
          ),
          Slider(
            value: _rgbSpeed,
            min: 1,
            max: 10,
            divisions: 9,
            activeColor: AppColors.gold,
            onChanged: enabled
                ? (value) => setState(() => _rgbSpeed = value)
                : null,
            onChangeEnd: enabled
                ? (value) =>
                      _sendRgbCommand(L200Protocol.rgbSpeed(value.round()))
                : null,
          ),
        ],
      ),
    );
  }

  Widget _tiltValue(String label, double value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF9E967D),
            fontSize: 10,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${value >= 0 ? '+' : ''}${value.toStringAsFixed(1)}°',
          style: const TextStyle(
            color: Color(0xFFF2E9CD),
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Future<void> _calibrateTilt() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Calibrate tilt sensor?'),
        content: const Text(
          'Park the vehicle on level ground and keep it still. The current position will be saved as level.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('CALIBRATE'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _service.calibrateTilt();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tilt calibration failed: $error')),
      );
      return;
    }
    if (!mounted) return;
    final message = switch (_service.vehicleState.tiltCalibrationStatus) {
      'ok' => 'Tilt sensor calibrated and saved.',
      'sensor_unavailable' =>
        'Calibration failed: MMA8452Q was not detected on I2C.',
      'sampling_failed' => 'Calibration failed: too few sensor samples. Keep the vehicle still and retry.',
      'save_failed' => 'Calibration failed: could not save offsets.',
      _ => 'No calibration confirmation received. Check the sensor connection.',
    };
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _controlButtons(
    VehicleState vehicle,
    bool controlsEnabled,
    EnginePhase phase,
  ) {
    return Row(
      children: [
        Expanded(
          child: Center(
            child: DashSwitchButton(
              label: vehicle.locked ? 'UNLOCK' : 'LOCK',
              icon: vehicle.locked ? Icons.lock_open : Icons.lock,
              glowColor: vehicle.locked
                  ? const Color(0xFF51A35B)
                  : const Color(0xFFD7463F),
              onPressed: controlsEnabled
                  ? () {
                      if (vehicle.locked) {
                        _runCommand(_service.unlockDoors);
                      } else {
                        _runCommand(_service.lockDoors);
                      }
                    }
                  : null,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: DashSwitchButton(
              label: vehicle.headlightsOn ? 'LIGHTS OFF' : 'LIGHTS ON',
              icon: Icons.lightbulb_outline,
              glowColor: vehicle.headlightsOn ? const Color(0xFFFFD83D) : null,
              onPressed: controlsEnabled
                  ? () => _runCommand(
                      () => _service.headlights(!vehicle.headlightsOn),
                    )
                  : null,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: DashSwitchButton(
              label: vehicle.ignition ? 'IGNITION OFF' : 'IGNITION ON',
              icon: Icons.power_settings_new,
              glowColor: phase == EnginePhase.running
                  ? const Color(0xFF6FA35C)
                  : null,
              onPressed: controlsEnabled
                  ? () {
                      if (vehicle.ignition) {
                        _handleEngineAction(stop: true);
                      } else {
                        _runCommand(_service.ignitionOn);
                      }
                    }
                  : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _engineControl(bool controlsEnabled, EnginePhase phase) {
    final state = _service.vehicleState;
    controlsEnabled =
        controlsEnabled &&
        (phase == EnginePhase.running || state.remoteStartEnabled);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        gradient: controlsEnabled
            ? AppColors.metallicGold
            : AppColors.blackShimmer,
        borderRadius: BorderRadius.circular(21),
        border: controlsEnabled
            ? null
            : Border.all(color: AppColors.gold.withValues(alpha: 0.25)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: AppColors.black,
          child: InkWell(
            onTap: controlsEnabled ? _handleEngineAction : null,
            child: Container(
              height: 72,
              alignment: Alignment.center,
              child: phase == EnginePhase.cranking
                  ? AnimatedBuilder(
                      animation: _crankAnimation!,
                      builder: (context, _) {
                        final flash = _crankAnimation!.value;
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.local_fire_department,
                              color: Color.lerp(
                                Colors.orangeAccent,
                                Colors.yellowAccent,
                                flash,
                              )!,
                              size: 28,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'CRANKING',
                              style: TextStyle(
                                color: Color.lerp(
                                  Colors.orangeAccent,
                                  Colors.yellowAccent,
                                  flash,
                                ),
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                          ],
                        );
                      },
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          phase == EnginePhase.running
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                          color: phase == EnginePhase.running
                              ? Colors.redAccent
                              : const Color(0xFF6FA35C),
                          size: 28,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          phase == EnginePhase.running
                              ? 'STOP ENGINE'
                              : !state.engineRunningValid
                              ? 'ENGINE STATE UNKNOWN'
                              : !state.remoteStartEnabled
                              ? 'START DISABLED'
                              : 'START ENGINE',
                          style: TextStyle(
                            color: phase == EnginePhase.running
                                ? Colors.redAccent
                                : const Color(0xFF6FA35C),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _runCommand(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Command failed: $error')));
      }
    }
  }

  Future<void> _handleEngineAction({bool? stop}) async {
    final stopping = stop ?? _service.enginePhase == EnginePhase.running;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(stopping ? 'Stop engine?' : 'Start engine?'),
        content: Text(
          stopping
              ? 'This will switch off ignition. Confirm the truck is parked.'
              : 'Confirm the truck is parked, in neutral and clear of people. The controller must also pass its hardware interlocks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(stopping ? 'STOP' : 'START'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await _runCommand(stopping ? _service.stopEngine : _service.startEngine);
    }
  }
}

class _HeaderStripe extends StatelessWidget {
  const _HeaderStripe();

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: .72,
      child: Image.asset(
        'assets/Logos/2000 sport.png',
        key: const Key('header-stripe'),
        height: 36,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        cacheWidth: 768,
        color: AppColors.gold,
        colorBlendMode: BlendMode.srcIn,
        semanticLabel: '2000 Sport',
      ),
    ),
  );
}

class _ConnectionStatus extends StatelessWidget {
  const _ConnectionStatus({
    required this.bleConnected,
    required this.wifiConnected,
  });

  final bool bleConnected;
  final bool wifiConnected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.bluetooth,
            size: 20,
            color: bleConnected ? Colors.greenAccent : Colors.redAccent,
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.wifi,
            size: 20,
            color: wifiConnected ? Colors.greenAccent : Colors.redAccent,
          ),
        ],
      ),
    );
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.locationService});

  final LocationService locationService;

  @override
  Widget build(BuildContext context) {
    final pos = locationService.lastPosition;
    final error = locationService.error;

    return AnimatedBuilder(
      animation: locationService,
      builder: (context, _) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: AppColors.blackShimmer,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.gps_fixed, size: 18, color: AppColors.gold),
                  const SizedBox(width: 8),
                  const Text(
                    'GPS LOCATION',
                    style: TextStyle(
                      color: AppColors.paleGold,
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
                    ),
                  ),
                  const Spacer(),
                  if (pos != null)
                    Text(
                      '±${pos.accuracy.toStringAsFixed(0)}m',
                      style: const TextStyle(
                        color: Color(0xFF9E967D),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (error != null)
                Text(
                  error,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                )
              else if (pos == null)
                const Row(
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.gold,
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Acquiring GPS fix...',
                      style: TextStyle(color: Color(0xFF9E967D), fontSize: 13),
                    ),
                  ],
                )
              else ...[
                Row(
                  children: [
                    const Icon(
                      Icons.my_location,
                      size: 14,
                      color: Color(0xFF9E967D),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${pos.latitude.toStringAsFixed(6)}, ${pos.longitude.toStringAsFixed(6)}',
                      style: const TextStyle(
                        color: Color(0xFFF2E9CD),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.speed, size: 14, color: Color(0xFF9E967D)),
                    const SizedBox(width: 6),
                    Text(
                      '${(pos.speed * 3.6).toStringAsFixed(1)} km/h  ·  ${pos.heading.toStringAsFixed(0)}° heading',
                      style: const TextStyle(
                        color: Color(0xFF9E967D),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
