package app.gamenative.wow.touch

import app.gamenative.wow.touch.BeaconReader.STATE
import app.gamenative.wow.touch.BeaconReader.UI
import app.gamenative.wow.touch.LinePicture.Companion.message
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/** What other addons ask for, beside the beacon. The rows are the ones beacon_spec.lua checks the addon against. */
class AskLineTest {
    private class Row(val bytes: IntArray, val beacon: IntArray, val cells: IntArray)

    private val rows = listOf("src/test/lua/ask_line_fixture.txt", "app/src/test/lua/ask_line_fixture.txt").map(::File).first { it.exists() }
        .readLines().filter { !it.startsWith("#") }.map { line ->
            val (bytes, beacon, cells) = line.split(' ')
            Row(bytes.chunked(2).map { it.toInt(16) }.toIntArray(), beacon.map { it - '0' }.toIntArray(), cells.map { it - '0' }.toIntArray())
        }
    private val line = LineRow()

    @Before fun clear() = BeaconReader.reset()

    /** One frame the game presents, as onFrame reads it. */
    private fun frame(beacon: IntArray, asks: IntArray?, now: Long, width: Int = 1414, short: Int = 0, blueFirst: Boolean = false): Int {
        val picture = LinePicture(beacon, IntArray(320) { it % 8 }, width, 816, blueFirst = blueFirst, short = short, asks = asks)
        assertTrue(line.open(picture.data, picture.stride, width, picture.height))
        val changed = BeaconReader.read(picture.data, line, width)
        return BeaconReader.step(BeaconReader.readAsks(picture.data, line, width) || changed, now)
    }

    private val asks get() = BeaconReader.pendingUi?.asks

    /** The pixels for [bytes] beside [beacon], as Beacon.lua makes them. */
    private fun cells(beacon: IntArray, vararg bytes: Int): IntArray {
        val all = bytes.copyOf(15)
        val sums = AskLine.sums(all, BeaconLine.decode(beacon)!!.sums)
        for (n in 0..3) all[11 + n] = sums ushr 24 - 8 * n and 255
        return IntArray(40) { i -> (0..2).fold(0) { acc, k -> acc shl 1 or (all[(3 * i + k) / 8] shr 7 - (3 * i + k) % 8 and 1) } }
    }

    @Test fun readsTheFixtureInBothByteOrders() {
        assertEquals(5, rows.size)
        for (blueFirst in listOf(false, true)) {
            val read = rows.mapIndexed { i, row ->
                frame(row.beacon, row.cells, i * 16L, blueFirst = blueFirst)
                asks!!
            }
            assertEquals(Asks(hideStick = true), read[0])
            assertEquals(Asks(hideStick = true, hideButtons = true, renewals = 255, focus = 17), read[1])
            assertEquals(7 to 2, read[2].renewals to read[2].focus)
            assertEquals(listOf(BeaconUi.Box(40 / 63f, 3 / 63f, 1f, 60 / 63f), BeaconUi.Box(0f, 0f, 20 / 63f, 1f)), read[2].areas)
            assertTrue("no area without a size", read[3].run { hideStick && hideButtons && numbers && voice && areas.isEmpty() })
            assertEquals(Asks(numbers = true, voice = true, focus = 5), read[4])
        }
    }

    @Test fun theTestsPainterIsTheAddons() = rows.forEach { assertEquals(it.cells.toList(), cells(it.beacon, *it.bytes).toList()) }

    @Test fun oneWrongPixelOrAnotherFramesBeaconIsNothing() {
        for (row in rows) {
            val (sums, other) = BeaconLine.decode(row.beacon)!!.sums to BeaconLine.decode(message(77))!!.sums
            assertNotNull(AskLine.decode(row.cells, sums, false))
            assertNull(AskLine.decode(row.cells, other, false))
            for (i in row.cells.indices) for (wrong in 1..7) {
                assertNull("pixel $i", AskLine.decode(row.cells.copyOf().also { it[i] = it[i] xor wrong }, sums, false))
            }
        }
    }

    /** An addon from before this, or no addon that asks: dark pixels there, and all as it was. */
    @Test fun withoutAsksOnlyTheBeaconCounts() {
        assertEquals(STATE or UI, frame(message(5), null, 0))
        assertEquals(Asks.NONE, asks)
        assertEquals("the same frame again", 0, frame(message(5), null, 16))
        assertEquals("a picture that ends before it", STATE, frame(message(6), null, 32, width = 390))
        assertEquals(Asks.NONE, asks)
    }

    @Test fun asksComeAndGoWithTheirPixels() {
        val beacon = message(1)
        frame(beacon, null, 0)
        assertEquals(UI, frame(beacon, cells(beacon, 0x41, 1), 16))
        assertTrue(asks!!.hideStick)
        assertEquals(0, frame(beacon, cells(beacon, 0x41, 1), 32))
        assertEquals("the beacon changes, the wish stays", STATE, frame(message(5), cells(message(5), 0x41, 1), 48))
        assertTrue(asks!!.hideStick)
        assertEquals(UI, frame(message(5), null, 64))
        assertEquals(Asks.NONE, asks)
    }

    @Test fun aTornFrameKeepsThemButNotForLong() {
        val beacon = message(1)
        val good = cells(beacon, 0x41, 1)
        val torn = good.copyOf().also { it[20] = it[20] xor 3 }
        frame(beacon, good, 0)
        assertEquals(0, frame(beacon, torn, 16))
        assertTrue(asks!!.hideStick)
        for (now in 100L..1400L step 100) frame(beacon, torn, now)
        assertTrue(asks!!.hideStick)
        frame(beacon, torn, 1600)
        assertFalse("the controls are back", asks!!.hideStick)
    }

    /** The client told the addon a smaller picture, so each cell is a bit wider than a pixel: this far right only one width fits. */
    @Test fun aLineDrawnForASmallerPictureIsRead() {
        var now = 0L
        for (short in 0..LineRow.MAX_SHORT) for (blueFirst in listOf(false, true)) {
            BeaconReader.reset()
            now += 100
            val beacon = message(1000 + short)
            frame(beacon, cells(beacon, 0x41, 3, short), now, 1766, short, blueFirst)
            assertEquals("$short", Asks(hideStick = true, hideButtons = true, renewals = short), asks)
        }
    }

    /** The friends of Heal mode over the app's buttons: a finger there is the game's, but no drag of a window. */
    @Test fun ourOwnButtonsAreApartFromTheAreasOfOtherAddons() {
        val beacon = message(1)
        val areas = intArrayOf(0xa0, 0x3f, 0xfc, 0x00, 0x05, 0x3f)
        frame(beacon, cells(beacon, 0x41, 16, 1, 0, *areas), 0)
        val over = listOf(BeaconUi.Box(40 / 63f, 3 / 63f, 1f, 60 / 63f), BeaconUi.Box(0f, 0f, 20 / 63f, 1f))
        assertEquals(Asks(renewals = 1, over = over), asks)
        assertEquals("not renewed", Asks(renewals = 1), liveAsks(asks!!, 1000, 3001))
        assertEquals(WowTouchLayer.shown("key:JUMP", SessionMode.TOUCH, BeaconState(1), true), WowTouchLayer.shown("key:JUMP", SessionMode.TOUCH, BeaconState(1), true, asks = asks!!))
        assertTrue(AskLine.setting(false).contains("over = true"))
    }

    @Test fun aHoldThatIsNotRenewedEnds() {
        val held = Asks(hideStick = true, hideButtons = true, numbers = true, voice = true, renewals = 4, areas = listOf(BeaconUi.Box(0f, 0f, 1f, 1f)))
        assertEquals(held, liveAsks(held, 1000, 3000))
        assertEquals("the keyboard and microphone are not a hold", Asks(numbers = true, voice = true, renewals = 4), liveAsks(held, 1000, 3001))
        val keyboard = Asks(numbers = true)
        assertEquals(keyboard, liveAsks(keyboard, 0, 1_000_000))
    }

    @Test fun asksOnlyEverHide() {
        val world = BeaconState(1)
        val ids = listOf("stick", "mic", "key:CHAT", "key:JUMP", "latch", "key:USE")
        fun shown(asks: Asks, beacon: BeaconState = world) =
            ids.filter { WowTouchLayer.shown(it, SessionMode.TOUCH, beacon, padVoice = true, asks = asks) }
        val use = BeaconState(1 or (1 shl 19))
        val all = shown(Asks.NONE, use)
        assertTrue(all.containsAll(listOf("stick", "mic", "key:CHAT", "key:JUMP", "latch", "key:USE")))
        assertEquals(listOf("key:JUMP", "latch", "key:USE"), shown(Asks(hideStick = true), use))
        assertEquals(listOf("stick", "mic", "key:CHAT"), shown(Asks(hideButtons = true), use))
        for (bits in listOf(0, 1, 1 shl 1, 1 shl 3, 1 shl 4, 1 shl 20)) for (asks in listOf(Asks(hideStick = true), Asks(hideButtons = true), Asks(numbers = true, voice = true))) {
            assertTrue("$bits $asks", shown(Asks.NONE, BeaconState(bits)).containsAll(shown(asks, BeaconState(bits))))
        }
    }

    @Test fun theBoxMicrophoneIsThereWhileTyping() {
        val typing = BeaconState(1 or (1 shl 3))
        fun shown(mode: SessionMode, beacon: BeaconState?) = WowTouchLayer.shown(WowTouchLayer.BOX_MIC, mode, beacon, padVoice = true)
        assertTrue(shown(SessionMode.TOUCH, typing) && shown(SessionMode.DESKTOP, typing))
        assertFalse(shown(SessionMode.TOUCH, BeaconState(1)) || shown(SessionMode.TOUCH, null) || shown(SessionMode.TOUCH, BeaconState(typing.bits or (1 shl 4))))
    }

    /** As much room as API.lua keeps free in the box. */
    @Test fun theBoxMicrophoneIsAtItsRightEnd() {
        fun at(top: Int, bottom: Int) = WowTouchLayer.boxMicBounds(intArrayOf(100, top, 700, bottom), 2f).toList()
        assertEquals("as high as the box", listOf(620, 100, 700, 180), at(100, 180))
        assertEquals("not under 32 dp", listOf(636, 88, 700, 152), at(100, 140))
        assertEquals("not over 44 dp", listOf(612, 156, 700, 244), at(100, 300))
    }
}
