package tech.frostbyte.frosttheme

import android.content.Context
import android.content.pm.PackageManager
import rikka.shizuku.Shizuku

class ShizukuBridge(@Suppress("unused") private val ctx: Context) {
    fun status(): Map<String, Any> {
        val alive = try { Shizuku.pingBinder() } catch (_: Throwable) { false }
        val granted = alive && try {
            !Shizuku.isPreV11() && Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED
        } catch (_: Throwable) { false }
        return mapOf("available" to alive, "granted" to granted)
    }

    fun request() {
        if (Shizuku.pingBinder() && !Shizuku.shouldShowRequestPermissionRationale()) {
            Shizuku.requestPermission(REQ_CODE)
        }
    }

    companion object { const val REQ_CODE = 7001 }
}
