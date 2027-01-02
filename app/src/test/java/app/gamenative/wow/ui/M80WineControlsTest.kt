package app.gamenative.wow.ui
import android.content.Context
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.assertIsDisplayed
import androidx.test.core.app.ApplicationProvider
import app.gamenative.wow.M80Wine
import app.gamenative.wow.M80EarlyWine
import app.gamenative.wow.ui.theme.ForeverGoTheme
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(ExperimentalTestApi::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [34], qualifiers = "zh-rCN-w809dp-h366dp-land-560dpi")
class M80WineControlsTest {
    @get:Rule val rule = createComposeRule()
    private val context: Context = ApplicationProvider.getApplicationContext()
    private fun show() {
        installFakeGame(context)
        M80Wine.choose(context, false)
        val launcher = LauncherController(context, CoroutineScope(Dispatchers.Unconfined)) {}
        rule.setContent {
            ForeverGoTheme {
                Column(Modifier.verticalScroll(rememberScrollState())) { M80WineControls(launcher); M80WineRecoveryControl(launcher) }
            }
        }
    }

    @Test fun checksDoNotToggleOrLaunch() {
        show()
        rule.onNodeWithText("M80 · Wine 自检").assertIsDisplayed().performClick()
        rule.waitUntil(6000) {
            rule.onAllNodes(hasText("运行文件还未就绪", substring = true)).fetchSemanticsNodes().isNotEmpty()
        }
        assertFalse(M80Wine.selected(context))
    }

    @Test fun preferenceIsReversible() {
        show()
        val button = rule.onNodeWithText("精简 Wine 组件")
        button.assertIsDisplayed().performClick()
        rule.waitForIdle()
        assertTrue(M80Wine.selected(context))
        button.performClick()
        rule.waitForIdle()
        assertFalse(M80Wine.selected(context))
    }

    @Test fun startupRecoveryIsOffByDefaultAndIndependentOfWineLibrary() {
        show()
        assertFalse(M80EarlyWine.enabled(context))
        val button = rule.onNodeWithText("登录前恢复 Wine 启动")
        button.assertIsDisplayed().performClick()
        rule.waitForIdle()
        assertTrue(M80EarlyWine.enabled(context))
        assertFalse(M80Wine.selected(context))
        button.performClick()
        rule.waitForIdle()
        assertFalse(M80EarlyWine.enabled(context))
    }
}
