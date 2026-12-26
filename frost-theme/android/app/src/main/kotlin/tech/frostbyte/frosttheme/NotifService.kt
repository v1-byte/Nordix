package tech.frostbyte.frosttheme

import android.app.ActivityOptions
import android.app.Notification
import android.os.Build
import android.service.notification.NotificationListenerService

class NotifService : NotificationListenerService() {
    companion object {
        var instance: NotifService? = null
    }

    override fun onListenerConnected() {
        instance = this
    }

    override fun onListenerDisconnected() {
        instance = null
    }

    fun list(): List<Map<String, Any>> = (activeNotifications ?: emptyArray())
        .filter { it.notification.flags and Notification.FLAG_GROUP_SUMMARY == 0 }
        .sortedByDescending { it.postTime }
        .map {
            val extras = it.notification.extras
            val app = try {
                packageManager.getApplicationLabel(
                    packageManager.getApplicationInfo(it.packageName, 0)).toString()
            } catch (e: Exception) {
                it.packageName
            }
            mapOf<String, Any>(
                "key" to it.key,
                "package" to it.packageName,
                "app" to app,
                "title" to (extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""),
                "text" to (extras.getCharSequence(Notification.EXTRA_TEXT)?.toString() ?: ""),
                "time" to it.postTime,
                "clearable" to it.isClearable
            )
        }

    fun open(key: String): Boolean {
        val item = activeNotifications?.firstOrNull { it.key == key } ?: return false
        val intent = item.notification.contentIntent ?: return false
        return try {
            if (Build.VERSION.SDK_INT >= 34) {
                // Android 14+ perlu izin eksplisit agar layar tujuan bisa terbuka.
                val options = ActivityOptions.makeBasic()
                    .setPendingIntentBackgroundActivityStartMode(
                        ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED)
                intent.send(this, 0, null, null, null, null, options.toBundle())
            } else {
                intent.send()
            }
            if (item.notification.flags and Notification.FLAG_AUTO_CANCEL != 0) cancelNotification(key)
            true
        } catch (e: Exception) {
            false
        }
    }
}
