package tech.frostbyte.frosttheme

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.net.wifi.WifiManager
import android.os.Build
import android.telephony.CellIdentityNr
import android.telephony.CellInfo
import android.telephony.CellInfoGsm
import android.telephony.CellInfoLte
import android.telephony.CellInfoNr
import android.telephony.CellInfoWcdma
import android.telephony.CellSignalStrengthNr
import android.telephony.TelephonyManager
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

/** Membaca menara seluler, WiFi, dan arah kompas milik perangkat ini. */
class SignalScanner(private val ctx: Context) : SensorEventListener {
    private val tm = ctx.getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
    private val wifi = ctx.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    private val sensors = ctx.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val callbacks = Executors.newSingleThreadExecutor()

    @Volatile
    private var azimuth: Double? = null

    private fun allowed() =
        ctx.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** Android memakai nilai MAX_VALUE untuk "tidak diketahui". */
    private fun known(v: Int): Int? = if (v == Int.MAX_VALUE || v < 0) null else v

    @SuppressLint("MissingPermission")
    private fun cellInfo(): List<CellInfo> {
        if (Build.VERSION.SDK_INT >= 29) {
            val latch = CountDownLatch(1)
            var fresh: List<CellInfo>? = null
            try {
                tm.requestCellInfoUpdate(callbacks, object : TelephonyManager.CellInfoCallback() {
                    override fun onCellInfo(cellInfo: MutableList<CellInfo>) {
                        fresh = cellInfo
                        latch.countDown()
                    }

                    override fun onError(errorCode: Int, detail: Throwable?) = latch.countDown()
                })
                latch.await(3, TimeUnit.SECONDS)
            } catch (_: Exception) {
            }
            fresh?.let { if (it.isNotEmpty()) return it }
        }
        return tm.allCellInfo ?: emptyList()
    }

    private fun cell(c: CellInfo): Map<String, Any?>? {
        fun row(
            radio: String, mcc: String?, mnc: String?, area: Int?, id: Long?, pci: Int?, dbm: Int, level: Int,
        ) = mapOf(
            "radio" to radio,
            "mcc" to mcc?.toIntOrNull(),
            "mnc" to mnc?.toIntOrNull(),
            "area" to area,
            "cid" to id,
            "pci" to pci,
            "dbm" to if (dbm == Int.MAX_VALUE) null else dbm,
            "level" to level,
            "serving" to c.isRegistered,
        )
        if (Build.VERSION.SDK_INT < 28) {
            // mccString/mncString baru ada di Android 9.
            return null
        }
        if (c is CellInfoLte) {
            val i = c.cellIdentity
            return row(
                "LTE", i.mccString, i.mncString, known(i.tac), known(i.ci)?.toLong(), known(i.pci),
                c.cellSignalStrength.dbm, c.cellSignalStrength.level,
            )
        }
        if (c is CellInfoWcdma) {
            val i = c.cellIdentity
            return row(
                "UMTS", i.mccString, i.mncString, known(i.lac), known(i.cid)?.toLong(), known(i.psc),
                c.cellSignalStrength.dbm, c.cellSignalStrength.level,
            )
        }
        if (c is CellInfoGsm) {
            val i = c.cellIdentity
            return row(
                "GSM", i.mccString, i.mncString, known(i.lac), known(i.cid)?.toLong(), null,
                c.cellSignalStrength.dbm, c.cellSignalStrength.level,
            )
        }
        if (Build.VERSION.SDK_INT >= 29 && c is CellInfoNr) {
            val i = c.cellIdentity as CellIdentityNr
            val s = c.cellSignalStrength as CellSignalStrengthNr
            val nci = i.nci
            return row(
                "NR", i.mccString, i.mncString, known(i.tac),
                if (nci == Long.MAX_VALUE || nci < 0) null else nci, known(i.pci),
                s.dbm, s.level,
            )
        }
        return null
    }

    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    private fun wifiList(): List<Map<String, Any?>> {
        val active = wifi.connectionInfo?.bssid
        // Android membatasi pemindaian baru; bila ditolak, hasil terakhir dipakai.
        try {
            wifi.startScan()
        } catch (_: Exception) {
        }
        return wifi.scanResults.sortedByDescending { it.level }.take(12).map {
            mapOf(
                "ssid" to it.SSID,
                "bssid" to it.BSSID,
                "dbm" to it.level,
                "mhz" to it.frequency,
                "connected" to (it.BSSID == active),
            )
        }
    }

    fun scan(): Map<String, Any?> {
        if (!allowed()) throw SecurityException("Izin lokasi (presisi) belum diberikan")
        var cellError: String? = null
        val cells = try {
            cellInfo().mapNotNull { cell(it) }.sortedByDescending { it["serving"] == true }
        } catch (e: Exception) {
            cellError = e.message
            emptyList()
        }
        val wifis = try {
            wifiList()
        } catch (_: Exception) {
            emptyList()
        }
        return mapOf(
            "operator" to tm.networkOperatorName,
            "cells" to cells,
            "wifi" to wifis,
            "cellError" to cellError,
        )
    }

    fun startCompass(): Boolean {
        val s = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) ?: return false
        azimuth = null
        return sensors.registerListener(this, s, SensorManager.SENSOR_DELAY_UI)
    }

    fun stopCompass() = sensors.unregisterListener(this)

    /** Satu contoh: arah HP (derajat dari utara) dan kuat sinyal saat ini. */
    @SuppressLint("MissingPermission")
    @Suppress("DEPRECATION")
    fun sample(useWifi: Boolean, lat: Double?, lon: Double?): Map<String, Any?> {
        var heading = azimuth
        if (heading != null && lat != null && lon != null) {
            // Koreksi utara magnetik ke utara sejati.
            val field = GeomagneticField(lat.toFloat(), lon.toFloat(), 0f, System.currentTimeMillis())
            heading = (heading + field.declination + 360) % 360
        }
        val dbm: Int? = if (useWifi) {
            wifi.connectionInfo?.rssi?.takeIf { it > -127 }
        } else {
            // SignalStrength diperbarui lebih sering daripada daftar sel.
            val live = if (Build.VERSION.SDK_INT >= 29) {
                tm.signalStrength?.cellSignalStrengths?.firstOrNull()?.dbm
            } else null
            (live ?: cellInfo().firstOrNull { it.isRegistered }?.let { cell(it)?.get("dbm") as? Int })
                ?.takeIf { it != Int.MAX_VALUE }
        }
        return mapOf("heading" to heading, "dbm" to dbm)
    }

    override fun onSensorChanged(event: SensorEvent) {
        val r = FloatArray(9)
        SensorManager.getRotationMatrixFromVector(r, event.values)
        // Arah punggung HP saat tegak, atau ujung atas HP saat rebah.
        val east = (r[1] - r[2]).toDouble()
        val north = (r[4] - r[5]).toDouble()
        val deg = Math.toDegrees(atan2(east, north))
        val rad = Math.toRadians(deg)
        azimuth = (Math.toDegrees(atan2(sin(rad), cos(rad))) + 360) % 360
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}
