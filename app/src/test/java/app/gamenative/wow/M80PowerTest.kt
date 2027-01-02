package app.gamenative.wow

import android.content.Context
import android.os.PowerManager
import androidx.test.core.app.ApplicationProvider
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.wow.debug.LaunchHistory
import app.gamenative.wow.debug.M80Frames
import app.gamenative.wow.debug.M80Pacing
import app.gamenative.wow.touch.BatterySaver
import org.junit.After
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class M80PowerTest {
    @get:Rule val folder = TemporaryFolder()
    private val ctx: Context = ApplicationProvider.getApplicationContext()
    private val gpu = GpuProfile.forRenderer("Maleoon 920", 36, "hisilicon kirin")
    private val plan get() = planGraphics(folder.root, gpu, null, GraphicsWrapper.AUTO, emptyMap(), "HUAWEI", 4096)
    private val launch = LaunchHistory.Launch(100L, "M80", GAMENATIVE_NEXT_WRAPPER, "Automatic", "System",
        "2.6.2", "1428x646", "m80_x11:safe+${M80Power.FLAG}", false)

    @After fun done() {
        LaunchHistory.complete("test", null, null)
        ctx.getSharedPreferences("m80_power", Context.MODE_PRIVATE).edit().clear().commit()
    }

    @Test fun onlyValidatedUnmultipliedPathOptsIn() {
        assertTrue(M80Power.enabled(ctx))
        assertEquals(listOf(M80Power.FLAG), M80Power.flags(ctx, gpu, plan, false))
        assertTrue(M80Power.flags(ctx, gpu, plan, true).isEmpty())
        assertTrue(M80Power.flags(ctx, gpu.copy(label = "Other"), plan, false).isEmpty())
        assertTrue(M80Power.flags(ctx, gpu, plan.copy(driver = "Other"), false).isEmpty())
        assertTrue(M80Power.flags(ctx, gpu, plan.copy(wrapper = GAMENATIVE_WRAPPER), false).isEmpty())
        M80Power.setEnabled(ctx, false)
        assertTrue(M80Power.flags(ctx, gpu, plan, false).isEmpty())
    }

    @Test fun eachLaunchKeepsItsOwnPolicyAndRuntime() {
        assertFalse(M80Power.active())
        LaunchHistory.start(ctx, launch)
        M80Power.setEnabled(ctx, false)
        assertTrue(M80Power.active())
        assertEquals(M80Runtime.Send.SAFE, LaunchHistory.evidence!!.runtime.send)
        LaunchHistory.complete("test", null, null)
        assertFalse(M80Power.active())
        LaunchHistory.start(ctx, launch.copy(options = "m80_x11:safe"))
        assertFalse(M80Power.active())
    }

    @Test fun userChoicesAndStricterThermalCapsTakePriority() {
        assertTrue(M80Power.supplyDefault(true, ""))
        assertFalse(M80Power.supplyDefault(false, ""))
        assertFalse(M80Power.supplyDefault(true, "false"))
        assertFalse(M80Power.supplyDefault(true, "true"))
        fun limit(status: Int) = BatterySaver.route(60, BatterySaver.thermalCapForStatus(status), false, 1, false)
        assertEquals(60, limit(PowerManager.THERMAL_STATUS_NONE).present)
        assertEquals(45, limit(PowerManager.THERMAL_STATUS_MODERATE).present)
        assertEquals(30, limit(PowerManager.THERMAL_STATUS_SEVERE).shm)
        assertEquals(20, limit(PowerManager.THERMAL_STATUS_CRITICAL).present)
        assertEquals(8, BatterySaver.route(60, 8, false, 1, false).present)
    }

    @Test fun noLoginOtherWindowsOrLateFramesAndNoPixelsInPowerMode() {
        LaunchHistory.start(ctx, launch)
        val run = LaunchHistory.evidence!!
        val frames = run.frames
        fun submit(id: Int, ms: Long) = M80Frames.presented(id, ms * 1000, 60)
        run.webStage(true, false)
        frames.map(null, 7, run)
        submit(7, 10)
        submit(7, 20)
        frames.sensors(2, 351)
        assertNull(frames.summary(false))
        run.webStage(false, true)
        frames.map(null, 7, run)
        submit(8, 22)
        submit(7, 30)
        submit(7, 47)
        frames.sensors(null, 0)
        assertFalse(frames.summary(false)!!.contains("battery"))
        frames.sensors(1, 313)
        frames.sensors(0, 315)
        frames.sensors(0, 314)
        frames.unmap(7)
        submit(7, 80)
        frames.map(null, 7, run)
        submit(7, 330)
        submit(7, 346)
        frames.close()
        submit(7, 390)
        frames.sensors(3, 420)
        assertEquals("gameX11 2 gaps 33ms 60.6 FPS p95 17 p99 17 slow 0 cap 60-60, heat peak 1, battery10 3 313/314/315",
            frames.summary(false))
    }

    @Test fun realIntervalsIncludeSlowFramesAndIgnorePausedTime() {
        val stats = M80Pacing()
        assertNull(stats.summary("labX11"))
        for (n in 0..120) stats.add(n * 1_000_000L / 60, 60)
        assertEquals("labX11 120 gaps 2000ms 60.0 FPS p95 17 p99 17 slow 0 cap 60-60", stats.summary("labX11"))
        stats.pause()
        stats.add(9_000_000L, 45)
        stats.add(9_000_000L, 45)
        stats.add(9_300_000L, 45)
        stats.add(9_610_000L, 45)
        assertEquals("addonX11 122 gaps 2610ms 46.7 FPS p95 17 p99 >250 slow 2 cap 45-60", stats.summary("addonX11"))
    }
}
