# Live dual signal gauge (1.3.9)

The Signal dial now has two labelled readings/needles: Bluetooth blue, Wi-Fi orange. These are phone-received RSSI from the actual connected link, not the old default signal=0 telemetry. Higher/less negative dBm is stronger. The visible scale is -100 to -20 dBm; a reading outside it retains its actual numeric value while the needle clamps. Missing links show a dash and no needle.

Android Bluetooth reads remote RSSI via BluetoothGatt.readRemoteRssi/onReadRemoteRssi. Signal reads are serialized with normal status operations, bounded to 1.5 seconds, skipped during pending vehicle commands and cleared on disconnect/error; a missing RSSI result does not itself force a reconnect. The native cache expires after six seconds.

Wi-Fi uses WifiInfo.rssi from the existing routed Wi-Fi network (legacy connectionInfo below Android 10). The UI only accepts it while the Wi-Fi vehicle service has a valid controller connection, so ordinary unrelated phone Wi-Fi is not shown as ute signal. Both transports are monitored even when Bluetooth is preferred for control. ACCESS_WIFI_STATE is a normal permission; no new scan or location prompt is added.

The app samples every two seconds while foreground, expires samples after six seconds, clears on background/error and rejects 0, positive and sentinel RSSI values. No missing measurement is replaced with full strength. Firmware remains unchanged. Existing authentication and vehicle-command gates remain required.

Validation covers independent link/disconnect/expiry, invalid/error readings, dual needle colours/readouts and hiding an absent link. Physical distance/range testing on the phone and controller remains required.
