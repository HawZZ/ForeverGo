package app.gamenative.wow.touch

/**
 * A place in the game where a finger is Interact for another addon's button (InteractKey.lua). [owner] is another number after each change of
 * whom or what it is for.
 */
data class AddonKey(val owner: Int, val box: BeaconUi.Box) {
    companion object {
        /**
         * The one switch of the whole part: whether Settings.lua tells the addon that this app sends the key. Off until it has been seen on a phone that a key
         * arriving just after a fight began meets the button that does nothing.
         */
        const val ON = false

        /** What a finger can mean, dp a side, as in InteractKey.lua. */
        const val LEAST_DP = 26f
        const val MOST_DP = 120f

        /** The most for our own Use: the grid's main button can be 20 cells of 11.6 dp. */
        const val USE_MOST_DP = 240f

        /** Whether [bounds] (left, top, right, bottom in px) are a size for a finger. Half a pixel's rounding on each edge is allowed. */
        fun fits(bounds: IntArray, density: Float, mostDp: Float = MOST_DP): Boolean {
            val (left, top, right, bottom) = bounds
            val range = LEAST_DP * density - 1..mostDp * density + 1
            return (right - left).toFloat() in range && (bottom - top).toFloat() in range
        }
    }
}

/**
 * [AddonKey] on the addon's line, right of [AskLine]: 'K', 1, [AddonKey.owner], a counter that goes on twice a second, the box in 65535ths of the
 * screen, two spare bytes, and sums like those of [AskLine]. Painted only for an app that says it knows it, and only while there is such a place.
 */
object AddonKeyLine {
    const val FIRST = AskLine.FIRST + AskLine.CELLS
    const val CELLS = 48

    /** The first cell of 'K', in both colour orders. */
    const val START = 2
    private const val BYTES = CELLS * 3 / 8
    private const val SUMMED = BYTES - 4
    private const val MAGIC = 0x4B
    private const val PRESS = 1

    class Reading(val key: AddonKey, val renewals: Int)

    fun decode(cells: IntArray, beaconSums: Int, swapped: Boolean): Reading? {
        val bytes = IntArray(BYTES).also { LineRow.unpack(cells, BYTES, swapped, it) }
        if (bytes[0] != MAGIC || bytes[1] != PRESS || !AskLine.signed(bytes, SUMMED, beaconSums)) return null

        fun edge(n: Int) = (bytes[4 + 2 * n] shl 8 or bytes[5 + 2 * n]) / 65535f
        val box = BeaconUi.Box(edge(0), edge(1), edge(2), edge(3))
        return if (box.left < box.right && box.top < box.bottom) Reading(AddonKey(bytes[2], box), bytes[3]) else null
    }
}

/**
 * Whether a finger on an [AddonKey] counts, whatever an addon paints: the same owner and place in the readings before it, the last reading new, and
 * the counter still going. Told of every frame on the X thread, asked on main.
 */
class AddonKeyGuard {
    private var key: AddonKey? = null
    private var renewals = 0
    private var since = 0L
    private var renewedAt = 0L
    private var seenAt = 0L

    @Synchronized
    fun see(reading: AddonKeyLine.Reading?, now: Long) {
        // A gap in the readings is a new beginning: what was there in between is not known.
        val same = reading?.key == key && now - seenAt <= FRESH_MS
        if (!same) since = now
        if (!same || reading?.renewals != renewals) renewedAt = now
        key = reading?.key
        renewals = reading?.renewals ?: 0
        seenAt = now
    }

    /** The place to lay a view over. Null when the addon behind it has stopped. */
    @Synchronized
    fun live(now: Long) = key.takeIf { now - renewedAt <= RENEW_MS }

    /** Whether a finger that lands now on a view for [shown] is the key. */
    @Synchronized
    fun counts(shown: AddonKey, now: Long) = shown == key && now - since >= STEADY_MS && now - seenAt <= FRESH_MS && now - renewedAt <= RENEW_MS

    @Synchronized
    fun reset() {
        key = null
        renewals = 0
        since = 0L
        renewedAt = 0L
        seenAt = 0L
    }

    companion object {
        const val STEADY_MS = 150L
        const val FRESH_MS = 250L
        const val RENEW_MS = 2000L
    }
}
