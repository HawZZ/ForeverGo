package app.gamenative.wow.touch

import android.app.Application
import android.content.ClipData
import android.content.ClipboardManager
import android.os.Looper
import android.os.SystemClock
import android.view.HapticFeedbackConstants.KEYBOARD_TAP
import android.view.HapticFeedbackConstants.LONG_PRESS
import android.view.MotionEvent
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.core.view.children
import androidx.core.view.isVisible
import app.gamenative.wow.touch.LinePicture.Companion.message
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.WindowManager
import com.winlator.xserver.XServer
import io.mockk.every
import io.mockk.mockk
import java.io.File
import java.time.Duration
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowSystemClock

private const val TYPING = 1 or (1 shl 3)

/**
 * From the picture to the phone's tick, with the pixels the addon paints (press_places_spec.lua): a spell ticks as the finger lands and not
 * again when the click comes back. Uses only what was there before the places, so it can be run against the code from then.
 */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34], qualifiers = "w1000dp-h500dp-land")
class PressTickTest {
    private val app = RuntimeEnvironment.getApplication()
    private val pages = listOf("src/test/lua/press_places_fixture.txt", "app/src/test/lua/press_places_fixture.txt").map(::File).first { it.exists() }
        .readLines().filter { !it.startsWith("#") }.map { it.split(' ') }
    private val cursor get() = (WowTouchLayer.root as ViewGroup).children.filterIsInstance<CursorGestureView>().single()
    private val felt get() = shadowOf(cursor).lastHapticFeedbackPerformed()
    private var press = 0

    /** The middle of the first button of the fixture, as a share of the screen. */
    private val button = pages[0][4].split(',').map { it.toInt() / 1023f }.let { (l, t, r, b) -> (l + r) / 2 to (t + b) / 2 }

    @Before fun attach() {
        // The time of the last tick outlives a test, the clock does not.
        ShadowSystemClock.advanceBy(Duration.ofHours(1))
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo(2000, 1000))
        XServer::class.java.getField("windowManager").apply { isAccessible = true }.set(xServer, mockk<WindowManager>(relaxed = true))
        every { xServer.renderer.isFullscreen } returns true
        val host = FrameLayout(app)
        Robolectric.buildActivity(ComponentActivity::class.java).setup().get().setContentView(host)
        WowTouchLayer.attach(host, xServer, mockk(relaxed = true), {}, {}, {}, {})
        pass(0)
        pages.forEach { frame(places = it[3]) }
    }

    @After fun detach() {
        TouchSettings.set(app, TouchOption.HAPTICS, true)
        TouchSession.detach()
        BeaconReader.disarm()
        BeaconReader.reset()
    }

    private fun frame(bits: Int = 1, places: String? = pages[0][3]) {
        val picture = LinePicture(message(bits or press), width = 2000, height = 1000, places = places?.map { it - '0' }?.toIntArray())
        BeaconReader.onFrame(picture.data, 2000, 2000, 1000)
        pass(0)
    }

    private fun pass(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))

    private fun finger(action: Int, at: Pair<Float, Float> = button) {
        val now = SystemClock.uptimeMillis()
        MotionEvent.obtain(now, now, action, at.first * cursor.width, at.second * cursor.height, 0).let { WowTouchLayer.root!!.dispatchTouchEvent(it); it.recycle() }
    }

    /** What the addon does with each click on a button, a while later. */
    private fun clicked(after: Long = 200) {
        pass(after)
        press = press xor (1 shl 22)
        frame()
        pass(20)
    }

    /** Anything else, so the next tick shows. */
    private fun forget() = cursor.performHapticFeedback(LONG_PRESS).let { }

    @Test fun aSpellTicksAsTheFingerLandsAndOnlyThen() {
        forget()
        finger(MotionEvent.ACTION_DOWN)
        assertEquals("the finger is still down", KEYBOARD_TAP, felt)
        forget()
        pass(90)
        finger(MotionEvent.ACTION_UP)
        clicked()
        assertEquals("the click came back: no second tick", LONG_PRESS, felt)

        clicked()
        assertEquals("a press nobody ticked for, from a button the app does not know", KEYBOARD_TAP, felt)
    }

    @Test fun besideAButtonAndWithoutPlacesItIsAsBefore() {
        forget()
        finger(MotionEvent.ACTION_DOWN, 0.5f to 0.5f)
        pass(90)
        finger(MotionEvent.ACTION_UP, 0.5f to 0.5f)
        pass(300)
        assertEquals(LONG_PRESS, felt)

        frame(places = null)
        finger(MotionEvent.ACTION_DOWN)
        pass(90)
        finger(MotionEvent.ACTION_UP)
        assertEquals("an older addon, or a window over it", LONG_PRESS, felt)
        clicked()
        assertEquals(KEYBOARD_TAP, felt)
    }

    @Test fun inEditModeAndSwitchedOffNothing() {
        frame(bits = 1 or 16)
        forget()
        finger(MotionEvent.ACTION_DOWN)
        finger(MotionEvent.ACTION_UP)
        assertEquals("Edit Mode", LONG_PRESS, felt)
        frame()
        TouchSettings.set(app, TouchOption.HAPTICS, false)
        finger(MotionEvent.ACTION_DOWN)
        pass(90)
        finger(MotionEvent.ACTION_UP)
        clicked()
        assertNotEquals("vibration is off", KEYBOARD_TAP, felt)
    }

    /** A box whose Paste lies right over the button. */
    private fun typingBesideIt() {
        app.getSystemService(ClipboardManager::class.java).setPrimaryClip(ClipData.newPlainText("", "guide"))
        frame(bits = TYPING)
        val (x, y) = button
        TouchSession.onBeaconUi(BeaconUi(false, BeaconUi.Box(x - 0.2f, y - 0.05f, x - 0.03f, y + 0.05f)))
        TouchSession.onBeacon(TYPING)
        pass(0)
    }

    @Test fun pasteOverAButtonTicksOnceAndTheButtonNever() {
        typingBesideIt()
        val paste = (WowTouchLayer.root as ViewGroup).children.single { it is TextView }
        val (x, y) = button.first * cursor.width to button.second * cursor.height
        assertTrue("Paste covers the button", paste.isVisible && x > paste.left && x < paste.right && y > paste.top && y < paste.bottom)
        forget()
        finger(MotionEvent.ACTION_DOWN)
        assertEquals("the button under it", LONG_PRESS, felt)
        assertEquals("a tap, not a landing", -1, shadowOf(paste).lastHapticFeedbackPerformed())
        finger(MotionEvent.ACTION_UP)
        pass(0)
        assertEquals(KEYBOARD_TAP, shadowOf(paste).lastHapticFeedbackPerformed())
        paste.performHapticFeedback(LONG_PRESS)
        pass(1000)
        assertEquals("once", LONG_PRESS, shadowOf(paste).lastHapticFeedbackPerformed())
        assertEquals(LONG_PRESS, felt)
    }

    /** The gear is such a button, and the box keeps its focus through a press on it (buttons_spec.lua). */
    @Test fun aButtonPressedWhileTypingTicksOnce() {
        frame(bits = TYPING)
        forget()
        finger(MotionEvent.ACTION_DOWN)
        assertEquals(KEYBOARD_TAP, felt)
        forget()
        pass(90)
        finger(MotionEvent.ACTION_UP)
        pass(200)
        press = 1 shl 22
        frame(bits = TYPING or press)
        pass(20)
        assertEquals(LONG_PRESS, felt)
    }
}
