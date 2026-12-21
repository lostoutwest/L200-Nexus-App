## Safety hardening candidate

## Selected controller

L200 app: NodeMCU-32S controller, protocol 2. The existing security APK uses this protocol; documentation alignment does not require rebuilding it.

Hardware allocation: L200 → NodeMCU-32S; ATEA → ESP32-C6 Nano. Apps are project-specific; neither board nor APK is interchangeable with the other project. Verify chip identity and wiring before writing firmware.

Commands now require protocol 2, a per-device session key, and controller acknowledgements. Enter the 64-character key from trusted USB provisioning once during phone setup. Android automatically stores it encrypted with Android Keystore and shares it across Bluetooth, widgets, Wi-Fi and OTA, including after restarting the app. The setup card stays hidden after pairing; Connection > menu > Reset phone pairing reveals it again. See [one-time phone pairing](docs/PHONE_PAIRING.md). See [direct Bluetooth widgets](docs/BLUETOOTH_WIDGETS.md). Use the device-specific BLE pairing passkey and WiFi password. Plaintext actuator fallback is removed. Start and stop require explicit confirmation; controller-side hardware interlocks remain mandatory.

See [ESP32_PROTOCOL.md](ESP32_PROTOCOL.md) for the selected NodeMCU-32S profile. The previous C6 material is archived and is not a supported L200 target. Unsupported controls fail visibly. No change here supplies a physical ignition latch, neutral switch or conditioned running signal.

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

## App-matched widget builds

Use `bash tool/build_apk.sh --debug --target-platform android-arm64` to render the actual in-app round button faces and build the APK. See [widget rendering](docs/WIDGET_APPEARANCE.md). Generated images have transparent corners; the Flutter component remains the single design source.
