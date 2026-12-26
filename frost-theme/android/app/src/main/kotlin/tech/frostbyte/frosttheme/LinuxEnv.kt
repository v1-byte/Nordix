package tech.frostbyte.frosttheme

import android.content.Context
import android.util.Log
import java.io.File
import java.io.FileInputStream
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Lingkungan Linux via proot.
 * - proot dikemas sebagai jniLibs/arm64-v8a/libproot.so dan libproot_loader.so
 *   supaya bisa dieksekusi dari nativeLibraryDir (Android 10+ melarang exec dari filesDir).
 * - Rootfs diunduh saat pertama dipakai agar APK tidak membengkak.
 *
 * Fitur yang ditambahkan:
 * - Verifikasi SHA-256 sebelum rootfs dipasang
 * - Progress unduhan (log tiap ~2 MB)
 * - Pilihan distro: Alpine (default), Ubuntu, Debian — semua root semu proot
 * - Wipe rootfs
 * - Akses /sdcard lewat bind (hanya bila izin penyimpanan diberikan)
 */
class LinuxEnv(private val ctx: Context) {
    private val rootfsBase = File(ctx.filesDir, "rootfs")
    private val tmp = File(ctx.cacheDir, "proot-tmp")
    private val prefs = ctx.getSharedPreferences("nordix-linux", Context.MODE_PRIVATE)

    /** Distro aktif (default alpine). */
    @Volatile
    var currentDistro: String = prefs.getString("distro", "alpine") ?: "alpine"
        private set

    private fun rootfsDir(distro: String = currentDistro): File =
        File(rootfsBase, distro)

    fun paths(): Map<String, String> {
        tmp.mkdirs()
        val lib = ctx.applicationInfo.nativeLibraryDir
        val rf = rootfsDir()
        val sdcard = sdcardGuestPath()
        val info = DISTROS[currentDistro]
        return mapOf(
            "proot" to "$lib/libproot.so",
            "loader" to "$lib/libproot_loader.so",
            "rootfs" to rf.absolutePath,
            "tmp" to tmp.absolutePath,
            "distro" to currentDistro,
            "distroName" to (info?.name ?: currentDistro),
            "sdcardHost" to (sdcard?.first ?: ""),
            "sdcardGuest" to (sdcard?.second ?: ""),
            // Jembatan Termux:API (shim shell <-> aplikasi), di-bind ke /frost-api.
            "apiBridge" to StorageAccess.bridgeDir(ctx).absolutePath,
        )
    }

    /**
     * Path host/guest untuk penyimpanan bersama (lihat [StorageAccess]).
     * Hanya di-bind bila pengguna mengaktifkan "Akses /sdcard" di menu
     * terminal; Dart menambahkannya ke argumen proot hanya bila ada isinya.
     */
    fun sdcardGuestPath(): Pair<String, String>? =
        StorageAccess.sdcardHostPath(ctx)?.let { it to StorageAccess.GUEST_PATH }

    /** Daftar distro yang dikenal (kunci -> nama tampil). */
    fun distroNames(): Map<String, String> = DISTROS.mapValues { it.value.name }

    /** Distro aktif saat ini (kunci), untuk dibaca Dart lewat channel. */
    fun getDistro(): String = currentDistro

    /** Pilih distro aktif dan simpan; tidak memasang apa pun. */
    fun setDistro(distro: String): String {
        val info = DISTROS[distro]
            ?: throw IllegalStateException("Distro tidak dikenal: $distro. Tersedia: ${DISTROS.keys.joinToString()}")
        currentDistro = distro
        prefs.edit().putString("distro", distro).apply()
        return "${info.name} dipilih."
    }

    /**
     * Pasang skrip penyiapan terminal ke rootfs. Dipanggil sebelum shell dimulai, jadi rootfs
     * lama pun ikut diperbarui. Tidak pernah melempar: shell harus tetap bisa dibuka.
     */
    @Synchronized
    fun prepareShell() {
        if (!isInstalled()) return
        val root = rootfsDir()
        try {
            syncAsset("scripts/setup-terminal.sh", File(root, "usr/local/bin/nordix-setup"), true)
            syncAsset("scripts/profile-nordix.sh", File(root, "etc/profile.d/nordix.sh"), false)
            // Jangan menimpa sudo asli bila pengguna memasangnya sendiri.
            val shim = File(root, "usr/local/bin/sudo")
            if (!File(root, "usr/bin/sudo").exists()) {
                syncAsset("scripts/sudo.sh", shim, true)
            } else if (shim.isFile && "nordix-sudo-shim" in shim.readText()) {
                shim.delete()
            }
            // Untuk Ubuntu/Debian: pastikan resolv.conf dan /etc/hosts wajar.
            val resolv = File(root, "etc/resolv.conf")
            if (!resolv.isFile || resolv.length() == 0L) {
                resolv.parentFile?.mkdirs()
                resolv.writeText("nameserver 1.1.1.1\nnameserver 8.8.8.8\n")
            }
            // Shim Termux:API (clipboard/notifikasi/baterai) untuk shell.
            // Di Alpine/Ubuntu/Debian nama perintahnya sama dengan Termux:API
            // asli agar skrip pengguna bisa dipakai apa adanya.
            TermuxApiBridge.installShims(File(root, "usr/local/bin"))
            // Alpine minirootfs tidak selalu membawa /etc/apk/repositories yang
            // benar; pastikan repo resmi ada supaya `apk update` langsung jalan.
            if (currentDistro == "alpine") {
                val repos = File(root, "etc/apk/repositories")
                val expected = "https://dl-cdn.alpinelinux.org/alpine/v3.20/main\n" +
                    "https://dl-cdn.alpinelinux.org/alpine/v3.20/community\n"
                if (!repos.isFile || repos.readText() != expected) {
                    repos.parentFile?.mkdirs()
                    repos.writeText(expected)
                }
            }
        } catch (e: Exception) {
            Log.w("LinuxEnv", "Penyiapan shell gagal", e)
        }
    }

    /** Salin aset bila isinya berbeda (tidak menulis ulang skrip yang mungkin sedang dibaca). */
    private fun syncAsset(asset: String, dest: File, executable: Boolean) {
        val data = ctx.assets.open(asset).use { it.readBytes() }
        dest.parentFile?.mkdirs()
        if (!dest.isFile || !dest.readBytes().contentEquals(data)) dest.writeBytes(data)
        if (executable) dest.setExecutable(true, false)
    }

    fun isInstalled(distro: String = currentDistro): Boolean =
        hasShell(rootfsDir(distro))

    /**
     * bin/sh di Alpine adalah symlink absolut ke /bin/busybox. isFile/exists()
     * mengikutinya ke sistem Android, bukan ke dalam rootfs, sehingga hasilnya false.
     * Karena itu bin/busybox ikut diterima.
     */
    private fun hasShell(root: File): Boolean =
        File(root, "bin/sh").isFile || File(root, "bin/busybox").isFile

    /**
     * Install rootfs.
     * @param distro "alpine" (default)
     * @return pesan status
     */
    @Synchronized
    fun install(distro: String = "alpine"): String {
        // Kegagalan dilempar sebagai exception (bukan teks biasa) supaya Dart menampilkannya sebagai galat.
        val info = DISTROS[distro]
            ?: throw IllegalStateException("Distro tidak dikenal: $distro. Tersedia: ${DISTROS.keys.joinToString()}")
        if (!info.sha256.matches(Regex("[0-9a-fA-F]{64}"))) {
            throw IllegalStateException("Checksum SHA-256 tidak tersedia atau tidak valid untuk ${info.name}; instalasi dibatalkan.")
        }
        if (!rootfsBase.exists() && !rootfsBase.mkdirs()) {
            throw IllegalStateException("Direktori rootfs tidak dapat dibuat: ${rootfsBase.absolutePath}")
        }
        tmp.mkdirs()

        val rootfs = rootfsDir(distro)
        val suffix = System.nanoTime()
        val stage = File(rootfsBase, ".$distro.staging-$suffix")
        val backup = File(rootfsBase, ".$distro.backup-$suffix")
        val tar = File(ctx.cacheDir, "rootfs-$distro.tar.gz")
        try {
            // Pakai arsip di dalam APK; unduh hanya bila build tidak menyertakannya.
            if (!copyBundled(distro, tar)) downloadWithProgress(info.url, tar)

            // Verifikasi checksum wajib sebelum arsip diekstrak atau rootfs disentuh.
            val actual = sha256(tar)
            if (!actual.equals(info.sha256, ignoreCase = true)) {
                throw IllegalStateException("SHA-256 tidak cocok!\nDiharapkan: ${info.sha256}\nDidapat  : $actual")
            }

            if (!stage.mkdir()) {
                throw IllegalStateException("Direktori staging rootfs tidak dapat dibuat: ${stage.absolutePath}")
            }
            val p = ProcessBuilder("tar", "-xzf", tar.absolutePath, "-C", stage.absolutePath)
                .redirectErrorStream(true)
                .start()
            val log = p.inputStream.bufferedReader().use { it.readText() }
            if (p.waitFor() != 0) {
                throw IllegalStateException("Ekstrak gagal: $log")
            }
            if (!hasShell(stage)) {
                throw IllegalStateException("Rootfs hasil ekstraksi tidak valid: bin/sh tidak ditemukan.")
            }

            // Siapkan konfigurasi sebelum rootfs aktif diganti.
            File(stage, "etc/resolv.conf").writeText(
                "nameserver 1.1.1.1\nnameserver 8.8.8.8\n"
            )
            File(stage, ".frost-distro").writeText(distro)

            // Stage dan tujuan berada di filesystem yang sama; rename mempertahankan
            // rootfs lama sebagai backup sampai staging berhasil menjadi rootfs aktif.
            val hadExistingRootfs = rootfs.exists()
            if (hadExistingRootfs && !rootfs.renameTo(backup)) {
                throw IllegalStateException("Rootfs lama tidak dapat dipindahkan; instalasi dibatalkan.")
            }
            if (!stage.renameTo(rootfs)) {
                if (hadExistingRootfs && backup.renameTo(rootfs)) {
                    throw IllegalStateException("Rootfs baru tidak dapat diaktifkan; rootfs lama berhasil dipulihkan.")
                }
                throw IllegalStateException(
                    if (hadExistingRootfs) {
                        "Rootfs baru tidak dapat diaktifkan dan pemulihan otomatis gagal; backup tersimpan di ${backup.absolutePath}."
                    } else {
                        "Rootfs baru tidak dapat diaktifkan."
                    }
                )
            }

            currentDistro = distro
            prefs.edit().putString("distro", distro).apply()
            if (hadExistingRootfs) {
                try {
                    if (!backup.deleteRecursively()) {
                        Log.w("LinuxEnv", "Rootfs lama tertinggal di ${backup.absolutePath}")
                    }
                } catch (e: Exception) {
                    Log.w("LinuxEnv", "Rootfs lama tidak dapat dibersihkan di ${backup.absolutePath}", e)
                }
            }
            return "${info.name} terpasang di ${rootfs.absolutePath}"
        } catch (e: InterruptedException) {
            Thread.currentThread().interrupt()
            restoreRootfsBackup(rootfs, backup)
            Log.e("LinuxEnv", "Instalasi rootfs dibatalkan untuk $distro", e)
            throw IllegalStateException("Instalasi rootfs dibatalkan. Coba lagi.")
        } catch (e: Exception) {
            restoreRootfsBackup(rootfs, backup)
            Log.e("LinuxEnv", "Instalasi rootfs gagal untuk $distro", e)
            throw IllegalStateException("Instalasi rootfs gagal: ${e.localizedMessage ?: e.javaClass.simpleName}")
        } finally {
            try {
                if (tar.exists() && !tar.delete()) Log.w("LinuxEnv", "Arsip sementara tertinggal di ${tar.absolutePath}")
            } catch (e: Exception) {
                Log.w("LinuxEnv", "Arsip sementara tidak dapat dibersihkan", e)
            }
            try {
                if (stage.exists() && !stage.deleteRecursively()) Log.w("LinuxEnv", "Staging rootfs tertinggal di ${stage.absolutePath}")
            } catch (e: Exception) {
                Log.w("LinuxEnv", "Staging rootfs tidak dapat dibersihkan", e)
            }
        }
    }

    private fun restoreRootfsBackup(rootfs: File, backup: File) {
        if (!backup.exists() || rootfs.exists()) return
        try {
            if (!backup.renameTo(rootfs)) {
                Log.e("LinuxEnv", "Rootfs lama tidak dapat dipulihkan; backup tersimpan di ${backup.absolutePath}")
            }
        } catch (e: Exception) {
            Log.e("LinuxEnv", "Pemulihan rootfs lama gagal; backup tersimpan di ${backup.absolutePath}", e)
        }
    }

    /** Hapus rootfs distro tertentu (atau yang aktif). */
    fun wipe(distro: String = currentDistro): String {
        val dir = rootfsDir(distro)
        return if (dir.exists()) {
            dir.deleteRecursively()
            "Rootfs $distro dihapus."
        } else {
            "Rootfs $distro tidak ditemukan."
        }
    }

    private fun copyBundled(distro: String, dest: File): Boolean = try {
        ctx.assets.open("$distro-rootfs.bin").use { input ->
            dest.outputStream().use { input.copyTo(it) }
        }
        true
    } catch (e: java.io.FileNotFoundException) {
        false
    }

    private fun downloadWithProgress(urlStr: String, dest: File) {
        val conn = URL(urlStr).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 30_000
            conn.readTimeout = 120_000
            conn.instanceFollowRedirects = true
            conn.connect()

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
                                "LinuxEnv",
                                "Download rootfs: ${downloaded / 1024 / 1024} MB" +
                                    if (pct >= 0) " ($pct%)" else ""
                            )
                        }
                    }
                }
            }
            Log.i("LinuxEnv", "Download selesai: ${downloaded / 1024 / 1024} MB")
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

    data class DistroInfo(
        val name: String,
        val url: String,
        val sha256: String,
    )

    companion object {
        private val DISTROS = mapOf(
            "alpine" to DistroInfo(
                name = "Alpine Linux 3.20",
                url = "https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64/alpine-minirootfs-3.20.3-aarch64.tar.gz",
                // SHA-256 resmi: https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64/alpine-minirootfs-3.20.3-aarch64.tar.gz.sha256
                sha256 = "041fa34a81788242df9e78fa69b97ab45b8ec47ddbf88864755610414a7bf3de"
            ),
            "ubuntu" to DistroInfo(
                name = "Ubuntu 24.04 (base)",
                // ubuntu-base resmi arm64; SHA256SUMS di folder yang sama.
                url = "https://cdimages.ubuntu.com/ubuntu-base/releases/24.04/release/ubuntu-base-24.04.5-base-arm64.tar.gz",
                sha256 = "a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2"
            ),
            "debian" to DistroInfo(
                name = "Debian 12 (rootfs Nordix)",
                // Debian tidak menerbitkan tarball rootfs siap pakai; berkas ini
                // dibuat dari debootstrap resmi lalu di-host di rilis repo ini
                // (lihat tool/build-debian-rootfs.sh). SHA diperbarui tiap rilis.
                url = "https://github.com/v1-byte/Nordix/releases/download/rootfs-v1/debian-rootfs-arm64.tar.gz",
                sha256 = "4b660eb660df2dc9189ad787a2dab196f7a70124e1698e02fb12aadaa55e328d"
            ),
        )
    }
}
