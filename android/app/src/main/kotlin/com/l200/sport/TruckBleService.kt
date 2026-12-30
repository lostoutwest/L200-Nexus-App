@file:Suppress("DEPRECATION", "MissingPermission")
package com.l200.sport

import android.Manifest
import android.app.*
import android.bluetooth.*
import android.bluetooth.le.*
import android.content.*
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.*
import org.json.JSONObject
import java.util.UUID

/** Single owner of GATT for the app and widgets. All state transitions run on the main looper. */
class TruckBleService : Service() {
    companion object {
        const val CHANNEL = "com.l200.sport/bluetooth"
        const val STOP = "com.l200.sport.BLUETOOTH_STOP"
        const val RETRY = "com.l200.sport.BLUETOOTH_RETRY"
        const val WIDGET = "com.l200.sport.WIDGET_COMMAND"
        val SERVICE: UUID = UUID.fromString("D7F0A100-3E91-4C25-9D8A-001122334455")
        val COMMAND: UUID = UUID.fromString("D7F0A101-3E91-4C25-9D8A-001122334455")
        val DIAGNOSTICS: UUID = UUID.fromString("D7F0A106-3E91-4C25-9D8A-001122334455")
        val STATUS: UUID = UUID.fromString("D7F0A102-3E91-4C25-9D8A-001122334455")
        val CCC: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
        var instance: TruckBleService? = null
            private set
        fun start(context: Context, action: String? = null) {
            val intent = Intent(context, TruckBleService::class.java)
            if (action == RETRY) intent.action = RETRY
            else if (action != null) intent.putExtra("widget_command", action).putExtra("issued_at", SystemClock.elapsedRealtime())
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent) else context.startService(intent)
        }
        fun permitted(context: Context): Boolean = Build.VERSION.SDK_INT < 31 ||
            (context.checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED &&
             context.checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) == PackageManager.PERMISSION_GRANTED)
    }
    private val handler = Handler(Looper.getMainLooper())
    private val prefs by lazy { getSharedPreferences("bluetooth-private", MODE_PRIVATE) }
    private val adapter get() = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
    private var gatt: BluetoothGatt? = null
    private var commandChar: BluetoothGattCharacteristic? = null
    private var statusChar: BluetoothGattCharacteristic? = null
    private var diagnosticsChar: BluetoothGattCharacteristic? = null
    private var diagnosticsBody = ""
    private var diagnosticsAt = 0L
    private var diagnosticsBusy = false
    private var scanning = false
    private var activeScan: ScanCallback? = null
    private val reconnectPolicy = BluetoothReconnectPolicy()
    private var connecting = false
    private var ready = false
    private var readBusy = false
    private var readId = 0
    private var rssiBusy = false
    private var rssiId = 0
    private var signalRssi: Int? = null
    private var signalAt = 0L
    private var settingUp = false
    private var attempts = 0
    private var enabled = true
    private var phase = "Disconnected"
    private var message = ""
    private var status = JSONObject()
    private var received = 0L
    private var pending: Pending? = null
    private var generation = 0
    private var lastWidgetPaint = 0L
    private val connectionWindow = BluetoothConnectionWindow()
    private data class Pending(val command: String, val callback: (String?) -> Unit,
        val deadline: Long, var nonce: String? = null)
    override fun onBind(intent: Intent?) = null
    override fun onCreate() {
        super.onCreate()
        instance = this
        DeviceCredentials.key(this)
        try { foreground("Bluetooth starting") } catch (_: Exception) { stopSelf(); return }
        val bluetoothEvents = IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED).apply { addAction(BluetoothAdapter.ACTION_STATE_CHANGED) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(bonds, bluetoothEvents, Context.RECEIVER_EXPORTED)
        else registerReceiver(bonds, bluetoothEvents)
        reconnect()
        handler.post(poll)
    }
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == STOP) { enabled = false; stopSelf(); return START_NOT_STICKY }
        if (intent?.action == RETRY && !ready && !scanning) { disconnect("Retrying Bluetooth"); attempts = 0; reconnect() }
        else reconnect()
        intent?.getStringExtra("widget_command")?.let { action ->
            if (!BluetoothCommandPolicy.freshClick(SystemClock.elapsedRealtime(), intent.getLongExtra("issued_at", 0))) {
                display("Tap expired — tap again"); return@let
            }
            // Reconnection may continue, but this tap never waits or gets queued.
            if (!ready) { display("Connecting — tap again when ready"); reconnect() }
            else send(action) { error -> display(error ?: "Command confirmed") }
        }
        // Restore the connection service if Android reclaims it, without replaying a widget tap.
        return START_STICKY
    }
    private fun foreground(text: String) {
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) manager.createNotificationChannel(NotificationChannel("truck-bluetooth", "L200 Bluetooth", NotificationManager.IMPORTANCE_LOW))
        val stop = PendingIntent.getService(this, 1, Intent(this, TruckBleService::class.java).setAction(STOP), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, "truck-bluetooth") else Notification.Builder(this)
        val notice = builder.setSmallIcon(R.drawable.ic_widget_lock).setContentTitle("L200 Bluetooth")
            .setContentText(text).setOngoing(true).addAction(Notification.Action.Builder(null, "Stop", stop).build()).build()
        if (Build.VERSION.SDK_INT >= 29) startForeground(200, notice, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else startForeground(200, notice)
    }
    fun snapshot(): Map<String, Any> = mapOf("connected" to ready, "label" to phase,
        "status" to status.toString(), "ageMs" to if (received == 0L) Long.MAX_VALUE else SystemClock.elapsedRealtime() - received,
        "message" to message, "keySaved" to (DeviceCredentials.snapshot(this)["saved"] == true))
    fun diagnostics(): Map<String, Any> {
        // Only requested by the open diagnostics screen. Never open a second GATT connection.
        if (ready && !readBusy && !rssiBusy && pending == null && diagnosticsChar != null) {
            val g = gatt
            val ch = diagnosticsChar
            if (g != null && ch != null && SystemClock.elapsedRealtime() - diagnosticsAt > 750) {
                readBusy = true; diagnosticsBusy = true
                val id = ++readId; val epoch = generation
                handler.postDelayed({
                    if (epoch == generation && diagnosticsBusy && readId == id) retry("Diagnostic read timed out")
                }, 3000)
                if (!g.readCharacteristic(ch)) { readBusy = false; diagnosticsBusy = false }
            }
        }
        return mapOf("body" to diagnosticsBody, "ageMs" to if (diagnosticsAt == 0L) Long.MAX_VALUE else SystemClock.elapsedRealtime() - diagnosticsAt)
    }
    fun signal(): Int? = signalRssi?.takeIf { ready && signalAt != 0L && SystemClock.elapsedRealtime() - signalAt <= 6000 }
    private fun readSignal() {
        if (!permitted(this)) { disconnect("Allow Nearby devices in Settings"); return }
        val connection = gatt ?: return
        if (!ready || readBusy || rssiBusy || pending != null) return
        rssiBusy = true
        val id = ++rssiId
        if (!connection.readRemoteRssi()) { rssiBusy = false; readStatus(); return }
        handler.postDelayed({
            if (current(connection) && rssiBusy && rssiId == id) {
                rssiBusy = false; signalRssi = null; readStatus()
            }
        }, 1500)
    }
    fun connectAddress(address: String) {
        require(BluetoothAdapter.checkBluetoothAddress(address))
        disconnect("Connecting")
        connect(adapter.getRemoteDevice(address))
    }
    fun reconnect() {
        if (!enabled || ready || connecting || scanning) return
        if (!permitted(this)) { phase = "Allow Nearby devices in Settings"; paint(); return }
        if (adapter?.isEnabled != true) { display("Bluetooth is off"); return }
        val wait = reconnectPolicy.delayBeforeScan(SystemClock.elapsedRealtime())
        if (wait > 0) {
            val epoch = generation
            handler.postDelayed({ if (epoch == generation) reconnect() }, wait)
            return
        }
        scan()
    }
    private fun scan() {
        if (!enabled || scanning || connecting || ready) return
        // A filtered scan can continue when Android turns the screen off. Stay
        // listening while the ute is away instead of cycling direct connects
        // with long timeouts and exponential backoff.
        val saved = prefs.getString("device", null)
        val filters = if (saved != null && BluetoothAdapter.checkBluetoothAddress(saved)) {
            listOf(ScanFilter.Builder().setDeviceAddress(saved).build())
        } else {
            listOf(ScanFilter.Builder().setDeviceName("L200-NEXUS").build(),
                ScanFilter.Builder().setServiceUuid(ParcelUuid(SERVICE)).build())
        }
        val callback = object : ScanCallback() {
            override fun onScanResult(type: Int, result: ScanResult) { handler.post {
                if (!scanning || activeScan !== this) return@post
                val match = if (saved != null && BluetoothAdapter.checkBluetoothAddress(saved)) {
                    result.device.address.equals(saved, ignoreCase = true)
                } else {
                    result.scanRecord?.deviceName == "L200-NEXUS" ||
                        result.scanRecord?.serviceUuids?.contains(ParcelUuid(SERVICE)) == true
                }
                if (match) { stopScan(); connect(result.device) }
            } }
            override fun onScanFailed(code: Int) { handler.post {
                if (activeScan !== this) return@post
                retry("Bluetooth scan failed ($code)")
            } }
        }
        activeScan = callback
        scanning = true
        phase = "Looking for your L200"
        message = "Waiting for the ute to come into range"
        try {
            val scanner = adapter.bluetoothLeScanner ?: throw IllegalStateException("Scanner unavailable")
            reconnectPolicy.scanStarted(SystemClock.elapsedRealtime())
            scanner.startScan(filters, ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(), callback)
            foreground("Looking for your L200 — will reconnect in range")
        } catch (_: Exception) { retry("Bluetooth scan unavailable") }
        paint()
    }
    private fun stopScan() {
        val callback = activeScan
        activeScan = null
        scanning = false
        if (callback != null) try { adapter.bluetoothLeScanner?.stopScan(callback) } catch (_: Exception) { }
    }
    private fun connect(device: BluetoothDevice) {
        if (connecting || ready || !enabled) return
        connecting = true; phase = "Connecting directly"; paint()
        try {
            gatt = device.connectGatt(this, false, callbacks, BluetoothDevice.TRANSPORT_LE)
            val connection = gatt
            if (connection != null) watch(connection, BluetoothConnectionWindow.Stage.CONNECTING)
            else retry("Connection unavailable")
        } catch (_: Exception) { retry("Connection unavailable") }
    }
    private fun watch(connection: BluetoothGatt, stage: BluetoothConnectionWindow.Stage) {
        val ticket = connectionWindow.begin(stage)
        handler.postDelayed({
            if (current(connection) && !ready && connectionWindow.current(ticket)) {
                retry(if (stage == BluetoothConnectionWindow.Stage.PAIRING) "Pairing timed out — accept the Android pairing prompt" else "Bluetooth setup timed out")
            }
        }, stage.timeoutMs)
    }
    private fun current(connection: BluetoothGatt) = enabled && gatt === connection
    private val callbacks = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt, code: Int, state: Int) { handler.post {
            if (!current(g)) return@post
            if (code == BluetoothGatt.GATT_SUCCESS && state == BluetoothProfile.STATE_CONNECTED) {
                if (g.device.bondState != BluetoothDevice.BOND_BONDED) {
                    watch(g, BluetoothConnectionWindow.Stage.PAIRING)
                    phase = "Accept the Android L200 pairing prompt"; paint()
                    if (g.device.bondState == BluetoothDevice.BOND_NONE && !g.device.createBond()) retry("Pair in the app first")
                } else setup(g)
            } else retry("Bluetooth disconnected (GATT $code)")
        } }
        override fun onReadRemoteRssi(g: BluetoothGatt, rssi: Int, code: Int) { handler.post {
            if (!current(g) || !rssiBusy) return@post
            rssiBusy = false
            signalRssi = if (code == BluetoothGatt.GATT_SUCCESS && rssi in -126..-1) rssi else null
            signalAt = SystemClock.elapsedRealtime()
            if (!readBusy) readStatus()
        } }
        override fun onMtuChanged(g: BluetoothGatt, mtu: Int, code: Int) { handler.post { if (current(g) && !g.discoverServices()) retry("Service discovery failed") } }
        override fun onServicesDiscovered(g: BluetoothGatt, code: Int) { handler.post {
            if (!current(g)) return@post
            val service = g.getService(SERVICE)
            commandChar = service?.getCharacteristic(COMMAND); statusChar = service?.getCharacteristic(STATUS); diagnosticsChar = service?.getCharacteristic(DIAGNOSTICS)
            val ch = statusChar
            if (code != BluetoothGatt.GATT_SUCCESS || ch == null || commandChar == null) { retry("L200 services unavailable"); return@post }
            val ccc = ch.getDescriptor(CCC)
            if (ccc == null || !g.setCharacteristicNotification(ch, true)) { retry("Notifications unavailable"); return@post }
            if (Build.VERSION.SDK_INT >= 33) {
                if (g.writeDescriptor(ccc, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE) != BluetoothStatusCodes.SUCCESS) retry("Notification setup failed")
            } else { ccc.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE; if (!g.writeDescriptor(ccc)) retry("Notification setup failed") }
        } }
        override fun onDescriptorWrite(g: BluetoothGatt, d: BluetoothGattDescriptor, code: Int) { handler.post {
            if (!current(g)) return@post
            if (code != BluetoothGatt.GATT_SUCCESS) { retry("Pairing or notification setup failed"); return@post }
            readStatus()
        } }
        override fun onCharacteristicRead(g: BluetoothGatt, ch: BluetoothGattCharacteristic, code: Int) { read(g, ch, ch.value ?: byteArrayOf(), code) }
        override fun onCharacteristicRead(g: BluetoothGatt, ch: BluetoothGattCharacteristic, value: ByteArray, code: Int) { read(g, ch, value, code) }
        override fun onCharacteristicChanged(g: BluetoothGatt, ch: BluetoothGattCharacteristic) { changed(g, ch, ch.value ?: byteArrayOf()) }
        override fun onCharacteristicChanged(g: BluetoothGatt, ch: BluetoothGattCharacteristic, value: ByteArray) { changed(g, ch, value) }
        override fun onCharacteristicWrite(g: BluetoothGatt, ch: BluetoothGattCharacteristic, code: Int) { handler.post {
            if (!current(g)) return@post
            if (code != BluetoothGatt.GATT_SUCCESS) retry("Command write failed; not retried")
            else pending?.let { ackRead(g, it) }
        } }
    }
    private val bonds = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                when (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)) {
                    BluetoothAdapter.STATE_ON -> reconnect()
                    BluetoothAdapter.STATE_OFF -> disconnect("Bluetooth is off")
                }
                return
            }
            val connection = gatt ?: return
            val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
            if (device?.address == connection.device.address) {
                when (device.bondState) {
                    BluetoothDevice.BOND_BONDED -> setup(connection)
                    BluetoothDevice.BOND_NONE -> retry("Pairing failed or cancelled — retry in the app")
                }
            }
        }
    }
    private fun setup(connection: BluetoothGatt) {
        if (settingUp) return
        settingUp = true
        watch(connection, BluetoothConnectionWindow.Stage.SETUP)
        phase = "Preparing Bluetooth"; paint()
        connection.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH)
        if (!connection.requestMtu(517) && !connection.discoverServices()) retry("Bluetooth setup failed")
    }
    private fun readStatus() {
        if (readBusy || rssiBusy) return
        val characteristic = statusChar ?: return
        val connection = gatt ?: return
        readBusy = true
        val id = ++readId
        val epoch = generation
        handler.postDelayed({ if (readBusy && readId == id && epoch == generation) retry("Status read timed out") }, 4000)
        if (!connection.readCharacteristic(characteristic)) { readBusy = false; retry("Cannot read truck status") }
    }
    private fun read(g: BluetoothGatt, ch: BluetoothGattCharacteristic, bytes: ByteArray, code: Int) { handler.post {
        if (!current(g)) return@post
        if (ch.uuid == DIAGNOSTICS && diagnosticsBusy) {
            diagnosticsBusy = false; readBusy = false
            if (code == BluetoothGatt.GATT_SUCCESS && bytes.size <= 512 && parse(bytes)?.optInt("v") == 1) {
                diagnosticsBody = String(bytes, Charsets.UTF_8); diagnosticsAt = SystemClock.elapsedRealtime()
            }
            if (pending != null) readStatus() // An actuator command always uses its normal authenticated path.
            return@post
        }
        if (ch.uuid != STATUS) return@post
        readBusy = false
        if (code != BluetoothGatt.GATT_SUCCESS) { retry("Status read failed; check pairing"); return@post }
        val value = parse(bytes) ?: run { retry("Invalid truck status"); return@post }
        if (value.optInt("protocol") != 2 || g.device.bondState != BluetoothDevice.BOND_BONDED) { retry("Secure L200 connection required"); return@post }
        update(value)
        if (!ready) {
            ready = true; connecting = false; attempts = 0; phase = "Bluetooth ready"
            prefs.edit().putString("device", g.device.address).apply()
            g.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_BALANCED)
            foreground("Connected — home-screen controls ready")
            message = "Ready"; paint()
        }
        val p = pending
        if (p != null) {
            if (p.nonce == null) transmit(g, value, p)
            else if (value.optString("request_nonce") == p.nonce) finish(if (value.optBoolean("ok")) null else "Controller rejected command")
            else ackRead(g, p)
        }
    } }
    // Large firmware status/ack JSON can exceed one notification payload. Read the full
    // characteristic after writing; these reads never retransmit an actuator command.
    private fun ackRead(connection: BluetoothGatt, p: Pending) {
        handler.postDelayed({
            if (current(connection) && pending === p && p.nonce != null &&
                SystemClock.elapsedRealtime() < p.deadline && !readBusy) readStatus()
        }, 40)
    }
    private fun changed(g: BluetoothGatt, ch: BluetoothGattCharacteristic, bytes: ByteArray) { handler.post {
        if (!current(g) || ch.uuid != STATUS) return@post
        val value = parse(bytes) ?: return@post // Large/truncated notifications are replaced by long status reads.
        update(value)
        val p = pending
        if (p?.nonce != null && value.optString("request_nonce") == p.nonce) {
            finish(if (value.optBoolean("ok")) null else "Controller rejected command")
        }
    } }
    private fun parse(bytes: ByteArray): JSONObject? = try { JSONObject(String(bytes, Charsets.UTF_8)) } catch (_: Exception) { null }
    private fun update(value: JSONObject) {
        // Firmware sends complete status. Never persist a challenge or credentials with widget display data.
        status = value; received = SystemClock.elapsedRealtime()
        if (received - lastWidgetPaint > 1000) { paint(); lastWidgetPaint = received }
    }
    fun send(action: String, callback: (String?) -> Unit) {
        if (!ready || gatt == null) { callback("Disconnected — tap again after reconnecting"); reconnect(); return }
        if (pending != null) { callback("Busy — tap again"); return }
        if (DeviceCredentials.key(this) == null) { callback("Set the device key in Connection first"); return }
        val p = Pending(action, callback, SystemClock.elapsedRealtime() + 5000)
        pending = p; display("Sending…"); readStatus()
        handler.postDelayed({ if (pending === p) retry("Command not confirmed; not retried") }, 5000)
    }
    private fun transmit(g: BluetoothGatt, snapshot: JSONObject, p: Pending) {
        if (pending !== p || SystemClock.elapsedRealtime() >= p.deadline) { retry("Command expired; not retried"); return }
        val command = try {
            BluetoothCommandPolicy.resolve(p.command,
                if (snapshot.has("locked")) snapshot.getBoolean("locked") else null,
                if (snapshot.has("headlights")) snapshot.getBoolean("headlights") else null,
                snapshot.optBoolean("horn_available"))
        } catch (error: Exception) { finish(error.message ?: "Controller state unavailable"); return }
        if (command == "ALARM_ARM" && !snapshot.optBoolean("alarm_available")) { finish("Alarm is disabled"); return }
        val nonce = snapshot.optString("nonce")
        if (!nonce.matches(Regex("[0-9a-f]{32}"))) { finish("Invalid controller challenge"); return }
        val secret = DeviceCredentials.key(this) ?: run { finish("Device key unavailable"); return }
        val signature = BluetoothCommandPolicy.mac(secret, nonce, command)
        val bytes = JSONObject().put("command", command).put("nonce", nonce).put("mac", signature).toString().toByteArray(Charsets.UTF_8)
        p.nonce = nonce
        val ch = commandChar ?: run { retry("Command service unavailable"); return }
        val accepted = if (Build.VERSION.SDK_INT >= 33) g.writeCharacteristic(ch, bytes, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT) == BluetoothStatusCodes.SUCCESS
            else { ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT; ch.value = bytes; g.writeCharacteristic(ch) }
        if (!accepted) retry("Command write refused; not retried")
    }
    private fun finish(error: String?) {
        val p = pending; pending = null
        message = error ?: "Command confirmed"; paint(); p?.callback?.invoke(error)
    }
    private fun disconnect(label: String) {
        generation++; rssiBusy = false; signalRssi = null; signalAt = 0L; rssiId++; connectionWindow.cancel(); stopScan(); ready = false; connecting = false; readBusy = false; settingUp = false
        commandChar = null; statusChar = null; diagnosticsChar = null; diagnosticsBusy = false; diagnosticsBody = ""; diagnosticsAt = 0L; received = 0L; status = JSONObject(); phase = label; message = label
        val old = gatt; gatt = null
        try { old?.disconnect(); old?.close() } catch (_: Exception) { }
        if (pending != null) finish("Command not confirmed; not retried")
        if (enabled) try { foreground(label) } catch (_: Exception) { }
        paint()
    }
    private fun retry(label: String) {
        disconnect(label); attempts++
        val epoch = generation
        val delay = reconnectPolicy.retryDelay(attempts)
        handler.postDelayed({ if (epoch == generation) reconnect() }, delay)
    }
    fun display(text: String) { message = text; paint() }
    private fun paint() { VehicleWidget.refreshAll(this) }
    private val poll = object : Runnable {
        override fun run() {
            if (!enabled) return
            if (ready && pending == null && !readBusy && !rssiBusy) readSignal()
            handler.postDelayed(this, 2000)
        }
    }
    override fun onDestroy() {
        enabled = false; handler.removeCallbacksAndMessages(null)
        disconnect("Bluetooth stopped")
        try { unregisterReceiver(bonds) } catch (_: Exception) { }
        instance = null; VehicleWidget.refreshAll(this)
        super.onDestroy()
    }
}
