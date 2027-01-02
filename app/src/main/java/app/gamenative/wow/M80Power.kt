package app.gamenative.wow

import android.content.Context
import app.gamenative.BuildConfig
import app.gamenative.ui.component.parseBooleanExtra
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.wow.debug.LaunchHistory

/** Frozen in the launch record, never a Wine option or a write to the player's game settings. */
internal object M80Power {
    const val FLAG = "m80_power:60"
    private const val PREF = "m80_power"
    private fun prefs(context: Context) = context.getSharedPreferences(PREF, Context.MODE_PRIVATE)

    @JvmStatic fun supported() = mate80Build && BuildConfig.MODERN_ANDROID
    @JvmStatic fun active() = supported() && LaunchHistory.evidence?.power60 == true

    fun enabled(context: Context) = supported() && prefs(context).getBoolean("enabled", true)
    fun setEnabled(context: Context, on: Boolean) = prefs(context).edit().putBoolean("enabled", on).apply()

    fun flags(context: Context, gpu: GpuProfile, plan: GraphicsPlan, generating: Boolean): List<String> =
        if (!generating && isMaleoon920(gpu) && plan.driver == GraphicsDrivers.SYSTEM &&
            plan.wrapper == GAMENATIVE_NEXT_WRAPPER && enabled(context)) listOf(FLAG) else emptyList()

    fun supplyDefault(active: Boolean, saved: String) = active && parseBooleanExtra(saved) == null
}
