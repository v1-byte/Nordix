package tech.frostbyte.frosttheme

import android.content.Context
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.os.Handler
import android.os.Looper

/** Senter lewat lampu kilat kamera. Tidak butuh izin. Status mengikuti perubahan dari luar app. */
class Torch(ctx: Context) {
    private val cm = ctx.applicationContext.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val id: String? = try {
        cm.cameraIdList.firstOrNull {
            cm.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        }
    } catch (_: Exception) {
        null
    }

    @Volatile
    var on = false
        private set

    private val callback = object : CameraManager.TorchCallback() {
        override fun onTorchModeChanged(cameraId: String, enabled: Boolean) {
            if (cameraId == id) on = enabled
        }
    }

    init {
        cm.registerTorchCallback(callback, Handler(Looper.getMainLooper()))
    }

    /** false bila HP tidak punya lampu kilat. */
    fun set(value: Boolean): Boolean {
        val camera = id ?: return false
        cm.setTorchMode(camera, value)
        on = value
        return true
    }

    fun close() = cm.unregisterTorchCallback(callback)
}
