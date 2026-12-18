import 'package:flutter/material.dart';

import '../services/vehicle_service.dart';

Future<void> showVehicleQuickControls(
  BuildContext context,
  VehicleService service, {
  String action = 'all',
}) => showModalBottomSheet<void>(
  context: context,
  builder: (sheetContext) => _QuickControls(service: service, action: action),
);

class _QuickControls extends StatefulWidget {
  const _QuickControls({required this.service, required this.action});
  final VehicleService service;
  final String action;
  @override
  State<_QuickControls> createState() => _QuickControlsState();
}

class _QuickControlsState extends State<_QuickControls> {
  bool busy = false;
  String? message;
  Future<void> send(Future<void> Function() command) async {
    final received = widget.service.vehicleState.receivedAt;
    if (busy ||
        !widget.service.isConnected ||
        received == null ||
        DateTime.now().difference(received).inSeconds >= 5)
      return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await command();
      if (mounted)
        setState(
          () => message = 'Command sent. Check the truck for confirmation.',
        );
    } catch (error) {
      if (mounted) setState(() => message = 'Command failed: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.service,
    builder: (context, _) {
      final service = widget.service;
      final state = service.vehicleState;
      final received = state.receivedAt;
      final fresh =
          received != null && DateTime.now().difference(received).inSeconds < 5;
      final enabled = service.isConnected && fresh && !busy;
      Widget button(
        String label,
        IconData icon,
        Future<void> Function() command, {
        bool supported = true,
      }) => FilledButton.icon(
        onPressed: enabled && supported ? () => send(command) : null,
        icon: Icon(icon),
        label: Text(label),
      );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'L200 QUICK CONTROLS',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  service.isConnected
                      ? (fresh
                            ? service.connectionLabel
                            : 'Waiting for fresh truck status…')
                      : 'Connect to the truck to use controls.',
                ),
                if (widget.action == 'all' || widget.action == 'locks') ...[
                  button('LOCK', Icons.lock, service.lockDoors),
                  button(
                    'SILENT LOCK / NO ALARM',
                    Icons.volume_off,
                    service.silentLock,
                    supported: state.hornAvailable,
                  ),
                  button(
                    'UNLOCK / DISARM',
                    Icons.lock_open,
                    service.unlockDoors,
                  ),
                ],
                if (widget.action == 'all' || widget.action == 'horn')
                  button(
                    'HORN — SHORT BEEP',
                    Icons.campaign,
                    service.horn,
                    supported: state.hornAvailable,
                  ),
                if (widget.action == 'all' || widget.action == 'lights') ...[
                  button(
                    'HEADLIGHTS ON',
                    Icons.lightbulb,
                    () => service.headlights(true),
                  ),
                  button(
                    'HEADLIGHTS OFF',
                    Icons.lightbulb_outline,
                    () => service.headlights(false),
                  ),
                ],
                if (widget.action == 'all') ...[
                  Text(
                    state.alarmAvailable
                        ? (state.alarmActive
                              ? 'ALARM SOUNDING'
                              : state.alarmArmed
                              ? 'ALARM ARMED'
                              : 'ALARM DISARMED')
                        : 'Alarm disabled until the engine-running signal and horn relay are verified.',
                  ),
                  button(
                    'ARM ALARM',
                    Icons.shield,
                    service.armAlarm,
                    supported: state.alarmAvailable,
                  ),
                  button(
                    'DISARM / SILENCE',
                    Icons.shield_outlined,
                    service.disarmAlarm,
                    supported: state.alarmAvailable,
                  ),
                ],
                if (widget.action == 'horn' && !state.hornAvailable)
                  const Text(
                    'Horn unavailable — updated firmware and verified relay wiring required.',
                  ),
                if (message != null) Text(message!),
              ],
            ),
          ),
        ),
      );
    },
  );
}
