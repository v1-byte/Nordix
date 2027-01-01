package tech.frostbyte.frosttheme

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import org.json.JSONObject

/**
 * Warna Material You seluruh sistem, tanpa aplikasi pihak ketiga (Android 12+).
 * Butuh WRITE_SECURE_SETTINGS, diberikan sekali (lihat AktivasiService); lihat docs/TEMA-SISTEM.md.
 */
object TemaSistem {
    private const val KEY = "theme_customization_overlay_packages"
    private const val P = "android.theme.customization."

    private fun siap(ctx: Context) = Build.VERSION.SDK_INT >= 31 &&
        ctx.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED

    private fun simpanan(ctx: Context) = ctx.getSharedPreferences("tema_sistem", Context.MODE_PRIVATE)

    fun status(ctx: Context): String = when {
        Build.VERSION.SDK_INT < 31 -> "tidak_didukung"
        siap(ctx) -> "aktif"
        else -> "belum"
    }

    /** false bila izin belum diberikan atau Android di bawah 12. */
    fun terapkan(ctx: Context, warna: Int): Boolean {
        if (!siap(ctx)) return false
        val lama = Settings.Secure.getString(ctx.contentResolver, KEY).orEmpty()
        // Simpan pengaturan asli hanya sekali, sebelum perubahan pertama.
        if (!simpanan(ctx).contains("asli")) simpanan(ctx).edit().putString("asli", lama).apply()
        val json = try { JSONObject(lama) } catch (_: Exception) { JSONObject() }
        val hex = String.format("%06X", warna and 0xFFFFFF)
        json.put(P + "system_palette", hex)
        json.put(P + "accent_color", hex)
        json.put(P + "color_source", "preset")
        json.put(P + "theme_style", "TONAL_SPOT")
        json.put("_applied_timestamp", System.currentTimeMillis())
        json.remove(P + "color_index")
        json.remove(P + "color_both")
        return Settings.Secure.putString(ctx.contentResolver, KEY, json.toString())
    }

    fun kembalikan(ctx: Context): Boolean {
        val p = simpanan(ctx)
        if (!siap(ctx) || !p.contains("asli")) return false
        val asli = p.getString("asli", "").orEmpty().ifEmpty { "{}" }
        val ok = Settings.Secure.putString(ctx.contentResolver, KEY, asli)
        if (ok) p.edit().clear().apply()
        return ok
    }
}
