package app.gamenative.wow.ui

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import app.gamenative.BuildConfig
import app.gamenative.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ChinaNoticeTest {
    @get:Rule
    val rule = createComposeRule()
    private val context = ApplicationProvider.getApplicationContext<Context>()

    private fun acceptsOnce() {
        var accepted by mutableStateOf(false)
        rule.setContent { ChinaNoticeScreen { accepted = true } }
        // The warning itself is on screen without scrolling.
        listOf(R.string.fw_cn_notice_title, R.string.fw_cn_notice_lead, R.string.fw_cn_notice_close).forEach { rule.onNodeWithText(context.getString(it)).assertIsDisplayed() }
        assertFalse(accepted)
        rule.onNodeWithText(context.getString(R.string.fw_cn_notice_accept)).assertIsDisplayed().performClick()
        assertTrue(accepted)
        assertFalse(ChinaNotice.pending(context))
    }

    @Test
    fun onlyChinaAsks() = assertEquals(BuildConfig.CHINA, ChinaNotice.pending(context))

    @Test
    @Config(sdk = [34], qualifiers = "w832dp-h384dp-land-xhdpi")
    fun acceptsOnceOnAShortScreen() = acceptsOnce()

    @Test
    @Config(sdk = [34], qualifiers = "zh-rCN-w640dp-h320dp-land-xhdpi")
    fun acceptsOnceInChinese() = acceptsOnce()
}
