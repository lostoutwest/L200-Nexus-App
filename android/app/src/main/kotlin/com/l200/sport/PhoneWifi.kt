package com.l200.sport

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.*
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.MethodChannel

/** Uses a normal, user-selected phone Wi-Fi network, never a temporary network request. */
class PhoneWifi(private val activity: Activity) {
    companion object {
        private var monitor: ConnectivityManager.NetworkCallback? = null
        private var routed: Network? = null
        @Synchronized private fun route(cm: ConnectivityManager, excluded: Network? = null) {
            val active = cm.activeNetwork
            val networks = cm.allNetworks.toList()
            val wifi = (listOfNotNull(active) + networks).distinct().firstOrNull {
                it != excluded && cm.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
            }
            if (wifi != routed && cm.bindProcessToNetwork(wifi)) routed = wifi
        }
        @Synchronized private fun monitor(cm: ConnectivityManager) {
            if (monitor == null) {
                val callback = object : ConnectivityManager.NetworkCallback() {
                    override fun onAvailable(network: Network) { runCatching { route(cm) } }
                    override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) { runCatching { route(cm) } }
                    override fun onLost(network: Network) { runCatching { route(cm, network) } }
                }
                val request = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                    .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET).build()
                cm.registerNetworkCallback(request, callback)
                monitor = callback
            }
            route(cm)
        }
    }
    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "signals" -> {
                    val cm = activity.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                    val network = routed
                    val caps = network?.let { cm.getNetworkCapabilities(it) }
                    val info = if (Build.VERSION.SDK_INT >= 29) caps?.transportInfo as? WifiInfo
                        else @Suppress("DEPRECATION") (activity.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager).connectionInfo
                    val rssi = info?.rssi?.takeIf { caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true && it in -126..-1 }
                    result.success(mapOf("bluetooth" to TruckBleService.instance?.signal(), "wifi" to rssi))
                }
                "route", "panel" -> {
                    val cm = activity.applicationContext.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                    monitor(cm)
                    if (call.method == "panel") {
                        activity.startActivity(Intent(if (Build.VERSION.SDK_INT >= 29) Settings.Panel.ACTION_WIFI else Settings.ACTION_WIFI_SETTINGS))
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) { result.error("WIFI", error.message ?: "Open phone Wi-Fi settings", null) }
    }
    fun dispose() { /* Application-context monitor survives activity recreation. */ }
}
