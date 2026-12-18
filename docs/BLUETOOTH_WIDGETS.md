# Direct Bluetooth widgets — 1.3 candidate

Android now uses one native connectedDevice foreground service for app and widget GATT operations. It requests Nearby-device permissions, displays a persistent Bluetooth notification with Stop, remembers the last validated/bonded L200 address and tries that address directly before falling back to scanning. Disconnect retries back off from two to thirty seconds. There is no boot receiver, automatic unlocking, or persistent command queue.

Widget buttons are icon-based immutable broadcast PendingIntents into a non-exported receiver. They never launch MainActivity or a Flutter route. A disconnected click starts reconnecting but is discarded: tap again once ready. Click delivery expires after three seconds. A connected command reads fresh controller status before resolving lock/headlight toggles, signs the unchanged protocol-v2 envelope, and waits for its matching nonce acknowledgement. A failed/timed-out operation closes the GATT session and never replays. Horn and alarm remain gated by firmware capability flags and existing disabled hardware configuration.

The optional Remember key checkbox stores only AES-GCM ciphertext in private preferences, with its AES key in Android Keystore. Without that opt-in, the key remains in service memory; after Android terminates the process it must be entered again. Android backup is disabled. No command key is placed in a widget intent, a notification, logs or telemetry cache.

The foreground service persists after the app closes; Android and vendor power management can still terminate it. A user click can restart the service but never revive a previous command. First-time bonding and permissions still require the app and Android's pairing prompt. Connection speed and range need testing on the phone and actual truck; these changes do not increase radio power or add cellular internet.

The quick-actions sheet entry point is removed. The app logo has no toolbar actions over it; firmware/driving icons live in the body below it. Existing transport/gauges/OTA remain reachable. Candidate 1.3 uses a separate application ID to avoid overwriting differently signed earlier APKs.

Validation includes Flutter tests for native state freshness/no automatic retry, JVM tests for click expiry/toggle availability/HMAC interoperability, Android compilation and XML validation. Actual BLE pairing/reconnection, lock/headlight wiring, screen-off operation and launcher sizing must still be verified on-device.
