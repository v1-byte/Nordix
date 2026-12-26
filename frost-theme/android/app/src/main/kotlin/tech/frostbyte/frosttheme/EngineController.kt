package tech.frostbyte.frosttheme

import android.content.Context
import android.util.Log
import java.io.File
import java.net.InetSocketAddress
import java.net.Socket

/**
 * Jembatan ringan ke kemampuan engine Nordix (VNC, status, script).
 * Tidak memakai Service penuh com.linuxphone.os agar tidak bentrok package/Flutter.
 * Script disalin dari assets/scripts ke rootfs saat dibutuhkan.
 */
class EngineController(private val ctx: Context, private val linux: LinuxEnv) {

    fun status(): Map<String, Any> {
        val paths = linux.paths()
        val rootfs = paths["rootfs"] ?: ""
        val proot = paths["proot"] ?: ""
        val loader = paths["loader"] ?: ""

        val prootOk = File(proot).exists() && File(loader).exists()
        val rootfsOk = linux.isInstalled()
        val vnc = isPortOpen("127.0.0.1", 5901)
        var ssh = false
        for (port in listOf(22, 2222, 8022)) {
            if (isPortOpen("127.0.0.1", port)) {
                ssh = true
                break
            }
        }

        var bridgeFiles = 0
        if (rootfsOk) {
            val runDir = File(rootfs, "run")
            for (name in listOf("android-wifi", "android-bluetooth", "android-kernel", "android-network")) {
                if (File(runDir, name).exists()) bridgeFiles++
            }
        }

        return mapOf(
            "prootOk" to prootOk,
            "rootfsInstalled" to rootfsOk,
            "vnc" to vnc,
            "ssh" to ssh,
            "bridgeFiles" to bridgeFiles,
            "distro" to (paths["distro"] ?: "alpine"),
            "rootfsPath" to rootfs,
        )
    }

    /**
     * Pastikan script engine ada di rootfs /opt/nordix/scripts
     * dan jalankan ensure-vnc (butuh rootfs + proot sudah siap).
     * @param password jika tidak kosong, di-set sebagai env VNC_PASS agar sinkron dengan app.
     *
     * Skrip menjalankan daemon (vncserver/sshd) sehingga proses tidak pernah "selesai" menurut proot.
     * Karena itu dijalankan terlepas, keluarannya ke berkas log, dan kesiapan dinilai dari port.
     */
    fun ensureVnc(password: String? = null): String {
        requireRootfs()
        syncScripts()
        return launch("vnc", "bash /opt/nordix/scripts/ensure-vnc.sh", password, 60) { isPortOpen("127.0.0.1", 5901) }
    }

    fun startDesktop(password: String? = null): String = ensureVnc(password)

    /** Memasang paket desktop. Selesai dinilai dari kode keluar (ready selalu false). */
    fun setupDesktop(): String {
        requireRootfs()
        syncScripts()
        return launch("setup", "bash /opt/nordix/scripts/setup-desktop.sh", null, 1800) { false }
    }

    fun ensureSsh(): String {
        requireRootfs()
        syncScripts()
        return launch("ssh", "bash /opt/nordix/scripts/ensure-sshd.sh", null, 25) {
            listOf(22, 2222, 8022).any { isPortOpen("127.0.0.1", it) }
        }
    }

    private fun requireRootfs() {
        if (!linux.isInstalled()) throw IllegalStateException("Rootfs belum terpasang. Pasang dulu (install-rootfs).")
        val paths = linux.paths()
        if (!File(paths["proot"]!!).exists() || !File(paths["loader"]!!).exists()) {
            throw IllegalStateException("libproot.so / libproot_loader.so tidak ditemukan di jniLibs.")
        }
    }

    private fun syncScripts() {
        val paths = linux.paths()
        val rootfs = File(paths["rootfs"]!!)
        val destDir = File(rootfs, "opt/nordix/scripts")
        destDir.mkdirs()

        try {
            ctx.assets.list("scripts")?.forEach { name ->
                val dest = File(destDir, name)
                ctx.assets.open("scripts/$name").use { input ->
                    dest.outputStream().use { output -> input.copyTo(output) }
                }
                dest.setExecutable(true)
            }
            // xstartup ke home user jika ada
            val xstartupAsset = "scripts/xstartup"
            try {
                ctx.assets.open(xstartupAsset).use { input ->
                    val homeVnc = File(rootfs, "home/user/.vnc")
                    homeVnc.mkdirs()
                    val dest = File(homeVnc, "xstartup")
                    dest.outputStream().use { output -> input.copyTo(output) }
                    dest.setExecutable(true)
                }
            } catch (_: Exception) { /* optional */ }
        } catch (e: Exception) {
            Log.w(TAG, "syncScripts: ${e.message}")
        }
    }

    /** Proses engine yang masih hidup, per nama ("vnc", "desktop", "ssh"). */
    private val running = java.util.concurrent.ConcurrentHashMap<String, Process>()

    /**
     * Jalankan [command] di rootfs secara terlepas. Keluaran ke `<tmp>/engine-<name>.log`.
     * Menunggu sampai [ready] benar, proses berakhir, atau [waitSec] habis.
     * Gagal => IllegalStateException berisi ekor log (Dart menampilkannya sebagai galat).
     */
    @Synchronized
    private fun launch(name: String, command: String, vncPassword: String?, waitSec: Int, ready: () -> Boolean): String {
        if (ready() && running[name]?.isAlive == true) return "$name sudah berjalan."
        running[name]?.takeIf { it.isAlive }?.destroy()

        val paths = linux.paths()
        val tmp = File(paths["tmp"]!!).also { it.mkdirs() }
        val log = File(tmp, "engine-$name.log")
        log.delete()

        // Alpine minirootfs hanya punya busybox sh; skrip engine butuh bash.
        val guard = "command -v bash >/dev/null 2>&1 || { command -v apk >/dev/null 2>&1 && apk add --no-cache bash >/dev/null 2>&1; }; " +
            "command -v bash >/dev/null 2>&1 || { echo 'bash tidak ada di rootfs (jalankan: apk add bash)'; exit 127; }; "
        val args = mutableListOf(
            paths["proot"]!!, "-0", "--link2symlink", "-r", paths["rootfs"]!!,
            "-b", "/dev", "-b", "/proc", "-b", "/sys", "-w", "/root",
            // env -i: PATH Android tidak berlaku di dalam rootfs
            "/usr/bin/env", "-i", "HOME=/root", "TERM=xterm-256color", "LANG=C.UTF-8", "PATH=$GUEST_PATH",
        )
        if (!vncPassword.isNullOrBlank()) args += "VNC_PASS=$vncPassword"
        args += listOf("/bin/sh", "-c", guard + command)

        val pb = ProcessBuilder(args)
        pb.environment()["PROOT_LOADER"] = paths["loader"]!!
        pb.environment()["PROOT_TMP_DIR"] = tmp.absolutePath
        pb.redirectErrorStream(true)
        pb.redirectOutput(ProcessBuilder.Redirect.to(log))

        val p = try {
            pb.start()
        } catch (e: Exception) {
            throw IllegalStateException("Gagal menjalankan proot: ${e.message}")
        }
        running[name] = p

        val deadline = System.currentTimeMillis() + waitSec * 1000L
        while (System.currentTimeMillis() < deadline) {
            if (ready()) return "$name siap.\n${tail(log)}".trim()
            if (!p.isAlive) {
                val code = p.exitValue()
                if (code == 0 && ready()) return "$name siap.\n${tail(log)}".trim()
                if (code == 0) return "Skrip $name selesai (kode 0).\n${tail(log)}".trim()
                throw IllegalStateException("$name gagal (kode $code).\n${hint(tail(log))}")
            }
            try {
                Thread.sleep(500)
            } catch (e: InterruptedException) {
                Thread.currentThread().interrupt()
                break
            }
        }
        throw IllegalStateException("$name belum siap setelah ${waitSec}s (proses masih berjalan).\n${hint(tail(log))}")
    }

    private fun tail(f: File, maxChars: Int = 1500): String =
        try { f.readText().takeLast(maxChars).trim() } catch (_: Exception) { "" }

    /** Pesan skrip ke panduan untuk rootfs Alpine. */
    private fun hint(out: String): String =
        if ("PAKET_KURANG" in out && "openssh" !in out) "$out\nTekan Siapkan desktop di panel Desktop pada Terminal." else out

    private fun isPortOpen(host: String, port: Int): Boolean {
        return try {
            Socket().use { s ->
                s.connect(InetSocketAddress(host, port), 600)
                true
            }
        } catch (_: Exception) {
            false
        }
    }

    companion object {
        private const val TAG = "EngineController"
        private const val GUEST_PATH = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
    }
}
