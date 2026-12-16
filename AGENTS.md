# L200 Nexus

Flutter app for a 1981 Mitsubishi L200 with an NodeMCU-32S (classic ESP32) controller.

## Working copies

- App root is this repository. Controller reference is ../L200-Nexus-Firmware.
- Preserve uncommitted work and existing BLE, Wi-Fi, vehicle controls, RGB, tilt and GPS functionality.
- L200 is assigned to NodeMCU-32S; ATEA is assigned to ESP32-C6 Nano. Never interchange their firmware or GPIO maps.
- Use firmware Config.h and docs/PINOUT.md for GPIO assignments; verify physical wiring before flashing.
- Firmware changes and flashing require explicit approval. Do not delete legacy folders without reviewing unique work.

## Heritage driving dashboard

- Match the user's two landscape reference images with deep-black instrument faces, electric-blue interior backlighting, soft blue halos, pale-blue markings and orange-red illuminated needles.
- Heritage A has a large central tachometer, digital speed and odometer area, with three smaller panels stacked on each side.
- Heritage A defaults are coolant, oil pressure and AFR on the left, and fuel, vacuum and EGT on the right.
- Heritage B has eight equal panels in a two-row, four-column grid. Defaults are RPM, speed, coolant, oil pressure, fuel, AFR, vacuum and volts.
- Use accurate scales and warning thresholds validated for the engine. Unsupported telemetry and warning lamps must show unavailable states.
- Long-press gauge assignment is allowed only with fresh, sufficiently accurate stationary GPS evidence and an explicit parked confirmation. GPS evidence is a UI editing gate, not a vehicle safety interlock.
- Persist the selected layout and per-layout gauge assignments. Recheck movement before committing an edit.
- Keep the existing control dashboard reachable and share its existing vehicle-service lifecycle.

## Sensor and telemetry scope

- Current hardware scope is two 2-wire coolant NTCs and one 3-wire oil-pressure sender. Digital temperature probes are parked.
- Pump NTC calibration is provisional. Oil sender identity and full scale require confirmation.
- RPM acquisition, fuel, vacuum, EGT, odometer and warning-lamp sources are not established in the inspected firmware.
- Do not simulate missing live readings. Keep any future demonstration mode explicitly separate.
- GPS speed is supplied in metres per second and must be converted to km/h.
- Preserve parser compatibility and validity flags. Check freshness as well as connection state.

## Verification

- Run dart format, flutter analyze and flutter test after dashboard changes.
- Cover both landscape layouts, missing telemetry, gauge assignment persistence and parked editing restrictions.
- Record any inability to build or physically validate the controller.
