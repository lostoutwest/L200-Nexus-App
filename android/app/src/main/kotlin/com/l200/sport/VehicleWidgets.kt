package com.l200.sport

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

// Widgets launch explicit quick controls. No commands or credentials in intents.
open class VehicleWidget : AppWidgetProvider() {
    protected open val layout = R.layout.widget_controls
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { id ->
            val views = RemoteViews(context.packageName, layout)
            val actions = if (layout == R.layout.widget_controls)
                listOf(R.id.widget_locks to "locks", R.id.widget_horn to "horn", R.id.widget_lights to "lights")
                else listOf(R.id.widget_locks to "locks")
            actions.forEach { (viewId, action) ->
                val intent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                    putExtra("widget_action", action)
                }
                val pending = PendingIntent.getActivity(context, id * 10 + actions.indexOf(viewId to action), intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
                views.setOnClickPendingIntent(viewId, pending)
            }
            manager.updateAppWidget(id, views)
        }
    }
}
class LockSmallWidget : VehicleWidget() { override val layout = R.layout.widget_lock }
class LockLargeWidget : VehicleWidget() { override val layout = R.layout.widget_lock }
