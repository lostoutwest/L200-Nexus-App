# Retired L200 C6 reference

Historical material only. The selected L200 board is NodeMCU-32S. This document is not an installation or flashing guide. ATEA uses its own C6 Nano firmware and pin map.

# Controller profiles and secure command migration

The matching NodeMCU-32S firmware contract is now protocol 2: see [firmware SECURITY.md](../L200-Nexus-Firmware/docs/SECURITY.md). Both repositories must use their corresponding safety branches until merged.

App commands require a session device key, a fresh protocol-2 nonce and HMAC-SHA256. BLE requires encrypted authenticated bonding, MTU 517, notification acknowledgement matched by request_nonce, and periodic status. WiFi uses the same signed envelope. Legacy controllers are read-only from this app; plaintext actuator fallback is deliberately absent. A timeout is an unknown command outcome; no automatic retries.

NodeMCU-32S supports lock/unlock, ignition, start/stop and headlights only. START_ENGINE is disabled until verified neutral/clutch and engine-running inputs are configured. RGB and CALIBRATE_TILT return a visible unsupported-command error. Battery/coolant are unavailable and must not be shown as live values. Lock state confirms an accepted relay pulse, not a door-position sensor.

The historical ESP32-C6 profile below is a separate controller reference, not a description of the NodeMCU-32S firmware. Its implementation of protocol 2 has not been verified. Do not copy pin assignments across the two targets.

---

# L200 ESP32 V2 Protocol

The ESP32 runs both BLE and WiFi AP simultaneously.

WiFi AP: `L200-NEXUS`; the historical shared password is retired. Secure firmware uses a per-device NVS password.
BLE name: `L200-NEXUS`

## Canonical firmware pinout

The current firmware targets an ESP32-C6 DevKit-compatible board. Active-low
relay outputs are GPIO18 (lock), GPIO19 (unlock), GPIO20 (ignition), GPIO21
(starter), and GPIO22 (headlights); WS2812B RGB data is GPIO23. Vehicle
inputs are battery ADC GPIO0, engine GPIO1, door GPIO2, and ignition GPIO3.
The MMA8452Q and ADS1115 share I²C on SDA GPIO6 / SCL GPIO7. The ADS1115 at
`0x48` reads intake coolant on A0, water-pump coolant on A1, and conditioned
oil pressure on A2. A waterproof DS18B20 coolant-reference probe is on GPIO10.
GPIO11 is reserved for a future cabin probe.

The battery ADC uses a 100kΩ upper / 22kΩ lower divider to GPIO0, with
automotive transient protection. Oil pressure uses the configured 10kΩ /
20kΩ divider on ADS1115 A2. See the firmware's `docs/WIRING.md` for wiring
and safety details. Do not connect vehicle voltage or an unconditioned 5V
sender signal directly to an ESP32 or ADS1115 input.

## BLE (V1 backward compatible)

Service UUID: `D7F0A100-3E91-4C25-9D8A-001122334455`
Command characteristic UUID: `D7F0A101-3E91-4C25-9D8A-001122334455`
Status characteristic UUID: `D7F0A102-3E91-4C25-9D8A-001122334455`

Write UTF-8 commands to the characteristic.

## HTTP REST API (V2)

Base URL: `http://192.168.4.1`

### `GET /api/status`

Returns JSON vehicle state (poll every 1s):

```json
{
  "locked": true,
  "engine": false,
  "headlights": false,
  "battery": 12.7,
  "batteryValid": true,
  "temp": 84,
  "intakeValid": true,
  "water_temp": 86,
  "waterPumpValid": true,
  "waterPumpCalibrated": false,
  "coolantReference": 85.5,
  "coolantReferenceValid": true,
  "signal": -52,
  "oilPressure": 72.5,
  "oilPressureValid": true,
  "oilPressureAdcRaw": 2010,
  "afr": null,
  "afrValid": false
}
```

### `POST /api/command`

Body: `{"command": "LOCK"}`

## Commands (BLE + HTTP)

- `STATUS` - read current state
- `LOCK` - lock doors
- `UNLOCK` - unlock doors
- `HEADLIGHT_ON` - headlights on
- `HEADLIGHT_OFF` - headlights off
- `IGNITION_ON` - ignition on
- `IGNITION_OFF` - ignition off
- `START_ENGINE` - crank starter
- `STOP_ENGINE` - stop engine
- `CALIBRATE_TILT` - save the current level position; available only with
  ignition and engine off
- `RGB AUTO` - resume automatic status lighting
- `RGB OFF` - turn off manual lighting
- `RGB COLOR <red> <green> <blue>` - set a solid RGB color (each channel 0-255)
- `RGB EFFECT <solid|breathe|pulse|chase>` - set the manual color effect
- `RGB BRIGHTNESS <0-80>` - set manual brightness
- `RGB SPEED <1-10>` - set manual effect speed

Manual RGB commands are rejected while ignition or engine is active. The
firmware uses the WS2812B driver in GRB order with 120 pixels on GPIO23.

## Centralised action functions (ESP32 firmware)

All transports call the same functions:

```cpp
void lockDoors();
void unlockDoors();
void ignitionOn();
void ignitionOff();
void startEngine();
void stopEngine();
void headlights(bool state);
```

## Status broadcast

ESP32 sends JSON status every second on both transports.

Tilt status fields are included when the sensor is available: `tiltPitch`, `tiltRoll`, `tiltValid`, and `tiltStatus` (`safe`, `warning`, `danger`, or `unavailable`). `tiltCalibrationStatus` reports `not_attempted`, `ok`, `sensor_unavailable`, `sampling_failed`, or `save_failed`.
The app reads this to update the live dashboard.

Coolant telemetry uses `temp` for Coolant A (intake NTC A0) and `water_temp` for
Coolant B (water-pump NTC A1). `intakeValid` and `waterPumpValid` control gauge availability;
`waterPumpCalibrated: false` marks the provisional pump-sender curve. The
separate `coolantReference` / `coolantReferenceValid` fields come from the
DS18B20. Battery voltage is available only when `batteryValid` is true. Oil
telemetry is reported in PSI with `oilPressureValid`. AFR fields (`afr` or
`afrRatio`, plus `afrValid`) remain reserved for a future wideband controller;
until implemented, the app displays `N/A`.

BLE status is sent once per second as partial JSON notifications: one for
vehicle/tilt state and separate sensor groups. The app merges the partial
status maps. BLE payload delivery depends on the negotiated MTU; verify the
connection with the target phone and controller.

GPS shown in the app is supplied by the phone. The ESP32 does not provide independent GPS unless a separate GPS receiver is added.

## Safety

The firmware initializes relay outputs off after reset, but vehicle hardware
and wiring must be tested separately. Engine-running state currently reflects
the start command rather than engine feedback, and fault monitoring and
authentication are not implemented. Do not rely on this firmware for engine
protection or unattended vehicle operation.
