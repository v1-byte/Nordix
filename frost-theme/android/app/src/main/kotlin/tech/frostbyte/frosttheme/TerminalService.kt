package tech.frostbyte.frosttheme

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/**
 * Menjaga sesi terminal tetap hidup di latar belakang.
 *
 * Android membunuh proses latar tanpa foreground service; dengan service ini
 * shell proot (Termux/Alpine) tidak mati saat aplikasi ditutup dari recents
 * selama service berjalan. Notifikasi punya tombol "Berhenti" yang mematikan
 * service (sesi di aplikasi juga ikut dihentikan lewat broadcast balik ke
 * MainActivity bila masih hidup).
 *
 * Wakelock PARTIAL opsional: hanya ditahan bila pengguna mengaktifkan
 * "Tetap bangun" di menu terminal. Default mati agar baterai hemat.
 */
class TerminalService : Service() {
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                // Beri tahu MainActivity (bila masih hidup) agar sesi shell
                // di UI ikut dimatikan, lalu berhenti.
                try {
                    sendBroadcast(
                        Intent(ACTION_SESSIONS_STOPPED)
                            .setPackage(packageName)
                            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
                    )
                } catch (_: Exception) {
                }
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_WAKELOCK_ON -> acquireWakeLock()
            ACTION_WAKELOCK_OFF -> releaseWakeLock()
        }
        ensureChannel()
        val notif = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else {
                startForeground(NOTIF_ID, notif)
            }
        } catch (e: Exception) {
            // Android 14+ ketat soal tipe FGS; manifest memakai specialUse
            // dengan properti yang dinyatakan. Bila tetap gagal, catat dan
            // biarkan service berhenti sendiri daripada crash.
            android.util.Log.w(TAG, "startForeground gagal", e)
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    override fun onDestroy() {
        releaseWakeLock()
        super.onDestroy()
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:terminal").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {
        }
        wakeLock = null
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                "Sesi terminal",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Menjaga shell Termux/Linux tetap berjalan di latar"
                setShowBadge(false)
            }
            nm.createNotificationChannel(ch)
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, TerminalService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_edit)
            .setContentTitle("Frost Theme — sesi terminal berjalan")
            .setContentText("Shell tetap hidup di latar. Ketuk untuk membuka, atau Berhenti untuk menutup.")
            .setOngoing(true)
            .setContentIntent(openIntent)
            .addAction(android.R.drawable.ic_menu_close_clear_cancel, "Berhenti", stopIntent)
            .build()
    }

    companion object {
        const val TAG = "TerminalService"
        const val CHANNEL_ID = "nordix-terminal"
        const val NOTIF_ID = 7401
        const val ACTION_START = "tech.frostbyte.frosttheme.terminal.START"
        const val ACTION_STOP = "tech.frostbyte.frosttheme.terminal.STOP"
        const val ACTION_WAKELOCK_ON = "tech.frostbyte.frosttheme.terminal.WAKELOCK_ON"
        const val ACTION_WAKELOCK_OFF = "tech.frostbyte.frosttheme.terminal.WAKELOCK_OFF"
        const val ACTION_SESSIONS_STOPPED = "tech.frostbyte.frosttheme.terminal.SESSIONS_STOPPED"

        fun start(ctx: Context) {
            val i = Intent(ctx, TerminalService::class.java).setAction(ACTION_START)
            try {
                ctx.startForegroundService(i)
            } catch (e: Exception) {
                android.util.Log.w(TAG, "startForegroundService gagal", e)
            }
        }

        fun stop(ctx: Context) {
            try {
                ctx.stopService(Intent(ctx, TerminalService::class.java))
            } catch (_: Exception) {
            }
        }

        /**
         * Nyalakan/matikan wakelock. Sengaja TIDAK memakai startForegroundService
         * dari latar (dilarang Android 12+): bila service belum jalan, mulai
         * dulu lewat start() (dipanggil dari UI yang sedang terlihat), lalu
         * kirim intent biasa. Bila service sudah jalan, intent biasa cukup.
         */
        fun setWakeLock(ctx: Context, on: Boolean) {
            val i = Intent(ctx, TerminalService::class.java)
                .setAction(if (on) ACTION_WAKELOCK_ON else ACTION_WAKELOCK_OFF)
            try {
                ctx.startService(i)
            } catch (e: Exception) {
                // Service belum jalan dan konteks tidak boleh startService
                // dari latar; pemanggil harus start() dulu dari UI.
                android.util.Log.w(TAG, "setWakeLock: startService ditolak", e)
            }
        }
    }
}
