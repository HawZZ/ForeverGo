package app.gamenative.wow.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.mutableStateOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import app.gamenative.wow.ui.components.FwChevron
import app.gamenative.wow.ui.theme.ForeverGoTheme
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Exercise the intermediate widths seen on a cold portrait-to-landscape transition. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], qualifiers = "w960dp-h434dp-land-420dpi")
class Mate80ChevronTest {
    @get:Rule val rule = createComposeRule()

    @Test fun noNegativeWidthDuringRotation() {
        val room = mutableStateOf(48.dp)
        rule.setContent {
            ForeverGoTheme { Box(Modifier.width(room.value)) { FwChevron() } }
        }
        for (dp in listOf(12, 9, 1, 0, 20, 48)) {
            rule.runOnIdle { room.value = dp.dp }
            rule.waitForIdle()
        }
    }
}
