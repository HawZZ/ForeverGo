package app.gamenative.wow.debug

import java.util.Locale

/** Times of successful X11 submissions to one mapped window. No pixels or individual frame log. */
internal class M80Pacing {
    private val histogram = IntArray(252)
    private var lastUs = -1L
    private var elapsedUs = 0L
    private var count = 0
    private var slow = 0
    private var low = Int.MAX_VALUE
    private var high = 0

    fun pause() { lastUs = -1 }

    fun add(nowUs: Long, cap: Int) {
        val before = lastUs
        if (nowUs <= before) return
        lastUs = nowUs
        if (before < 0) return
        val gap = nowUs - before
        count++
        elapsedUs += gap
        histogram[((gap + 500) / 1000).coerceAtMost(251).toInt()]++
        if (gap > 25_000L) slow++
        low = minOf(low, cap)
        high = maxOf(high, cap)
    }

    private fun percentile(p: Int): String {
        var n = (count.toLong() * p + 99) / 100
        for (ms in histogram.indices) {
            n -= histogram[ms]
            if (n <= 0) return if (ms == 251) ">250" else ms.toString()
        }
        return "?"
    }

    fun summary(label: String): String? {
        if (count == 0) return null
        val fps = String.format(Locale.US, "%.1f", count * 1e6 / elapsedUs)
        return "$label $count gaps ${elapsedUs / 1000}ms $fps FPS p95 ${percentile(95)} p99 ${percentile(99)} slow $slow cap $low-$high"
    }
}
