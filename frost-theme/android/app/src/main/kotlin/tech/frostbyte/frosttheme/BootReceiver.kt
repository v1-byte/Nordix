package tech.frostbyte.frosttheme

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import java.io.File

/**
 * Padanan Termux:Boot di dalam aplikasi ini.
 *
 * Setelah HP dinyalakan ulang (BOOT_COMPLETED), bila pengguna sudah mengizinkan
 * "Mulai otomatis" di menu terminal, receiver ini menjalankan skrip pengguna
 * dari folder khusus tanpa membuka UI:
 *   - Termux:  files/termux-env/home/.boot/ (skrip di folder .boot guest)
 *   - Linux:   files/rootfs/<distro>/root/.boot/
 *
 * Skrip dijalankan lewat proot yang sama dengan tab terminal, keluarannya ke
 * log di cacheDir/boot-<env>.log. Bila izin belum diberikan / belum aktif,
 * receiver tidak melakukan apa pun. Foreground service TerminalService
 * dimulai agar prosesnya tidak langsung dibunuh Android.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.getBoolean(KEY_AUTOSTART, false)) return

        // Jalankan di thread terpisah: onReceive harus cepat.
        val pending = goAsync()
        Thread {
            try {
                runBootScripts(context)
            } catch (e: Exception) {
                Log.e(TAG, "Boot autostart gagal", e)
            } finally {
                pending.finish()
            }
        }.start()
    }

    private fun runBootScripts(context: Context) {
        TerminalService.start(context)

        // --- Termux ---
        try {
            val termux = TermuxEnv(context)
            if (termux.isInstalled()) {
                val paths = termux.paths()
                val bootDir = File(paths["home"]!!, ".boot")
                val scripts = bootDir.listFiles()?.filter { it.isFile }?.sortedBy { it.name }
                if (!scripts.isNullOrEmpty()) {
                    val log = File(context.cacheDir, "boot-termux.log")
                    val cmd = scripts.joinToString("; ") { "'${paths["guestHome"]}/.boot/${it.name}'" }
                    runProot(context, paths, cmd, log)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Boot Termux gagal", e)
        }

        // --- Linux (distro aktif) ---
        try {
            val linux = LinuxEnv(context)
            if (linux.isInstalled()) {
                linux.prepareShell()
                val paths = linux.paths()
                val rootfs = File(paths["rootfs"]!!)
                val bootDir = File(rootfs, "root/.boot")
                val scripts = bootDir.listFiles()?.filter { it.isFile }?.sortedBy { it.name }
                if (!scripts.isNullOrEmpty()) {
                    val log = File(context.cacheDir, "boot-linux.log")
                    val cmd = scripts.joinToString("; ") { "'/root/.boot/${it.name}'" }
                    runProot(context, paths, cmd, log)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Boot Linux gagal", e)
        }
    }

    private fun runProot(context: Context, paths: Map<String, String>, guestCmd: String, log: File) {
        val proot = paths["proot"] ?: return
        val loader = paths["loader"] ?: return
        val args = mutableListOf<String>()
        // Distro Linux memakai -0 (root semu); Termux tidak. Bedakan lewat
        // keberadaan kunci guestPrefix (hanya paths Termux yang punya).
        val isTermux = paths.containsKey("guestPrefix")
        if (!isTermux) args += "-0"
        args += "--link2symlink"
        args += listOf("-r", paths["rootfs"]!!)
        if (isTermux) {
            args += listOf(
                "-b", "${paths["prefix"]}:${paths["guestPrefix"]}",
                "-b", "${paths["home"]}:${paths["guestHome"]}",
                "-b", "${paths["cache"]}:${paths["guestCache"]}",
                // Jembatan Termux:API + penyimpanan HP (sama seperti sesi interaktif).
                "-b", "${paths["apiBridge"]}:${TermuxApiBridge.BRIDGE_GUEST_DIR}",
                "-w", paths["guestHome"]!!,
                "/usr/bin/env", "-i",
                "HOME=${paths["guestHome"]}",
                "PREFIX=${paths["guestPrefix"]}",
                "PATH=${paths["guestPrefix"]}/bin",
                "LD_PRELOAD=${paths["guestPrefix"]}/lib/libtermux-exec-ld-preload.so",
            )
            val sdHost = paths["sdcardHost"].orEmpty()
            if (sdHost.isNotEmpty()) {
                args += listOf("-b", "$sdHost:${paths["sdcardGuest"] ?: StorageAccess.GUEST_PATH}")
            }
        } else {
            args += listOf(
                "-b", "/dev", "-b", "/proc", "-b", "/sys",
                // Jembatan Termux:API + penyimpanan HP (sama seperti sesi interaktif).
                "-b", "${paths["apiBridge"]}:${TermuxApiBridge.BRIDGE_GUEST_DIR}",
                "-w", "/root",
                "/usr/bin/env", "-i",
                "HOME=/root", "USER=root", "SHELL=/bin/sh", "TMPDIR=/tmp",
                "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
            )
            val sdHost = paths["sdcardHost"].orEmpty()
            if (sdHost.isNotEmpty()) {
                args += listOf("-b", "$sdHost:${paths["sdcardGuest"] ?: StorageAccess.GUEST_PATH}")
            }
        }
        args += listOf("/bin/sh", "-c", guestCmd)

        val pb = ProcessBuilder(listOf(proot) + args)
        pb.environment()["PROOT_LOADER"] = loader
        pb.environment()["PROOT_TMP_DIR"] = paths["tmp"] ?: context.cacheDir.absolutePath
        pb.redirectErrorStream(true)
        pb.redirectOutput(ProcessBuilder.Redirect.appendTo(log))
        // Sengaja tanpa waitFor(): broadcast punya batas waktu, sedangkan skrip boot
        // boleh berjalan lama. Proses dijaga hidup oleh TerminalService.
        try {
            pb.start()
        } catch (e: Exception) {
            Log.w(TAG, "Proot boot gagal", e)
        }
    }

    companion object {
        const val TAG = "BootReceiver"
        const val PREFS = "nordix-boot"
        const val KEY_AUTOSTART = "autostart"

        fun setAutostart(context: Context, on: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_AUTOSTART, on).apply()
        }

        fun isAutostart(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_AUTOSTART, false)
    }
}
