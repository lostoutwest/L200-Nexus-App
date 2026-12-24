# Simple phone Wi-Fi in Connection (1.3.8)

There is one Connect to ute button and one indicator. The button opens Android's standard Wi-Fi panel, where the user joins the normal saved L200-NEXUS network. If Android reports no internet, choose to stay connected. Android manages the password and saved network. There is no in-app duplicate scan/password list, temporary WifiNetworkSpecifier request or extra phone-radio indicator.

The single indicator is green only after WifiVehicleService receives a valid protocol-2 L200 response (including locked state) from /api/status, rather than a phone Wi-Fi association or arbitrary HTTP 200. It shows controller reachability, not a guarantee that a vehicle command has been accepted; existing per-device command authentication remains required.

The native application-context network observer routes app traffic through an existing normal Wi-Fi connection, including a no-internet AP when cellular remains the phone's default. It does not request, create or join a network. It releases routing when Wi-Fi disappears and follows the replacement network. Connect to ute starts the Wi-Fi service immediately, independent of Bluetooth fallback timing. No scan/location/Nearby Wi-Fi permission is needed for this screen; existing GPS/Bluetooth permissions remain unchanged.

Tests cover one button, system-panel dispatch, no temporary join call, controller-driven red/green state, error feedback and rejecting invalid controller responses. Real phone join, stay-connected confirmation and no-internet routing remain to be physically tested. No controller firmware changes.
