package tech.frostbyte.frosttheme

import android.content.Context
import android.system.Os
import android.util.Log
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.zip.ZipInputStream

/**
 * Lingkungan Termux di dalam aplikasi ini (tanpa aplikasi Termux terpisah).
 *
 * Pilihan teknis: bootstrap Termux resmi dijalankan lewat proot dengan prefix
 * di-bind ke path aslinya, /data/data/com.termux/files/usr. Bootstrap resmi
 * tidak bisa dipindah ke package lain: shebang skrip, RUNPATH biner, dan repo
 * paket apt semuanya absolut ke prefix itu (ratusan file). Dengan bind,
 * path itu muncul di dalam proot sehingga `pkg`/apt resmi bekerja apa adanya.
 * Membangun ulang bootstrap ditolak karena butuh repo paket sendiri yang
 * harus dipelihara terus-menerus.
 *
 * Beda dengan tab Alpine: TIDAK memakai `proot -0` (root semu). `pkg`
 * menolak jalan sebagai root, jadi uid di sini adalah uid aplikasi apa
 * adanya. Tab Alpine tetap root semu untuk `apk`.
 *
 * Eksekusi biner guest lewat loader proot dari nativeLibraryDir, bukan
 * execve langsung dari folder data aplikasi, sehingga larangan Android 10+
 * (W^X) tidak kena. Lisensi: lihat docs/THIRD-PARTY-NOTICES.md.
 */
class TermuxEnv(private val ctx: Context) {
    private val base = File(ctx.filesDir, "termux-env")
    private val prefixDir = File(base, "prefix")
    private val homeDir = File(base, "home")
    private val cacheGuestDir = File(base, "cache")
    private val skeleton = File(base, "rootfs")
    private val tmp = File(ctx.cacheDir, "proot-tmp-termux")

    /** Path guest yang wajib sama persis dengan yang tertanam di bootstrap. */
    companion object {
        const val GUEST_PREFIX = "/data/data/com.termux/files/usr"
        const val GUEST_HOME = "/data/data/com.termux/files/home"
        const val GUEST_CACHE = "/data/data/com.termux/cache"
        const val BOOTSTRAP_URL =
            "https://github.com/termux/termux-packages/releases/download/bootstrap-2026.12.20-r1%2Bapt.android-7/bootstrap-aarch64.zip"
        const val BOOTSTRAP_SHA256 =
            "72825dd591bf09d412bc0f0f1f911c2971a121d9aa8c67e4651d4a595f651309"
        private const val TAG = "TermuxEnv"
    }

    fun isInstalled(): Boolean =
        File(prefixDir, "bin/bash").isFile && File(prefixDir, "bin/pkg").isFile

    fun paths(): Map<String, String> {
        tmp.mkdirs()
        ensureSkeleton()
        val lib = ctx.applicationInfo.nativeLibraryDir
        val sdcard = StorageAccess.sdcardHostPath(ctx)
        return mapOf(
            "proot" to "$lib/libproot.so",
            "loader" to "$lib/libproot_loader.so",
            "prefix" to prefixDir.absolutePath,
            "home" to homeDir.absolutePath,
            "cache" to cacheGuestDir.absolutePath,
            "rootfs" to skeleton.absolutePath,
            "tmp" to tmp.absolutePath,
            "guestPrefix" to GUEST_PREFIX,
            "guestHome" to GUEST_HOME,
            "guestCache" to GUEST_CACHE,
            // Penyimpanan HP bersama; kosong bila pengguna belum mengizinkan.
            "sdcardHost" to (sdcard ?: ""),
            "sdcardGuest" to if (sdcard != null) StorageAccess.GUEST_PATH else "",
            // Jembatan Termux:API (shim shell <-> aplikasi), di-bind ke /frost-api.
            "apiBridge" to StorageAccess.bridgeDir(ctx).absolutePath,
        )
    }

    /** Folder kosong di rootfs proot tempat bind tujuan dipasang. */
    private fun ensureSkeleton() {
        File(skeleton, "data/data/com.termux/files/usr").mkdirs()
        File(skeleton, "data/data/com.termux/files/home").mkdirs()
        File(skeleton, "data/data/com.termux/cache").mkdirs()
        File(skeleton, "tmp").mkdirs()
        // Folder tujuan bind /sdcard dan /frost-api di guest Termux.
        File(skeleton, "sdcard").mkdirs()
        File(skeleton, "frost-api").mkdirs()
        homeDir.mkdirs()
        cacheGuestDir.mkdirs()
        File(cacheGuestDir, "apt/archives").mkdirs()
    }

    /**
     * Tulis skrip profil Nordix ke prefix (sekali per versi). Tidak pernah
     * melempar: shell harus tetap bisa dibuka walau penulisan gagal.
     */
    @Synchronized
    fun prepareShell() {
        if (!isInstalled()) return
        try {
            // Shim Termux:API (clipboard/notifikasi/baterai) di $PREFIX/bin,
            // nama sama dengan Termux:API asli agar skrip pengguna langsung jalan.
            TermuxApiBridge.installShims(File(prefixDir, "bin"))
            val dest = File(prefixDir, "etc/profile.d/99-nordix.sh")
            val body = """
                # Nordix (Frost Theme) - tab Termux. Dibuat ulang oleh aplikasi.
                if [ ! -f "${'$'}HOME/.nordix-termux-ready" ]; then
                  echo "Frost Termux: jalankan 'pkg update' lalu 'pkg install python' untuk mulai."
                fi
                alias ll='ls -la'
            """.trimIndent() + "\n"
            dest.parentFile?.mkdirs()
            if (!dest.isFile || dest.readText() != body) dest.writeText(body)
        } catch (e: Exception) {
            Log.w(TAG, "Penyiapan shell Termux gagal", e)
        }
    }

    /**
     * Pasang bootstrap Termux resmi. @return pesan status.
     * Kegagalan dilempar sebagai exception agar Dart menampilkannya sebagai
     * galat dan pengguna bisa mengulang (mis. setelah internet tersambung).
     */
    @Synchronized
    fun install(): String {
        if (isInstalled()) return "Termux sudah terpasang di ${prefixDir.absolutePath}"
        if (!base.exists() && !base.mkdirs()) {
            throw IllegalStateException("Direktori Termux tidak dapat dibuat: ${base.absolutePath}")
        }
        tmp.mkdirs()
        val zip = File(ctx.cacheDir, "termux-bootstrap.zip")
        val stage = File(base, ".prefix.staging-${System.nanoTime()}")
        try {
            downloadWithProgress(BOOTSTRAP_URL, zip)

            val actual = sha256(zip)
            if (!actual.equals(BOOTSTRAP_SHA256, ignoreCase = true)) {
                throw IllegalStateException(
                    "SHA-256 bootstrap Termux tidak cocok!\nDiharapkan: $BOOTSTRAP_SHA256\nDidapat  : $actual"
                )
            }

            if (!stage.mkdir()) {
                throw IllegalStateException("Direktori staging Termux tidak dapat dibuat: ${stage.absolutePath}")
            }
            extractBootstrap(zip, stage)
            if (!File(stage, "bin/bash").isFile || !File(stage, "bin/pkg").isFile) {
                throw IllegalStateException("Bootstrap hasil ekstraksi tidak valid: bin/bash atau bin/pkg tidak ditemukan.")
            }
            applySymlinks(stage)
            File(stage, "tmp").mkdirs()
            File(stage, ".frost-termux").writeText("termux\n")

            // Stage dan tujuan satu filesystem; rename menjaga prefix lama
            // (bila ada sisa gagal) sampai yang baru benar-benar valid.
            val hadExisting = prefixDir.exists()
            val backup = File(base, ".prefix.backup-${System.nanoTime()}")
            if (hadExisting && !prefixDir.renameTo(backup)) {
                throw IllegalStateException("Prefix Termux lama tidak dapat dipindahkan; instalasi dibatalkan.")
            }
            if (!stage.renameTo(prefixDir)) {
                if (hadExisting) backup.renameTo(prefixDir)
                throw IllegalStateException("Prefix Termux baru tidak dapat diaktifkan.")
            }
            if (hadExisting) {
                try {
                    if (!backup.deleteRecursively()) Log.w(TAG, "Sisa prefix lama tertinggal di ${backup.absolutePath}")
                } catch (e: Exception) {
                    Log.w(TAG, "Prefix lama tidak dapat dibersihkan", e)
                }
            }
            homeDir.mkdirs()
            cacheGuestDir.mkdirs()
            prepareShell()
            return "Termux terpasang di ${prefixDir.absolutePath}"
        } catch (e: InterruptedException) {
            Thread.currentThread().interrupt()
            Log.e(TAG, "Instalasi Termux dibatalkan", e)
            throw IllegalStateException("Instalasi Termux dibatalkan. Coba lagi.")
        } catch (e: Exception) {
            Log.e(TAG, "Instalasi Termux gagal", e)
            throw IllegalStateException("Instalasi Termux gagal: ${e.localizedMessage ?: e.javaClass.simpleName}")
        } finally {
            try {
                if (zip.exists() && !zip.delete()) Log.w(TAG, "Arsip bootstrap tertinggal di ${zip.absolutePath}")
            } catch (e: Exception) {
                Log.w(TAG, "Arsip bootstrap tidak dapat dibersihkan", e)
            }
            try {
                if (stage.exists() && !stage.deleteRecursively()) Log.w(TAG, "Staging Termux tertinggal di ${stage.absolutePath}")
            } catch (e: Exception) {
                Log.w(TAG, "Staging Termux tidak dapat dibersihkan", e)
            }
        }
    }

    /** Hapus seluruh lingkungan Termux (prefix, home, cache). */
    fun wipe(): String =
        if (base.exists()) {
            base.deleteRecursively()
            "Lingkungan Termux dihapus."
        } else {
            "Lingkungan Termux tidak ditemukan."
        }

    /**
     * Ekstrak zip bootstrap. Entri symlink tidak ada di zip resmi (dinyatakan
     * lewat SYMLINKS.txt), jadi di sini hanya file/direktori biasa dibuat.
     * Path traversal ditolak.
     */
    private fun extractBootstrap(zipFile: File, dest: File) {
        val destCanon = dest.canonicalPath
        ZipInputStream(FileInputStream(zipFile)).use { zis ->
            var entry = zis.nextEntry
            while (entry != null) {
                val out = File(dest, entry.name)
                val outCanon = out.canonicalPath
                if (!outCanon.startsWith(destCanon + File.separator) && outCanon != destCanon) {
                    throw IllegalStateException("Entri bootstrap tidak aman: ${entry.name}")
                }
                if (entry.isDirectory) {
                    out.mkdirs()
                } else {
                    out.parentFile?.mkdirs()
                    FileOutputStream(out).use { fos -> zis.copyTo(fos) }
                    // ZipInputStream tidak membawa bit izin Unix; semua berkas
                    // prefix dibuat executable agar biner, skrip, metode apt
                    // (lib/apt/methods/), dan helper libexec bisa dijalankan.
                    // File data ikut executable tidak berbahaya di dalam proot.
                    out.setExecutable(true, false)
                }
                zis.closeEntry()
                entry = zis.nextEntry
            }
        }
    }

    /**
     * Buat symlink sesuai SYMLINKS.txt bootstrap (format: target←./path).
     * Target boleh relatif (mis. `dash`) atau absolut ke prefix guest;
     * keduanya dipertahankan apa adanya karena di dalam proot path absolut
     * itu benar.
     */
    private fun applySymlinks(root: File) {
        val list = File(root, "SYMLINKS.txt")
        if (!list.isFile) return
        var made = 0
        list.readLines().forEach { line ->
            val sep = line.indexOf('←')
            if (sep < 0) return@forEach
            val target = line.substring(0, sep).trim()
            var rel = line.substring(sep + 1).trim()
            if (rel.startsWith("./")) rel = rel.substring(2)
            if (rel.isEmpty() || rel.startsWith("/")) return@forEach
            val dest = File(root, rel)
            // Tolak path yang keluar dari root.
            if (!dest.canonicalPath.startsWith(root.canonicalPath + File.separator)) return@forEach
            dest.parentFile?.mkdirs()
            // Lewati bila sudah ada (berkas biasa atau symlink apa pun):
            // exists() false untuk symlink rusak, jadi lstat ikut dicek —
            // tapi lstat melempar bila belum ada, jadi hanya bila exists()
            // atau parent baru saja... aman: coba lstat dalam try terpisah.
            val alreadyThere = dest.exists() || try {
                Os.lstat(dest.absolutePath).st_mode and 0xA000 != 0
            } catch (_: Exception) {
                false
            }
            if (alreadyThere) return@forEach
            try {
                Os.symlink(target, dest.absolutePath)
                made++
            } catch (e: Exception) {
                Log.w(TAG, "Symlink gagal dibuat: $rel -> $target", e)
            }
        }
        Log.i(TAG, "Symlink bootstrap dibuat: $made")
    }

    private fun downloadWithProgress(urlStr: String, dest: File) {
        val conn = URL(urlStr).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 30_000
            conn.readTimeout = 120_000
            conn.instanceFollowRedirects = true
            conn.connect()
            if (conn.responseCode !in 200..299) {
                throw IllegalStateException("Unduhan bootstrap gagal: HTTP ${conn.responseCode}")
            }
            val total = conn.contentLengthLong
            var downloaded = 0L
            var lastLog = 0L
            conn.inputStream.use { input ->
                dest.outputStream().use { output ->
                    val buf = ByteArray(64 * 1024)
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        if (n == 0) continue
                        output.write(buf, 0, n)
                        downloaded += n
                        if (downloaded - lastLog >= 2 * 1024 * 1024) {
                            lastLog = downloaded
                            val pct = if (total > 0) (downloaded * 100 / total) else -1
                            Log.i(
                                TAG,
                                "Download bootstrap Termux: ${downloaded / 1024 / 1024} MB" +
                                    if (pct >= 0) " ($pct%)" else ""
                            )
                        }
                    }
                }
            }
            Log.i(TAG, "Download bootstrap Termux selesai: ${downloaded / 1024 / 1024} MB")
        } finally {
            conn.disconnect()
        }
    }

    private fun sha256(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        FileInputStream(file).use { fis ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = fis.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }
}
