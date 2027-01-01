package tech.frostbyte.frosttheme

import android.graphics.Color
import android.service.dreams.DreamService
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.TextClock

/** Screensaver sistem Android (Setelan > Tampilan > Screensaver). */
class SaverService : DreamService() {
    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        isFullscreen = true
        isInteractive = false
        fun clock(pattern: String, size: Float) = TextClock(this).apply {
            format12Hour = pattern
            format24Hour = pattern
            textSize = size
            setTextColor(Color.parseColor("#5FE1F0"))
            gravity = Gravity.CENTER
        }
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.BLACK)
            addView(clock("HH:mm", 72f))
            addView(clock("EEEE, d MMMM", 18f))
        })
    }
}
