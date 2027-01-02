package app.gamenative.wow.debug

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.wow.GraphicsRecovery
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class Mate80EvidenceTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val early = "00d4:err:virtual:virtual_alloc_first_teb wine: failed to map the shared user data: c0000018"
    private val fault = "0060:0064:err:vulkan:vkDestroySwapchainKHR Exception 0xc0000005 in Unix call."

    @Test fun ignoredErrorsDuringAnOtherwiseSuccessfulStart() {
        val ev = Mate80Evidence()
        ev.observe(early)
        assertNull(ev.summary(0))
        assertNull(ev.summary(null))
        assertEquals("Wine shared data 0xC0000018", ev.summary(1))
        ev.observe("info: Using feature level D3D_FEATURE_LEVEL_11_0")
        assertEquals("D3D11", ev.summary(1))
    }

    @Test fun failedTeardownDoesNotTurnAnEarlyChildErrorIntoTheCause() {
        val ev = Mate80Evidence()
        ev.observe(early)
        ev.observe("info: Presenter: Actual swap chain properties:")
        ev.observe("info: Present mode: VK_PRESENT_MODE_IMMEDIATE_KHR")
        ev.mapped()
        ev.observe(fault)
        ev.observe(fault)
        assertEquals("swapchain, DXVK Immediate, game window mapped, vkDestroySwapchainKHR exception 0xC0000005", ev.summary(0))
    }

    @Test fun onlyFixedMarkersReachTheReport() {
        val ev = Mate80Evidence()
        ev.observe("unused text 0xc0000005")
        ev.observe("unrelated Present mode: UNKNOWN")
        ev.observe("nonfatal virtual_alloc_first_teb")
        assertNull(ev.summary(1))
        ev.observe("vk_default_alloc assertion MAX_ALIGN ignore-this")
        ev.observe("VK_ERROR_DEVICE_LOST text that must be discarded")
        assertEquals("vk_default_alloc MAX_ALIGN, VK_ERROR_DEVICE_LOST", ev.summary(1))
    }

    @Test fun browserOnlyAndHandoffAreDifferentMilestones() {
        val ev = Mate80Evidence()
        ev.observe(early)
        ev.webStage(browserVisible = true, launchRequested = false)
        ev.webStage(browserVisible = false, launchRequested = false)
        assertEquals("browser opened", ev.summary(1))
        ev.webStage(browserVisible = false, launchRequested = true)
        assertEquals("browser opened, game launch requested", ev.summary(0))
    }

    @Test fun lastObservedDxvkModeWins() {
        val ev = Mate80Evidence()
        ev.observe("Present mode: VK_PRESENT_MODE_MAILBOX_KHR")
        assertEquals("DXVK Mailbox", ev.summary(null))
        ev.observe("Present mode: VK_PRESENT_MODE_FIFO_KHR")
        assertEquals("DXVK FIFO", ev.summary(null))
    }

    @Test fun completionStoresOnlyTheCurrentLaunchAndLateOutputCannotAmendIt() {
        context.getSharedPreferences("launch_history", Context.MODE_PRIVATE).edit().clear().commit()
        val launch = LaunchHistory.Launch(100L, "M80", "new", "Automatic", "System", "2.4.1", "1280x720", "none", false)
        LaunchHistory.start(context, launch)
        val previous = checkNotNull(LaunchHistory.evidence)
        previous.observe(early)
        GraphicsRecovery.guestExited(context, 1)
        LaunchHistory.complete("guest_terminated", null, null)
        assertNull(LaunchHistory.evidence)
        LaunchHistory.start(context, launch.copy(at = 200L))
        previous.observe(fault)
        LaunchHistory.evidence?.mapped()
        GraphicsRecovery.guestExited(context, 0)
        LaunchHistory.complete("guest_terminated", null, null)
        val (latest, first) = LaunchHistory.lines(context, withRecordedExit = true)
        assertTrue(first, first.endsWith("Wine status 1, Wine shared data 0xC0000018"))
        assertTrue(latest, latest.endsWith("Wine status 0, game window mapped"))
        assertFalse(latest.contains("0xC0000005"))
    }
}
