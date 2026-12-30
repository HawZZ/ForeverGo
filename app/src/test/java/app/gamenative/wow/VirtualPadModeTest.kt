package app.gamenative.wow

import android.app.Activity
import android.content.Context
import android.content.pm.ActivityInfo
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import app.gamenative.MainActivity
import app.gamenative.PrefManager
import app.gamenative.ui.enums.Orientation
import app.gamenative.ui.screen.wow.largestScreenSize
import app.gamenative.wow.touch.BeaconState
import app.gamenative.wow.touch.SessionMode
import app.gamenative.wow.touch.TouchSession
import app.gamenative.wow.touch.TouchSettings
import app.gamenative.wow.touch.UiMode
import app.gamenative.wow.touch.VirtualPadConfig
import app.gamenative.wow.touch.VirtualPadOrientation
import app.gamenative.wow.touch.VirtualPadPrefs
import app.gamenative.wow.touch.WowTouchLayer
import com.winlator.widget.TouchpadView
import com.winlator.winhandler.WinHandler
import com.winlator.xserver.ScreenInfo
import com.winlator.xserver.XServer
import io.mockk.every
import io.mockk.mockk
import io.mockk.verify
import java.time.Duration
import java.util.EnumSet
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
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements

/** Its static block loads a library of the phone's. */
@Implements(WinHandler::class)
class WinHandlerWithoutNative {
    companion object {
        @JvmStatic
        @Implementation
        fun __staticInitializer__() = Unit
    }
}

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], shadows = [WinHandlerWithoutNative::class], instrumentedPackages = ["com.winlator.winhandler.WinHandler"])
class VirtualPadModeTest {
    private val activity = Robolectric.buildActivity(MainActivity::class.java).get()
    private val context: Context get() = RuntimeEnvironment.getApplication()

    @Before
    fun setUp() = PrefManager.init(context)

    @After
    fun tearDown() {
        VirtualPadMode.end()
        TouchSettings.setVirtualPad(context, false)
        TouchSettings.setUiMode(context, UiMode.AUTO)
        FishingMode.setWanted(context, false)
        ready(FishingMode, false)
        ready(VirtualPadMode, false)
    }

    private fun ready(mode: Any, value: Boolean) = mode::class.java.getDeclaredField("ready").apply { isAccessible = true }.setBoolean(null, value)

    private fun choose(mode: UiMode) = TouchSettings.setUiMode(context, mode)

    private fun turn(asked: EnumSet<Orientation> = PrefManager.allowedOrientation) = activity.also {
        MainActivity::class.java.getDeclaredMethod("setOrientationTo", EnumSet::class.java).apply { isAccessible = true }.invoke(it, asked)
    }.requestedOrientation

    @Test
    fun offByDefaultAndAStoredModeCountsAsAuto() {
        choose(UiMode.VIRTUAL_PAD)
        assertFalse(TouchSettings.virtualPad(context))
        assertEquals(UiMode.AUTO, TouchSettings.uiMode(context))
        assertEquals(listOf(UiMode.AUTO, UiMode.TOUCH, UiMode.PAD, UiMode.DESKTOP), TouchSettings.uiModes(context))
        VirtualPadMode.gameStarts(context)
        assertEquals("1466x628", GameScreen.startSize(context, "1466x628"))
        VirtualPadMode.follow(context)
        assertFalse(VirtualPadMode.on)
    }

    @Test
    fun theSwitchMakesRoomWhenTheGameStarts() {
        ready(VirtualPadMode, true)
        assertEquals(largestScreenSize("1466x628"), GameScreen.startSize(context, "1466x628"))
    }

    @Test
    fun nothingElseTurnsTheScreenUpright() {
        val landscape = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
        listOf(Orientation.PORTRAIT, Orientation.REVERSE_PORTRAIT, Orientation.UNSPECIFIED).forEach { assertEquals("$it", landscape, turn(EnumSet.of(it))) }
        assertEquals(landscape, turn(EnumSet.allOf(Orientation::class.java)))

        TouchSettings.setVirtualPad(context, true)
        choose(UiMode.VIRTUAL_PAD)
        assertEquals("the launcher, with the mode chosen", landscape, turn())
        val expected = mapOf(VirtualPadOrientation.AUTO to ActivityInfo.SCREEN_ORIENTATION_USER, VirtualPadOrientation.PORTRAIT to ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT, VirtualPadOrientation.LANDSCAPE to landscape)
        expected.forEach { (choice, value) ->
            VirtualPadPrefs.save(context, VirtualPadConfig(orientation = choice))
            VirtualPadMode.follow(context)
            assertEquals("$choice", value, turn())
        }
        VirtualPadPrefs.reset(context)
        VirtualPadMode.end()
        assertEquals("the game is gone", landscape, turn())
    }

    @Test
    fun theFishingModeEndsAndStaysOff() {
        FishingMode.setWanted(context, true)
        FishingMode.setStartsGame(context, true)
        ready(FishingMode, true)
        FishingMode.set(true)
        TouchSettings.setVirtualPad(context, true)
        choose(UiMode.VIRTUAL_PAD)
        VirtualPadMode.follow(context)
        assertFalse(FishingMode.on)
        FishingMode.set(true)
        assertFalse(FishingMode.on)
        assertEquals(ActivityInfo.SCREEN_ORIENTATION_USER, turn())

        // The start switch, for a game that starts with the Virtual pad: also not once it goes back to Touch.
        FishingMode.gameStarts(context)
        ready(FishingMode, true)
        choose(UiMode.TOUCH)
        VirtualPadMode.follow(context)
        FishingMode.inWorld(BeaconState(1))
        assertFalse(FishingMode.on)
    }

    /** The real touch layer on a phone held upright: the game's view gets the top, and the whole screen back. */
    @Test
    @Config(qualifiers = "w360dp-h800dp-port-xxhdpi")
    fun switchingItGivesTheGameTheTopAndTheWholeScreenBack() {
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo("1466x628"))
        val handler = mockk<WinHandler>(relaxed = true)
        every { xServer.winHandler } returns handler
        val window = Robolectric.buildActivity(Activity::class.java).setup().get()
        val host = FrameLayout(window).also(window::setContentView)
        val game = View(window).also { host.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)) }
        TouchSettings.setVirtualPad(context, true)
        WowTouchLayer.attach(host, xServer, mockk<TouchpadView>(relaxed = true), {}, {}, {}, {}, game)
        fun lay() = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(100))
        try {
            lay()
            assertTrue("a phone held upright", host.height > host.width)
            assertEquals(host.height, game.height)

            choose(UiMode.VIRTUAL_PAD)
            TouchSession.refresh()
            lay()
            assertTrue("${game.height}", game.height > 0 && game.height <= host.width * 0.8f)
            verify { handler.setVirtualDeckActive(true) }

            // The switch in the settings, with the mode chosen.
            TouchSettings.setVirtualPad(context, false)
            lay()
            assertEquals(host.height, game.height)
            assertEquals(UiMode.AUTO, TouchSettings.uiMode(context))
            assertFalse(VirtualPadMode.on)
            verify { handler.setVirtualDeckActive(false) }
        } finally {
            TouchSession.detach()
        }
    }

    /** In Auto mode with Virtual pad enabled and ready, half-folding switches to the Virtual pad and unfolding gives back the full screen. */
    @Test
    @Config(qualifiers = "w360dp-h800dp-port-xxhdpi")
    fun autoSwitchesToVirtualPadWhenHalfFoldedAndRestoresWhenFlat() {
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo("1466x628"))
        val handler = mockk<WinHandler>(relaxed = true)
        every { xServer.winHandler } returns handler
        val window = Robolectric.buildActivity(Activity::class.java).setup().get()
        val host = FrameLayout(window).also(window::setContentView)
        val game = View(window).also { host.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)) }
        TouchSettings.setVirtualPad(context, true)
        VirtualPadPrefs.save(context, VirtualPadConfig(autoOnFold = true))
        choose(UiMode.AUTO)
        ready(VirtualPadMode, true)
        WowTouchLayer.attach(host, xServer, mockk<TouchpadView>(relaxed = true), {}, {}, {}, {}, game)
        fun lay(ms: Long = 100) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        try {
            TouchSession.onFold(tabletop = false, halfOpened = false)
            lay()
            assertEquals(host.height, game.height)
            assertFalse(VirtualPadMode.on)
            assertEquals(SessionMode.TOUCH, TouchSession.mode)

            // Half-folding switches to Virtual pad after FOLD_ENTER_DEBOUNCE_MS + ticker period.
            TouchSession.onFold(tabletop = true, halfOpened = true)
            lay(1100)
            assertTrue(TouchSession.virtualPad)
            assertTrue(VirtualPadMode.on)
            assertEquals(SessionMode.PAD, TouchSession.mode)
            assertTrue("${game.height}", game.height > 0 && game.height < host.height)
            verify { handler.setVirtualDeckActive(true) }

            // Re-following orientation with TouchSession.virtualPad preserves Virtual pad while auto-active.
            VirtualPadMode.follow(context, active = TouchSession.virtualPad)
            assertTrue(VirtualPadMode.on)

            // Wait past cooldown, then unfolding flat restores Touch mode and the full viewport after FOLD_EXIT_DEBOUNCE_MS.
            lay(3100)
            TouchSession.onFold(tabletop = false, halfOpened = false)
            lay(1800)
            assertFalse(TouchSession.virtualPad)
            assertFalse(VirtualPadMode.on)
            assertEquals(SessionMode.TOUCH, TouchSession.mode)
            assertEquals(host.height, game.height)
            verify { handler.setVirtualDeckActive(false) }
        } finally {
            TouchSession.detach()
            VirtualPadPrefs.reset(context)
        }
    }

    /** Folding while Fishing mode is active must not cancel fishing. */
    @Test
    @Config(qualifiers = "w360dp-h800dp-port-xxhdpi")
    fun autoFoldDoesNotCancelFishingMode() {
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo("1466x628"))
        val handler = mockk<WinHandler>(relaxed = true)
        every { xServer.winHandler } returns handler
        val window = Robolectric.buildActivity(Activity::class.java).setup().get()
        val host = FrameLayout(window).also(window::setContentView)
        val game = View(window).also { host.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)) }
        FishingMode.setWanted(context, true)
        ready(FishingMode, true)
        FishingMode.set(true)
        TouchSettings.setVirtualPad(context, true)
        VirtualPadPrefs.save(context, VirtualPadConfig(autoOnFold = true))
        ready(VirtualPadMode, true)
        choose(UiMode.AUTO)
        WowTouchLayer.attach(host, xServer, mockk<TouchpadView>(relaxed = true), {}, {}, {}, {}, game)
        fun lay(ms: Long = 100) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        try {
            TouchSession.onFold(tabletop = false, halfOpened = false)
            lay()
            TouchSession.onFold(tabletop = true, halfOpened = true)
            lay(1200)
            assertTrue(FishingMode.on)
            assertFalse(TouchSession.virtualPad)
            assertFalse(VirtualPadMode.on)
            assertEquals(SessionMode.TOUCH, TouchSession.mode)
        } finally {
            TouchSession.detach()
            VirtualPadPrefs.reset(context)
        }
    }

    /** autoOnFold is off by default so folding/closing to the cover screen never surprises the player; explicit Virtual pad still works. */
    @Test
    @Config(qualifiers = "w360dp-h800dp-port-xxhdpi")
    fun autoOnFoldSwitchIsOffByDefaultAndExplicitVirtualPadStillWorks() {
        val xServer = mockk<XServer>(relaxed = true)
        XServer::class.java.getField("screenInfo").apply { isAccessible = true }.set(xServer, ScreenInfo("1466x628"))
        val handler = mockk<WinHandler>(relaxed = true)
        every { xServer.winHandler } returns handler
        val window = Robolectric.buildActivity(Activity::class.java).setup().get()
        val host = FrameLayout(window).also(window::setContentView)
        val game = View(window).also { host.addView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)) }
        TouchSettings.setVirtualPad(context, true)
        assertFalse(VirtualPadPrefs.load(context).autoOnFold)
        ready(VirtualPadMode, true)
        choose(UiMode.AUTO)
        WowTouchLayer.attach(host, xServer, mockk<TouchpadView>(relaxed = true), {}, {}, {}, {}, game)
        fun lay(ms: Long = 100) = shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(ms))
        try {
            TouchSession.onFold(tabletop = false, halfOpened = false)
            lay()
            TouchSession.onFold(tabletop = true, halfOpened = true)
            lay(1200)
            assertFalse(TouchSession.virtualPad)
            assertFalse(VirtualPadMode.on)
            assertEquals(SessionMode.TOUCH, TouchSession.mode)
            assertEquals(host.height, game.height)

            // Explicit Virtual pad still works even with autoOnFold off.
            choose(UiMode.VIRTUAL_PAD)
            TouchSession.refresh()
            lay()
            assertTrue(TouchSession.virtualPad)
            assertTrue(VirtualPadMode.on)
        } finally {
            TouchSession.detach()
            VirtualPadPrefs.reset(context)
        }
    }

    /** In Auto mode, TouchSettingsLua.render writes session="pad" when GameScreen supplies a non-empty pad size. */
    @Test
    fun settingsLuaWritesPadSessionForAutoVirtualPadResize() {
        TouchSettings.setVirtualPad(context, true)
        choose(UiMode.AUTO)
        ready(VirtualPadMode, true)
        val screen = app.gamenative.wow.touch.TouchScreen(2184, 1968, 3f, 2.5f, 0f)
        val padLua = app.gamenative.wow.touch.TouchSettingsLua.render(context, touch = true, screen = screen, pad = "2184x960")
        assertTrue(padLua.contains("session = { v = \"pad\","))
        assertTrue(padLua.contains("pad = { w = 2184, h = 960 },"))

        val touchLua = app.gamenative.wow.touch.TouchSettingsLua.render(context, touch = true, screen = screen, pad = "")
        assertTrue(touchLua.contains("session = { v = \"touch\","))
        assertTrue(touchLua.contains("pad = {},"))
    }
}
