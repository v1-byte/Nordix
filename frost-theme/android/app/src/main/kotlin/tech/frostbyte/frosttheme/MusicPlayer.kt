package tech.frostbyte.frosttheme

import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.MediaPlayer
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.provider.MediaStore

data class Track(val id: Long, val title: String, val artist: String, val duration: Int)

/** Pemutar lagu lokal. Semua fungsi kecuali [scan] dipanggil di thread utama. */
object MusicPlayer {
    @Volatile
    var tracks: List<Track> = emptyList()
        private set
    var current: Track? = null
        private set
    var session: MediaSession? = null
        private set
    var shuffle = false
    var repeatOne = false

    /** Diisi MusicService agar notifikasi ikut diperbarui. */
    var onChange: (() -> Unit)? = null

    private var app: Context? = null
    private var player: MediaPlayer? = null
    private var prepared = false
    private var wantPlay = false
    private var focus: AudioFocusRequest? = null
    private var failures = 0

    val playing get() = wantPlay && current != null
    private val position get() = if (prepared) player?.currentPosition ?: 0 else 0

    private val focusListener = AudioManager.OnAudioFocusChangeListener {
        if (it == AudioManager.AUDIOFOCUS_LOSS || it == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) pause()
    }

    /** Membaca daftar musik HP lewat MediaStore. */
    fun scan(ctx: Context): List<Map<String, Any>> {
        val found = mutableListOf<Track>()
        val columns = arrayOf(
            MediaStore.Audio.Media._ID, MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST, MediaStore.Audio.Media.DURATION,
        )
        ctx.contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, columns,
            "${MediaStore.Audio.Media.IS_MUSIC} != 0", null,
            "${MediaStore.Audio.Media.TITLE} COLLATE NOCASE",
        )?.use {
            while (it.moveToNext()) {
                val artist = it.getString(2)
                found += Track(
                    it.getLong(0),
                    it.getString(1) ?: "Tanpa judul",
                    if (artist == null || artist == MediaStore.UNKNOWN_STRING) "Tidak diketahui" else artist,
                    it.getInt(3),
                )
            }
        }
        tracks = found
        return found.map { mapOf("id" to it.id, "title" to it.title, "artist" to it.artist, "duration" to it.duration) }
    }

    fun play(ctx: Context, id: Long) {
        val track = tracks.firstOrNull { it.id == id } ?: return
        val context = ctx.applicationContext
        app = context
        if (session == null) session = newSession(context)
        release()
        current = track
        wantPlay = requestFocus(context)
        val p = MediaPlayer()
        player = p
        try {
            p.setAudioAttributes(attributes())
            p.setDataSource(context, ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id))
            p.setOnPreparedListener {
                prepared = true
                failures = 0
                if (wantPlay) it.start()
                publish()
            }
            p.setOnCompletionListener { if (repeatOne) resume() else next() }
            p.setOnErrorListener { _, _, _ ->
                skipBroken()
                true
            }
            p.prepareAsync()
        } catch (_: Exception) {
            skipBroken()
            return
        }
        // onChange terisi selama service hidup; jangan memulainya ulang dari latar belakang.
        if (onChange == null) {
            val service = Intent(context, MusicService::class.java)
            if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(service) else context.startService(service)
        }
        publish()
    }

    /** File rusak dilewati; berhenti setelah tiga kali gagal berturut-turut. */
    private fun skipBroken() {
        if (++failures >= 3) stop() else next()
    }

    fun toggle() = if (playing) pause() else resume()

    fun pause() {
        if (current == null) return
        wantPlay = false
        if (prepared) player?.pause()
        publish()
    }

    fun resume() {
        val context = app ?: return
        if (current == null || !requestFocus(context)) return
        wantPlay = true
        if (prepared) player?.start()
        publish()
    }

    fun next() = move(1)

    fun previous() = if (position > 3000) seek(0) else move(-1)

    private fun move(step: Int) {
        val context = app ?: return
        val size = tracks.size
        if (size == 0) return
        val at = tracks.indexOfFirst { it.id == current?.id }
        val to = if (shuffle && size > 1) {
            (tracks.indices - at).random()
        } else {
            ((at + step) % size + size) % size
        }
        play(context, tracks[to].id)
    }

    fun seek(ms: Int) {
        if (!prepared) return
        player?.seekTo(ms)
        publish()
    }

    fun stop() {
        val context = app ?: return
        release()
        current = null
        wantPlay = false
        abandonFocus(context)
        session?.release()
        session = null
        context.stopService(Intent(context, MusicService::class.java))
    }

    fun status(): Map<String, Any?> = mapOf(
        "id" to current?.id,
        "title" to current?.title,
        "artist" to current?.artist,
        "duration" to (current?.duration ?: 0),
        "position" to position,
        "playing" to playing,
        "shuffle" to shuffle,
        "repeat" to repeatOne,
    )

    private fun release() {
        prepared = false
        player?.release()
        player = null
    }

    private fun attributes() = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()

    @Suppress("DEPRECATION")
    private fun requestFocus(ctx: Context): Boolean {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val result = if (Build.VERSION.SDK_INT >= 26) {
            val request = focus ?: AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(attributes())
                .setOnAudioFocusChangeListener(focusListener)
                .build()
                .also { focus = it }
            am.requestAudioFocus(request)
        } else {
            am.requestAudioFocus(focusListener, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN)
        }
        return result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
    }

    @Suppress("DEPRECATION")
    private fun abandonFocus(ctx: Context) {
        val am = ctx.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT >= 26) focus?.let { am.abandonAudioFocusRequest(it) }
        else am.abandonAudioFocus(focusListener)
    }

    /** Sesi media: tombol headset, panel notifikasi, dan kartu musik tema ikut bisa mengendalikan. */
    private fun newSession(ctx: Context) = MediaSession(ctx, "FrostMusic").apply {
        setCallback(object : MediaSession.Callback() {
            override fun onPlay() = resume()
            override fun onPause() = pause()
            override fun onSkipToNext() = next()
            override fun onSkipToPrevious() {
                previous()
            }
            override fun onSeekTo(pos: Long) = seek(pos.toInt())
            override fun onStop() = stop()
        })
        isActive = true
    }

    private fun publish() {
        val track = current ?: return
        session?.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, track.title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, track.artist)
                .putLong(MediaMetadata.METADATA_KEY_DURATION, track.duration.toLong())
                .build(),
        )
        session?.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or PlaybackState.ACTION_PLAY_PAUSE or
                        PlaybackState.ACTION_SKIP_TO_NEXT or PlaybackState.ACTION_SKIP_TO_PREVIOUS or
                        PlaybackState.ACTION_SEEK_TO or PlaybackState.ACTION_STOP,
                )
                .setState(
                    if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                    position.toLong(),
                    if (playing) 1f else 0f,
                )
                .build(),
        )
        onChange?.invoke()
    }
}
