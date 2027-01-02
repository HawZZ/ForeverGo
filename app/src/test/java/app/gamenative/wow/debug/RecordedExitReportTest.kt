package app.gamenative.wow.debug

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.wow.GraphicsRecovery
import java.io.File
import org.junit.After
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class RecordedExitReportTest {
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Before
    @After
    fun reset() {
        DebugTimeline.stop()
        LaunchHistory.live = null
        context.getSharedPreferences("launch_history", Context.MODE_PRIVATE).edit().clear().commit()
    }

    private fun example() =
        LaunchHistory.Launch(
            System.currentTimeMillis(), LaunchHistory.appVersion, "GameNative", "Automatic",
            "System", "2.4.1", "1428x646", "none", true,
        )

    private fun recorded(): File {
        DebugSessions.begin(context, "test")
        DebugSessions.gameStarts(context)
        val launch = example()
        LaunchHistory.start(context, launch)
        val f = File(requireNotNull(DebugTimeline.session), SignalLog.FILE)
        f.writeText(
            "${launch.at} EXIT status=-2147483391 (0x80000101) pid=100 ppid=8 pgrp=2 name=(Wow-arm64.exe) cmd=[hidden]\n" +
                "${launch.at} EXIT status=0 (0x0) pid=8 ppid=4 pgrp=2 name=(wow-session-bri) cmd=[Wow-arm64.exe]\n",
        )
        GraphicsRecovery.guestExited(context, 0)
        LaunchHistory.complete("guest_terminated", 3f, 27f)
        DebugTimeline.stop()
        return f
    }

    @Test
    fun showsBothStatusesOnlyInTheShortReportAndHandlesRemovedLogs() {
        val file = recorded()
        val text = DeviceTestReport.of(context).text()
        assertTrue(text, text.contains("Wine status 0, Wow-arm64.exe exit 0x80000101"))
        assertFalse(text.contains("hidden"))
        assertFalse(LaunchHistory.lines(context).single().contains("Wow-arm64.exe"))
        assertTrue(file.delete())
        assertFalse(DeviceTestReport.of(context).text().contains("Wow-arm64.exe"))
    }

    @Test
    fun aNewUnrecordedLaunchCannotInheritThePreviousExit() {
        recorded()
        LaunchHistory.start(context, example())
        GraphicsRecovery.guestExited(context, 1)
        LaunchHistory.complete("guest_terminated", 0f, 0f)
        val lines = LaunchHistory.lines(context, withRecordedExit = true)
        assertTrue(lines.first().endsWith("Wine status 1"))
        assertFalse(lines.any { it.contains("0x80000101") })
    }
}
