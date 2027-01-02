package app.gamenative.wow.touch

import android.app.Application
import android.os.Looper
import android.os.SystemClock
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.core.view.children
import com.winlator.renderer.GLRenderer
import com.winlator.widget.TouchpadView
import com.winlator.xserver.InputDeviceManagerButtonReleaseTest.HeadlessDrawable
import com.winlator.xserver.Pointer
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.XServer
import io.mockk.every
import io.mockk.mockk
import io.mockk.spyk
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val STICK = 0
private const val CAMERA = 1

/** The left thumb on the move stick and the right one on the camera, through the whole touch layer. The view and the game are both 2000 by 1000. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34], shadows = [HeadlessDrawable::class])
class CameraWithStickTest {
    private val app = RuntimeEnvironment.getApplication()
    private val fingers = LinkedHashMap<Int, Pair<Float, Float>>()
    private var downTime = 0L
    private val buttons = ArrayList<String>()
    private val stick by lazy { (WowTouchLayer.root as ViewGroup).children.first { it is MoveStickView } }
    private val stickX get() = (MoveStickView::class.java.getDeclaredField("stick").apply { isAccessible = true }.get(stick) as Stick).x

    // The game while a button turns the camera: after every move it puts its cursor back to where the button went down.
    private var cursor = 0 to 0
    private var lookFrom: Pair<Int, Int>? = null
    private var turned = 0 to 0

    private fun moved(x: Int, y: Int) {
        cursor = x to y
        val (fromX, fromY) = lookFrom ?: return
        turned = turned.first + x - fromX to turned.second + y - fromY
        cursor = fromX to fromY
    }

    @Before fun attach() {
        val xServer = spyk(XServer(ScreenInfo(2000, 1000), false).apply { renderer = mockk<GLRenderer>(relaxed = true) }) {
            every { injectPointerMove(any(), any()) } answers { moved(firstArg(), secondArg()) }
            every { injectPointerMoveDelta(any(), any()) } answers { moved(cursor.first + firstArg<Int>(), cursor.second + secondArg<Int>()) }
            every { injectPointerButtonPress(any()) } answers { buttons += "${firstArg<Pointer.Button>()} down"; lookFrom = cursor }
            every { injectPointerButtonRelease(any()) } answers { buttons += "${firstArg<Pointer.Button>()} up"; lookFrom = null }
        }
        val pad = mockk<TouchpadView>(relaxed = true) { every { width } returns 2000; every { height } returns 1000 }
        WowTouchLayer.attach(FrameLayout(app), xServer, pad, {}, {}, {}, {})
        TouchSession.onBeacon(1)
        WowTouchLayer.root!!.run {
            measure(View.MeasureSpec.makeMeasureSpec(2000, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
            layout(0, 0, 2000, 1000)
        }
        assertEquals(View.VISIBLE, stick.visibility)
    }

    @After fun detach() {
        TouchSession.detach()
        BeaconReader.disarm()
    }

    private fun send(action: Int, id: Int) {
        val now = SystemClock.uptimeMillis()
        val ids = fingers.keys.toList()
        val props = ids.map { MotionEvent.PointerProperties().apply { this.id = it; toolType = MotionEvent.TOOL_TYPE_FINGER } }.toTypedArray()
        val coords = fingers.values.map { (x, y) -> MotionEvent.PointerCoords().apply { this.x = x; this.y = y; pressure = 1f } }.toTypedArray()
        val full = if (action == MotionEvent.ACTION_MOVE || ids.size == 1) action else (if (action == MotionEvent.ACTION_DOWN) MotionEvent.ACTION_POINTER_DOWN else MotionEvent.ACTION_POINTER_UP) or (ids.indexOf(id) shl MotionEvent.ACTION_POINTER_INDEX_SHIFT)
        val event = MotionEvent.obtain(downTime, now, full, ids.size, props, coords, 0, 0, 1f, 1f, 1, 0, android.view.InputDevice.SOURCE_TOUCHSCREEN, 0)
        WowTouchLayer.root!!.dispatchTouchEvent(event)
        event.recycle()
    }

    private fun down(id: Int, x: Float, y: Float) {
        if (fingers.isEmpty()) downTime = SystemClock.uptimeMillis()
        fingers[id] = x to y
        send(MotionEvent.ACTION_DOWN, id)
    }

    private fun move(id: Int, dx: Float, dy: Float) {
        val (x, y) = fingers.getValue(id)
        fingers[id] = x + dx to y + dy
        send(MotionEvent.ACTION_MOVE, id)
    }

    private fun up(id: Int) {
        send(MotionEvent.ACTION_UP, id)
        fingers.remove(id)
    }

    private fun pass(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(java.time.Duration.ofMillis(ms))

    private fun play(stickFirst: Boolean, stickLiftsFirst: Boolean, rest: Long, hover: Boolean) {
        val name = "stick lands ${if (stickFirst) "first" else "second"}, lifts ${if (stickLiftsFirst) "first" else "last"}, rest $rest ms, hover $hover"
        buttons.clear()
        turned = 0 to 0
        for (id in if (stickFirst) listOf(STICK, CAMERA) else listOf(CAMERA, STICK)) {
            if (id == STICK) down(STICK, 300f, 800f) else down(CAMERA, 1400f, 500f)
            pass(8)
        }
        // The stick moves while the other thumb rests, which is an event for both.
        repeat((rest / 10).toInt()) { move(STICK, if (it % 2 == 0) 3f else -3f, 0f); pass(10) }
        TouchSession.onBeacon(if (hover) 5 else 1)
        repeat(10) { move(CAMERA, 15f, -4f); move(STICK, 2f, 0f); pass(8) }
        assertTrue("$name: the stick drives", stickX > 0f)
        if (stickLiftsFirst) {
            up(STICK)
            assertEquals("$name: the stick let go", 0f, stickX)
            move(CAMERA, 15f, 0f)
            down(STICK, 300f, 800f)
            move(CAMERA, 15f, 0f)
            up(STICK)
            up(CAMERA)
        } else {
            up(CAMERA)
            assertTrue("$name: the stick goes on", stickX > 0f)
            up(STICK)
        }
        assertEquals(name, (if (stickLiftsFirst) 180 else 150) to -40, turned)
        val click = if (rest >= TouchSpec.HOLD_RIGHT_CLICK_MS) listOf("BUTTON_RIGHT down", "BUTTON_RIGHT up") else emptyList()
        assertEquals(name, click + listOf("BUTTON_LEFT down", "BUTTON_LEFT up"), buttons.take(click.size + 2))
        assertEquals("$name: nothing stays down", null, lookFrom)
        pass(3000)
    }

    private fun playAll(rest: Long, hover: Boolean) {
        for (stickFirst in listOf(true, false)) for (stickLiftsFirst in listOf(true, false)) play(stickFirst, stickLiftsFirst, rest, hover)
    }

    @Test fun aQuickCameraDragTurnsAsFarAsTheThumb() = playAll(rest = 0, hover = false)

    @Test fun aCameraDragRightAfterASpellTapTurnsAsFarAsTheThumb() = playAll(rest = 0, hover = true)

    @Test fun aThumbThatRestedFirstTurnsTheCameraToo() = playAll(rest = 600, hover = false)
}
