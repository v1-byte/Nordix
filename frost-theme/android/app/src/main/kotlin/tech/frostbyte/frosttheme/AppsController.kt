package tech.frostbyte.frosttheme

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.AdaptiveIconDrawable
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.Settings
import java.io.ByteArrayOutputStream

/** Daftar dan peluncur aplikasi untuk peran Frost sebagai home launcher. */
class AppsController(private val ctx: Context) {
    private val pm: PackageManager get() = ctx.packageManager

    fun list(): List<Map<String, Any?>> {
        val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(main, 0)
            .distinctBy { it.activityInfo.packageName }
            .map {
                val icon = it.loadIcon(pm)
                mapOf<String, Any?>(
                    "package" to it.activityInfo.packageName,
                    "label" to it.loadLabel(pm).toString(),
                    "icon" to iconPng(icon),
                    // Lapisan monokrom (ikon bertema Android 13+); null bila aplikasi tidak menyediakan.
                    "mono" to monoPng(icon),
                )
            }
            .sortedBy { (it["label"] as String).lowercase() }
    }

    fun launch(pkg: String): Boolean {
        val i = pm.getLaunchIntentForPackage(pkg) ?: return false
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        ctx.startActivity(i)
        return true
    }

    /** Aplikasi bawaan untuk telepon, peramban, pesan, dan kamera (dipakai sebagai isi dock awal). */
    fun defaults(): List<String> {
        val intents = listOf(
            Intent(Intent.ACTION_DIAL),
            Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")),
            Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:")),
            Intent(MediaStore.ACTION_IMAGE_CAPTURE),
        )
        return intents
            .mapNotNull { pm.resolveActivity(it, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName }
            .filter { it != "android" && it != ctx.packageName }
            .distinct()
    }

    fun openAppSettings(pkg: String) {
        ctx.startActivity(
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$pkg"))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }

    fun openHomeSettings() {
        ctx.startActivity(Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    /** True bila Frost sedang dipakai sebagai aplikasi beranda bawaan. */
    fun isDefaultHome(): Boolean {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        return pm.resolveActivity(home, PackageManager.MATCH_DEFAULT_ONLY)?.activityInfo?.packageName == ctx.packageName
    }

    /** Membuka aplikasi musik bawaan; false bila tidak ada yang menangani. */
    fun openMusic(): Boolean =
        start(Intent.makeMainSelectorActivity(Intent.ACTION_MAIN, Intent.CATEGORY_APP_MUSIC))

    fun openSystemSettings(): Boolean = start(Intent(Settings.ACTION_SETTINGS))

    private fun start(i: Intent): Boolean = try {
        ctx.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun iconPng(d: Drawable): ByteArray {
        val size = 96
        val src = (d as? BitmapDrawable)?.bitmap
        val bmp = if (src != null) {
            Bitmap.createScaledBitmap(src, size, size, true)
        } else {
            val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            d.setBounds(0, 0, size, size)
            d.draw(Canvas(b))
            b
        }
        return png(bmp)
    }

    /**
     * Lapisan monokrom ikon adaptif (hanya bentuk/alpha) agar Flutter bisa mewarnainya
     * dengan warna aksen tema. Kanvas adaptif 108dp, area terlihat 72dp, jadi digambar
     * 1,5x lalu dipotong ke tengah supaya ukurannya sama dengan ikon biasa.
     */
    private fun monoPng(d: Drawable): ByteArray? {
        if (Build.VERSION.SDK_INT < 33 || d !is AdaptiveIconDrawable) return null
        val mono = d.monochrome ?: return null
        val size = 96
        val off = size / 4 // (1,5*size - size) / 2
        val b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val layer = mono.mutate()
        layer.setBounds(-off, -off, size + off, size + off)
        layer.draw(Canvas(b))
        return png(b)
    }

    private fun png(bmp: Bitmap): ByteArray {
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        return out.toByteArray()
    }
}
