package app.gamenative.wow.touch

/**
 * What other addons ask for through ForeverGoAPI (API.lua). They can only hide some of the app's controls, choose the digits keyboard, offer
 * a microphone that waits for a finger, and say where a finger is on UI. No key follows from any of it.
 *
 * [renewals] counts on while what must not outlive its addon ([held]) is still true: TouchSession drops that when it stops. [focus] counts every change of
 * the focused edit box. [numbers] and [voice] are about that box ([BeaconUi.edit]). [over] is our own addon's: buttons of the game that lie under the
 * app's (the friends of Heal mode), where a finger is the game's.
 */
data class Asks(
    val hideStick: Boolean = false,
    val hideButtons: Boolean = false,
    val numbers: Boolean = false,
    val voice: Boolean = false,
    val renewals: Int = 0,
    val focus: Int = 0,
    val areas: List<BeaconUi.Box> = emptyList(),
    val over: List<BeaconUi.Box> = emptyList(),
) {
    val held get() = hideStick || hideButtons || areas.isNotEmpty() || over.isNotEmpty()

    companion object {
        val NONE = Asks()
    }
}

/**
 * [Asks] on the addon's line, right of the log: 'A', flags, [Asks.renewals], [Asks.focus], two areas of 3 bytes (left, top, right, bottom in
 * 63rds of the screen), a spare byte, and the sums of the beacon's own four check bytes and those eleven, so it is of the same frame.
 * The addon paints it only when Settings.lua says that this app knows it ([setting]), and only while an addon asks for something. The beacon
 * itself stays as it is: an older app or addon never meets this.
 */
object AskLine {
    const val FIRST = LineRow.WIDTH
    const val CELLS = 40

    /** The first cell of 'A', in both colour orders: without it nothing more is read. */
    const val START = 2

    /** What this app can do for them, for the addon. [interact]: [AddonKeyLine] too. places: [PressPlaceLine]. */
    fun setting(interact: Boolean) = "signal = { asks = 1, controls = true, digits = true, voice = true, areas = true, over = true, places = 1${if (interact) ", interact = true" else ""} }"
    private const val BYTES = CELLS * 3 / 8
    private const val SUMMED = BYTES - 4
    private const val MAGIC = 0x41

    fun decode(cells: IntArray, beaconSums: Int, swapped: Boolean): Asks? {
        val bytes = IntArray(BYTES).also { LineRow.unpack(cells, BYTES, swapped, it) }
        if (bytes[0] != MAGIC || !signed(bytes, SUMMED, beaconSums)) return null

        fun flag(bit: Int) = bytes[1] shr bit and 1 == 1
        val (areas, over) = listOfNotNull(area(bytes, 4), area(bytes, 7)).partition { !flag(4) }
        return Asks(flag(0), flag(1), flag(2), flag(3), bytes[2], bytes[3], areas, over)
    }

    private fun area(bytes: IntArray, at: Int): BeaconUi.Box? {
        val all = bytes[at] shl 16 or (bytes[at + 1] shl 8) or bytes[at + 2]
        fun edge(n: Int) = (all shr 18 - 6 * n and 63) / 63f
        return BeaconUi.Box(edge(0), edge(1), edge(2), edge(3)).takeIf { it.left < it.right && it.top < it.bottom }
    }

    /** Whether the four bytes after the first [count] are their sums. */
    internal fun signed(bytes: IntArray, count: Int, beaconSums: Int) = (count until count + 4).fold(0) { acc, n -> acc shl 8 or bytes[n] } == sums(bytes, beaconSums, count)

    internal fun sums(bytes: IntArray, beaconSums: Int, count: Int = SUMMED): Int {
        var (a, b) = 0 to 0
        for (n in 0 until 4 + count) {
            a += if (n < 4) beaconSums ushr 24 - 8 * n and 255 else bytes[n - 4]
            b += a
        }
        return b shl 16 or a
    }
}
