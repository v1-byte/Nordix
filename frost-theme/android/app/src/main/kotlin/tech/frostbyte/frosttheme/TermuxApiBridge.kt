package tech.frostbyte.frosttheme

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.widget.Toast
import androidx.core.app.NotificationCompat
import java.io.File

/**
 * Padanan Termux:API di dalam aplikasi ini (tanpa aplikasi Termux:API terpisah).
 *
 * Perintah shell memanggilnya lewat skrip shim yang ditulis ke prefix Termux
 * dan rootfs Linux (lihat TermuxEnv.prepareShell / LinuxEnv.prepareShell):
 *   termux-clipboard-get | termux-clipboard-set | termux-notification |
 *   termux-battery-status | termux-toast | termux-vibrate | termux-info
 *
 * Cara kerja shim: menulis file permintaan ke folder jembatan bersama
 * (cacheDir/termux-api), aplikasi membaca & menjawab. Implementasi langsung
 * di sini dipakai lewat method channel Dart untuk hal yang sama dari UI.
 * Urutan pengerjaan sesuai permintaan: clipboard, notifikasi, status baterai
 * dulu — sisanya (toast/vibrate/info) menyusul dalam file yang sama.
 */
class TermuxApiBridge(private val ctx: Context) {

    // --- Clipboard ---
    fun clipboardGet(): String {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        val clip = cm.primaryClip ?: return ""
        if (clip.itemCount == 0) return ""
        return clip.getItemAt(0).coerceToText(ctx)?.toString() ?: ""
    }

    fun clipboardSet(text: String): String {
        val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
        cm.setPrimaryClip(ClipData.newPlainText("Frost Theme", text))
        return "OK"
    }

    // --- Notifikasi ---
    fun notify(title: String, content: String, id: Int = DEFAULT_NOTIF_ID): String {
        ensureNotifChannel()
        val open = PendingIntent.getActivity(
            ctx, 0,
            Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val notif = NotificationCompat.Builder(ctx, API_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title.ifBlank { "Frost Theme" })
            .setContentText(content)
            .setStyle(NotificationCompat.BigTextStyle().bigText(content))
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.notify(id, notif)
        return "OK"
    }

    private fun ensureNotifChannel() {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (nm.getNotificationChannel(API_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(API_CHANNEL_ID, "Termux:API (Frost)", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
    }

    // --- Baterai ---
    fun batteryStatus(): Map<String, Any> {
        val intent = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = intent?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = intent?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val status = intent?.getIntExtra(BatteryManager.EXTRA_STATUS, BatteryManager.BATTERY_STATUS_UNKNOWN)
            ?: BatteryManager.BATTERY_STATUS_UNKNOWN
        val plugged = intent?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0
        val temp = intent?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) ?: 0
        val voltage = intent?.getIntExtra(BatteryManager.EXTRA_VOLTAGE, 0) ?: 0
        val pct = if (scale > 0) (level * 100 / scale) else -1
        val health = intent?.getIntExtra(BatteryManager.EXTRA_HEALTH, BatteryManager.BATTERY_HEALTH_UNKNOWN)
            ?: BatteryManager.BATTERY_HEALTH_UNKNOWN
        return mapOf(
            "percentage" to pct,
            "status" to when (status) {
                BatteryManager.BATTERY_STATUS_CHARGING -> "charging"
                BatteryManager.BATTERY_STATUS_DISCHARGING -> "discharging"
                BatteryManager.BATTERY_STATUS_NOT_CHARGING -> "not_charging"
                BatteryManager.BATTERY_STATUS_FULL -> "full"
                else -> "unknown"
            },
            "plugged" to plugged,
            "temperature" to temp / 10.0,
            "voltage" to voltage,
            "health" to when (health) {
                BatteryManager.BATTERY_HEALTH_GOOD -> "good"
                BatteryManager.BATTERY_HEALTH_OVERHEAT -> "overheat"
                BatteryManager.BATTERY_HEALTH_DEAD -> "dead"
                else -> "unknown"
            },
            "present" to (intent?.getBooleanExtra(BatteryManager.EXTRA_PRESENT, false) ?: false),
        )
    }

    // --- Toast & vibrate ---
    fun toast(text: String): String {
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            Toast.makeText(ctx, text, Toast.LENGTH_LONG).show()
        }
        return "OK"
    }

    fun vibrate(ms: Long = 200L): String {
        try {
            val vib = ctx.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            if (Build.VERSION.SDK_INT >= 26) {
                vib.vibrate(VibrationEffect.createOneShot(ms.coerceIn(1, 10_000), VibrationEffect.DEFAULT_AMPLITUDE))
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(ms.coerceIn(1, 10_000))
            }
        } catch (_: Exception) {
        }
        return "OK"
    }

    // --- Info perangkat (padanan termux-info ringkas) ---
    fun deviceInfo(): Map<String, Any> = mapOf(
        "manufacturer" to Build.MANUFACTURER,
        "model" to Build.MODEL,
        "android" to (Build.VERSION.RELEASE ?: ""),
        "sdk" to Build.VERSION.SDK_INT,
        "uptimeMs" to SystemClock.elapsedRealtime(),
        "packages" to "${ctx.packageName} ${ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName}",
    )

    companion object {
        const val API_CHANNEL_ID = "nordix-termux-api"
        const val DEFAULT_NOTIF_ID = 7402

        // --- Jembatan file shell <-> aplikasi ---
        //
        // Shim di guest menulis permintaan ke folder bersama yang di-bind ke
        // /frost-api, lalu menunggu jawaban. Thread watcher di bawah membaca
        // permintaan itu, menjalankan fungsi di atas, dan menulis hasilnya.
        // Format nama berkas: <aksi>-<id>.req  (isi = argumen teks, boleh kosong)
        // Balasan: <aksi>-<id>.res             (isi = hasil teks / JSON)
        // Aksi: clipboard-get, clipboard-set, notify (judul\tisi), battery,
        //       toast, vibrate (ms), info.
        const val BRIDGE_GUEST_DIR = "/frost-api"

        @Volatile
        private var watcherStarted = false

        /** Mulai thread watcher sekali per proses. Dipanggil dari MainActivity. */
        @Synchronized
        fun ensureWatcher(ctx: Context) {
            if (watcherStarted) return
            watcherStarted = true
            val dir = StorageAccess.bridgeDir(ctx)
            Thread({
                val bridge = TermuxApiBridge(ctx.applicationContext)
                while (true) {
                    try {
                        val reqs = dir.listFiles()?.filter {
                            it.isFile && it.name.endsWith(".req")
                        } ?: emptyList()
                        for (req in reqs) {
                            try {
                                val base = req.name.removeSuffix(".req")
                                val action = base.substringBeforeLast('-', base)
                                val arg = try {
                                    req.readText()
                                } catch (_: Exception) {
                                    ""
                                }
                                val res = when (action) {
                                    "clipboard-get" -> bridge.clipboardGet()
                                    "clipboard-set" -> bridge.clipboardSet(arg)
                                    "notify" -> {
                                        val parts = arg.split('\t', limit = 2)
                                        bridge.notify(
                                            parts.getOrNull(0) ?: "",
                                            parts.getOrNull(1) ?: "",
                                        )
                                    }
                                    "battery" -> batteryToJson(bridge.batteryStatus())
                                    "toast" -> bridge.toast(arg)
                                    "vibrate" -> bridge.vibrate(arg.toLongOrNull() ?: 200L)
                                    "info" -> deviceInfoToJson(bridge.deviceInfo())
                                    else -> "ERR aksi tidak dikenal: $action"
                                }
                                File(dir, "$base.res").writeText(res)
                            } catch (e: Exception) {
                                try {
                                    val base = req.name.removeSuffix(".req")
                                    File(dir, "$base.res").writeText("ERR ${e.localizedMessage ?: e.javaClass.simpleName}")
                                } catch (_: Exception) {
                                }
                            } finally {
                                try {
                                    req.delete()
                                } catch (_: Exception) {
                                }
                            }
                        }
                    } catch (_: Exception) {
                    }
                    try {
                        Thread.sleep(120)
                    } catch (_: InterruptedException) {
                        break
                    }
                }
            }, "frost-termux-api-watcher").apply { isDaemon = true }.start()
        }

        private fun batteryToJson(m: Map<String, Any>): String =
            m.entries.joinToString(",") { "\"${it.key}\":${jsonVal(it.value)}" }
                .let { "{$it}" }

        private fun deviceInfoToJson(m: Map<String, Any>): String =
            m.entries.joinToString(",") { "\"${it.key}\":${jsonVal(it.value)}" }
                .let { "{$it}" }

        private fun jsonVal(v: Any): String = when (v) {
            is Number, is Boolean -> v.toString()
            else -> "\"" + v.toString()
                .replace("\\", "\\\\").replace("\"", "\\\"")
                .replace("\n", "\\n") + "\""
        }

        /**
         * Tulis skrip shim perintah Termux:API ke [binDir] (prefix Termux atau
         * /usr/local/bin Linux). Shim hanya menulis berkas permintaan ke
         * /frost-api dan menunggu balasan; tidak menjalankan apa pun langsung.
         * Tidak pernah melempar: shell harus tetap bisa dibuka walau gagal.
         */
        fun installShims(binDir: java.io.File) {
            try {
                binDir.mkdirs()
                fun shim(name: String, action: String, argExpr: String) {
                    val body = """
                        #!/bin/sh
                        # Frost Theme - padanan $name (Termux:API internal).
                        # Dibuat ulang oleh aplikasi; jangan diedit manual.
                        B="$BRIDGE_GUEST_DIR"
                        [ -d "${'$'}B" ] || { echo "$name: jembatan /frost-api tidak tersedia" >&2; exit 1; }
                        ID="$$-${'$'}RANDOM"
                        printf '%s' $argExpr > "${'$'}B/$action-${'$'}ID.req"
                        i=0
                        while [ ! -f "${'$'}B/$action-${'$'}ID.res" ] && [ ${'$'}i -lt 100 ]; do
                          sleep 0.1 2>/dev/null || sleep 1
                          i=${'$'}((i+1))
                        done
                        if [ -f "${'$'}B/$action-${'$'}ID.res" ]; then
                          cat "${'$'}B/$action-${'$'}ID.res"
                          rm -f "${'$'}B/$action-${'$'}ID.res"
                        else
                          echo "$name: aplikasi tidak menjawab" >&2; exit 1
                        fi
                    """.trimIndent() + "\n"
                    val dest = java.io.File(binDir, name)
                    if (!dest.isFile || dest.readText() != body) dest.writeText(body)
                    dest.setExecutable(true, false)
                }
                shim("termux-clipboard-get", "clipboard-get", "\"\"")
                shim("termux-clipboard-set", "clipboard-set", "\"${'$'}*\"")
                shim("termux-notification", "notify", "\"${'$'}1\t${'$'}2\"")
                shim("termux-battery-status", "battery", "\"\"")
                shim("termux-toast", "toast", "\"${'$'}*\"")
                shim("termux-vibrate", "vibrate", "\"${'$'}1\"")
                shim("termux-info", "info", "\"\"")
            } catch (_: Exception) {
            }
        }
    }
}
