package tech.frostbyte.frosttheme

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.media.AudioManager
import android.os.Build
import android.os.IBinder

/** Menjaga musik tetap berbunyi di latar belakang dan menampilkan kontrol di panel notifikasi. */
class MusicService : Service() {
    private val noisy = object : BroadcastReceiver() {
        // Headset dicabut: jeda agar tidak bunyi lewat speaker.
        override fun onReceive(context: Context?, intent: Intent?) = MusicPlayer.pause()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL, "Pemutar musik", NotificationManager.IMPORTANCE_LOW),
            )
        }
        registerReceiver(noisy, IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY))
        MusicPlayer.onChange = { show() }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        show()
        when (intent?.action) {
            "previous" -> MusicPlayer.previous()
            "toggle" -> MusicPlayer.toggle()
            "next" -> MusicPlayer.next()
            "stop" -> MusicPlayer.stop()
        }
        if (MusicPlayer.current == null) stopSelf()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        MusicPlayer.onChange = null
        unregisterReceiver(noisy)
        super.onDestroy()
    }

    private fun button(action: String, icon: Int, label: String): Notification.Action {
        val intent = Intent(this, MusicService::class.java).setAction(action)
        val pending = PendingIntent.getService(this, action.hashCode(), intent, PendingIntent.FLAG_IMMUTABLE)
        return Notification.Action.Builder(Icon.createWithResource(this, icon), label, pending).build()
    }

    @Suppress("DEPRECATION")
    private fun show() {
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL) else Notification.Builder(this)
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        builder
            .setSmallIcon(R.drawable.ic_frost_music)
            .setContentTitle(MusicPlayer.current?.title ?: "Pemutar musik")
            .setContentText(MusicPlayer.current?.artist ?: "")
            .setContentIntent(open)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .addAction(button("previous", android.R.drawable.ic_media_previous, "Sebelumnya"))
            .addAction(
                if (MusicPlayer.playing) button("toggle", android.R.drawable.ic_media_pause, "Jeda")
                else button("toggle", android.R.drawable.ic_media_play, "Putar"),
            )
            .addAction(button("next", android.R.drawable.ic_media_next, "Berikutnya"))
            .addAction(button("stop", android.R.drawable.ic_menu_close_clear_cancel, "Tutup"))
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(MusicPlayer.session?.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2),
            )
        if (Build.VERSION.SDK_INT >= 29) {
            startForeground(ID, builder.build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK)
        } else {
            startForeground(ID, builder.build())
        }
    }

    private companion object {
        const val CHANNEL = "frost_music"
        const val ID = 41
    }
}
