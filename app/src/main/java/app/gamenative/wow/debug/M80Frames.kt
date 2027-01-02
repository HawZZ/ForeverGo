package app.gamenative.wow.debug

import android.graphics.Bitmap
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.PixelCopy
import android.view.SurfaceView
import java.lang.ref.WeakReference
import kotlin.math.abs

/**
 * Only the launcher's own X11 SurfaceView, never a phone display, activity, input, overlay or browser.
 * A single read may be outstanding. No frame, screenshot, window title or hash is written to disk.
 */
internal class M80Frames {
    private var samples = 0
    private var dark = 0
    private var changes = 0
    private var errors = 0
    private var lastError = -1
    private var colors = 0
    private var previous: IntArray? = null
    private var firstMs = -1L
    private var lastMs = -1L
    @Volatile private var target = -1
    @Volatile private var closed = false
    private var started = false
    private val window = M80Pacing()
    private val addon = M80Pacing()
    private var heatPeak = -1
    private var batteryFirst = -1
    private var batteryLast = -1
    private var batteryPeak = -1
    private var batteryCount = 0

    companion object {
        @JvmStatic fun presented(id: Int, us: Long, cap: Int) {
            val live = LaunchHistory.evidence ?: return
            if (live.frames.target != id || !live.allowSurface()) return
            val at = app.gamenative.wow.touch.BeaconReader.sampleAt
            val recent = !live.displayTest && at > 0 && SystemClock.uptimeMillis() - at in 0..250
            live.frames.submit(id, us, cap, recent)
        }

        const val WIDTH = 48
        const val HEIGHT = 24
        private val delays = longArrayOf(0, 160, 330, 500, 730, 950, 1250, 1550, 1830, 2140,
            2500, 2820, 3160, 3470, 3820, 4210, 4680, 5100, 5500, 6020, 6600, 7200, 8000, 9350, 10700, 12500, 14500)
    }

    @Synchronized
    private fun submit(id: Int, us: Long, cap: Int, recent: Boolean) {
        if (closed || id != target) return
        window.add(us, cap)
        if (recent) addon.add(us, cap) else addon.pause()
    }

    /** Reuse the launcher's existing 30 s samples. Temperatures are battery tenths, never chip readings. */
    @Synchronized
    fun sensors(status: Int?, tenths: Int?) {
        if (closed || target < 0) return
        if (status != null) heatPeak = maxOf(heatPeak, status)
        if (tenths == null || tenths <= 0) return
        if (batteryCount++ == 0) batteryFirst = tenths
        batteryLast = tenths
        batteryPeak = maxOf(batteryPeak, tenths)
    }

    /** Quantise small groups to distinguish a changing picture from a few bright cursor pixels. */
    @Synchronized
    internal fun add(pixels: IntArray, ms: Long) {
        if (closed || samples >= delays.size || pixels.size != WIDTH * HEIGHT) return
        var lit = 0
        val colorBins = IntArray(3)
        val levels = IntArray(8 * 4 * 3)
        pixels.forEachIndexed { i, c ->
            val r = (c ushr 16) and 255
            val g = (c ushr 8) and 255
            val b = c and 255
            if (maxOf(r, g, b) >= 18) lit++
            when {
                r >= 128 && r > g * 2 && r > b * 2 -> colorBins[0]++
                g >= 128 && g > r * 2 && g > b * 2 -> colorBins[1]++
                b >= 128 && b > r * 2 && b > g * 2 -> colorBins[2]++
            }
            val index = (i / WIDTH / 6 * 8 + i % WIDTH / 6) * 3
            levels[index] += r
            levels[index + 1] += g
            levels[index + 2] += b
        }
        if (samples == 0) firstMs = ms
        lastMs = ms
        samples++
        if (lit * 100 < pixels.size) dark++
        for (i in colorBins.indices) if (colorBins[i] * 10 >= pixels.size) colors = colors or (1 shl i)
        previous?.let { last ->
            if (levels.indices.count { abs(levels[it] - last[it]) > 36 * 8 } >= 3) changes++
            last.fill(0)
        }
        previous = levels
    }

    @Synchronized
    private fun error(code: Int) {
        if (!closed) {
            errors++
            lastError = code
        }
    }

    @Synchronized
    fun close() {
        closed = true
        previous?.fill(0)
        previous = null
    }

    @Synchronized
    fun unmap(id: Int) {
        if (target == id) {
            target = -1
            window.pause()
            addon.pause()
        }
    }

    @Synchronized
    fun map(view: SurfaceView?, id: Int, session: Mate80Evidence) {
        if (closed || session !== LaunchHistory.evidence || !session.allowSurface()) return
        if (target != id) {
            window.pause()
            addon.pause()
        }
        target = id
        // The offline colour test still needs PixelCopy. Gameplay in power mode only needs timestamps.
        if (session.power60 && !session.displayTest) return
        if (started) return
        if (view == null) return error(6)
        started = true
        val surface = WeakReference(view)
        val main = Handler(Looper.getMainLooper())
        val start = SystemClock.uptimeMillis()
        fun active() = !closed && session === LaunchHistory.evidence && session.allowSurface()
        fun next(index: Int) {
            if (index >= delays.size || !active()) return
            main.postAtTime({
                if (!active()) return@postAtTime
                val now = SystemClock.uptimeMillis() - start
                if (now > 15500) return@postAtTime
                var following = index + 1
                while (following < delays.size && delays[following] <= now) following++
                val src = surface.get() ?: return@postAtTime
                val wanted = target
                if (wanted < 0 || !src.isAttachedToWindow || !src.hasWindowFocus() ||
                    !src.isShown || !src.holder.surface.isValid) {
                    if (wanted >= 0) error(7)
                    next(following)
                    return@postAtTime
                }
                val bitmap = Bitmap.createBitmap(WIDTH, HEIGHT, Bitmap.Config.ARGB_8888)
                try {
                    PixelCopy.request(src, bitmap, { result ->
                        try {
                            if (active() && target == wanted && src.hasWindowFocus() && src.isShown) {
                                if (result == PixelCopy.SUCCESS) {
                                    val pixels = IntArray(WIDTH * HEIGHT)
                                    bitmap.getPixels(pixels, 0, WIDTH, 0, 0, WIDTH, HEIGHT)
                                    add(pixels, now)
                                    pixels.fill(0)
                                } else error(result)
                            }
                        } finally {
                            bitmap.recycle()
                            next(following)
                        }
                    }, main)
                } catch (_: RuntimeException) {
                    bitmap.recycle()
                    error(8)
                    next(following)
                }
            }, start + delays[index])
        }
        next(0)
    }

    @Synchronized
    fun summary(lab: Boolean): String? {
        return buildList {
            window.summary(if (lab) "labX11" else "gameX11")?.let(::add)
            if (!lab) addon.summary("addonX11")?.let(::add)
            if (heatPeak >= 0) add("heat peak $heatPeak")
            if (batteryCount > 0) add("battery10 $batteryCount $batteryFirst/$batteryLast/$batteryPeak")
            if (samples > 0 || errors > 0) add("surface frames $samples dark $dark changed $changes")
            if (samples > 0) add("frames ms $firstMs-$lastMs")
            if (lab && samples > 0) add("test colors $colors")
            if (errors > 0) add("surface misses $errors last $lastError")
        }.takeIf { it.isNotEmpty() }?.joinToString(", ")
    }
}
