package tech.frostbyte.frosttheme

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import java.io.File

/**
 * Akses penyimpanan HP (/sdcard) dari tab Termux dan Linux.
 *
 * Pilihan: pakai MANAGE_EXTERNAL_STORAGE ("Akses semua file") karena tab
 * terminal memang diminta pengguna mengakses seluruh /sdcard, bukan hanya
 * folder app. Izin ini hanya diminta lewat layar Pengaturan Android setelah
 * pengguna menekan tombol di menu terminal — tidak pernah otomatis.
 *
 * Tanpa izin itu, yang di-bind hanya folder milik aplikasi sendiri
 * (/sdcard/Android/data/<pkg>/files) lewat getExternalFilesDir(), yang
 * selalu boleh diakses. Path guest tetap /sdcard di kedua kasus.
 */
object StorageAccess {
    private const val PREFS = "nordix-storage"
    private const val KEY_ENABLED = "sdcard_enabled"

    fun isEnabled(ctx: Context): Boolean =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY_ENABLED, false)

    fun setEnabled(ctx: Context, on: Boolean) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putBoolean(KEY_ENABLED, on).apply()
    }

    /** true bila app boleh membaca/menulis penyimpanan bersama secara penuh. */
    fun hasFullAccess(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 30 || Environment.isExternalStorageManager()

    /**
     * Path host yang di-bind ke /sdcard di guest.
     * - Bila izin penuh diberikan: /storage/emulated/0 (seluruh /sdcard).
     * - Bila hanya toggle aktif tapi izin belum diberikan: folder app sendiri
     *   di penyimpanan eksternal, supaya sesi tetap jalan tanpa galat izin.
     * - Bila toggle mati: null (tidak ada bind sama sekali).
     */
    fun sdcardHostPath(ctx: Context): String? {
        if (!isEnabled(ctx)) return null
        if (hasFullAccess(ctx)) {
            val root = Environment.getExternalStorageDirectory()
            if (root != null && root.exists()) return root.absolutePath
        }
        val external = ctx.getExternalFilesDir(null) ?: return null
        return if (external.exists()) external.absolutePath else null
    }

    const val GUEST_PATH = "/sdcard"

    /** Buka layar "Akses semua file" di Pengaturan. false bila sudah punya izin. */
    fun requestFullAccess(ctx: Context): Boolean {
        if (hasFullAccess(ctx)) return true
        try {
            val intent = Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION).apply {
                data = Uri.parse("package:${ctx.packageName}")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            ctx.startActivity(intent)
        } catch (_: Exception) {
            try {
                ctx.startActivity(
                    Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Exception) {
                return false
            }
        }
        return false
    }

    /** Folder jembatan Termux:API bersama (di-bind ke guest). */
    fun bridgeDir(ctx: Context): File = File(ctx.cacheDir, "termux-api").apply { mkdirs() }
}
