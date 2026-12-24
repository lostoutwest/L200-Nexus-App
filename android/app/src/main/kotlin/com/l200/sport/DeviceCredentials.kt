package com.l200.sport

import android.content.Context

/** One app-private key for every transport; only ciphertext is persisted. */
object DeviceCredentials {
    private var loaded = false
    private var session: String? = null
    @Synchronized fun key(context: Context): String? {
        if (!loaded) { session = DeviceKeyVault(context).load(); loaded = true }
        return session
    }
    @Synchronized fun save(context: Context, value: String, remember: Boolean = true) {
        require(value.matches(Regex("[0-9a-fA-F]{64}"))) { "Enter the 64-character device key" }
        val normalized = value.lowercase()
        DeviceKeyVault(context).save(normalized, remember)
        session = normalized
        loaded = true
    }
    @Synchronized fun forget(context: Context) {
        DeviceKeyVault(context).clear()
        session = null
        loaded = true
    }
    @Synchronized fun snapshot(context: Context): Map<String, Boolean> = mapOf(
        "ready" to (key(context) != null),
        "saved" to (key(context) != null && DeviceKeyVault(context).hasSavedKey()))
}
