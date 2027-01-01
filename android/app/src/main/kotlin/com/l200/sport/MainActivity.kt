package com.l200.sport

import android.content.Intent
import android.app.Activity
import android.view.WindowManager
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var phoneWifi: PhoneWifi? = null
    override fun onDestroy() {
        fileResult?.error("FILE_PICKER", "File picker closed; select the firmware again", null)
        fileResult = null
        pendingFirmwareRequest = null
        phoneWifi?.dispose()
        super.onDestroy()
    }
    private var fileResult: MethodChannel.Result? = null
    private var nextFirmwareRequest = 6201
    private var pendingFirmwareRequest: Int? = null

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pendingFirmwareRequest) return
        val reply = fileResult ?: return
        fileResult = null
        pendingFirmwareRequest = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { reply.success(null); return }
        Thread {
            try {
                var name = "firmware.bin"
                runCatching {
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                        if (cursor.moveToFirst()) name = cursor.getString(0) ?: "firmware.bin"
                    }
                }
                // Some Android document providers omit or change the filename extension.
                // Dart validates the actual image bytes before allowing an update.
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val output = java.io.ByteArrayOutputStream()
                    val buffer = ByteArray(8192)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        if (output.size() + count > 2 * 1024 * 1024) throw IllegalArgumentException("File exceeds the 2 MB picker limit")
                        output.write(buffer, 0, count)
                    }
                    output.toByteArray()
                } ?: throw IllegalArgumentException("Cannot read firmware file")
                runOnUiThread { reply.success(mapOf("name" to name, "bytes" to bytes)) }
            } catch (error: Exception) {
                runOnUiThread { reply.error("FILE_READ", error.message, null) }
            }
        }.start()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        phoneWifi = PhoneWifi(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.l200.sport/wifi")
            .setMethodCallHandler { call, result -> phoneWifi!!.handle(call, result) }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.l200.sport/firmware")
            .setMethodCallHandler { call, result ->
                if (call.method == "cancelFirmwarePick") {
                    fileResult?.error("FILE_PICKER", "Firmware picker expired", null)
                    fileResult = null
                    pendingFirmwareRequest = null
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method != "pickFirmware") { result.notImplemented(); return@setMethodCallHandler }
                if (fileResult != null) { result.error("BUSY", "File selection already open", null); return@setMethodCallHandler }
                fileResult = result
                val requestCode = nextFirmwareRequest
                nextFirmwareRequest = if (nextFirmwareRequest == 6500) 6201 else nextFirmwareRequest + 1
                pendingFirmwareRequest = requestCode
                try {
                    startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        type = "*/*"
                    }, requestCode)
                } catch (error: Exception) {
                    fileResult = null
                    pendingFirmwareRequest = null
                    result.error("FILE_PICKER", error.message, null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.l200.sport/display")
            .setMethodCallHandler { call, result ->
                if (call.method != "awake") result.notImplemented()
                else {
                    if (call.argument<Boolean>("enabled") == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TruckBleService.CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    val service = TruckBleService.instance
                    when (call.method) {
                        "start" -> {
                            if (!TruckBleService.permitted(this)) result.error("PERMISSION", "Allow Nearby devices first", null)
                            else { TruckBleService.start(this); result.success(null) }
                        }
                        "retry" -> {
                            if (!TruckBleService.permitted(this)) result.error("PERMISSION", "Allow Nearby devices first", null)
                            else { TruckBleService.start(this, TruckBleService.RETRY); result.success(null) }
                        }
                        "stop" -> { stopService(Intent(this, TruckBleService::class.java)); result.success(null) }
                        "diagnostics" -> result.success(service?.diagnostics() ?: emptyMap<String, Any>())
                        "status" -> result.success(service?.snapshot() ?: mapOf("connected" to false, "label" to "Bluetooth stopped"))
                        "connect" -> {
                            requireNotNull(service) { "Start Bluetooth first" }.connectAddress(requireNotNull(call.argument<String>("address")))
                            result.success(null)
                        }
                        "key" -> {
                            DeviceCredentials.save(this, requireNotNull(call.argument<String>("key")), call.argument<Boolean>("remember") != false)
                            result.success(null)
                        }
                        "loadKey" -> result.success(DeviceCredentials.key(this))
                        "keyStatus" -> result.success(DeviceCredentials.snapshot(this))
                        "forgetKey" -> { DeviceCredentials.forget(this); result.success(null) }
                        "command" -> {
                            requireNotNull(service) { "Bluetooth is disconnected" }.send(requireNotNull(call.argument<String>("command"))) { error ->
                                if (error == null) result.success(null) else result.error("COMMAND", error, null)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) { result.error("BLUETOOTH", error.message, null) }
            }
    }
}
