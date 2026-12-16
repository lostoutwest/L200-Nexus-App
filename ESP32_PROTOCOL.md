# L200 protocol 2 — NodeMCU-32S

Selected controller: NodeMCU-32S, classic ESP32. Companion firmware: [L200-Nexus-Firmware](https://github.com/lostoutwest/L200-Nexus-Firmware). ATEA is a separate app and firmware project assigned to ESP32-C6 Nano.

## Build and wiring

Firmware environment: `nodemcu32s`, board `nodemcu-32s`. Use firmware `include/Config.h` and `docs/PINOUT.md`. The app connects by protocol and UUID; it does not assign physical pins.

| Function | GPIO |
| --- | --- |
| Lock / unlock | 16 / 17 |
| Ignition / starter | 18 / 19 |
| Headlights / RGB | 21 / 22 |
| Engine-running input | 34 (externally conditioned; verification required) |
| Battery input | 35 (acquisition unavailable) |
| Door / ignition inputs | 32 / 33 (not established as live telemetry) |
| MMA8452Q SDA / SCL | 25 / 26 |

No C6 pin numbers, ADS1115 acquisition or digital temperature probe support are implied by this profile. Sensor additions need separate wiring, calibration and firmware work.

## Transport contract

BLE device and WiFi SSID: `L200-NEXUS`. BLE service: `D7F0A100-3E91-4C25-9D8A-001122334455`; command/status characteristics use A101/A102 respectively. HTTP base: `http://192.168.4.1`.

Read BLE status or GET `/api/status` for protocol 2 and a fresh 32-character hex nonce. Sign the UTF-8 bytes `L200-CMD-V2\n<nonce>\n<command>` using HMAC-SHA256 and the raw 32-byte per-device key. Send JSON fields `command`, `nonce`, `mac` (lowercase hexadecimal digest) by authenticated/encrypted BLE write or POST `/api/command`. Separators are LF bytes, with no trailing newline. No plaintext actuator fallback or automatic retries.

BLE requires bonding and authenticated encryption. Android negotiates MTU 517. Match command acknowledgements by `request_nonce` and check `ok`; a successful write alone does not confirm actuation. Periodic status does not replace acknowledgements. HTTP returns 401 for authentication failure and 409 for command rejection.

Supported: LOCK, UNLOCK, IGNITION_ON, IGNITION_OFF, START_ENGINE, STOP_ENGINE, HEADLIGHT_ON, HEADLIGHT_OFF. RGB and CALIBRATE_TILT are unsupported by this firmware and must fail visibly. STATUS is a read, not an actuator command.

Credentials are per-device in NVS. Retrieve over trusted USB using `SHOW_DEVICE_CREDENTIALS`; enter the command key in Connection, pair with the device passkey, and use the device WiFi password. The key remains in app memory for the session.

Battery/coolant are unavailable, not simulated. Respect engine_valid, remote_start_enabled, battery_valid and coolant_valid. GPIO34 feedback and remote starting remain gated pending verified engine sensing and neutral/clutch inputs. Retain independent ignition/key fallback; no app UI confirmation substitutes for hardware interlocks. See firmware docs/SECURITY.md.

Historical C6 material is preserved in docs/ESP32_C6_REFERENCE_RETIRED.md and must not be used to wire or flash the selected L200 controller.
