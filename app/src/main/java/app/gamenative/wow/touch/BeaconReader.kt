package app.gamenative.wow.touch

import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import app.gamenative.wow.debug.DebugMark
import app.gamenative.wow.debug.DebugStrip
import app.gamenative.wow.debug.DebugTimeline
import app.gamenative.wow.debug.FrameLog
import java.nio.ByteBuffer

/**
 * Reads the addon's line ([LineRow]) from every frame the game presents, on the X thread (VulkanRenderer hook): the game's own frame, before
 * scaling, effects and frame generation. Hands each change to [TouchSession] on main.
 */
object BeaconReader {
    private const val TAG = "BeaconReader"
    private const val STALE_MS = 1500L
    private const val STALE_POLL_MS = 500L
    private const val NEAR = 12

    // What step found new.
    internal const val STATE = 1
    internal const val UI = 2

    // Never a valid value: a state has 25 bits.
    internal const val NONE = -1

    /** uptimeMillis of the last valid sample, changed or not. TouchSession.beaconAt only moves on a change. */
    @Volatile var sampleAt = 0L
        private set

    @Volatile private var screenWidth = 0
    @Volatile private var pending = NONE
    private var emitted = NONE
    private var seen = false
    private var logged = false
    private var warned = false

    // The pixels last read, the message they hold, and what of it was handed to main.
    private val row = LineRow()
    private val cells = IntArray(BeaconLine.CELLS) { NONE }
    private var message: BeaconLine.Message? = null
    private var ui: BeaconUi? = null
    // The other addons' part ([AskLine]): its pixels while it is lit, what they said last, and when.
    private val askBlock = Block(AskLine.FIRST, AskLine.CELLS, AskLine.START) { cells, of -> AskLine.decode(cells, of.sums, of.swapped) != null }
    private var asks = Asks.NONE
    private var asksAt = 0L
    // Where a finger is Interact ([AddonKeyLine]): its pixels, and what they said if they could be read.
    private val keyBlock = Block(AddonKeyLine.FIRST, AddonKeyLine.CELLS, AddonKeyLine.START) { cells, of -> AddonKeyLine.decode(cells, of.sums, of.swapped) != null }
    private var keyGood = true
    private var keyRead: AddonKeyLine.Reading? = null
    internal val keyGuard = AddonKeyGuard()
    // Where our buttons are ([PressPlaceLine]). Between two changes only the first cells are read.
    private val placeBlock = Block(PressPlaceLine.FIRST, PressPlaceLine.CELLS, PressPlaceLine.START, PressPlaceLine.HEAD) { cells, of -> PressPlaceLine.decode(cells, of.swapped) != null }
    internal val places = PressPlaces()
    private var uiAt = 0L
    private var uiEmitted: BeaconUi? = null
    @Volatile internal var pendingUi: BeaconUi? = null
        private set
    private var menuTaps = NONE
    private var menuDue = false

    private val main by lazy { Handler(Looper.getMainLooper()) }

    private val deliver = Runnable {
        if (screenWidth == 0) return@Runnable
        val bits = pending
        Log.d(TAG, "bits=${if (bits == NONE) "null" else Integer.toHexString(bits)}")
        TouchSession.onBeacon(if (bits == NONE) null else bits)
    }

    private val deliverUi = Runnable {
        if (screenWidth == 0) return@Runnable
        val ui = pendingUi
        Log.d(TAG, "ui=$ui")
        TouchSession.onBeaconUi(ui)
    }

    private val openMenu = Runnable { if (screenWidth != 0) WowTouchLayer.quickOptions() }

    private val staleCheck: Runnable = Runnable {
        if (screenWidth == 0) return@Runnable
        val now = SystemClock.uptimeMillis()
        if (expire(now)) deliver.run()
        if (expireUi(now)) deliverUi.run()
        main.postDelayed(staleCheck, STALE_POLL_MS)
    }

    /** Main thread. [xScreenWidth] = X screen width in px; narrower windows (popups, tooltips) are skipped. */
    fun arm(xScreenWidth: Int) {
        reset()
        screenWidth = xScreenWidth
        main.removeCallbacks(staleCheck)
        main.postDelayed(staleCheck, STALE_POLL_MS)
    }

    /** Main thread. The game's screen got another size. */
    fun resized(xScreenWidth: Int) {
        if (screenWidth != 0) screenWidth = xScreenWidth
        keyGuard.reset()
    }

    fun disarm() {
        screenWidth = 0
        main.removeCallbacks(staleCheck)
        main.removeCallbacks(deliver)
        main.removeCallbacks(deliverUi)
        main.removeCallbacks(openMenu)
    }

    /** Whether a frame of this [width] is looked at. */
    @JvmStatic
    fun reads(width: Short) = screenWidth.let { it != 0 && width >= it / 2 }

    /** Rows of the picture the game does not know of, by the last line read. */
    @Volatile internal var missingRows = 0

    /** X thread, inside the pixmap render lock. Must stay cheap and must never throw. */
    @JvmStatic
    fun onFrame(data: ByteBuffer?, stride: Short, width: Short, height: Short) {
        if (!reads(width)) return
        if (DebugTimeline.on) debug(data, stride.toInt(), width.toInt(), height.toInt())
        if (data == null) return

        try {
            if (!seen) Log.i(TAG, "first frame ${width}x$height stride=$stride order=${data.order()} cap=${data.capacity()}")
            seen = true
            // Without the line nothing is sent, and the stale check says so after STALE_MS.
            if (!row.open(data, stride.toInt(), width.toInt(), height.toInt())) return
            val short = row.short
            val changed = read(data, row, width.toInt())
            val asked = readAsks(data, row, width.toInt())
            val due = step(AddonKey.ON && readKey(data, row, width.toInt()) || asked || changed, SystemClock.uptimeMillis())
            readPlaces(data, row, width.toInt())
            if (DebugTimeline.on) runCatching { DebugStrip.onFrame(data, row, width.toInt()) }
            missingRows = row.short
            if (row.short != short) Log.i(TAG, "line in ${width}x$height, drawn for ${height - row.short} rows")
            if (!logged && message != null) {
                logged = true
                Log.i(TAG, "line in ${width}x$height, levels %06x and %06x".format(row.levels.first, row.levels.second))
            }
            if (due and STATE != 0) main.post(deliver)
            if (due and UI != 0) main.post(deliverUi)
            if (takeMenuTap()) main.post(openMenu)
        } catch (e: Exception) {
            // Stale check turns a reader that keeps failing into beacon = null.
            if (!warned) Log.w(TAG, "beacon read failed", e)
            warned = true
        }
    }

    private fun debug(data: ByteBuffer?, stride: Int, width: Int, height: Int) {
        runCatching {
            FrameLog.onFrame(data, stride, width, height)
            if (data != null) DebugMark.onFrame(data, stride, width, height)
        }
    }

    /** Reads the message of an open [row] in a picture [width] wide. True when one of its cells changed. */
    internal fun read(data: ByteBuffer, row: LineRow, width: Int): Boolean {
        if (!cells(data, row)) return false
        if (decoded() != null || !BeaconLine.starts(cells)) return true

        // The line is there and can't be read: the addon may have been told another height.
        val before = row.short
        val right = (0..LineRow.MAX_SHORT).filter { short ->
            row.short = short
            row.fits(short, width) && cells(data, row).let { decoded() != null }
        }
        // Neighbours read the same pixels here, not so far out as the log is: DebugStrip finds the one.
        row.short = if (0 in right) 0 else right.getOrNull(right.size / 2) ?: before
        cells(data, row)

        return true
    }

    // The byte order of the buffer (RGBA or BGRA) is whichever one the magic fits.
    private fun decoded() = BeaconLine.decode(cells) ?: BeaconLine.decode(cells, swapped = true)

    private fun cells(data: ByteBuffer, row: LineRow): Boolean {
        var changed = false
        for (i in cells.indices) {
            val cell = row.cell(data, BeaconLine.FIRST + i)
            if (cells[i] == cell) continue
            cells[i] = cell
            changed = true
        }

        return changed
    }

    /** The same for [AskLine], after [read]. */
    internal fun readAsks(data: ByteBuffer, row: LineRow, width: Int) = askBlock.read(data, row, width)

    /** The same for [AddonKeyLine]. */
    internal fun readKey(data: ByteBuffer, row: LineRow, width: Int) = keyBlock.read(data, row, width)

    /** The places of our buttons, after [step]. */
    @Synchronized
    internal fun readPlaces(data: ByteBuffer, row: LineRow, width: Int) {
        val swapped = message?.swapped ?: return
        if (!placeBlock.read(data, row, width)) return
        // A page that can't be read keeps what is known: the same pixels are read again in the next frame.
        if (placeBlock.on) PressPlaceLine.decode(placeBlock.cells, swapped)?.let(places::see) else places.clear()
    }

    /**
     * A part of the line beside the message, from the pixel [first] on, which is there only now and then. Costs its first pixel, and the few that can be moved to,
     * while it is dark. [head]: the number of cells at its start that change with any other, 0 for none. [good]: whether the cells can be read beside the message.
     */
    private class Block(private val first: Int, count: Int, private val start: Int, private val head: Int = 0, private val good: (IntArray, BeaconLine.Message) -> Boolean) {
        val cells = IntArray(count) { NONE }
        var on = false
            private set
        private var settled = false

        /** True when one of its cells changed. */
        fun read(data: ByteBuffer, row: LineRow, width: Int): Boolean {
            val found = !lit(data, row, width) && find(data, row, width)
            if (!found && !lit(data, row, width)) {
                if (!on) return false
                clear()
                return true
            }
            on = true
            if (found) return true.also { settled = true }
            if (settled && head > 0 && sameHead(data, row) || !take(data, row)) return false

            settled = readable() || find(data, row, width)
            if (!settled) take(data, row)
            return true
        }

        fun clear() {
            on = false
            settled = false
            cells.fill(NONE)
        }

        private fun sameHead(data: ByteBuffer, row: LineRow): Boolean {
            for (i in 0 until head) if (row.cell(data, first + i) != cells[i]) return false
            return true
        }

        private fun readable() = decoded()?.let { good(cells, it) } == true

        private fun lit(data: ByteBuffer, row: LineRow, width: Int) = row.reaches(data, first + cells.size - 1, width) && row.cell(data, first) == start

        /** Out here only one [LineRow.short] fits, as for the log (DebugStrip.find). The beacon itself reads the same with the first few as with none. */
        private fun find(data: ByteBuffer, row: LineRow, width: Int): Boolean {
            val about = row.short
            for (short in (about - NEAR).coerceAtLeast(0)..about + NEAR) {
                if (!row.fits(short, width)) continue
                row.short = short
                if (!lit(data, row, width)) continue
                take(data, row)
                if (readable()) return true
            }
            row.short = about
            return false
        }

        private fun take(data: ByteBuffer, row: LineRow): Boolean {
            var changed = false
            for (i in cells.indices) {
                val cell = row.cell(data, first + i)
                if (cells[i] == cell) continue
                cells[i] = cell
                changed = true
            }
            return changed
        }
    }

    /** What stands there beside this [message]; a frame that can't be read keeps the one before, which then gets too old for a finger ([AddonKeyGuard]). */
    private fun keyOf(message: BeaconLine.Message): AddonKey? {
        val read = if (keyBlock.on) AddonKeyLine.decode(keyBlock.cells, message.sums, message.swapped) else null
        keyGood = read != null || !keyBlock.on || message.bits == null
        if (keyGood) keyRead = read.takeIf { message.bits != null }
        return keyRead?.key
    }

    /** A torn frame keeps what was asked before, for as long as the beacon itself may be missing. */
    private fun asksOf(message: BeaconLine.Message, now: Long): Asks {
        val read = if (askBlock.on) AskLine.decode(askBlock.cells, message.sums, message.swapped) else Asks.NONE
        if (read != null || now - asksAt >= STALE_MS) asks = read ?: Asks.NONE
        if (read != null) asksAt = now
        return asks
    }

    /**
     * After [read]: [STATE] when the state differs from the last one handed over and is now [pending], [UI] when the rest does and is now
     * [pendingUi]. The checksum drops a torn frame, so one good frame is enough. Decodes only when a pixel changed: a steady line costs no allocation.
     */
    @Synchronized
    internal fun step(changed: Boolean, now: Long): Int {
        if (changed || asks !== Asks.NONE && now - asksAt >= STALE_MS) {
            message = decoded()
            ui = message?.let { BeaconUi.of(it.ui).copy(asks = asksOf(it, now), key = keyOf(it)) }
        }
        val read = message ?: return 0

        if (keyGood) keyGuard.see(keyRead, now)
        countTaps(read.ui, lost = now - uiAt >= STALE_MS)
        uiAt = now
        var due = 0
        if (ui != uiEmitted) {
            uiEmitted = ui
            pendingUi = ui
            due = UI
        }
        val bits = read.bits ?: return due

        sampleAt = now
        if (bits == emitted) return due
        emitted = bits
        pending = bits

        return due or STATE
    }

    /**
     * The addon's count of taps on the gear's Quick Options. Only one more than the count before is a tap:
     * the first count after a start or a lost beacon is where counting begins, a UI load starts again at 0, and an addon without the count sends 0.
     */
    private fun countTaps(message: ByteArray, lost: Boolean) {
        val menu = message[BeaconLine.MENU_TAPS].toInt() and 255
        if (!lost && menuTaps != NONE && menu == menuTaps % 255 + 1) menuDue = true
        menuTaps = menu
    }

    /** True once for each tap on Quick Options. */
    @Synchronized
    internal fun takeMenuTap() = menuDue.also { menuDue = false }

    /** True when the last valid message is older than [STALE_MS] and null must be delivered. */
    @Synchronized
    internal fun expireUi(now: Long): Boolean {
        if (uiEmitted == null || now - uiAt < STALE_MS) return false

        uiEmitted = null
        pendingUi = null

        return true
    }

    /** True when the last valid state is older than [STALE_MS] and null must be delivered. */
    @Synchronized
    internal fun expire(now: Long): Boolean {
        if (emitted == NONE || now - sampleAt < STALE_MS) return false

        emitted = NONE
        pending = NONE
        placeBlock.clear()
        places.clear()

        return true
    }

    @Synchronized
    internal fun reset() {
        emitted = NONE
        pending = NONE
        sampleAt = 0L
        cells.fill(NONE)
        row.short = 0
        missingRows = 0
        message = null
        ui = null
        askBlock.clear()
        keyBlock.clear()
        keyGood = true
        keyRead = null
        keyGuard.reset()
        placeBlock.clear()
        places.clear()
        asks = Asks.NONE
        asksAt = 0L
        uiAt = 0L
        uiEmitted = null
        pendingUi = null
        menuTaps = NONE
        menuDue = false
        seen = false
        logged = false
        warned = false
    }
}
