package app.gamenative.wow.ui

import android.content.Context
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ApplicationProvider
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.wow.GraphicsOption
import app.gamenative.wow.GraphicsTuning
import app.gamenative.wow.GraphicsWrapper
import app.gamenative.wow.WrapperSettings
import app.gamenative.wow.resolveGraphics
import app.gamenative.wow.ui.theme.ForeverGoTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

/** Renders the real driver screen with a simulated GPU profile. No game or browser process. */
@OptIn(ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "zh-rCN-w960dp-h434dp-land-xhdpi")
class Mate80ControlsTest {
    @get:Rule val rule = createComposeRule()
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val gpu = GpuProfile.forRenderer("Maleoon 920", 36)
    private fun show() {
        installFakeGame(context)
        val launcher = LauncherController(context, CoroutineScope(Dispatchers.Unconfined)) {}
        launcher.useGpu(gpu)
        WrapperSettings.reset(context, gpu)
        GraphicsTuning.reset(context)
        rule.setContent {
            ForeverGoTheme {
                Box(Modifier.padding(start = 21.dp, end = 88.dp).verticalScroll(rememberScrollState())) {
                    DriverPage(launcher, {})
                }
            }
        }
    }

    private fun click(text: String, last: Boolean = false) {
        val all = rule.onAllNodes(hasText(text) and hasClickAction())
        val count = all.fetchSemanticsNodes().size
        assertTrue("No control named $text", count > 0)
        all[if (last) count - 1 else 0].performScrollTo().performClick()
        rule.waitForIdle()
    }

    @Test fun localSummaryPrefersSpecificObservedEventsOverTheOuterStatus() {
        val base = "Wine status 0, browser opened"
        assertEquals(app.gamenative.R.string.m80_browser, m80StageLabel(base))
        assertEquals(app.gamenative.R.string.m80_requested, m80StageLabel("$base, game launch requested"))
        assertEquals(app.gamenative.R.string.m80_mapped, m80StageLabel("$base, D3D11, game window mapped"))
        assertEquals(app.gamenative.R.string.m80_teardown, m80StageLabel("$base, game window mapped, vkDestroySwapchainKHR exception 0xC0000005"))
        assertEquals(app.gamenative.R.string.m80_shared, m80StageLabel("Wine status 1, Wine shared data 0xC0000018"))
        assertEquals(app.gamenative.R.string.m80_unknown, m80StageLabel("Wine status 0"))
        assertEquals(app.gamenative.R.string.m80_incomplete, m80StageLabel(null))
    }

    @Test fun selectingEachWrapperRestoresItsOwnControls() {
        show()
        click("精细调节")
        rule.onNodeWithText("M80 · 请求 FIFO · 同步开启").assertExists()
        click("GameNative")
        assertEquals(GraphicsWrapper.GAMENATIVE, WrapperSettings.chosen(context))
        rule.onNodeWithText("M80 · 请求 Mailbox · 同步关闭").assertExists()
        click("标准")
        assertEquals(GraphicsWrapper.STANDARD, WrapperSettings.chosen(context))
        rule.onNodeWithText("M80 画面同步").assertDoesNotExist()
        click("GameNative 27 Dec")
        assertEquals(GraphicsWrapper.GAMENATIVE_NEXT, WrapperSettings.chosen(context))
        rule.onNodeWithText("M80 画面同步").assertExists()
    }

    @Test fun settingsReachTheActualNextLaunchPlan() {
        show()
        click("精细调节")
        click("仅封装层")
        click("标准", last = true)
        click("关闭", last = true)
        val plan = resolveGraphics(context, gpu, null, WrapperSettings.chosen(context))
        assertEquals("off", plan.overrides[GraphicsOption.M80_SYNC])
        assertEquals("wrapper", plan.overrides[GraphicsOption.M80_BCN])
        assertEquals("standard", plan.overrides[GraphicsOption.DXVK])
        assertFalse(plan.config.contains("bcnEmulationType=compute"))
        assertFalse(plan.env.contains("forcesync"))
        rule.onNodeWithText("M80 · 请求 Mailbox · 同步关闭").assertExists()
    }
}
