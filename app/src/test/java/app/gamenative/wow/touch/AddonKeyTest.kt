package app.gamenative.wow.touch

import android.app.Application
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.core.view.children
import app.gamenative.wow.touch.BeaconReader.STATE
import app.gamenative.wow.touch.BeaconReader.UI
import app.gamenative.wow.touch.LinePicture.Companion.message
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.WindowManager
import com.winlator.xserver.XServer
import com.winlator.xserver.XKeycode
import io.mockk.every
import io.mockk.mockk
import java.io.File
import java.lang.reflect.Proxy
import java.time.Duration
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowSystemClock

/** The key other addons' buttons can bring about: read from the line, laid over the button, and sent only for a finger that means it. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class AddonKeyTest {
    private class Row(val bytes: IntArray, val beacon: IntArray, val cells: IntArray)

    private val rows = listOf("src/test/lua/key_line_fixture.txt", "app/src/test/lua/key_line_fixture.txt").map(::File).first { it.exists() }
        .readLines().filter { !it.startsWith("#") }.map { line ->
            val (bytes, beacon, cells) = line.split(' ')
            Row(bytes.chunked(2).map { it.toInt(16) }.toIntArray(), beacon.map { it - '0' }.toIntArray(), cells.map { it - '0' }.toIntArray())
        }
    private val app = RuntimeEnvironment.getApplication()
    private val line = LineRow()
    private val guard = AddonKeyGuard()
    private val box = BeaconUi.Box(0.5f, 0.5f, 0.55f, 0.6f)
    private val keys = mutableListOf<Any?>()

    @Before fun clear() = BeaconReader.reset()

    @After fun detach() {
        TouchSession.detach()
        BeaconReader.disarm()
    }

    private fun frame(beacon: IntArray, key: IntArray?, now: Long, width: Int = 1414, short: Int = 0, blueFirst: Boolean = false, asks: IntArray? = null): Int {
        val picture = LinePicture(beacon, IntArray(320) { it % 8 }, width, 816, blueFirst = blueFirst, short = short, asks = asks, key = key)
        assertTrue(line.open(picture.data, picture.stride, width, picture.height))
        val changed = BeaconReader.read(picture.data, line, width)
        val asked = BeaconReader.readAsks(picture.data, line, width)
        return BeaconReader.step(BeaconReader.readKey(picture.data, line, width) || asked || changed, now)
    }

    private val read get() = BeaconReader.pendingUi?.key

    private fun signed(beacon: IntArray, bytes: IntArray, count: Int): IntArray {
        val all = bytes.copyOf(count + 4)
        val sums = AskLine.sums(all, BeaconLine.decode(beacon)!!.sums, count)
        for (n in 0..3) all[count + n] = sums ushr 24 - 8 * n and 255
        return IntArray((count + 4) * 8 / 3) { i -> (0..2).fold(0) { acc, k -> acc shl 1 or (all[(3 * i + k) / 8] shr 7 - (3 * i + k) % 8 and 1) } }
    }

    /** The pixels Beacon.lua makes beside [beacon]. */
    private fun cells(beacon: IntArray, owner: Int = 1, renewals: Int = 0, at: BeaconUi.Box = box): IntArray {
        val bytes = IntArray(14)
        bytes[0] = 0x4B
        bytes[1] = 1
        bytes[2] = owner
        bytes[3] = renewals
        listOf(at.left, at.top, at.right, at.bottom).forEachIndexed { n, share ->
            val whole = (share * 65535 + 0.5f).toInt()
            bytes[4 + 2 * n] = whole shr 8
            bytes[5 + 2 * n] = whole and 255
        }
        return signed(beacon, bytes, 14)
    }

    // The line --------------------------------------------------------------------------------------------------------------------------

    @Test fun readsTheFixtureInBothByteOrders() {
        assertEquals(3, rows.size)
        for (blueFirst in listOf(false, true)) {
            val got = rows.mapIndexed { i, row ->
                frame(row.beacon, row.cells, i * 16L, blueFirst = blueFirst)
                read!!
            }
            assertEquals(listOf(1, 255, 7), got.map { it.owner })
            assertEquals(BeaconUi.Box(0f, 0f, 1f, 1f), got[1].box)
            assertEquals(0.8125f, got[2].box.bottom, 0.0001f)
        }
        rows.forEach { assertEquals(it.cells.toList(), signed(it.beacon, it.bytes, 14).toList()) }
    }

    @Test fun oneWrongPixelOrAnotherFramesBeaconIsNothing() {
        for (row in rows) {
            val (sums, other) = BeaconLine.decode(row.beacon)!!.sums to BeaconLine.decode(message(77))!!.sums
            assertNotNull(AddonKeyLine.decode(row.cells, sums, false))
            assertNull(AddonKeyLine.decode(row.cells, other, false))
            for (i in row.cells.indices) for (wrong in 1..7) {
                assertNull("pixel $i", AddonKeyLine.decode(row.cells.copyOf().also { it[i] = it[i] xor wrong }, sums, false))
            }
        }
        val beacon = message(1)
        assertNull("no size", AddonKeyLine.decode(cells(beacon, at = BeaconUi.Box(0.5f, 0.5f, 0.5f, 0.6f)), BeaconLine.decode(beacon)!!.sums, false))
    }

    /** An addon from before this, or none that wants it: dark pixels, and all as it was. */
    @Test fun withoutTheBlockNothingChanges() {
        assertEquals(STATE or UI, frame(message(5), null, 0))
        assertNull(read)
        assertEquals(0, frame(message(5), null, 16))
        assertEquals("a picture that ends before it", STATE, frame(message(6), null, 32, width = 440))
        assertNull(read)
    }

    @Test fun itStandsBesideTheWishesAndGoesAtOnce() {
        val beacon = message(1)
        val asks = signed(beacon, intArrayOf(0x41, 1), 11)
        assertEquals(STATE or UI, frame(beacon, cells(beacon), 0, asks = asks))
        assertTrue(read != null && BeaconReader.pendingUi!!.asks.hideStick)
        assertEquals("only the counter: nothing for main", 0, frame(beacon, cells(beacon, renewals = 1), 16, asks = asks))
        assertEquals(UI, frame(beacon, null, 32, asks = asks))
        assertNull(read)
        assertTrue(BeaconReader.pendingUi!!.asks.hideStick)
        frame(message(1, shown = false), cells(message(1, shown = false)), 48)
        assertNull("the interface is hidden", read)
    }

    @Test fun aLineDrawnForASmallerPictureIsRead() {
        var now = 0L
        for (short in 0..LineRow.MAX_SHORT) for (blueFirst in listOf(false, true)) for (withAsks in listOf(false, true)) {
            BeaconReader.reset()
            now += 100
            val beacon = message(1000 + short)
            frame(beacon, cells(beacon, owner = 1 + short), now, 1766, short, blueFirst, if (withAsks) signed(beacon, intArrayOf(0x41, 3, short), 11) else null)
            assertEquals("$short", 1 + short, read?.owner)
            if (withAsks) assertEquals(short, BeaconReader.pendingUi!!.asks.renewals)
        }
    }

    // A finger ------------------------------------------------------------------------------------------------------------------------

    private fun see(now: Long, owner: Int = 1, renewals: Int = 0, at: BeaconUi.Box = box) = guard.see(AddonKeyLine.Reading(AddonKey(owner, at), renewals), now)
    private fun counts(now: Long, owner: Int = 1, at: BeaconUi.Box = box) = guard.counts(AddonKey(owner, at), now)

    @Test fun aFingerCountsOnlyOnAPlaceThatHasStood() {
        see(1000)
        assertFalse(counts(1000))
        see(1100)
        assertFalse(counts(1149))
        assertTrue(counts(1150))
    }

    /** The fight: the addon takes its place away, the app may still have the view, and its finger is nothing. */
    @Test fun aPlaceThatIsGoneTakesNoFinger() {
        for (now in 1000L..1400L step 50) see(now)
        assertTrue(counts(1400))
        guard.see(null, 1416)
        assertFalse(counts(1416))
        assertNull(guard.live(1416))
        see(1432)
        assertFalse("back again: it has to stand first", counts(1432))
    }

    @Test fun aPlaceThatMovesOrChangesHandsTakesNoFinger() {
        for (now in 1000L..1400L step 50) see(now)
        see(1416, owner = 2)
        assertFalse("the view is still the first one's", counts(1416))
        assertFalse(counts(1416, owner = 2))
        for (now in 1450L..1600L step 50) see(now, owner = 2)
        assertTrue(counts(1600, owner = 2))
        // An addon that slides its button under the finger, a pixel each frame.
        for (n in 1..60) {
            val at = box.copy(left = box.left + n / 1000f)
            see(1600L + 16 * n, owner = 2, at = at)
            assertFalse(counts(1600L + 16 * n, owner = 2, at = at))
        }
    }

    @Test fun anOldReadingOrAStoppedCounterTakesNoFinger() {
        for (now in 1000L..1400L step 50) see(now)
        assertTrue(counts(1650))
        assertFalse("no frame for longer than that", counts(1651))
        see(1700)
        assertFalse("a gap is a new beginning", counts(1700))
        for (now in 1750L..3700L step 50) see(now)
        assertTrue(counts(3700))
        see(3750)
        assertFalse("its addon has stopped", counts(3750))
        assertNull(guard.live(3750))
        see(3800, renewals = 1)
        assertTrue(counts(3800))
    }

    // The view --------------------------------------------------------------------------------------------------------------------------

    private val sink = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(TouchSink::class.java)) { _, method, args ->
        if (method.name == "tap") keys += args[0]
        null
    } as TouchSink

    private fun touch(view: View, action: Int, late: Long = 0) = SystemClock.uptimeMillis().let { now ->
        MotionEvent.obtain(now, now - late, action, 5f, 5f, 0).let { event -> view.dispatchTouchEvent(event).also { event.recycle() } }
    }

    @Test fun oneFingerIsOneKeyHoweverLongItStays() {
        var yes = true
        val view = AddonKeyView(app, sink) { yes }.apply { laid = AddonKey(1, box) }
        ShadowSystemClock.advanceBy(Duration.ofSeconds(5))
        assertTrue(touch(view, MotionEvent.ACTION_DOWN))
        assertEquals(listOf<Any?>(Chord(listOf(XKeycode.KEY_CTRL_L, XKeycode.KEY_SHIFT_L), XKeycode.KEY_F2)), keys)
        repeat(50) { touch(view, MotionEvent.ACTION_MOVE) }
        touch(view, MotionEvent.ACTION_POINTER_DOWN)
        touch(view, MotionEvent.ACTION_UP)
        assertEquals(1, keys.size)

        yes = false
        assertTrue("kept, so nothing under it gets the finger", touch(view, MotionEvent.ACTION_DOWN))
        yes = true
        assertTrue(touch(view, MotionEvent.ACTION_MOVE))
        assertTrue("it waited in the queue", touch(view, MotionEvent.ACTION_DOWN, late = 251))
        view.laid = null
        assertTrue(touch(view, MotionEvent.ACTION_DOWN))
        assertEquals(1, keys.size)
    }

    @Test fun onlyASizeAFingerCanMean() {
        fun size(w: Float, h: Float) = WowTouchLayer.addonKeyBounds(BeaconUi.Box(0.1f, 0.1f, 0.1f + w / 3000, 0.1f + h / 1500), 3000, 1500, 3000, 1500, true, 3f)
        assertNotNull(size(78f, 78f))
        assertNotNull(size(360f, 360f))
        assertNull(size(70f, 200f))
        assertNull(size(200f, 70f))
        assertNull(size(370f, 200f))
        assertNull("the whole screen", WowTouchLayer.addonKeyBounds(BeaconUi.Box(0f, 0f, 1f, 1f), 3000, 1500, 3000, 1500, true, 3f))
        assertNull("the screen turns", WowTouchLayer.addonKeyBounds(box, 1500, 3000, 3000, 1500, true, 3f))
        assertArrayEquals(intArrayOf(1500, 750, 1650, 900), WowTouchLayer.addonKeyBounds(box, 3000, 1500, 1500, 750, true, 3f))
        assertTrue("the largest main button of the grid", AddonKey.fits(intArrayOf(0, 0, 696, 696), 3f, AddonKey.USE_MOST_DP))
        assertFalse(AddonKey.fits(intArrayOf(0, 0, 730, 300), 3f, AddonKey.USE_MOST_DP))
    }

    @Test fun whereItIsNotShown() {
        fun shown(mode: SessionMode, beacon: BeaconState?, upright: Boolean = false) = WowTouchLayer.shown(WowTouchLayer.ADDON_KEY, mode, beacon, padVoice = true, upright = upright)
        val world = BeaconState(1)
        assertTrue(shown(SessionMode.TOUCH, world))
        assertFalse(shown(SessionMode.TOUCH, null) || shown(SessionMode.PAD, world) || shown(SessionMode.DESKTOP, world))
        val window = BeaconState((0..24).map { 1 shl it }.first { BeaconState(it).window })
        val typing = BeaconState((0..24).map { 1 shl it }.first { BeaconState(it).typing })
        val edit = BeaconState((0..24).map { 1 shl it }.first { BeaconState(it).edit })
        assertFalse(shown(SessionMode.TOUCH, window) || shown(SessionMode.TOUCH, typing) || shown(SessionMode.TOUCH, edit))
        assertTrue("upright a window ends above it", shown(SessionMode.TOUCH, window, upright = true))
    }

    private fun attach() {
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo(2000, 1000))
        XServer::class.java.getField("windowManager").apply { isAccessible = true }.set(xServer, mockk<WindowManager>(relaxed = true))
        every { xServer.renderer.isFullscreen } returns true
        WowTouchLayer.attach(FrameLayout(app), xServer, mockk(relaxed = true), {}, {}, {}, {})
    }

    private fun lay() = WowTouchLayer.root!!.run {
        measure(View.MeasureSpec.makeMeasureSpec(2000, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
        layout(0, 0, 2000, 1000)
    }

    /** Heal mode's friends ([Asks.over]) can lie on the addon's button. The view is laid by hand, so this runs without [AddonKey.ON] too. */
    @Test fun aFingerOnAFriendOverTheKeyIsTheGames() {
        attach()
        val layer = WowTouchLayer.root as ViewGroup
        val key = layer.children.filterIsInstance<AddonKeyView>().single()
        val hits = mutableListOf<String>()
        key.setOnTouchListener { _, event -> if (event.actionMasked == MotionEvent.ACTION_DOWN) hits += "key"; true }
        layer.children.filterIsInstance<CursorGestureView>().single().setOnTouchListener { _, event -> if (event.actionMasked == MotionEvent.ACTION_DOWN) hits += "game"; true }

        fun tap(asks: IntArray): String {
            val beacon = message(1)
            frame(beacon, null, SystemClock.uptimeMillis(), asks = signed(beacon, asks, 11))
            TouchSession.onBeacon(1)
            TouchSession.onBeaconUi(BeaconReader.pendingUi)
            lay()
            key.visibility = View.VISIBLE
            key.layout(700, 300, 760, 360)
            val now = SystemClock.uptimeMillis()
            for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) MotionEvent.obtain(now, now, action, 730f, 330f, 0).let { layer.dispatchTouchEvent(it); it.recycle() }
            assertEquals("still there for the next finger", View.VISIBLE, key.visibility)
            return hits.joinToString().also { hits.clear() }
        }
        // 'A', flags (16: over), renewals, focus, an area in 63rds: the left half, or the right one.
        assertEquals("key", tap(intArrayOf(0x41, 0, 1)))
        assertEquals("game", tap(intArrayOf(0x41, 16, 2, 0, 0, 7, 255)))
        assertEquals("the friends are elsewhere", "key", tap(intArrayOf(0x41, 16, 3, 0, 32 * 4, 15, 255)))
        assertEquals("the arch is gone", "key", tap(intArrayOf(0x41, 0, 4)))
    }

    /** All of it together, from the picture to the key. Runs with [AddonKey.ON] only. */
    @Test fun fromTheLineToTheKey() {
        assumeTrue(AddonKey.ON)
        attach()
        fun view() = (WowTouchLayer.root as ViewGroup).children.filterIsInstance<AddonKeyView>().single()
        val beacon = message(1)
        fun stand(now: Int) {
            val at = BeaconUi.Box(0.5f, 0.4f, 0.53f, 0.46f)
            frame(beacon, cells(beacon, renewals = now % 256, at = at), SystemClock.uptimeMillis())
            TouchSession.onBeacon(1)
            TouchSession.onBeaconUi(BeaconReader.pendingUi)
            lay()
        }
        repeat(5) {
            ShadowSystemClock.advanceBy(Duration.ofMillis(50))
            stand(it)
        }
        assertEquals(View.VISIBLE, view().visibility)
        assertEquals(listOf(1000, 400, 1060, 460), view().run { listOf(left, top, right, bottom) })
        assertTrue(BeaconReader.keyGuard.counts(view().laid!!, SystemClock.uptimeMillis()))

        frame(beacon, null, SystemClock.uptimeMillis())
        assertFalse("gone from the line, the view not yet", BeaconReader.keyGuard.counts(view().laid!!, SystemClock.uptimeMillis()))
        TouchSession.onBeaconUi(BeaconReader.pendingUi)
        assertEquals(View.GONE, view().visibility)

        TouchSettings.set(app, TouchOption.ADDON_INTERACT, false)
        repeat(5) {
            ShadowSystemClock.advanceBy(Duration.ofMillis(50))
            stand(it)
        }
        assertEquals("the player's switch", View.GONE, view().visibility)
    }
}
