package com.l200.sport

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.*
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import android.widget.Toast
import org.json.JSONObject

open class VehicleWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) { refreshAll(context) }
    companion object {
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val snapshot = TruckBleService.instance?.snapshot()
            val live = snapshot?.get("connected") == true && (snapshot["ageMs"] as? Long ?: Long.MAX_VALUE) < 5000
            val status = try { JSONObject(snapshot?.get("status") as? String ?: "{}") } catch (_: Exception) { JSONObject() }
            val message = (snapshot?.get("message") as? String)?.takeIf { it.isNotEmpty() }
                ?: if (live) "Ready" else "Connect Bluetooth in app"
            for ((clazz, layout) in listOf(
                VehicleWidget::class.java to R.layout.widget_controls,
                LockSmallWidget::class.java to R.layout.widget_lock,
                LockLargeWidget::class.java to R.layout.widget_lock)) {
                for (id in manager.getAppWidgetIds(ComponentName(context, clazz))) {
                    val views = RemoteViews(context.packageName, layout)
                    val actions = if (layout == R.layout.widget_controls)
                        listOf(R.id.widget_locks to "LOCK_TOGGLE", R.id.widget_horn to "HORN", R.id.widget_lights to "LIGHTS_TOGGLE")
                        else listOf(R.id.widget_locks to "LOCK_TOGGLE")
                    actions.forEachIndexed { index, (viewId, command) ->
                        val intent = Intent(context, WidgetCommandReceiver::class.java).setAction(TruckBleService.WIDGET)
                            .putExtra("command", command)
                        views.setOnClickPendingIntent(viewId, PendingIntent.getBroadcast(context, id * 10 + index, intent,
                            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
                        val available = live && (command != "HORN" || status.optBoolean("horn_available"))
                        val face = when (command) {
                            "LOCK_TOGGLE" -> if (live && status.has("locked") && !status.optBoolean("locked")) "lock" else "unlock"
                            "LIGHTS_TOGGLE" -> if (live && status.optBoolean("headlights")) "lights_off" else "lights_on"
                            else -> "horn"
                        }
                        val resource = context.resources.getIdentifier("widget_face_" + face + if (available) "" else "_dim", "drawable", context.packageName)
                        check(resource != 0) { "Run the app-button renderer before building widgets" }
                        // Preserve the pixels from Flutter; no native tint or rectangular button background.
                        views.setInt(viewId, "setColorFilter", Color.TRANSPARENT)
                        views.setImageViewResource(viewId, resource)
                    }
                    val notice = message !in listOf("Ready", "Command confirmed", "Device key ready")
                    views.setViewVisibility(R.id.widget_status, if (notice) View.VISIBLE else View.GONE)
                    views.setTextViewText(R.id.widget_status, message)
                    manager.updateAppWidget(id, views)
                }
            }
        }
    }
}
class LockSmallWidget : VehicleWidget()
class LockLargeWidget : VehicleWidget()
class WidgetCommandReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != TruckBleService.WIDGET) return
        val command = intent.getStringExtra("command") ?: return
        if (command !in listOf("LOCK_TOGGLE", "LIGHTS_TOGGLE", "HORN")) return
        if (!TruckBleService.permitted(context)) {
            Toast.makeText(context, "Allow Nearby devices in the L200 app first", Toast.LENGTH_SHORT).show(); return
        }
        try { TruckBleService.start(context, command) }
        catch (_: Exception) { Toast.makeText(context, "Start Bluetooth in the L200 app first", Toast.LENGTH_SHORT).show() }
    }
}
