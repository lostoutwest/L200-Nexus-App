# Phone GPS and speedometer (1.3.5)

The Android app requests navigation-quality phone GPS updates about once per second using Android LocationManager. Coordinates, heading and speed are calculated on the phone; they are independent of Wi-Fi/Bluetooth connectivity to the L200 and do not require mobile internet. No position or journey history is stored or uploaded to the controller.

The existing home GPS card now shows large km/h digits, coordinates and accuracy. SPEEDOMETER opens a dedicated responsive speedometer. In driving mode the existing speed gauges use the same reading; tapping a speed gauge opens the dedicated screen. The dedicated speedometer keeps its visible Android window awake and restores normal screen behaviour on exit. The home header, logos, controls and gauge assignments are preserved.

GPS speed comes from Position.speed (m/s) multiplied by 3.6. It is available only for real, valid fixes no older than five seconds, horizontal accuracy <=20 m and speed accuracy <=1 m/s. Negative/unknown/non-finite speed, future/stale timestamps, invalid coordinates and mock fixes show unavailable rather than a fabricated zero or stale reading. A genuine zero-speed fix shows zero. Heading is shown only above 3.6 km/h.

Users must enable precise location and phone location services. GPS SETTINGS links to app permissions when denied/reduced, otherwise to system location settings. RETRY GPS restarts acquisition. Activity backgrounding cancels location subscriptions, timers and cached fixes; resuming starts a fresh foreground feed. This adds no background location service/permission. GPS signal can take time to acquire indoors; test outdoors before judging the display.

The stationary-editing requirement still includes fresh vehicle telemetry and ignition/engine off, in addition to usable stationary GPS. It is not relaxed by this change.

Verification covers conversion, invalid/stale/poor fixes, genuine zero, GPS loss/late updates, permission refusal, disposal during permission acquisition, duplicate-start prevention, pause/resume, and phone layouts in both orientations. Real phone GNSS/road accuracy still needs testing. This APK uses the same stable package/signing identity as 1.3.4 so an in-place update preserves saved pairing.
