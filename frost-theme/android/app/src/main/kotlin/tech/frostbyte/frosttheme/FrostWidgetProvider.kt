package tech.frostbyte.frosttheme

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews

/**
 * Widget layar utama Frost Theme (padanan Termux:Widget).
 *
 * Tombol:
 * - Termux   : buka aplikasi ke tab Termux
 * - Linux    : buka aplikasi ke tab Linux Alpine
 * - Clipboard: tampilkan isi clipboard sebagai toast (dari termux-clipboard-get)
 * - Baterai  : tampilkan status baterai sebagai toast
 *
 * Layout: res/layout/widget_frost.xml; metadata: res/xml/widget_frost_info.xml.
 */
class FrostWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) updateWidget(context, manager, id)
    }

    companion object {
        const val ACTION_OPEN_TERMUX = "tech.frostbyte.frosttheme.widget.OPEN_TERMUX"
        const val ACTION_OPEN_LINUX = "tech.frostbyte.frosttheme.widget.OPEN_LINUX"
        const val ACTION_CLIPBOARD = "tech.frostbyte.frosttheme.widget.CLIPBOARD"
        const val ACTION_BATTERY = "tech.frostbyte.frosttheme.widget.BATTERY"
        const val EXTRA_ENV = "tech.frostbyte.frosttheme.extra.ENV"

        fun updateWidget(context: Context, manager: AppWidgetManager, widgetId: Int) {
            val views = RemoteViews(context.packageName, R.layout.widget_frost)

            fun tap(action: String, viewId: Int, req: Int) {
                val intent = Intent(context, FrostWidgetProvider::class.java)
                    .setAction(action)
                val pi = PendingIntent.getBroadcast(
                    context, req, intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
                views.setOnClickPendingIntent(viewId, pi)
            }

            tap(ACTION_OPEN_TERMUX, R.id.widget_btn_termux, 10)
            tap(ACTION_OPEN_LINUX, R.id.widget_btn_linux, 11)
            tap(ACTION_CLIPBOARD, R.id.widget_btn_clip, 12)
            tap(ACTION_BATTERY, R.id.widget_btn_batt, 13)

            // Info baterai singkat langsung di widget.
            try {
                val bridge = TermuxApiBridge(context)
                val batt = bridge.batteryStatus()
                views.setTextViewText(
                    R.id.widget_batt_text,
                    "Baterai ${batt["percentage"]}% · ${batt["status"]}",
                )
            } catch (_: Exception) {
            }

            manager.updateAppWidget(widgetId, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_OPEN_TERMUX -> openApp(context, "termux")
            ACTION_OPEN_LINUX -> openApp(context, "alpine")
            ACTION_CLIPBOARD -> {
                try {
                    val text = TermuxApiBridge(context).clipboardGet()
                    val bridge = TermuxApiBridge(context)
                    bridge.toast(if (text.isBlank()) "(clipboard kosong)" else text.take(300))
                } catch (_: Exception) {
                }
            }
            ACTION_BATTERY -> {
                try {
                    val b = TermuxApiBridge(context).batteryStatus()
                    TermuxApiBridge(context).toast(
                        "Baterai ${b["percentage"]}% · ${b["status"]} · ${b["temperature"]}°C"
                    )
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun openApp(context: Context, env: String) {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            putExtra(EXTRA_ENV, env)
        }
        try {
            context.startActivity(intent)
        } catch (_: Exception) {
        }
    }
}
