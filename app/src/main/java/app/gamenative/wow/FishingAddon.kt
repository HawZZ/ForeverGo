package app.gamenative.wow

import android.content.Context

/** Fishing: the addon ForeverGo_Fishing, whose buttons come with an equipped fishing pole. The game hears of a change when it starts. */
object FishingAddon {
    private const val PREFS = "wow_settings"
    /** Also what [PortraitMode] was switched on by, before the two were apart. */
    internal const val KEY = "fishingMode"
    private const val BITE_KEY = "fishingBite"

    /** The running game was started with it. */
    @Volatile var ready = false
        private set

    fun wanted(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun setWanted(context: Context, wanted: Boolean) {
        PortraitMode.keep(context)
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, wanted).apply()
    }

    /** On a bite the addon noticed. */
    fun vibrates(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(BITE_KEY, true)

    fun setVibrates(context: Context, value: Boolean) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(BITE_KEY, value).apply()

    fun gameStarts(context: Context) { ready = wanted(context) }
}
