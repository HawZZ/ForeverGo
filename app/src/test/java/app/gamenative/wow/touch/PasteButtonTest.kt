package app.gamenative.wow.touch

import android.app.Activity
import android.app.Application
import android.content.ClipData
import android.content.ClipboardManager
import android.os.Looper
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.TextView
import androidx.core.view.children
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.WindowManager
import com.winlator.xserver.XServer
import io.mockk.mockk
import io.mockk.verify
import java.util.concurrent.TimeUnit
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

private const val TYPING = 1 or (1 shl 3)

/** Paste beside the edit box that has the focus, and what the Quick Menu does to the keyboard. The view and the game are 2000 by 1000. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34], qualifiers = "w2000dp-h1000dp-land-mdpi")
class PasteButtonTest {
    private val app = RuntimeEnvironment.getApplication()
    private val clipboard = app.getSystemService(ClipboardManager::class.java)
    private val xServer = mockk<XServer>(relaxed = true)
    private val keyboard = mutableListOf<String>()
    private var pastes = 0
    private val layer get() = WowTouchLayer.root as ViewGroup
    private val paste get() = layer.children.single { it is TextView }

    @Before fun attach() {
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo(2000, 1000))
        XServer::class.java.getField("windowManager").apply { isAccessible = true }.set(xServer, mockk<WindowManager>(relaxed = true))
        clipboard.setPrimaryClip(ClipData.newPlainText("", "guide"))
        val host = FrameLayout(app)
        Robolectric.buildActivity(Activity::class.java).setup().get().setContentView(host)
        WowTouchLayer.attach(host, xServer, mockk(relaxed = true), { keyboard += "show" }, { keyboard += "hide" }, {}, {}, paste = { pastes++ })
    }

    @After fun detach() {
        TouchSession.detach()
        BeaconReader.disarm()
    }

    private fun focus(bits: Int = TYPING) {
        TouchSession.onBeaconUi(if (bits and TYPING == TYPING) BeaconUi(false, BeaconUi.Box(0.25f, 0.3f, 0.5f, 0.5f)) else null)
        TouchSession.onBeacon(bits)
        layer.measure(View.MeasureSpec.makeMeasureSpec(2000, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(1000, View.MeasureSpec.EXACTLY))
        layer.layout(0, 0, 2000, 1000)
    }

    private fun settle() = shadowOf(Looper.getMainLooper()).idleFor(KeyboardFollower.DEBOUNCE_MS + 50, TimeUnit.MILLISECONDS)

    private fun tap(x: Float, y: Float) = listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP).forEach { action ->
        MotionEvent.obtain(0, 10, action, x, y, 0).also(layer::dispatchTouchEvent).recycle()
    }

    @Test fun aTapOnItPastesAndTheGameSeesNoPress() {
        focus()
        assertEquals(View.VISIBLE, paste.visibility)
        assertTrue("right of the box", paste.left > 1000 && paste.top < 500 && paste.bottom > 300)
        tap((paste.left + paste.right) / 2f, (paste.top + paste.bottom) / 2f)
        settle()
        assertEquals(1, pastes)
        verify(exactly = 0) { xServer.injectPointerButtonPress(any()) }

        focus()
        tap(200f, 200f)
        verify(atLeast = 1) { xServer.injectPointerButtonPress(any()) }
        assertEquals(1, pastes)
    }

    @Test fun onlyForAFocusedBoxAndCopiedText() {
        focus(1)
        assertEquals("no box", View.GONE, paste.visibility)
        clipboard.clearPrimaryClip()
        focus()
        assertEquals("nothing copied", View.GONE, paste.visibility)
        clipboard.setPrimaryClip(ClipData.newPlainText("", "guide"))
        layer.dispatchWindowFocusChanged(true)
        assertEquals("copied in another app", View.VISIBLE, paste.visibility)

        fun shown(mode: SessionMode, bits: Int?) = WowTouchLayer.shown(WowTouchLayer.PASTE, mode, bits?.let(::BeaconState), padVoice = false)
        assertTrue(shown(SessionMode.TOUCH, TYPING) && shown(SessionMode.PAD, TYPING))
        assertFalse(shown(SessionMode.DESKTOP, TYPING) || shown(SessionMode.TOUCH, null) || shown(SessionMode.TOUCH, TYPING or (1 shl 4)))
    }

    /** The box keeps the focus under the Quick Menu, so nothing else would bring the keyboard back. */
    @Test fun theKeyboardMakesRoomForTheQuickMenuAndComesBack() {
        focus()
        settle()
        assertEquals("show", keyboard.last())
        TouchSession.menuOpen = true
        assertEquals(View.GONE, paste.visibility)
        settle()
        assertEquals("hide", keyboard.last())
        TouchSession.menuOpen = false
        settle()
        assertEquals("show", keyboard.last())
        assertEquals(View.VISIBLE, paste.visibility)
    }

    @Test fun itStaysInWhatTheKeyboardLeavesFree() {
        fun at(l: Int, t: Int, r: Int, b: Int, bottom: Int = 1000) = WowTouchLayer.pasteBounds(intArrayOf(l, t, r, b), intArrayOf(50, 0, 1950, bottom), 200, 80, 16).toList()
        assertEquals("right", listOf(1016, 360, 1216, 440), at(500, 300, 1000, 500))
        assertEquals("left", listOf(1284, 360, 1484, 440), at(1500, 300, 1900, 500))
        assertEquals("above", listOf(1700, 204, 1900, 284), at(100, 300, 1900, 500))
        assertEquals("below", listOf(1700, 156, 1900, 236), at(100, 20, 1900, 140))
        assertEquals("a tall box: beside the part that shows", listOf(1016, 260, 1216, 340), at(500, 200, 1000, 900, bottom = 400))
        assertEquals("a box that fills it", listOf(1700, 320, 1900, 400), at(100, 20, 1900, 900, bottom = 400))
    }
}
