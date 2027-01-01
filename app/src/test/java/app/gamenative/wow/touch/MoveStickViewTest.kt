package app.gamenative.wow.touch

import android.app.Application
import android.os.Looper
import android.view.MotionEvent
import android.view.MotionEvent.PointerCoords
import android.view.MotionEvent.PointerProperties
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import androidx.core.view.children
import app.gamenative.wow.WinHandlerWithoutNative
import com.winlator.inputcontrols.GamepadState
import com.winlator.winhandler.WinHandler
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.WindowManager
import com.winlator.xserver.XServer
import io.mockk.every
import io.mockk.mockk
import java.lang.reflect.Proxy
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

/** Two fingers in the stick's zone: only the one that drives it moves it or ends it. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34], shadows = [WinHandlerWithoutNative::class], instrumentedPackages = ["com.winlator.winhandler.WinHandler"])
class MoveStickViewTest {
    private val sticks = mutableListOf<Pair<Float, Float>>()
    private val others = mutableListOf<String>()
    private val activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
    private val sink = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(TouchSink::class.java)) { _, method, args ->
        if (method.name == "leftStick") sticks += args[0] as Float to args[1] as Float else others += if (method.name == "control") "${args[0]}" else method.name
        null
    } as TouchSink
    private val view = MoveStickView(activity, sink).also { activity.setContentView(FrameLayout(activity).apply { addView(it, ViewGroup.LayoutParams(400, 400)) }) }

    private class Finger(val id: Int, val x: Float, val y: Float)

    /** [index] is the finger that lands or lifts. */
    private fun touch(action: Int, vararg fingers: Finger, index: Int = 0, time: Long = 0, to: (MotionEvent) -> Boolean = view::onTouchEvent) {
        val ids = fingers.map { PointerProperties().apply { id = it.id } }.toTypedArray()
        val at = fingers.map { PointerCoords().apply { x = it.x; y = it.y } }.toTypedArray()
        to(MotionEvent.obtain(0, time, action or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), fingers.size, ids, at, 0, 0, 1f, 1f, 0, 0, 0, 0))
    }

    private val rest = Finger(1, 50f, 50f)

    /** Finger 0 drives from (200, 200) to [y], with [rest] down beside it. */
    private fun drive(y: Float) {
        touch(MotionEvent.ACTION_DOWN, Finger(0, 200f, 200f))
        touch(MotionEvent.ACTION_POINTER_DOWN, Finger(0, 200f, 200f), rest, index = 1)
        touch(MotionEvent.ACTION_MOVE, Finger(0, 200f, y), rest)
    }

    @Test fun drivingFingerLiftsFirst() {
        drive(170f)
        assertTrue(sticks.last().second > 0f)
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, 170f), rest, time = 1000)
        assertEquals(0f to 0f, sticks.last())

        val sent = sticks.size
        touch(MotionEvent.ACTION_MOVE, Finger(1, 90f, 90f))
        touch(MotionEvent.ACTION_UP, Finger(1, 90f, 90f))
        assertEquals(sent, sticks.size)
        assertEquals(emptyList<String>(), others)
    }

    @Test fun restingFingerLiftsFirst() {
        drive(170f)
        val sent = sticks.toList()
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, 170f), rest, index = 1)
        assertEquals(sent, sticks)
        touch(MotionEvent.ACTION_UP, Finger(0, 200f, 170f), time = 1000)
        assertEquals(0f to 0f, sticks.last())
    }

    @Test fun newFingerDrivesPastTheRestingOne() {
        drive(170f)
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, 170f), rest, time = 1000)
        touch(MotionEvent.ACTION_POINTER_DOWN, Finger(0, 300f, 300f), rest)
        touch(MotionEvent.ACTION_MOVE, Finger(0, 330f, 300f), rest)
        assertTrue(sticks.last().first > 0f)
        assertEquals(0f, sticks.last().second, 0f)
    }

    @Test fun autoRunLocksOnceOnTheDrivingFingersLift() {
        drive(-400f)
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, -400f), rest, time = 1000)
        touch(MotionEvent.ACTION_UP, rest, time = 1100)
        assertEquals(0f to 0f, sticks.last())
        assertEquals(listOf("AUTORUN_ON"), others)
        shadowOf(Looper.getMainLooper()).idleFor(1000, TimeUnit.MILLISECONDS)
        assertEquals(listOf("AUTORUN_ON", "tap"), others)
    }

    /** The addon hears of a start before the key itself and of an end after it. One that is over before its key goes down never runs. */
    @Test fun autoRunIsToldToTheAddon() {
        fun start() { drive(-400f); touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, -400f), rest, time = 1000); touch(MotionEvent.ACTION_UP, rest, time = 1100) }
        fun wait(ms: Long) = shadowOf(Looper.getMainLooper()).idleFor(ms, TimeUnit.MILLISECONDS)
        start()
        wait(TouchSpec.TAP_HOLD_MS)
        assertEquals(listOf("AUTORUN_ON"), others)
        wait(TouchSpec.AUTORUN_LEAD_MS)
        assertEquals(listOf("AUTORUN_ON", "tap"), others)

        others.clear()
        touch(MotionEvent.ACTION_DOWN, Finger(0, 200f, 200f))
        wait(200)
        assertEquals(listOf("tap", "AUTORUN_OFF"), others.filter { it != "rightClickAt" })

        touch(MotionEvent.ACTION_CANCEL, Finger(0, 200f, 200f))
        others.clear()
        start()
        touch(MotionEvent.ACTION_DOWN, Finger(0, 200f, 200f))
        wait(200)
        assertEquals(listOf("AUTORUN_ON", "AUTORUN_OFF"), others.filter { it != "rightClickAt" })
    }

    @Test fun quickTapClicksOnTheTappingFingersLift() {
        touch(MotionEvent.ACTION_DOWN, Finger(0, 200f, 200f))
        touch(MotionEvent.ACTION_POINTER_DOWN, Finger(0, 200f, 200f), rest, index = 1)
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, 200f), rest, time = 100)
        touch(MotionEvent.ACTION_UP, rest, time = 200)
        assertEquals(listOf("clickAt"), others)
    }

    /** In the whole layer, as another addon's hold or a game window hides the stick: the hidden view still gets its finger's lift. */
    @Test fun hiddenUnderTheFingersItLetsGoWithTheDrivingOne() {
        // Upright, a game window leaves the stick where it is.
        for ((upright, byWindow) in listOf(false to false, false to true, true to false)) {
            val sent = mutableListOf<Pair<Float, Float>>()
            val pad = mockk<WinHandler>(relaxed = true) { every { sendTouchStickState(any()) } answers { firstArg<GamepadState>().run { sent += thumbLX to thumbLY } } }
            val xServer = mockk<XServer>(relaxed = true) { every { winHandler } returns pad }
            XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo(1000, 1000))
            XServer::class.java.getField("windowManager").apply { isAccessible = true }.set(xServer, mockk<WindowManager>(relaxed = true))
            try {
                WowTouchLayer.attach(FrameLayout(activity), xServer, mockk(relaxed = true), {}, {}, {}, {})
                val layer = WowTouchLayer.root as ViewGroup
                fun look(asks: Asks = Asks.NONE, bits: Int = 1) {
                    TouchSession.onBeaconUi(BeaconUi(movie = false, edit = null, upright = upright, asks = asks))
                    TouchSession.onBeacon(bits)
                    layer.measure(View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
                    layer.layout(0, 0, 1000, 1000)
                }
                look()
                val stick = layer.children.single { it is MoveStickView }
                val (x, y) = stick.left + stick.width / 2f to stick.top + stick.height / 2f
                val still = Finger(1, x + 40f, y + 40f)
                val drive = Finger(0, x, y - 30f)
                touch(MotionEvent.ACTION_DOWN, Finger(0, x, y), to = layer::dispatchTouchEvent)
                touch(MotionEvent.ACTION_POINTER_DOWN, Finger(0, x, y), still, index = 1, to = layer::dispatchTouchEvent)
                touch(MotionEvent.ACTION_MOVE, drive, still, to = layer::dispatchTouchEvent)
                assertTrue("pushed", sent.last().second < 0f)

                if (byWindow) look(bits = 1 or (1 shl 1)) else look(Asks(hideStick = true))
                assertEquals(View.GONE, stick.visibility)
                touch(MotionEvent.ACTION_POINTER_UP, drive, still, time = 1000, to = layer::dispatchTouchEvent)
                assertEquals("let go", 0f, sent.last().second, 0f)

                val count = sent.size
                look()
                assertEquals(View.VISIBLE, stick.visibility)
                touch(MotionEvent.ACTION_MOVE, Finger(1, x, y - 60f), time = 1100, to = layer::dispatchTouchEvent)
                touch(MotionEvent.ACTION_UP, Finger(1, x, y - 60f), time = 1200, to = layer::dispatchTouchEvent)
                assertEquals("the resting finger never pushes", count, sent.size)
            } finally {
                TouchSession.detach()
                BeaconReader.disarm()
            }
        }
    }
}
