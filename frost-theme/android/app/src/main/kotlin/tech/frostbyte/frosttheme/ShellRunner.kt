package tech.frostbyte.frosttheme

import android.content.pm.PackageManager
import rikka.shizuku.Shizuku
import java.lang.reflect.InvocationTargetException
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * Menjalankan perintah sebagai shell (uid 2000) atau root (tergantung cara Shizuku dimulai).
 * Shizuku.newProcess bersifat private sejak API 13.x; pendekatan jangka panjang yang benar
 * adalah UserService (AIDL). Refleksi di bawah hanya untuk kerangka awal.
 * Build rilis: R8 harus mempertahankan kelas ini, lihat docs/OVERLAY-TEST.md.
 * TODO: pindahkan ke Shizuku UserService.
 */
object ShellRunner {
    data class Result(val code: Int, val out: String, val err: String) {
        val ok: Boolean get() = code == 0

        /** Satu baris ringkas untuk laporan galat. */
        fun brief(): String {
            val text = err.ifBlank { out }.trim().lineSequence().firstOrNull().orEmpty().take(160)
            return if (text.isEmpty()) "kode=$code" else "kode=$code, $text"
        }
    }

    private const val TIMEOUT_SECONDS = 20L

    fun run(cmd: String): Result {
        check(Shizuku.pingBinder()) { "Shizuku tidak aktif. Mulai Shizuku dulu." }
        check(Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED) {
            "Izin Shizuku belum diberikan ke Frost Theme."
        }

        val process = try {
            val m = Shizuku::class.java.getDeclaredMethod(
                "newProcess", Array<String>::class.java, Array<String>::class.java, String::class.java
            ).apply { isAccessible = true }
            m.invoke(null, arrayOf("sh", "-c", cmd), null, null) as Process
        } catch (e: NoSuchMethodException) {
            throw IllegalStateException("Shizuku.newProcess tidak ditemukan; versi Shizuku API berubah.", e)
        } catch (e: InvocationTargetException) {
            throw IllegalStateException(e.targetException?.message ?: "Shizuku.newProcess gagal", e.targetException)
        }

        // stdout dan stderr dibaca bersamaan agar buffer pipa tidak penuh lalu macet.
        val out = StringBuilder()
        val err = StringBuilder()
        val tOut = thread(isDaemon = true) { out.append(process.inputStream.bufferedReader().readText()) }
        val tErr = thread(isDaemon = true) { err.append(process.errorStream.bufferedReader().readText()) }

        if (!process.waitFor(TIMEOUT_SECONDS, TimeUnit.SECONDS)) {
            process.destroy()
            tOut.join(1000); tErr.join(1000)
            return Result(124, out.toString(), "timeout setelah ${TIMEOUT_SECONDS}s: $cmd")
        }
        tOut.join(2000); tErr.join(2000)
        return Result(process.exitValue(), out.toString(), err.toString())
    }
}
