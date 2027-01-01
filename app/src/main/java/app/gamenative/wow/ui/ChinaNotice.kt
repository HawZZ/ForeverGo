package app.gamenative.wow.ui

import android.content.Context
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import app.gamenative.BuildConfig
import app.gamenative.R
import app.gamenative.wow.ui.components.FwArtBackground
import app.gamenative.wow.ui.components.FwDialog
import app.gamenative.wow.ui.theme.Fw
import app.gamenative.wow.ui.theme.ForeverGoTheme

/** The China edition's first start: the risk to the player's account, before the app contacts or opens anything. */
internal object ChinaNotice {
    private const val PREFS = "wow_settings"
    private const val KEY = "china_notice_accepted"

    fun pending(context: Context) = BuildConfig.CHINA && !context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun accept(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, true).apply()
}

@Composable
internal fun ChinaNoticeScreen(onAccept: () -> Unit) {
    val context = LocalContext.current
    val activity = LocalActivity.current
    ForeverGoTheme {
        Box(Modifier.fillMaxSize()) { FwArtBackground() }

        FwDialog(
            title = stringResource(R.string.fw_cn_notice_title),
            message = null,
            confirm = stringResource(R.string.fw_cn_notice_accept),
            onConfirm = {
                ChinaNotice.accept(context)
                onAccept()
            },
            // Back or a tap outside is no answer, so the question stays.
            onDismiss = {},
            dismiss = stringResource(R.string.fw_cn_notice_close),
            onDismissButton = { activity?.finish() },
            wide = true,
        ) {
            Text(stringResource(R.string.fw_cn_notice_lead), style = Fw.Secondary.copy(color = Fw.Warn))

            Text(stringResource(R.string.fw_cn_notice), style = Fw.Secondary)
        }
    }
}
