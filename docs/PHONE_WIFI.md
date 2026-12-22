# Phone Wi-Fi in Connection

1.3.7 replaces the static Wi-Fi instructions below Bluetooth with an actual phone Wi-Fi scan, signal strength/security/age, network selection, a password dialog and connection status. Android's Wi-Fi panel supplies its required on/off control. Scan results are deduplicated per SSID/security and strongest AP; cached/throttled results are labelled. Scans require precise Location permission and phone Location enabled, plus Nearby Wi-Fi permission for joining on newer Android.

Android 10+ uses WifiNetworkSpecifier and the system confirmation prompt for a local connection. Only this app is routed through the selected network, so the no-internet L200 AP remains reachable even when mobile data is enabled. Disconnect releases the app's request and routing. This is a local device connection; use the Android Wi-Fi panel to manage saved internet networks or enterprise/WEP networks. Android before 10 uses system Wi-Fi settings for selection. Passwords are not saved or logged by the app. No controller credentials, firmware or vehicle commands change.

Validation covers returned scan rendering/cached warnings, explicit selection/password flow, and Wi-Fi-off/system-panel interaction. Physical phone scanning, system confirmation, local routing and reconnect need on-device validation.
