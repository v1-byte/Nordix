package tech.frostbyte.frosttheme

import android.Manifest
import android.annotation.TargetApi
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.app.Service
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import io.github.muntashirakon.adb.android.AdbMdns
import kotlin.concurrent.thread

/**
 * Aktivasi sekali jalan tanpa komputer: pairing Debugging nirkabel ke HP ini sendiri, lalu `pm grant`.
 * Kode 6 digit diketik lewat notifikasi, karena dialog pairing tertutup bila pindah aplikasi.
 */
@TargetApi(31)
class AktivasiService : Service() {
    private val utama = Handler(Looper.getMainLooper())
    private var mdns: AdbMdns? = null
    private var warna = 0
    private var sibuk = false

    @Volatile
    private var port = -1

    private val batasWaktu = Runnable { selesai("Waktu aktivasi habis. Buka Nordix dan mulai lagi.") }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            MULAI -> mulai(intent.getIntExtra(WARNA, 0))
            KODE -> terimaKode(intent)
            else -> selesai(null)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        utama.removeCallbacks(batasWaktu)
        mdns?.stop()
        mdns = null
        super.onDestroy()
    }

    private fun mulai(warnaTema: Int) {
        warna = warnaTema
        notifikasi().createNotificationChannel(
            NotificationChannel(KANAL, "Aktivasi warna sistem", NotificationManager.IMPORTANCE_HIGH),
        )
        startForeground(ID, formulir(MENUNGGU), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        if (mdns == null) {
            mdns = AdbMdns(this, AdbMdns.SERVICE_TYPE_TLS_PAIRING) { _, ditemukan ->
                utama.post {
                    port = ditemukan
                    if (mdns != null && !sibuk) {
                        tampilkan(formulir(if (ditemukan > 0) "Dialog ditemukan. Kirim 6 digit kodenya di sini." else MENUNGGU))
                    }
                }
            }.also { it.start() }
        }
        utama.removeCallbacks(batasWaktu)
        utama.postDelayed(batasWaktu, 5 * 60_000L)
    }

    private fun terimaKode(intent: Intent) {
        if (sibuk) return
        if (mdns == null) return selesai("Sesi aktivasi berakhir. Buka Nordix dan mulai lagi.")
        val kode = RemoteInput.getResultsFromIntent(intent)?.getCharSequence(KODE)
            ?.toString()?.filter { it.isDigit() }.orEmpty()
        val tujuan = port
        if (kode.length != 6) return tampilkan(formulir("Kode harus 6 digit. Coba lagi."))
        if (tujuan <= 0) return tampilkan(formulir("Dialog kode belum terlihat. Biarkan dialog terbuka, lalu kirim lagi."))
        sibuk = true
        notifikasi().cancel(ID_HASIL)
        tampilkan(dasar("Menyambungkan...").build())
        thread { aktifkan(tujuan, kode) }
    }

    private fun aktifkan(tujuan: Int, kode: String) {
        var adb: AdbNordix? = null
        var berhasil = false
        val pesan = try {
            val klien = AdbNordix(this).also { adb = it }
            klien.pair("127.0.0.1", tujuan, kode)
            check(klien.connectTls(this, 15_000L)) { "Tidak bisa tersambung ke Debugging nirkabel." }
            val izin = Manifest.permission.WRITE_SECURE_SETTINGS
            val keluaran = klien.perintah("pm grant $packageName $izin")
            check(checkSelfPermission(izin) == PackageManager.PERMISSION_GRANTED) {
                "Izin ditolak. Di Realme, aktifkan \"Disable permission monitoring\". ${keluaran.take(150)}"
            }
            berhasil = true
            if (warna != 0 && TemaSistem.terapkan(this, warna)) {
                "Berhasil, warna tema sudah diterapkan. Debugging nirkabel boleh dimatikan."
            } else {
                "Berhasil diaktifkan. Buka Nordix lalu tekan Terapkan."
            }
        } catch (e: Throwable) {
            "Gagal: ${e.message ?: e.javaClass.simpleName}. Buka dialog kode baru lalu coba lagi."
        } finally {
            runCatching { adb?.disconnect() }
        }
        utama.post {
            sibuk = false
            // Sesi bisa sudah dibatalkan selagi menyambung.
            if (mdns == null) return@post
            if (berhasil) {
                selesai(pesan)
            } else {
                // Galat di notifikasi terpisah, agar tidak tertimpa status pencarian dialog.
                laporkan(pesan)
                tampilkan(formulir(MENUNGGU))
            }
        }
    }

    private fun selesai(pesan: String?) {
        utama.removeCallbacks(batasWaktu)
        mdns?.stop()
        mdns = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        if (pesan != null) laporkan(pesan)
        stopSelf()
    }

    private fun laporkan(pesan: String) =
        notifikasi().notify(ID_HASIL, dasar(pesan).setOngoing(false).setAutoCancel(true).build())

    private fun notifikasi() = getSystemService(NotificationManager::class.java)

    private fun tampilkan(n: Notification) = notifikasi().notify(ID, n)

    private fun dasar(teks: String) = Notification.Builder(this, KANAL)
        .setSmallIcon(R.drawable.ic_frost_tile)
        .setContentTitle("Aktifkan warna sistem")
        .setContentText(teks)
        .setStyle(Notification.BigTextStyle().bigText(teks))
        .setOngoing(true)

    private fun aksi(kodeMinta: Int, nama: String, bendera: Int) = PendingIntent.getService(
        this, kodeMinta, Intent(this, AktivasiService::class.java).setAction(nama),
        PendingIntent.FLAG_UPDATE_CURRENT or bendera,
    )

    private fun formulir(teks: String): Notification {
        // RemoteInput butuh PendingIntent yang mutable.
        val kirim = Notification.Action.Builder(null, "Masukkan kode", aksi(1, KODE, PendingIntent.FLAG_MUTABLE))
            .addRemoteInput(RemoteInput.Builder(KODE).setLabel("6 digit kode").build())
            .build()
        val batal = Notification.Action.Builder(null, "Batal", aksi(2, BATAL, PendingIntent.FLAG_IMMUTABLE)).build()
        return dasar(teks).addAction(kirim).addAction(batal).build()
    }

    companion object {
        const val MULAI = "tech.frostbyte.frosttheme.AKTIVASI_MULAI"
        const val WARNA = "warna"
        private const val KODE = "tech.frostbyte.frosttheme.AKTIVASI_KODE"
        private const val BATAL = "tech.frostbyte.frosttheme.AKTIVASI_BATAL"
        private const val KANAL = "aktivasi_sistem"
        private const val MENUNGGU = "Buka \"Sambungkan perangkat dengan kode penyambungan\" di Debugging nirkabel."
        private const val ID = 7101
        private const val ID_HASIL = 7102
    }
}
