# Safety change validation

16 December 2026; local branch `fix/safety-command-auth`. The matching firmware branch has the same name.

- Dart format passed for changed sources and tests.
- Dart analyzer passed with no issues using the pinned application dependencies and Flutter 3.44 source/engine metadata.
- The executable `test/secure_protocol_smoke.dart` passed with crypto 3.0.7: unprovisioned/invalid key rejection, legacy/malformed challenge rejection, an independently computed HMAC test vector, binding to command/challenge, coolant key mapping and invalidation of stale telemetry.
- `test/command_auth_test.dart` adds Flutter test equivalents. The widget regression now expects unknown engine state and covers confirmation cancellation plus visible start rejection. These Flutter tests were not executed: the Flutter runner could not bootstrap missing tool dependencies. Static analysis does not replace widget execution.
- Android APK build, OS bonding/passkey prompts, MTU negotiation, BLE acknowledgement/timeouts, and real WiFi command behavior have not been tested on a phone/controller.
- No app was installed and no firmware was flashed. Remote start remains disabled until controller hardware interlocks and running detection are verified. Original key ignition and an independently maintained ignition path are still required.

See ESP32_PROTOCOL.md for the NodeMCU-32S/C6 profile distinction and the matching firmware docs/SECURITY.md for outstanding work. The dashboard extraction/refactor is deferred.
