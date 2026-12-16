## Safety hardening candidate

Commands now require protocol 2, a per-device session key, and controller acknowledgements. Enter the 64-character key from trusted USB provisioning in Connection; it is kept in memory only. Use the device-specific BLE pairing passkey and WiFi password. Plaintext actuator fallback is removed. Start and stop require explicit confirmation; controller-side hardware interlocks remain mandatory.

See [ESP32_PROTOCOL.md](ESP32_PROTOCOL.md) for the separate NodeMCU-32S and ESP32-C6 profiles. The C6 profile is not verified for secure protocol 2. Unsupported controls fail visibly. No change here supplies a physical ignition latch, neutral switch or conditioned running signal.

The control dashboard remains in one screen; a larger widget refactor is deferred from this safety patch. HTTP commands are signed, but telemetry responses are not authenticated; physical safety must not depend on them. Full Bluetooth and vehicle testing is still required.

# L200 Nexus App

Flutter dashboard for the L200 Nexus ACP vehicle controller.

## Features

- BLE and Wi-Fi vehicle control
- Lock, unlock, ignition, starter, and headlights
- Live battery, temperature, signal, and vehicle status
- Live TILS tilt pitch/roll and Safe/Warning/Danger status
- Level-position tilt calibration UI (requires matching firmware support)
- GPS location display

## Canonical hardware pinout

The companion ESP32 firmware uses this current configuration:

| Function | ESP32 pin |
| :--- | :---: |
| Lock relay (active-low) | GPIO16 |
| Unlock relay (active-low) | GPIO17 |
| Ignition relay (active-low) | GPIO18 |
| Starter relay (active-low) | GPIO19 |
| Headlights relay (active-low) | GPIO21 |
| SM16703P RGB data | GPIO22 |
| Engine-running input | GPIO34 |
| Battery-sense input | GPIO35 |
| Door-trigger input | GPIO32 |
| Ignition input | GPIO33 |
| TILS I²C SDA | GPIO25 |
| TILS I²C SCL | GPIO26 |

Relay outputs are inactive HIGH. The RGB output is GPIO22 using the SM16703P single-wire protocol with 12 addressable pixel groups. The strip requires its separate 24V supply, common ground, and a 5V logic-level buffer on the data line. The current remote firmware detects the MMA8452Q tilt sensor at I²C address `0x1C` or `0x1D`. The ESP32 has no onboard GPS receiver; the dashboard’s GPS comes from the phone, while the operating system may improve its position using nearby Wi-Fi or Bluetooth signals.

The calibration button is present in the app, but the current remote firmware branch does not yet implement the `CALIBRATE_TILT` command. That must be aligned after the installed sensor configuration is confirmed.

## Development

```text
flutter pub get
flutter analyze
flutter test
flutter run
```

The companion ESP32 firmware is maintained separately in
[L200-Nexus-Firmware](https://github.com/lostoutwest/L200-Nexus-Firmware).

The app expects the ESP32 to advertise as `L200-NEXUS` and uses the BLE and
Wi-Fi protocol documented in [ESP32_PROTOCOL.md](ESP32_PROTOCOL.md).
