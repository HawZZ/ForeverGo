package app.gamenative.wow.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import app.gamenative.PluviaApp
import app.gamenative.R
import app.gamenative.wow.GameCloser
import app.gamenative.wow.GraphicsOption
import app.gamenative.wow.GraphicsTuning
import app.gamenative.wow.ui.components.FwChoiceRow
import app.gamenative.wow.M80Wine
import app.gamenative.wow.M80Runtime
import app.gamenative.wow.M80EarlyWine
import app.gamenative.wow.mate80Build
import app.gamenative.wow.ui.components.FwGroup
import app.gamenative.wow.ui.components.FwIcons
import app.gamenative.wow.ui.components.FwSettingRow
import app.gamenative.wow.ui.components.FwSwitchRow
import kotlinx.coroutines.launch

@Composable
internal fun M80WineControls(launcher: LauncherController) {
    if (!mate80Build) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var tried by remember { mutableStateOf(false) }
    var result by remember { mutableStateOf<M80Wine.Check?>(null) }
    var minimal by remember { mutableStateOf(M80Wine.selected(context)) }
    var config by remember { mutableStateOf(M80Runtime.choices(context)) }
    val available = !launcher.busy && PluviaApp.xEnvironment == null && !GameCloser.closing
    val status = result
    val subtitle = when {
        busy -> stringResource(R.string.m80_probe_busy)
        !available -> stringResource(R.string.m80_probe_close)
        status != null -> stringResource(
            R.string.m80_probe_result,
            status.normal.passed, status.normal.conflict, status.normal.other,
            status.candidate.passed, status.candidate.conflict, status.candidate.other,
            status.slots.joinToString("/"),
            stringResource(if (status.entry == M80Runtime.Entry.RESERVE) R.string.m80_hold else R.string.m80_reexec),
        )
        tried -> stringResource(R.string.m80_probe_missing)
        else -> stringResource(R.string.m80_probe_help)
    }
    var confirm by remember { mutableStateOf(false) }
    var mode by remember { mutableStateOf(0) }
    if (app.gamenative.wow.isMaleoon920(launcher.gpu)) {
        FwGroup {
            FwSettingRow(
                title = stringResource(R.string.m80_display),
                subtitle = stringResource(R.string.m80_display_help),
                icon = FwIcons.Picture,
                enabled = available && !busy && launcher.canPlay,
                onClick = { if (available && !busy && launcher.canPlay) confirm = true },
            )
        }
        // The executable and display choices are read once when a launch is prepared.
        val values = GraphicsTuning.load(context)
        FwGroup {
            FwChoiceRow(
                title = stringResource(R.string.m80_what),
                options = listOf("D3D11", stringResource(R.string.m80_fit), "Vulkan", stringResource(R.string.m80_lifecycle)),
                selected = mode,
                enabled = available && !busy && !confirm,
                onSelect = { if (it in 0..3) mode = it },
            )
            FwChoiceRow(
                title = stringResource(R.string.m80_x11),
                options = listOf(R.string.fw_wrapper_automatic, R.string.m80_trace, R.string.m80_safe, R.string.m80_tiled, R.string.m80_direct)
                    .map { stringResource(it) },
                selected = config.send.ordinal,
                enabled = available && !busy && !confirm,
                onSelect = { index ->
                    M80Runtime.Send.entries.getOrNull(index)?.let {
                        config = config.copy(send = it)
                        M80Runtime.choose(context, config)
                    }
                },
            )
            FwChoiceRow(
                title = stringResource(R.string.m80_entry),
                options = listOf(R.string.m80_original, R.string.m80_hold, R.string.m80_reexec).map { stringResource(it) },
                selected = config.entry.ordinal,
                enabled = available && !busy && !confirm,
                onSelect = { index ->
                    M80Runtime.Entry.entries.getOrNull(index)?.let {
                        config = config.copy(entry = it)
                        M80Runtime.choose(context, config)
                        result = null
                        tried = false
                    }
                },
            )
            val dx = GraphicsOption.DXVK
            FwChoiceRow(
                title = stringResource(R.string.m80_render),
                options = listOf(stringResource(R.string.fw_wrapper_automatic), "2.4.1", "2.6.2"),
                selected = dx.overrides.indexOf(values[dx]) + 1,
                enabled = available && !busy && !confirm,
                onSelect = { GraphicsTuning.choose(context, dx, dx.overrides.getOrNull(it - 1)) },
            )
        }
        if (confirm) {
            app.gamenative.wow.ui.components.FwDialog(
                title = stringResource(R.string.fw_gpu_warning_title),
                message = stringResource(R.string.fw_gpu_unverified, launcher.gpu.edition) + "\n\n" +
                    stringResource(R.string.m80_display_help),
                confirm = stringResource(R.string.m80_run_display),
                onConfirm = {
                    confirm = false
                    if (available && !busy && launcher.canPlay) launcher.checkM80Display(mode)
                },
                onDismiss = { confirm = false },
            )
        }
    }
    SettingsPair(
        {
            FwGroup {
                FwSettingRow(
                    title = stringResource(R.string.m80_probe),
                    subtitle = subtitle,
                    icon = FwIcons.Phone,
                    enabled = available && !busy,
                    onClick = {
                        if (available && !busy) {
                            busy = true
                            scope.launch {
                                try {
                                    result = M80Wine.check(context)
                                    tried = true
                                } finally {
                                    busy = false
                                }
                            }
                        }
                    },
                )
            }
        },
        {
            FwGroup {
                FwSwitchRow(
                    title = stringResource(R.string.m80_minimal),
                    checked = minimal,
                    enabled = available && !busy,
                    subtitle = stringResource(if (minimal) R.string.m80_mini_on else R.string.m80_mini_off),
                    icon = FwIcons.FixStick,
                    onCheckedChange = { value ->
                        M80Wine.choose(context, value)
                        minimal = M80Wine.selected(context)
                        result = null
                        tried = false
                    },
                )
            }
        },
    )
}

@Composable
internal fun M80WineRecoveryControl(launcher: LauncherController) {
    if (!mate80Build) return
    val context = LocalContext.current
    var recovery by remember { mutableStateOf(M80EarlyWine.enabled(context)) }
    FwGroup {
        FwSwitchRow(
            title = stringResource(R.string.m80_restart),
            subtitle = stringResource(if (recovery) R.string.m80_restart_on else R.string.m80_restart_off),
            checked = recovery,
            enabled = !launcher.busy && PluviaApp.xEnvironment == null && !GameCloser.closing,
            icon = FwIcons.FixStick,
            onCheckedChange = {
                M80EarlyWine.enable(context, it)
                recovery = M80EarlyWine.enabled(context)
            },
        )
    }
}
