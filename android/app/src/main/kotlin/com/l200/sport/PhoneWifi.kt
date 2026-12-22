@file:Suppress("DEPRECATION", "MissingPermission")
package com.l200.sport

import android.app.Activity
import android.content.*
import android.net.*
import android.net.wifi.*
import android.os.*
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel

/** User-requested local Wi-Fi connection. Never sends a vehicle command. */
class PhoneWifi(private val activity: Activity) {
    private val context = activity.applicationContext
    private val wifi = context.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
    private val handler = Handler(Looper.getMainLooper())
    private var scanReply: MethodChannel.Result? = null
    private var receiver: BroadcastReceiver? = null
    private val scanTimeout = Runnable { finishScan(false) }
    companion object {
        private var connection: ConnectivityManager.NetworkCallback? = null
        private var joined: String? = null
        private var connectionState = ""
        private var attempt = 0
    }
    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "status" -> result.success(mapOf("enabled" to wifi.isWifiEnabled, "joined" to joined, "message" to connectionState))
                "panel" -> {
                    activity.startActivity(Intent(if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_WIFI else Settings.ACTION_WIFI_SETTINGS))
                    result.success(null)
                }
                "scan" -> {
                    check(scanReply == null) { "A Wi-Fi scan is already running" }
                    check(wifi.isWifiEnabled) { "Turn Wi-Fi on first" }
                    scanReply = result
                    receiver = object : BroadcastReceiver() {
                        override fun onReceive(c: Context, intent: Intent) {
                            finishScan(intent.getBooleanExtra(WifiManager.EXTRA_RESULTS_UPDATED, false))
                        }
                    }
                    val filter = IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION)
                    if (Build.VERSION.SDK_INT >= 33) context.registerReceiver(receiver, filter, Context.RECEIVER_EXPORTED)
                    else context.registerReceiver(receiver, filter)
                    handler.postDelayed(scanTimeout, 12000)
                    if (!wifi.startScan()) finishScan(false)
                }
                "join" -> {
                    if (Build.VERSION.SDK_INT < 29) {
                        activity.startActivity(Intent(Settings.ACTION_WIFI_SETTINGS)); result.success(null)
                    } else {
                        val ssid = requireNotNull(call.argument<String>("ssid"))
                        val security = requireNotNull(call.argument<String>("security"))
                        val builder = WifiNetworkSpecifier.Builder().setSsid(ssid)
                        when (security) {
                            "WPA2" -> builder.setWpa2Passphrase(requireNotNull(call.argument<String>("password")))
                            "WPA3" -> builder.setWpa3Passphrase(requireNotNull(call.argument<String>("password")))
                            "OPEN" -> Unit
                            else -> error("Use Android Wi-Fi settings for this network")
                        }
                        // Build before replacing an existing connection, so invalid input leaves it intact.
                        val request = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
                            .setNetworkSpecifier(builder.build()).build()
                        disconnect()
                        val token = ++attempt
                        connectionState = "Confirm $ssid in the Android connection prompt"
                        val callback = object : ConnectivityManager.NetworkCallback() {
                            override fun onAvailable(network: Network) { handler.post {
                                if (token != attempt) return@post
                                if (connectivity.bindProcessToNetwork(network)) { joined = ssid; connectionState = "Connected to $ssid" }
                                else { disconnect(); connectionState = "Could not route the app through Wi-Fi" }
                            } }
                            override fun onUnavailable() { handler.post {
                                if (token == attempt) { disconnect(); connectionState = "Connection cancelled or unavailable — try again" }
                            } }
                            override fun onLost(network: Network) { handler.post {
                                if (token == attempt) { disconnect(); connectionState = "Wi-Fi connection lost" }
                            } }
                        }
                        connection = callback
                        try { connectivity.requestNetwork(request, callback, 60000) }
                        catch (error: Exception) { disconnect(); throw error }
                        result.success(null)
                    }
                }
                "disconnect" -> { disconnect(); result.success(null) }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            if (scanReply === result) { clearScan(); scanReply = null }
            result.error("WIFI", error.message ?: "Wi-Fi unavailable", null)
        }
    }
    private fun finishScan(updated: Boolean) {
        val reply = scanReply ?: return
        scanReply = null; clearScan()
        try {
            val now = SystemClock.elapsedRealtime()
            val networks = wifi.scanResults.filter { it.SSID.isNotBlank() }
                .groupBy { it.SSID to security(it.capabilities) }
                .values.map { group -> group.maxBy { it.level } }.sortedByDescending { it.level }
                .map { mapOf("ssid" to it.SSID, "security" to security(it.capabilities), "rssi" to it.level,
                    "ageSeconds" to ((now - it.timestamp / 1000).coerceAtLeast(0) / 1000)) }
            reply.success(mapOf("fresh" to updated, "networks" to networks))
        } catch (error: Exception) { reply.error("WIFI_SCAN", "Allow precise location and enable phone Location to scan Wi-Fi", null) }
    }
    private fun security(caps: String): String = when {
        caps.contains("EAP") || caps.contains("WEP") -> "OTHER"
        caps.contains("PSK") -> "WPA2"
        caps.contains("SAE") -> "WPA3"
        caps.contains("OWE") -> "OTHER"
        else -> "OPEN"
    }
    private fun clearScan() {
        handler.removeCallbacks(scanTimeout)
        receiver?.let { try { context.unregisterReceiver(it) } catch (_: Exception) {} }
        receiver = null
    }
    private fun disconnect() {
        attempt++
        connection?.let { try { connectivity.unregisterNetworkCallback(it) } catch (_: Exception) {} }
        connection = null; joined = null; connectionState = ""
        connectivity.bindProcessToNetwork(null)
    }
    fun dispose() {
        clearScan()
        scanReply?.error("WIFI_SCAN", "Scan closed — try again", null)
        scanReply = null
        // The user-selected local network stays available across screen rotation.
    }
}
