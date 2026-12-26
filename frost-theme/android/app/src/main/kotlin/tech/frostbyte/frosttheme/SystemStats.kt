package tech.frostbyte.frosttheme

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.TrafficStats
import android.os.BatteryManager
import android.os.Environment
import android.os.StatFs
import java.io.File

/**
 * Bacaan status perangkat untuk gauge. Tanpa izin khusus.
 * CPU dibaca dari /proc/stat; di Android 8+ file ini sering diblokir untuk aplikasi biasa,
 * maka hasilnya bisa kosong (null di sisi Flutter).
 */
class SystemStats(private val ctx: Context) {

    fun read(): Map<String, Any?> {
        val out = HashMap<String, Any?>()

        val b = ctx.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        if (b != null) {
            val level = b.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
            val scale = b.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
            if (level >= 0 && scale > 0) out["battery"] = level.toDouble() / scale
            val tenthsC = b.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, Int.MIN_VALUE)
            if (tenthsC != Int.MIN_VALUE) out["batteryTemp"] = tenthsC / 10.0
            val st = b.getIntExtra(BatteryManager.EXTRA_STATUS, -1)
            out["charging"] = st == BatteryManager.BATTERY_STATUS_CHARGING ||
                st == BatteryManager.BATTERY_STATUS_FULL
        }

        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val mi = ActivityManager.MemoryInfo()
        am.getMemoryInfo(mi)
        if (mi.totalMem > 0) {
            out["ram"] = 1.0 - mi.availMem.toDouble() / mi.totalMem
            out["ramTotal"] = mi.totalMem
        }

        try {
            val sf = StatFs(Environment.getDataDirectory().path)
            val total = sf.blockCountLong * sf.blockSizeLong
            if (total > 0) {
                out["storage"] = 1.0 - (sf.availableBlocksLong * sf.blockSizeLong).toDouble() / total
                out["storageTotal"] = total
            }
        } catch (_: Exception) {
        }

        val unsupported = TrafficStats.UNSUPPORTED.toLong()
        val rx = TrafficStats.getTotalRxBytes()
        val tx = TrafficStats.getTotalTxBytes()
        if (rx != unsupported && tx != unsupported) out["netBytes"] = rx + tx

        readCpuGhz()?.let { out["cpuGhz"] = it }

        val cpu = readCpu()
        if (cpu != null) {
            out["cpuTotal"] = cpu.first
            out["cpuIdle"] = cpu.second
        }
        return out
    }

    /** Clock tertinggi di antara inti (GHz) dari sysfs. Sering diblokir; null bila tidak terbaca. */
    private fun readCpuGhz(): Double? {
        return try {
            var bestKhz = 0L
            File("/sys/devices/system/cpu").listFiles()?.forEach { c ->
                if (!c.name.matches(Regex("cpu\\d+"))) return@forEach
                val f = File(c, "cpufreq/scaling_cur_freq")
                val khz = if (f.canRead()) f.readText().trim().toLongOrNull() ?: 0L else 0L
                if (khz > bestKhz) bestKhz = khz
            }
            if (bestKhz > 0) bestKhz / 1_000_000.0 else null
        } catch (_: Exception) {
            null
        }
    }

    private fun readCpu(): Pair<Long, Long>? {
        return try {
            val line = File("/proc/stat").bufferedReader().use { it.readLine() } ?: return null
            val p = line.trim().split(Regex("\\s+")).drop(1).map { it.toLong() }
            if (p.size < 5) null else Pair(p.sum(), p[3] + p.getOrElse(4) { 0L })
        } catch (_: Exception) {
            null
        }
    }
}
