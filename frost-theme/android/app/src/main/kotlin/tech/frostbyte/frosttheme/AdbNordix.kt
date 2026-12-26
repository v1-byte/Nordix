package tech.frostbyte.frosttheme

import android.content.Context
import android.os.Build
import io.github.muntashirakon.adb.AbsAdbConnectionManager
import java.io.IOException
import java.security.PrivateKey
import java.security.cert.Certificate
import java.util.Timer
import java.util.concurrent.TimeUnit
import kotlin.concurrent.schedule

/** Klien ADB di dalam aplikasi, untuk tersambung ke adbd milik HP ini sendiri. */
class AdbNordix(ctx: Context) : AbsAdbConnectionManager() {
    private val kunci = AdbKunci.muat(ctx.noBackupFilesDir)

    init {
        setApi(Build.VERSION.SDK_INT)
        setTimeout(15, TimeUnit.SECONDS)
    }

    override fun getPrivateKey(): PrivateKey = kunci.first
    override fun getCertificate(): Certificate = kunci.second
    override fun getDeviceName(): String = "Nordix"

    /** Jalankan satu perintah shell, kembalikan keluarannya. */
    fun perintah(cmd: String): String {
        val stream = openStream("shell:$cmd 2>&1")
        val keluaran = StringBuilder()
        // Jangan menunggu selamanya bila adbd tidak menutup stream.
        val penjaga = Timer(true).apply { schedule(15_000L) { runCatching { stream.close() } } }
        try {
            val masukan = stream.openInputStream()
            val buf = ByteArray(4096)
            while (true) {
                val n = masukan.read(buf)
                if (n < 0) break
                keluaran.append(String(buf, 0, n))
            }
        } catch (_: IOException) {
            // Stream ditutup adbd setelah perintah selesai.
        } finally {
            penjaga.cancel()
            runCatching { stream.close() }
        }
        return keluaran.toString().trim()
    }
}
