package app.gamenative.wow.ui

import android.content.Context
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import app.gamenative.PrefManager
import app.gamenative.wow.FishingAddon
import app.gamenative.wow.PortraitMode
import app.gamenative.wow.touch.TouchSettings
import app.gamenative.wow.touch.UiMode
import app.gamenative.wow.ui.theme.ForeverGoTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Settings, Controls, Extra modes. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w891dp-h411dp-land-xhdpi")
class ExtraModesTest {
    @get:Rule
    val rule = createComposeRule()
    private val context: Context = ApplicationProvider.getApplicationContext()

    @Before
    fun setUp() {
        PrefManager.init(context)
        PortraitMode.setWanted(context, false)
    }

    private fun show() = rule.setContent { ForeverGoTheme { Column(Modifier.verticalScroll(rememberScrollState())) { ControlsPane {} } } }

    @Test
    fun theStartSwitchIsOnThePageAndNeedsTheMode() {
        val start = rule.onNode(hasText("Start game in Portrait mode") and hasClickAction())
        var page by mutableStateOf(true)
        rule.setContent { ForeverGoTheme { if (page) PortraitPage {} } }
        start.assertIsNotEnabled().performClick()
        assertFalse(PortraitMode.startsGame(context))

        rule.runOnIdle { page = false; PortraitMode.setWanted(context, true) }
        rule.runOnIdle { page = true }
        start.assertIsOff().performClick().assertIsOn()
        assertTrue(PortraitMode.startsGame(context))
        PortraitMode.setWanted(context, false)
        assertFalse(PortraitMode.startsGame(context))
    }

    @Test
    fun portraitModeGoesOnAndOffAtOnce() {
        show()
        val portrait = rule.onNode(hasContentDescription("Portrait mode") and hasClickAction())
        portrait.performScrollTo().assertIsOff().performClick().assertIsOn()
        assertTrue(PortraitMode.wanted(context))
        portrait.performClick().assertIsOff()
        assertFalse(PortraitMode.wanted(context))
    }

    @Test
    fun fishingIsOffUntilItsSwitchIsUsed() {
        show()
        val fishing = rule.onNode(hasText("Fishing") and hasClickAction())
        fishing.performScrollTo().assertIsOff().performClick().assertIsOn()
        assertTrue(FishingAddon.wanted(context) && NextPlay.pending)
        fishing.performClick().assertIsOff()
        assertFalse(FishingAddon.wanted(context) || PortraitMode.wanted(context))
    }

    @Test
    fun oneSwitchForEachModeAndTheirRowsOpenTheirPages() {
        val opened = mutableListOf<SettingsPage>()
        rule.setContent { ForeverGoTheme { Column(Modifier.verticalScroll(rememberScrollState())) { ControlsPane { opened += it } } } }
        listOf("Portrait mode", "Virtual pad").forEach { name ->
            rule.onAllNodes(hasText(name) or hasContentDescription(name)).assertCountEquals(2)
            rule.onNode(hasText(name) and hasClickAction()).performScrollTo().performClick()
        }
        assertEquals(listOf(SettingsPage.PORTRAIT, SettingsPage.VIRTUAL_PAD), opened)
    }

    @Test
    fun theVirtualPadIsAChoiceOnlyWhileItsSwitchIsOn() {
        fun card(name: String) = rule.onAllNodes(hasText(name) and SemanticsMatcher.expectValue(SemanticsProperties.Role, Role.RadioButton))
        val switch = rule.onNode(hasContentDescription("Virtual pad") and hasClickAction())
        show()
        listOf("Auto", "Touch", "Controller", "Desktop").forEach { card(it).assertCountEquals(1) }
        card("Virtual pad").assertCountEquals(0)

        switch.performScrollTo().assertIsOff().performClick().assertIsOn()
        card("Virtual pad").assertCountEquals(1)[0].performScrollTo().performClick().assertIsSelected()
        assertEquals(UiMode.VIRTUAL_PAD, TouchSettings.uiMode(context))

        switch.performScrollTo().performClick().assertIsOff()
        card("Virtual pad").assertCountEquals(0)
        card("Auto")[0].assertIsSelected()
        TouchSettings.setVirtualPad(context, true)
        assertEquals("not remembered", UiMode.AUTO, TouchSettings.uiMode(context))
        TouchSettings.setVirtualPad(context, false)
    }
}
