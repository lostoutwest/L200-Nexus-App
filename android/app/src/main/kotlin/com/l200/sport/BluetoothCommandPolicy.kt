package com.l200.sport

import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

object BluetoothCommandPolicy {
    fun freshClick(now: Long, issued: Long) = issued > 0 && now - issued in 0..3000
    fun resolve(action: String, locked: Boolean?, headlights: Boolean?, horn: Boolean): String = when (action) {
        "LOCK_TOGGLE" -> if (locked == null) throw IllegalStateException("Lock state unavailable") else if (locked) "UNLOCK" else "LOCK"
        "LIGHTS_TOGGLE" -> if (headlights == null) throw IllegalStateException("Light state unavailable") else if (headlights) "HEADLIGHT_OFF" else "HEADLIGHT_ON"
        "HORN" -> if (horn) "HORN" else throw IllegalStateException("Horn not wired yet")
        else -> action
    }
    fun mac(secret: String, nonce: String, command: String): String {
        require(secret.matches(Regex("[0-9a-f]{64}")) && nonce.matches(Regex("[0-9a-f]{32}")))
        val bytes = ByteArray(32) { secret.substring(it * 2, it * 2 + 2).toInt(16).toByte() }
        try {
            val mac = Mac.getInstance("HmacSHA256").apply { init(SecretKeySpec(bytes, "HmacSHA256")) }
            return mac.doFinal("L200-CMD-V2\n$nonce\n$command".toByteArray(Charsets.UTF_8))
                .joinToString("") { "%02x".format(it.toInt() and 255) }
        } finally { bytes.fill(0) }
    }
}
