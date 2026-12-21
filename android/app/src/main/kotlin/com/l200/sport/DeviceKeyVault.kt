package com.l200.sport

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Optional device-key storage. Ciphertext only in preferences; AES key stays in Android Keystore. */
class DeviceKeyVault(context: Context) {
    private val prefs = context.getSharedPreferences("bluetooth-private", Context.MODE_PRIVATE)
    private fun aes(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("l200-widget-key", null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder("l200-widget-key", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    fun hasSavedKey(): Boolean = prefs.contains("ciphertext") && prefs.contains("iv")
    fun clear() { check(prefs.edit().remove("ciphertext").remove("iv").commit()) }
    fun save(key: String, remember: Boolean) {
        if (!remember) { clear(); return }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, aes()) }
        val bytes = cipher.doFinal(key.toByteArray(Charsets.UTF_8))
        check(prefs.edit().putString("ciphertext", Base64.encodeToString(bytes, Base64.NO_WRAP))
            .putString("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP)).commit())
    }
    fun load(): String? = try {
        val data = prefs.getString("ciphertext", null)
        val iv = prefs.getString("iv", null)
        if (data == null || iv == null) null else {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.DECRYPT_MODE, aes(), GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP)))
            }
            String(cipher.doFinal(Base64.decode(data, Base64.NO_WRAP)), Charsets.UTF_8)
                .takeIf { it.matches(Regex("[0-9a-f]{64}")) }
        }
    } catch (_: Exception) { null }
}
