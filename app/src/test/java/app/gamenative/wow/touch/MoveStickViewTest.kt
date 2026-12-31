package app.gamenative.wow.touch

import android.app.Application
import android.view.MotionEvent
import android.view.MotionEvent.PointerCoords
import android.view.MotionEvent.PointerProperties
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.activity.ComponentActivity
import java.lang.reflect.Proxy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Two fingers in the stick's zone: only the one that drives it moves it or ends it. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class MoveStickViewTest {
    private val sticks = mutableListOf<Pair<Float, Float>>()
    private val others = mutableListOf<String>()
    private val activity = Robolectric.buildActivity(ComponentActivity::class.java).setup().get()
    private val sink = Proxy.newProxyInstance(javaClass.classLoader, arrayOf(TouchSink::class.java)) { _, method, args ->
        if (method.name == "leftStick") sticks += args[0] as Float to args[1] as Float else others += method.name
        null
    } as TouchSink
    private val view = MoveStickView(activity, sink).also { activity.setContentView(FrameLayout(activity).apply { addView(it, ViewGroup.LayoutParams(400, 400)) }) }

    private class Finger(val id: Int, val x: Float, val y: Float)

    /** [index] is the finger that lands or lifts. */
    private fun touch(action: Int, vararg fingers: Finger, index: Int = 0, time: Long = 0) {
        val ids = fingers.map { PointerProperties().apply { id = it.id } }.toTypedArray()
        val at = fingers.map { PointerCoords().apply { x = it.x; y = it.y } }.toTypedArray()
        view.onTouchEvent(MotionEvent.obtain(0, time, action or (index shl MotionEvent.ACTION_POINTER_INDEX_SHIFT), fingers.size, ids, at, 0, 0, 1f, 1f, 0, 0, 0, 0))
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
        assertEquals(listOf("tap"), others)
    }

    @Test fun quickTapClicksOnTheTappingFingersLift() {
        touch(MotionEvent.ACTION_DOWN, Finger(0, 200f, 200f))
        touch(MotionEvent.ACTION_POINTER_DOWN, Finger(0, 200f, 200f), rest, index = 1)
        touch(MotionEvent.ACTION_POINTER_UP, Finger(0, 200f, 200f), rest, time = 100)
        touch(MotionEvent.ACTION_UP, rest, time = 200)
        assertEquals(listOf("clickAt"), others)
    }
}
