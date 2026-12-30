package app.gamenative.wow

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.gamenative.PluviaApp
import app.gamenative.PrefManager
import app.gamenative.events.AndroidEvent
import app.gamenative.wow.touch.BeaconState
import app.gamenative.wow.touch.TouchSettings
import app.gamenative.wow.touch.UiMode

/**
 * Portrait mode: the game upright. It was the fishing mode once, hence the name; what fishes is [FishingAddon]. The setting makes
 * room for that screen when the game starts ([GameScreen]); the Quick Menu's tile and the gear menu's entry then turn the mode on
 * and off while it runs. It is never saved: each game starts without it, or with [startsGame] turns upright by itself once, in the world.
 * Main thread, but for [ready].
 */
object FishingMode {
    private const val PREFS = "wow_settings"
    private const val KEY = "portraitMode"
    private const val START_KEY = "fishingStart"

    /** The running game was started with room for the upright screen. */
    @Volatile var ready = false
        private set
    var on by mutableStateOf(false)
        private set
    // This game still has to turn upright by itself.
    @Volatile private var waits = false

    /** The game is upright, or still waiting to turn upright in the world. */
    val active get() = on || waits

    /** One switch was both modes once: its value counts until this one has its own. */
    fun wanted(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).let { it.getBoolean(KEY, it.getBoolean(FishingAddon.KEY, false)) }

    fun setWanted(context: Context, wanted: Boolean) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, wanted).apply { if (!wanted) remove(START_KEY) }.apply()
        if (!wanted) set(false)
    }

    /** Before [FishingAddon] changes the switch that was both: what counts here now is this mode's own from then on. */
    internal fun keep(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, wanted(context)).apply()

    /** The game turns upright in the world by itself. */
    fun startsGame(context: Context) = wanted(context) && context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(START_KEY, false)

    fun setStartsGame(context: Context, value: Boolean) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(START_KEY, value).apply()

    fun gameStarts(context: Context) {
        ready = wanted(context) && GameScreen.canResize(context)
        waits = ready && startsGame(context) && TouchSettings.uiMode(context) != UiMode.VIRTUAL_PAD
    }

    /**
     * The touch session's beacon. Addons run in the world only, so the first one is where [startsGame] turns the phone: whether
     * the login and character screens work upright is not known. A UI load the addon still asks for comes first, and Edit Mode as for the tile.
     */
    fun inWorld(beacon: BeaconState) { if (waits && beacon.session && !beacon.reload && !beacon.edit) set(true) }

    /** MainActivity turns the screen by the event; the game's window follows the new surface. Whoever sets it first, the start has had its turn. */
    fun set(value: Boolean) {
        waits = false
        if (on == value || (value && (!ready || VirtualPadMode.on))) return
        on = value
        PluviaApp.events.emit(AndroidEvent.SetAllowedOrientation(PrefManager.allowedOrientation))
        GameScreen.check()
    }
}
