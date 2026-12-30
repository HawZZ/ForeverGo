package app.gamenative.wow

import android.content.Context
import android.content.pm.ActivityInfo
import android.os.Looper
import app.gamenative.MainActivity
import app.gamenative.PrefManager
import app.gamenative.ui.screen.wow.largestScreenSize
import app.gamenative.wow.touch.BeaconState
import app.gamenative.wow.touch.TouchSession
import io.mockk.mockk
import java.time.Duration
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

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class PortraitModeTest {
    private val context: Context = RuntimeEnvironment.getApplication()

    @Before
    fun setUp() = PrefManager.init(context)

    @After
    fun tearDown() {
        context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE).edit().clear().commit()
        PortraitMode.setWanted(context, false)
        FishingAddon.gameStarts(context)
        ready(false)
    }

    private fun ready(value: Boolean) = PortraitMode::class.java.getDeclaredField("ready").apply { isAccessible = true }.setBoolean(null, value)

    @Test
    fun offByDefaultAndTheGameStartsAsBefore() {
        assertFalse(PortraitMode.wanted(context))
        PortraitMode.gameStarts(context)
        assertFalse(PortraitMode.ready)
        assertEquals("1466x628", GameScreen.startSize(context, "1466x628"))
    }

    /** What the app saved before Portrait mode and Fishing were apart. */
    private fun saved(vararg values: Pair<String, Boolean>) =
        context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE).edit().clear().apply { values.forEach { (key, value) -> putBoolean(key, value) } }.commit()

    @Test
    fun neverSwitchedOnBothStayOff() {
        saved()
        assertFalse(PortraitMode.wanted(context) || FishingAddon.wanted(context))
        saved("fishingMode" to false, "fishingBite" to false)
        assertFalse(PortraitMode.wanted(context) || FishingAddon.wanted(context) || FishingAddon.vibrates(context))
    }

    @Test
    fun theOldSwitchIsBothAndItsOptionsStay() {
        saved("fishingMode" to true, "fishingStart" to true, "fishingBite" to false)
        assertTrue(PortraitMode.wanted(context) && PortraitMode.startsGame(context))
        assertTrue(FishingAddon.wanted(context) && !FishingAddon.vibrates(context))
        FishingAddon.gameStarts(context)
        assertTrue(FishingAddon.ready)
    }

    @Test
    fun afterTheOldSwitchEachGoesOffAndOnByItself() {
        saved("fishingMode" to true, "fishingStart" to true)
        FishingAddon.setWanted(context, false)
        assertTrue("Portrait mode stays, with its start", PortraitMode.wanted(context) && PortraitMode.startsGame(context) && !FishingAddon.wanted(context))

        saved("fishingMode" to true)
        PortraitMode.setWanted(context, false)
        assertTrue(FishingAddon.wanted(context) && !PortraitMode.wanted(context))

        saved()
        FishingAddon.setWanted(context, true)
        assertTrue("Fishing alone turns no screen", FishingAddon.wanted(context) && !PortraitMode.wanted(context))
        play()
        FishingAddon.gameStarts(context)
        assertTrue("and does not keep the Virtual pad from opening on a fold", FishingAddon.ready && !PortraitMode.active)
        PortraitMode.setWanted(context, true)
        FishingAddon.setWanted(context, false)
        assertTrue(PortraitMode.wanted(context) && !FishingAddon.wanted(context))
    }

    @Test
    fun theGameStartsWithRoomForBothWays() {
        ready(true)
        val (width, height) = GameScreen.startSize(context, "1466x628").split("x").map { it.toInt() }
        assertEquals(width, height)
        assertEquals(largestScreenSize("1466x628").substringBefore('x').toInt(), width)
    }

    private val world = BeaconState(1)

    /** What gameStarts leaves on a phone; the Windows program it looks for is not in the unit tests' assets. */
    private fun play() {
        PortraitMode.gameStarts(context)
        ready(PortraitMode.wanted(context))
        PortraitMode::class.java.getDeclaredField("waits").apply { isAccessible = true }.setBoolean(null, PortraitMode.startsGame(context))
    }

    @Test
    fun theStartSwitchIsOffByDefaultAndGoesOffWithTheMode() {
        PortraitMode.setWanted(context, true)
        assertFalse(PortraitMode.startsGame(context))
        play()
        PortraitMode.inWorld(world)
        assertFalse("starts as before", PortraitMode.on)

        PortraitMode.setStartsGame(context, true)
        assertTrue(PortraitMode.startsGame(context))
        PortraitMode.setWanted(context, false)
        PortraitMode.setWanted(context, true)
        assertFalse("off with the mode, and not back with it", PortraitMode.startsGame(context))
    }

    @Test
    fun theGameTurnsUprightByItselfOnceForEachPlay() {
        PortraitMode.setWanted(context, true)
        PortraitMode.setStartsGame(context, true)
        repeat(2) {
            play()
            assertFalse("not before the world", PortraitMode.on)
            PortraitMode.inWorld(BeaconState(0))
            PortraitMode.inWorld(BeaconState(1 or (1 shl 24)))
            PortraitMode.inWorld(BeaconState(1 or (1 shl 4)))
            assertFalse("not while the addon wants a UI load, or in Edit Mode", PortraitMode.on)
            PortraitMode.inWorld(world)
            assertTrue(PortraitMode.on)

            PortraitMode.set(false)
            PortraitMode.inWorld(world)
            assertFalse("left by hand, it stays off", PortraitMode.on)
        }
    }

    @Test
    fun theTouchSessionTurnsItInTheWorldButNotWithAController() {
        PortraitMode.setWanted(context, true)
        PortraitMode.setStartsGame(context, true)
        try {
            listOf(0 to true, 1 to false).forEach { (pads, upright) ->
                play()
                TouchSession.onPads(pads)
                TouchSession.attach(context, mockk(relaxed = true))
                shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(2))
                assertFalse("no beacon at the login", PortraitMode.on)
                TouchSession.onBeacon(world.bits)
                shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(300))
                assertEquals("$pads controllers", upright, PortraitMode.on)
                PortraitMode.set(false)
            }
        } finally {
            TouchSession.onPads(0)
            TouchSession.detach()
        }
    }

    /** MainActivity's own rule, without the rest of its start. */
    @Test
    fun onlyTheModeTurnsTheScreenUpright() {
        val activity = Robolectric.buildActivity(MainActivity::class.java).get()
        val apply = MainActivity::class.java.getDeclaredMethod("setOrientationTo", java.util.EnumSet::class.java).apply { isAccessible = true }
        fun turn() = activity.also { apply.invoke(it, PrefManager.allowedOrientation) }.requestedOrientation
        val before = turn()
        ready(true)
        assertEquals("the setting alone turns nothing", before, turn())
        PortraitMode.set(true)
        assertEquals(ActivityInfo.SCREEN_ORIENTATION_PORTRAIT, turn())
        PortraitMode.set(false)
        assertEquals(before, turn())
    }
}
