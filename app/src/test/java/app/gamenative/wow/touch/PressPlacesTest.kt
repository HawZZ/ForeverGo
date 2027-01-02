package app.gamenative.wow.touch

import app.gamenative.wow.touch.LinePicture.Companion.message
import java.io.File
import kotlin.random.Random
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Where the addon's buttons are, as the line says it, and what a finger there means for the tick. Nothing of it reaches the game. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class PressPlacesTest {
    private class Row(val page: Int, val pages: Int, val cells: IntArray, val edges: List<Int>)

    private val rows = listOf("src/test/lua/press_places_fixture.txt", "app/src/test/lua/press_places_fixture.txt").map(::File).first { it.exists() }
        .readLines().filter { !it.startsWith("#") }.map { line ->
            val (_, page, pages, cells, edges) = line.split(' ')
            Row(page.toInt(), pages.toInt(), IntArray(cells.length) { cells[it] - '0' }, edges.split(',').map(String::toInt))
        }
    private val line = LineRow()
    private val places get() = BeaconReader.places

    @Before @After fun clear() = BeaconReader.reset()

    private fun frame(cells: IntArray?, width: Int = 1766, short: Int = 0, blueFirst: Boolean = false, shown: Boolean = true) {
        val picture = LinePicture(message(1, shown = shown), width = width, height = 816, blueFirst = blueFirst, short = short, places = cells)
        assertTrue(line.open(picture.data, picture.stride, width, picture.height))
        BeaconReader.step(BeaconReader.read(picture.data, line, width), 0)
        BeaconReader.readPlaces(picture.data, line, width)
    }

    /** The middle of button [n] of a page, in a view twice the picture. */
    private fun on(row: Row, n: Int = 0) = row.edges.subList(4 * n, 4 * n + 4).let { (l, t, r, b) -> places.at((l + r) / 2046f * 3532, (t + b) / 2046f * 1632, 3532, 1632, 1766, 816, true) }

    @Test fun readsWhatTheAddonPaints() {
        assertEquals(2, rows.size)
        for (blueFirst in listOf(false, true)) for (short in listOf(0, 1, 22, LineRow.MAX_SHORT)) {
            BeaconReader.reset()
            line.short = short
            frame(rows[0].cells, short = short, blueFirst = blueFirst)
            assertTrue("$short", on(rows[0]))
            assertFalse("the other page is still to come", on(rows[1]))
            frame(rows[1].cells, short = short, blueFirst = blueFirst)
            for (row in rows) for (n in 0 until row.edges.size / 4) assertTrue("$short: $n", on(row, n))
            assertFalse(places.at(1766f, 816f, 3532, 1632, 1766, 816, true))
            frame(null, short = short, blueFirst = blueFirst)
            assertFalse("gone from the line", on(rows[0]) || on(rows[1]))
        }
    }

    @Test fun oneWrongPixelIsNoPage() {
        for (row in rows) for (i in row.cells.indices) for (wrong in 1..7) {
            assertNull("pixel $i", PressPlaceLine.decode(row.cells.copyOf().also { it[i] = it[i] xor wrong }, false))
        }
        frame(rows[0].cells.copyOf().also { it[100] = it[100] xor 1 })
        assertFalse(on(rows[0]))
        frame(rows[0].cells)
        assertTrue("read again, though its first pixels are the same", on(rows[0]))
    }

    @Test fun aNewSetEndsTheOldOne() {
        fun page(set: Int, page: Int, pages: Int, left: Float) = PressPlaceLine.Page(set, page, pages, listOf(BeaconUi.Box(left, 0f, left + 0.1f, 1f)))
        val all = PressPlaces()
        fun at(x: Float) = all.at(x * 1000, 100f, 1000, 500, 1000, 500, true)
        all.see(page(1, 0, 2, 0f))
        all.see(page(1, 1, 2, 0.5f))
        assertTrue(at(0.05f) && at(0.55f))
        all.see(page(2, 0, 2, 0.2f))
        assertTrue(at(0.25f))
        assertFalse(at(0.05f) || at(0.55f))
        assertFalse("the screen turns", all.at(250f, 100f, 1000, 500, 500, 1000, true))
        assertFalse("beside a picture that does not fill the view", all.at(250f, 10f, 1000, 800, 1000, 500, false))
        assertTrue(all.at(250f, 200f, 1000, 800, 1000, 500, false))
    }

    @Test fun anInterfaceThatIsGoneHasNoPlaces() {
        frame(rows[0].cells)
        assertTrue(on(rows[0]))
        assertTrue(BeaconReader.expire(60_000))
        assertFalse(on(rows[0]))
    }

    @Test fun anEchoIsTakenOnceAndNotForever() {
        val echo = PressEcho()
        assertFalse(echo.takes(0))
        echo.clicked(0)
        echo.clicked(100)
        assertTrue(echo.takes(583))
        assertTrue(echo.takes(600))
        assertFalse(echo.takes(601))
        echo.clicked(1000)
        assertFalse(echo.takes(1801))
    }

    // The finger ------------------------------------------------------------------------------------------------------------------------

    private fun reducer(button: Boolean = true) = GestureReducer(1f).apply { if (button) onButton = { x, _ -> x < 500 } }
    private val List<Out>.felt get() = filter { it == Out.Press || it == Out.Pressed }

    @Test fun aTapTicksAtOnceAndExpectsItsClick() {
        val r = reducer()
        assertEquals(listOf(Out.MoveTo(10f, 10f), Out.Press), r.down(0, 10f, 10f, 0))
        assertEquals(listOf(Out.Button(MouseButton.LEFT, true), Out.Pressed), r.up(0, 10f, 10f, 80))
        r.tick(200)
        assertEquals(emptyList<Out>(), (r.down(0, 600f, 10f, 1000) + r.up(0, 600f, 10f, 1080)).felt)
    }

    /** It can't be known yet that the finger will go on, so it has ticked. The page that turns still has its own. */
    @Test fun aSwipeAHoldAndTwoFingersExpectNoClick() {
        val hover = GestureReducer.Beacon(uiHover = true, window = false, at = 50)
        val r = reducer().apply { beacon = hover }
        assertEquals(listOf(Out.Press), (r.down(0, 100f, 10f, 0) + r.move(0, 200f, 10f, 60) + r.up(0, 200f, 10f, 120)).felt)
        r.cancel()
        assertEquals(listOf(Out.Press), (r.down(0, 100f, 10f, 1000) + r.tick(1450) + r.up(0, 100f, 10f, 1600)).felt)
        r.cancel()
        assertEquals("the second finger makes it no tap at all", listOf(Out.Press), (r.down(0, 100f, 10f, 2000) + r.down(1, 300f, 10f, 2050) + r.up(1, 300f, 10f, 2100) + r.up(0, 100f, 10f, 2120)).felt)
        r.cancel()
        r.beacon = hover.copy(at = 3050)
        assertEquals("a tap that slipped is a click", listOf(Out.Press, Out.Pressed), (r.down(0, 100f, 10f, 3000) + r.move(0, 112f, 10f, 3060) + r.up(0, 112f, 10f, 3080)).felt)
    }

    @Test fun aSpellWhileTheCameraTurnsTicksAsTheSecondFingerLands() {
        val r = reducer().apply { beacon = GestureReducer.Beacon(uiHover = false, window = false, at = 50) }
        assertEquals(emptyList<Out>(), (r.down(0, 600f, 10f, 0) + r.move(0, 700f, 10f, 60)).felt)
        assertEquals(listOf(Out.Press), r.down(1, 100f, 10f, 500).felt)
        assertEquals(listOf(Out.Pressed), r.up(1, 100f, 10f, 580).felt)
    }

    /** The same fingers, with and without buttons under them: the game is sent the same, at the same time. */
    @Test fun theGameIsSentTheSame() {
        val random = Random(7)
        repeat(3000) {
            val (with, without) = reducer() to reducer(button = false)
            val down = mutableMapOf<Int, Pair<Float, Float>>()
            var now = 0L
            repeat(30) {
                now += random.nextLong(1, 200)
                val beacon = GestureReducer.Beacon(random.nextBoolean(), random.nextInt(4) == 0, now - random.nextLong(0, 100), arch = random.nextInt(4) == 0)
                val id = random.nextInt(3)
                val old = down[id]
                val (x, y) = if (old == null || random.nextInt(3) == 0) random.nextInt(1000).toFloat() to random.nextInt(500).toFloat() else old.first + random.nextInt(-9, 9) to old.second
                val lift = random.nextBoolean()
                val (a, b) = listOf(with, without).map { r ->
                    r.beacon = beacon
                    if (old == null) r.down(id, x, y, now) else if (lift) r.up(id, x, y, now) else r.move(id, x, y, now)
                }
                if (old != null && lift) down.remove(id) else down[id] = x to y
                assertEquals(b, a - a.felt.toSet())
                assertEquals(without.wakeAt, with.wakeAt)
            }
        }
    }
}
