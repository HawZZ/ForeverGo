package app.gamenative.wow.touch

/**
 * Where a finger is a press on one of the addon's buttons (PressPlaces.lua), so the tick comes as the finger lands. Without it (an older addon,
 * the login, a button the addon left out) the tick comes with the click, over the signal line. Told on the X thread, asked on main.
 */
class PressPlaces {
    private var set = -1
    private var pages = emptyArray<List<BeaconUi.Box>?>()
    @Volatile private var boxes = emptyList<BeaconUi.Box>()

    /** Places of another set are gone at once, also while the rest of the new ones is still to come. */
    @Synchronized
    fun see(read: PressPlaceLine.Page) {
        if (read.set != set || read.pages != pages.size) pages = arrayOfNulls(read.pages)
        set = read.set
        pages[read.page] = read.boxes
        boxes = pages.filterNotNull().flatten()
    }

    @Synchronized
    fun clear() {
        set = -1
        pages = emptyArray()
        boxes = emptyList()
    }

    /** Whether ([x], [y]) of a view [w] by [h] over the game is on one. Never while the screen turns and the picture is still the other way round. */
    fun at(x: Float, y: Float, w: Int, h: Int, gameW: Int, gameH: Int, fullscreen: Boolean): Boolean {
        val now = boxes
        if (now.isEmpty() || (w > h) != (gameW > gameH)) return false

        val (left, top, right, bottom) = WowTouchLayer.useBounds(BeaconUi.Box(0f, 0f, 1f, 1f), w, h, gameW, gameH, fullscreen)
        return right > left && bottom > top && WowTouchLayer.under((x - left) / (right - left), (y - top) / (bottom - top), now)
    }
}

/**
 * [PressPlaces] on the addon's line, right of [AddonKeyLine]: 'P', 1, the number of the set, page * 16 + pages, how many are on this page, 15 times
 * left, top, right, bottom in 1023rds of the screen, and two sums. Painted only for an app that says it knows it.
 */
object PressPlaceLine {
    const val FIRST = AddonKeyLine.FIRST + AddonKeyLine.CELLS
    const val CELLS = 224

    /** The first cell of 'P', in both colour orders, and the cells with everything before the places: the same there, the same page. */
    const val START = 2
    const val HEAD = 14
    private const val BYTES = CELLS * 3 / 8
    private const val SUMMED = BYTES - 4
    private const val MAGIC = 0x50
    private const val VERSION = 1
    private const val PLACES = 5
    private const val PER_PAGE = 15

    class Page(val set: Int, val page: Int, val pages: Int, val boxes: List<BeaconUi.Box>)

    fun decode(cells: IntArray, swapped: Boolean): Page? {
        val bytes = IntArray(BYTES).also { LineRow.unpack(cells, BYTES, swapped, it) }
        val (page, pages) = (bytes[3] shr 4) to (bytes[3] and 15)
        if (bytes[0] != MAGIC || bytes[1] != VERSION || page >= pages || bytes[4] > PER_PAGE || !signed(bytes)) return null

        return Page(bytes[2], page, pages, List(bytes[4]) { box(bytes, PLACES + 5 * it) })
    }

    private fun box(bytes: IntArray, at: Int): BeaconUi.Box {
        val all = (0 until 5).fold(0L) { acc, n -> acc shl 8 or bytes[at + n].toLong() }
        fun edge(n: Int) = (all shr 30 - 10 * n and 1023) / 1023f
        return BeaconUi.Box(edge(0), edge(1), edge(2), edge(3))
    }

    private fun signed(bytes: IntArray): Boolean {
        var (a, b) = 0 to 0
        for (n in 0 until SUMMED) {
            a += bytes[n]
            b = b + a and 0xFFFF
        }
        return bytes[SUMMED] shl 8 or bytes[SUMMED + 1] == b && bytes[SUMMED + 2] shl 8 or bytes[SUMMED + 3] == a
    }
}

/**
 * Taps that ticked as the finger landed: the addon still tells of each (the press bit), and that is no second tick. One is waited for until
 * [WAIT_MS] after the click; the slowest of 322 taps on a phone took 583 ms.
 */
class PressEcho {
    private val until = ArrayDeque<Long>()

    fun clicked(now: Long) = until.addLast(now + WAIT_MS)

    /** The press bit turned: whether that was one of them. */
    fun takes(now: Long): Boolean {
        while (until.isNotEmpty() && until.first() < now) until.removeFirst()
        return until.removeFirstOrNull() != null
    }

    fun clear() = until.clear()

    private companion object {
        const val WAIT_MS = 800L
    }
}
