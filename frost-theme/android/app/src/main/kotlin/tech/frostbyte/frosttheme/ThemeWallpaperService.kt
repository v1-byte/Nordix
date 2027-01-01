package tech.frostbyte.frosttheme

import android.content.Intent
import android.content.IntentFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.service.wallpaper.WallpaperService
import android.view.SurfaceHolder
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import kotlin.math.sin

/** Wallpaper hidup: tema tetap berjalan di beranda dan layar kunci, di luar aplikasi. */
class ThemeWallpaperService : WallpaperService() {
    override fun onCreateEngine(): Engine = ThemeEngine()

    private inner class ThemeEngine : Engine() {
        private val handler = Handler(Looper.getMainLooper())
        private val p = Paint()
        private var shown = false
        private val tick = Runnable { render() }

        override fun onVisibilityChanged(visible: Boolean) {
            shown = visible
            handler.removeCallbacks(tick)
            if (visible) render()
        }

        override fun onSurfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            super.onSurfaceChanged(holder, format, width, height)
            render()
        }

        override fun onSurfaceDestroyed(holder: SurfaceHolder) {
            shown = false
            handler.removeCallbacks(tick)
            super.onSurfaceDestroyed(holder)
        }

        override fun onDestroy() {
            handler.removeCallbacks(tick)
            super.onDestroy()
        }

        private fun render() {
            handler.removeCallbacks(tick)
            if (!shown) return
            val cfg = getSharedPreferences(PREFS, MODE_PRIVATE)
            val style = cfg.getInt("style", 0)
            val canvas = surfaceHolder.lockCanvas()
            if (canvas != null) {
                try {
                    paint(
                        canvas, style,
                        cfg.getInt("bg", Color.rgb(232, 232, 232)),
                        cfg.getInt("accent", Color.rgb(123, 166, 232)),
                        cfg.getInt("ink", Color.rgb(21, 21, 21)),
                    )
                } finally {
                    surfaceHolder.unlockCanvasAndPost(canvas)
                }
            }
            // Jelly bergerak halus; tema lain cukup sekali per detik agar hemat baterai.
            handler.postDelayed(tick, if (style == 2) 50L else 1000L - System.currentTimeMillis() % 1000)
        }

        private fun brush(color: Int): Paint {
            p.reset()
            p.isAntiAlias = true
            p.color = color
            p.textAlign = Paint.Align.CENTER
            return p
        }

        private fun paint(c: Canvas, style: Int, bg: Int, accent: Int, ink: Int) {
            val w = c.width.toFloat()
            val h = c.height.toFloat()
            val u = w / 360f
            val x = w / 2
            val y = h * .38f
            val now = Calendar.getInstance()
            val second = now.get(Calendar.SECOND)
            val time = SimpleDateFormat("HH:mm", Locale.US).format(Date())
            val date = SimpleDateFormat("EEEE, d MMMM", Locale("id", "ID")).format(Date())
            val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                ?.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) ?: 0

            fun text(s: String, ty: Float, size: Float, color: Int, face: Typeface = Typeface.DEFAULT, glow: Int = 0) {
                brush(color).textSize = size * u
                p.typeface = face
                if (glow != 0) p.setShadowLayer(16 * u, 0f, 0f, glow)
                c.drawText(s, x, ty, p)
            }

            c.drawColor(bg)
            when (style) {
                1 -> { // LED Digital
                    val box = RectF(x - 150 * u, y - 80 * u, x + 150 * u, y + 80 * u)
                    brush(accent).style = Paint.Style.STROKE
                    p.strokeWidth = 2 * u
                    p.setShadowLayer(14 * u, 0f, 0f, accent)
                    c.drawRoundRect(box, 18 * u, 18 * u, p)
                    val blink = if (second % 2 == 0) time else time.replace(':', ' ')
                    text(blink, y + 20 * u, 82f, accent, Typeface.MONOSPACE, accent)
                    text(date.uppercase(), y + 56 * u, 14f, accent, Typeface.MONOSPACE)
                    for (i in 0 until 20) {
                        val left = x - 149 * u + i * 15 * u
                        brush(accent).alpha = if (i < battery / 5) 255 else 45
                        c.drawRect(left, y + 100 * u, left + 11 * u, y + 112 * u, p)
                    }
                    text("BATERAI $battery%", y + 138 * u, 13f, ink, Typeface.MONOSPACE)
                }
                2 -> { // Jelly Pastel
                    brush(Color.WHITE).shader = LinearGradient(0f, 0f, w, h, bg, accent, Shader.TileMode.CLAMP)
                    c.drawRect(0f, 0f, w, h, p)
                    val t = (System.currentTimeMillis() % 100_000) / 1000.0
                    for (i in 0 until 7) {
                        val bx = w * ((i * 37 % 100) / 100f) + (sin(t * .5 + i) * 24).toFloat() * u
                        val by = h * ((i * 61 % 100) / 100f) + (sin(t * .7 + i * 2) * 40).toFloat() * u
                        brush(Color.WHITE).alpha = 80
                        c.drawCircle(bx, by, (24 + i * 9) * u, p)
                    }
                    brush(Color.argb(210, 255, 255, 255)).setShadowLayer(18 * u, 0f, 8 * u, Color.argb(70, 90, 30, 60))
                    c.drawRoundRect(RectF(x - 140 * u, y - 85 * u, x + 140 * u, y + 85 * u), 60 * u, 60 * u, p)
                    text(time, y + 8 * u, 72f, ink, Typeface.DEFAULT_BOLD)
                    text(date, y + 42 * u, 15f, ink)
                    text("Baterai $battery%", y + 66 * u, 12f, ink)
                }
                else -> { // Neumorphic Putih
                    val r = 130 * u
                    brush(bg).setShadowLayer(22 * u, -10 * u, -10 * u, Color.WHITE)
                    c.drawCircle(x, y, r, p)
                    brush(bg).setShadowLayer(24 * u, 12 * u, 12 * u, Color.argb(60, 0, 0, 0))
                    c.drawCircle(x, y, r, p)
                    brush(accent).style = Paint.Style.STROKE
                    p.strokeWidth = 7 * u
                    p.strokeCap = Paint.Cap.ROUND
                    val ring = r - 16 * u
                    c.drawArc(RectF(x - ring, y - ring, x + ring, y + ring), -90f, (second + 1) * 6f, false, p)
                    text(time, y + 12 * u, 62f, ink, Typeface.DEFAULT_BOLD)
                    text(date, y + 44 * u, 13f, ink)
                    text("Baterai $battery%", y + r + 44 * u, 14f, ink)
                }
            }
        }
    }

    companion object {
        const val PREFS = "frost_wallpaper"
    }
}
