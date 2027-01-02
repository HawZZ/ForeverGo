package app.gamenative.wow.touch

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import app.gamenative.BuildConfig
import app.gamenative.wow.PortraitMode
import app.gamenative.wow.VirtualPadMode
import app.gamenative.wow.GameScreen
import app.gamenative.wow.GraphicsRecovery
import app.gamenative.wow.SustainedPlay
import app.gamenative.wow.debug.DevLog
import com.winlator.xserver.XKeycode

enum class SessionMode { TOUCH, PAD, DESKTOP }

/** What one reducer step asks the caller to do: switch the sink/views to [mode], and/or send [send] to the addon. */
data class SessionStep(val changed: Boolean = false, val send: Control? = null)

/** Whether the on-screen Virtual pad should be active right now. Pure. */
fun virtualPadActive(
    uiMode: UiMode,
    virtualPadEnabled: Boolean,
    virtualPadReady: Boolean,
    foldActive: Boolean,
    portrait: Boolean,
    handoff: Boolean,
    pads: Int,
) = when (uiMode) {
    UiMode.VIRTUAL_PAD -> true
    UiMode.AUTO -> virtualPadEnabled && virtualPadReady && foldActive && !portrait && !(handoff && pads > 0)
    UiMode.TOUCH, UiMode.PAD, UiMode.DESKTOP -> false
}

/** The session [uiMode] asks for, given the hand-off setting, connected controllers and auto Virtual pad state. Pure. */
fun sessionMode(uiMode: UiMode, handoff: Boolean, pads: Int, virtualPad: Boolean = false) = when (uiMode) {
    UiMode.AUTO -> if ((handoff && pads > 0) || virtualPad) SessionMode.PAD else SessionMode.TOUCH
    UiMode.TOUCH -> SessionMode.TOUCH
    UiMode.PAD, UiMode.VIRTUAL_PAD -> SessionMode.PAD
    UiMode.DESKTOP -> SessionMode.DESKTOP
}

/**
 * Pure session rules, no Android. The app owns the wanted mode; the beacon only acknowledges it.
 * A pad change must hold for PAD_DEBOUNCE_MS (a controller that flaps while pairing must not flip the HUD),
 * except the first count after attach, which applies at once so a launch with a pad never shows the touch HUD.
 * A fold change in AUTO must hold for FOLD_ENTER_DEBOUNCE_MS to enter and FOLD_EXIT_DEBOUNCE_MS to exit (with a
 * cooldown after each automatic fold switch so hinge wobble cannot ping-pong reloads), except the first posture after
 * attach which applies immediately on the touch layer.
 * An explicit [UiMode] wins over pads and folding and applies at once; AUTO follows connected controllers first, then
 * half-opened fold posture when Virtual pad is enabled and ready (and Portrait mode is not active).
 */
class SessionReducer(private val attachedAt: Long) {
    var mode = SessionMode.TOUCH
        private set
    var virtualPad = false
        private set
    private var pads = 0
    private var handoff = true
    private var uiMode = UiMode.AUTO
    private var virtualPadEnabled = false
    private var virtualPadReady = false
    private var portrait = false
    private var foldTabletop = false
    private var foldHalfOpened = false
    private var pendingTarget: Pair<SessionMode, Boolean>? = null
    private var pendingSince = -1L
    private var pendingDelay = 0L
    private var pendingIsFold = false
    private var lastFoldSwitchAt = Long.MIN_VALUE / 2
    private var lastSend = -1L
    private var blindSent = false
    private var seeded = false
    private var foldSeeded = false
    private var mismatchAt = -1L
    private var defer = false
    private var lastReload = -1L
    // The beacon says touch or not, so a key for Controller or Desktop that fell into a loading screen goes unnoticed. After a change the
    // interface style of the next load tells, once: the player may have switched the styles off.
    private var unproven = false
    private var gone = false
    private var checkStyle = false

    private fun foldWantsVirtualPad() = if (virtualPad) foldHalfOpened else foldTabletop

    private fun wantedVirtualPad() =
        virtualPadActive(uiMode, virtualPadEnabled, virtualPadReady, foldWantsVirtualPad(), portrait, handoff, pads)

    private fun wanted() = sessionMode(uiMode, handoff, pads, wantedVirtualPad())

    private fun control() = when (mode) {
        SessionMode.TOUCH -> Control.SESSION_TOUCH
        SessionMode.PAD -> Control.SESSION_PAD
        SessionMode.DESKTOP -> Control.SESSION_DESKTOP
    }

    private fun commit(now: Long, isFold: Boolean): SessionStep {
        val nextMode = wanted()
        val nextVpad = wantedVirtualPad()
        val modeChanged = nextMode != mode
        mode = nextMode
        virtualPad = nextVpad
        pendingTarget = null
        pendingSince = -1L
        pendingDelay = 0L
        pendingIsFold = false
        if (isFold) lastFoldSwitchAt = now
        if (!modeChanged) return SessionStep(changed = true)
        lastSend = now
        mismatchAt = -1L
        defer = false
        unproven = now > attachedAt
        checkStyle = false

        return SessionStep(changed = true, send = control())
    }

    private fun settle(
        now: Long,
        immediate: Boolean,
        delayMs: Long = TouchSpec.PAD_DEBOUNCE_MS,
        isFold: Boolean = false,
    ): SessionStep {
        val target = wanted() to wantedVirtualPad()
        if (target == (mode to virtualPad)) {
            pendingTarget = null
            pendingSince = -1L
            pendingDelay = 0L
            pendingIsFold = false
            return SessionStep()
        }
        if (immediate) return commit(now, isFold = isFold)
        val required = if (isFold) maxOf(delayMs, (lastFoldSwitchAt + FOLD_COOLDOWN_MS - now).coerceAtLeast(0L)) else delayMs
        if (pendingTarget != target) {
            pendingTarget = target
            pendingSince = now
            pendingDelay = required
            pendingIsFold = isFold
        } else if (required < pendingDelay) {
            pendingDelay = required
            pendingIsFold = isFold
        }

        return SessionStep()
    }

    fun onPads(count: Int, now: Long): SessionStep {
        val first = !seeded
        seeded = true
        if (count == pads && !first) return SessionStep()
        pads = count

        return settle(now, immediate = first)
    }

    fun onHandoffSetting(on: Boolean, now: Long): SessionStep {
        if (on == handoff) return SessionStep()
        handoff = on

        return settle(now, immediate = false)
    }

    fun onUiMode(chosen: UiMode, now: Long): SessionStep {
        if (chosen == uiMode) return SessionStep()
        uiMode = chosen

        return settle(now, immediate = true)
    }

    fun onVirtualPadEnabled(on: Boolean, ready: Boolean, now: Long): SessionStep {
        if (on == virtualPadEnabled && ready == virtualPadReady) return SessionStep()
        virtualPadEnabled = on
        virtualPadReady = ready

        return settle(now, immediate = true)
    }

    fun onPortrait(active: Boolean, now: Long): SessionStep {
        if (active == portrait) return SessionStep()
        portrait = active

        return settle(now, immediate = true)
    }

    fun onFold(tabletop: Boolean, halfOpened: Boolean, now: Long): SessionStep {
        val first = !foldSeeded
        foldSeeded = true
        if (tabletop == foldTabletop && halfOpened == foldHalfOpened && !first) return SessionStep()
        foldTabletop = tabletop
        foldHalfOpened = halfOpened
        val entering = !virtualPad && wantedVirtualPad()
        val delay = if (entering) FOLD_ENTER_DEBOUNCE_MS else FOLD_EXIT_DEBOUNCE_MS

        return settle(now, immediate = first, delayMs = delay, isFold = !first)
    }

    /** [beacon] must already be null when stale. Call about every 200 ms. A mismatch resends every 300 ms for the first 3 s, then every 1 s. */
    fun tick(now: Long, beacon: BeaconState?): SessionStep {
        if (pendingSince >= 0 && now - pendingSince >= pendingDelay) return commit(now, isFold = pendingIsFold)
        if (beacon == null) {
            gone = true
            if (blindSent || now - attachedAt < BLIND_RESEND_MS) return SessionStep()
            blindSent = true
            lastSend = now

            return SessionStep(send = control())
        }
        val touch = mode == SessionMode.TOUCH
        if (gone && unproven) {
            checkStyle = !touch
            unproven = false
        }
        gone = false
        if (beacon.session == touch) {
            mismatchAt = -1L
            defer = false
            if (checkStyle && !beacon.typing) {
                checkStyle = false
                if (beacon.padUi != (mode == SessionMode.PAD)) return SessionStep(send = control()).also { lastSend = now }
            }
            // The addon asks (beacon reload bit) when its loaded mode addon is not this mode's: touch code taints Blizzard's gamepad
            // UI, so only a reload into ForeverGo_Controller gives clean face buttons. Also after its voice button Edit Mode saves.
            // The gap stops a bit that stays set from reloading in a loop. Typing, an open Edit Mode or the hub hold it: a reload
            // would drop the text or the unsaved drafts.
            if (!beacon.reload || beacon.typing || beacon.edit || beacon.hub) return SessionStep()
            if (lastReload >= 0 && now - lastReload < RELOAD_GAP_MS) return SessionStep()
            lastReload = now
            return SessionStep(send = Control.RELOAD)
        }
        if (mismatchAt < 0) mismatchAt = now
        // A chord while typing would land in the edit box. The first tick after it clears sends at once.
        if (beacon.typing) {
            defer = true
            return SessionStep()
        }
        val interval = if (now - mismatchAt < FAST_WINDOW_MS) FAST_RESEND_MS else TouchSpec.RECONCILE_MS
        if (!defer && lastSend >= 0 && now - lastSend < interval) return SessionStep()
        defer = false
        lastSend = now

        return SessionStep(send = control())
    }

    companion object {
        const val BLIND_RESEND_MS = 5000L
        const val FAST_RESEND_MS = 300L
        const val FAST_WINDOW_MS = 3000L
        const val RELOAD_GAP_MS = 5000L
        const val FOLD_ENTER_DEBOUNCE_MS = 800L
        const val FOLD_EXIT_DEBOUNCE_MS = 1500L
        const val FOLD_COOLDOWN_MS = 3000L
    }
}

/**
 * Who keeps pad slot 0 connected, pure. Every input-device rescan rewrote the slot as "a physical controller or Winlator's on-screen
 * pad" and so dropped the touch stick's pad: the game announced a disconnect at each rescan and a connect at the next push. The stick
 * claims the slot at its first real push and keeps it for the session, so the game meets one pad, once. A new run starts unclaimed.
 */
class TouchPadClaim {
    @Volatile var claimed = false
        private set

    fun onStick(x: Float, y: Float) { if (x != 0f || y != 0f) claimed = true }

    fun claim() { claimed = true }

    fun slotConnected(physical: Boolean, overlayPad: Boolean) = physical || overlayPad || claimed
}

/** The debug line for a beacon change in session, window, edit or noPad; null when none of them changed. Pure. */
fun beaconChange(prev: BeaconState?, next: BeaconState?): String? {
    if ((prev == null) != (next == null)) return if (next == null) "beacon gone" else "beacon back: ${flags(next)}"
    if (prev == null || next == null) return null

    return if (flags(prev) == flags(next)) null else "beacon ${flags(prev)} -> ${flags(next)}"
}

private fun flags(b: BeaconState) = listOf("session" to b.session, "window" to b.window, "edit" to b.edit, "noPad" to b.noPad).filter { it.second }.joinToString("+") { it.first }.ifEmpty { "none" }

/**
 * AFK pad drop, pure. After a long AFK the game can drop the stick's virtual pad and never list it again, while the app still
 * writes it. With the beacon's noPad set the app re-plugs it: at most every [GAP_MS], [MAX_TRIES] times until the game lists a
 * pad again, so a pad the game refuses is not unplugged forever.
 */
class PadReplug {
    private var lastAt = Long.MIN_VALUE / 2
    private var tries = 0

    fun due(noPad: Boolean, now: Long): Boolean {
        if (!noPad) { tries = 0; return false }
        if (tries >= MAX_TRIES || now - lastAt < GAP_MS) return false

        lastAt = now
        tries++
        return true
    }

    companion object {
        const val GAP_MS = 5000L
        const val MAX_TRIES = 3
    }
}

/**
 * Phantom pad rule, pure. The virtual pad's slot reports connected only from its first non-neutral write, so the game meets the
 * pad at the first real stick push, never at login. Outside the touch session the slot belongs to a physical controller: only a
 * release (neutral) still goes through, so a stick held through the hand-off cannot leave the character running.
 */
fun stickReachesPad(mode: SessionMode, enabled: Boolean, x: Float, y: Float) = (x == 0f && y == 0f) || (enabled && mode == SessionMode.TOUCH)

private const val BEACON_STALE_MS = 1500L

/**
 * [beacon] while the game still paints it. BeaconReader hands over changes only, so [beaconAt] stops moving on a steady beacon
 * (a reload request that waits out the reducer's gap); [sampleAt] is its last valid sample, changed or not.
 */
internal fun freshBeacon(beacon: BeaconState?, beaconAt: Long, sampleAt: Long, now: Long) =
    beacon.takeIf { now - maxOf(beaconAt, sampleAt) <= BEACON_STALE_MS }

/** [HOLD_RENEW_MS] is four times what the addon takes to renew one (API.lua). */
private const val HOLD_RENEW_MS = 2000L

/** An addon's hold of the controls and its areas end when they are no longer renewed, whatever the line goes on saying. */
internal fun liveAsks(asks: Asks, renewedAt: Long, now: Long) =
    if (asks.held && now - renewedAt > HOLD_RENEW_MS) asks.copy(hideStick = false, hideButtons = false, areas = emptyList(), over = emptyList()) else asks

/** Wanted session mode, last beacon and the Back rule. Main thread only. */
object TouchSession {
    private const val TICK_MS = 200L
    /** Debug log tag: state changes only, never per frame. The report zip carries them (logcat). */
    const val TAG = "FGo"

    var mode = SessionMode.TOUCH
        private set
    var virtualPad = false
        private set
    @Volatile var beacon: BeaconState? = null
        private set
    var beaconAt = 0L
        private set

    /** Strip v2 message; it stays on screen through a cinematic, when [beacon] is gone. */
    @Volatile var ui: BeaconUi? = null
        private set

    /** What other addons ask for now ([liveAsks]). */
    var asks = Asks.NONE
        private set
    private var renewedAt = 0L

    /** Where a finger is Interact for another addon now ([AddonKeyGuard.live]). */
    var key: AddonKey? = null
        private set
    private fun liveKey() = BeaconReader.keyGuard.live(SystemClock.uptimeMillis()).takeIf { it != null && it == ui?.key }

    /** The focused edit box of an addon that wants voice typing in it. Another one, or the same one focused again, is another target. */
    data class VoiceTarget(val focus: Int, val box: BeaconUi.Box)

    /** Any thread: asked again right before the paste. */
    val voiceTarget get() = ui?.let { ui -> ui.edit?.takeIf { ui.asks.voice && beacon?.typing == true }?.let { VoiceTarget(ui.asks.focus, it) } }

    /** The focused edit box wants the digits keyboard. */
    val digits get() = ui?.let { it.edit != null && it.asks.numbers } == true

    /** Auto-run started by the stick and not cancelled yet; camera drags then steer the run. */
    @Volatile var autoRunning = false

    /** Touch layer is live: the sink exists and the HUD is the touch session's. */
    val attached get() = sink != null

    /** Opens the Quick Menu (4-finger tap, or Quick Options in the hub). */
    var onQuickMenu: (() -> Unit)? = null

    /** The Quick Menu is up. The keyboard waits until it closes, then comes back for an edit box that still has the focus. */
    var menuOpen = false
        set(value) {
            if (field == value) return
            field = value
            refresh()
        }

    private val listeners = mutableListOf<() -> Unit>()
    private val handler = Handler(Looper.getMainLooper())
    private var sink: TouchSink? = null
    private var context: Context? = null
    private var reducer: SessionReducer? = null
    private var pads = 0
    private var replug = PadReplug()
    private var screenTries = 0
    private var screenToldAt = 0L
    private const val SCREEN_TRIES = 5
    /** With the Virtual pad the addon leaves the size to the key, so it must still come after a long loading screen. */
    private const val SCREEN_TRIES_PAD = 10
    /** How often the key is pressed for rows the game lost, after each change of the screen. */
    private const val ROW_TRIES = 3
    private var rowTries = ROW_TRIES
    private const val SCREEN_RESEND_MS = 3000L
    private var play = SustainedPlay()

    private fun autoFoldEnabled(ctx: Context) = TouchSettings.virtualPad(ctx) && VirtualPadPrefs.load(ctx).autoOnFold

    private val ticker = object : Runnable {
        override fun run() {
            val (current, ctx) = reducer to context
            if (current == null || ctx == null) return
            val now = SystemClock.uptimeMillis()
            apply(current.onVirtualPadEnabled(autoFoldEnabled(ctx), VirtualPadMode.ready, now))
            apply(current.onPortrait(PortraitMode.active, now))
            apply(current.onUiMode(TouchSettings.uiMode(ctx), now))
            apply(current.onHandoffSetting(TouchSettings.bool(ctx, TouchOption.PAD_HANDOFF), now))
            val fresh = freshBeacon(beacon, beaconAt, BeaconReader.sampleAt, now)
            apply(current.tick(now, fresh))
            if (mode == SessionMode.TOUCH) fresh?.let(PortraitMode::inWorld)
            if (asks.held && !liveAsks(asks, renewedAt, now).held) refresh()
            if (key != liveKey()) refresh()
            if (now - screenToldAt >= SCREEN_RESEND_MS) checkScreen(now, fresh != null)
            if ((mode == SessionMode.TOUCH || VirtualPadMode.on) && replug.due(fresh?.noPad == true, now)) sink?.replugPad("auto")
            if (play.tick(now, inGame = fresh != null)) GraphicsRecovery.onWorking()
            handler.postDelayed(this, TICK_MS)
        }
    }

    fun attach(context: Context, sink: TouchSink) {
        detach()
        screenTries = 0
        rowTries = ROW_TRIES
        this.sink = sink
        this.context = context
        val now = SystemClock.uptimeMillis()
        val created = SessionReducer(now).also { reducer = it }
        created.onHandoffSetting(TouchSettings.bool(context, TouchOption.PAD_HANDOFF), now)
        created.onVirtualPadEnabled(autoFoldEnabled(context), VirtualPadMode.ready, now)
        created.onPortrait(PortraitMode.active, now)
        apply(created.onUiMode(TouchSettings.uiMode(context), now))
        apply(created.onPads(pads, now))
        handler.postDelayed(ticker, TICK_MS)
    }

    /** Ends the touch layer, not the launch: XServerScreen tells GraphicsRecovery about that. */
    fun detach() {
        handler.removeCallbacks(ticker)
        listeners.clear()
        menuOpen = false
        beacon = null
        ui = null
        asks = Asks.NONE
        key = null
        autoRunning = false
        mode = SessionMode.TOUCH
        virtualPad = false
        sink = null
        context = null
        reducer = null
        replug = PadReplug()
        play = SustainedPlay()
    }

    fun listen(listener: () -> Unit): () -> Unit {
        listeners.add(listener)
        return { listeners.remove(listener) }
    }

    /** A setting the overlay reads changed: show it now. */
    fun refresh() {
        asks = liveAsks(ui?.asks ?: Asks.NONE, renewedAt, SystemClock.uptimeMillis())
        key = liveKey()
        val (current, ctx) = reducer to context
        if (current != null && ctx != null) {
            val now = SystemClock.uptimeMillis()
            apply(current.onVirtualPadEnabled(autoFoldEnabled(ctx), VirtualPadMode.ready, now), notify = false)
            apply(current.onPortrait(PortraitMode.active, now), notify = false)
            apply(current.onUiMode(TouchSettings.uiMode(ctx), now), notify = false)
            apply(current.onHandoffSetting(TouchSettings.bool(ctx, TouchOption.PAD_HANDOFF), now), notify = false)
        }
        listeners.toList().forEach { it() }
    }

    fun onBeacon(bits: Int?) {
        val next = bits?.let { BeaconState(it) }
        beaconChange(beacon, next)?.let { Log.i(TAG, it) }
        if (BuildConfig.DEV && next?.bits != beacon?.bits) DevLog.session("beacon ${DevLog.beacon(next)}")
        beacon = next
        if (bits != null) beaconAt = SystemClock.uptimeMillis()
        refresh()
    }

    fun onBeaconUi(ui: BeaconUi?) {
        if (ui?.asks?.renewals != this.ui?.asks?.renewals || ui?.asks?.held != this.ui?.asks?.held) renewedAt = SystemClock.uptimeMillis()
        this.ui = ui
        refresh()
    }

    /** Escape opens the game's own "skip cinematic?" dialog; the addon clears the movie flag while it is up. */
    fun skipMovie() = sink?.tap(Chord(emptyList(), XKeycode.KEY_ESC))

    /** A captured mouse let go of a button: outside Desktop its click does what a finger's does beside the click itself. */
    fun onMouseClick() {
        if (mode == SessionMode.DESKTOP) return
        if (ui?.movie == true) skipMovie() else sink?.afterClick()
    }

    /** Count of connected game controllers; remembered before attach so a launch with a pad hands off at once. */
    fun onPads(count: Int) {
        pads = count
        val current = reducer ?: return
        apply(current.onPads(count, SystemClock.uptimeMillis()))
    }

    /** Half-opened fold posture (Flex / Tabletop mode); debounced in Auto mode so folding shut never flips the UI. */
    fun onFold(tabletop: Boolean, halfOpened: Boolean = tabletop) {
        val current = reducer ?: return
        apply(current.onFold(tabletop, halfOpened, SystemClock.uptimeMillis()))
    }

    /** Quick menu Action bars switch (wheel or grid): the addon applies it live (Settings.lua only updates on the next launch). */
    fun wheel(on: Boolean) = sink?.control(if (on) Control.WHEEL_ON else Control.WHEEL_OFF)

    /** Quick menu row: opens the ForeverGo settings hub in game (the addon refuses in combat). */
    fun openHub() = sink?.control(Control.OPEN_HUB)

    /** The addon follows Debug Log while the game runs; Settings.lua carries it from the next UI load. */
    fun debug(on: Boolean) = handler.post {
        sink?.control(if (on) Control.DEBUG_ON else Control.DEBUG_OFF)
    }

    /**
     * The game's window has a new size: the addon asks the game to take it, then wants a reload for the new Settings.lua. The
     * beacon can't be read until the game did, so it is told again until the beacon is back. In Portrait mode the same key also
     * swaps the buttons, in combat too, so it is told again until the beacon shows the right ones.
     */
    fun screenChanged() {
        screenTries = if (VirtualPadMode.ready) SCREEN_TRIES_PAD else SCREEN_TRIES
        rowTries = ROW_TRIES
        tellScreen(SystemClock.uptimeMillis())
    }

    private fun checkScreen(now: Long, seen: Boolean) {
        val settled = seen && knowsUpright()
        if (screenTries > 0 && !settled) return tellScreen(now)

        // Over the pad the line can be read at a wrong size too: one more press, which the addon ignores when the size is right.
        val last = screenTries > 0 && VirtualPadMode.on
        screenTries = 0
        if (last) return press(now)

        if (!settled || !VirtualPadMode.ready || rowTries == 0 || BeaconReader.missingRows == 0) return
        rowTries--
        Log.i(TAG, "the game lost ${BeaconReader.missingRows} rows, asked again")
        // Only the size: a turn key in a fight would also shrink buttons that already lie upright.
        press(now, Control.SCREEN)
    }

    private fun tellScreen(now: Long) {
        screenTries--
        press(now)
    }

    private fun press(now: Long, key: Control = turnKey()) {
        screenToldAt = now
        sink?.control(key)
    }

    /** The turn keys are the touch addon's; with the Virtual pad the game runs the controller's. */
    private fun turnKey() = if (!PortraitMode.ready || VirtualPadMode.on) Control.SCREEN else if (GameScreen.upright) Control.UPRIGHT_ON else Control.UPRIGHT_OFF

    private fun knowsUpright() = !PortraitMode.ready || ui?.upright == GameScreen.upright

    /** Mark problem: the addon writes its full state into the log. */
    fun markProblem() = handler.post { sink?.control(Control.DEBUG_MARK) }

    /** Quick menu Reload: lets go of every held key, button and latch, re-plugs the stick's pad and reloads the addon UI. */
    fun reload() {
        val target = sink ?: return
        Log.i(TAG, "reload from the quick menu")
        if (BuildConfig.DEV) DevLog.session("reload from the quick menu")
        target.releaseAll()
        target.replugPad("manual")
        target.control(Control.RELOAD)
    }

    /** Lets go of every held key, button and latch before the app closes the game. */
    fun releaseAll() = sink?.releaseAll()

    /** The upright screen's chat, open or closed. A focused typing line takes every key of the game's, so Esc leaves it first. */
    fun toggleChat() {
        if (beacon?.typing == true) sink?.tap(Chord(emptyList(), XKeycode.KEY_ESC))
        sink?.control(Control.CHAT)
    }

    /** Back in the touch session is Esc: returns true when sent (caller stops). False opens the Quick Menu: outside touch mode, or when Back is its way in. */
    fun onBack(): Boolean {
        val target = sink
        if (target == null || mode != SessionMode.TOUCH) return false
        if (context?.let { Openers.load(it).menu } == Opener.NONE) return false
        // Android itself took the Back that closed the keyboard, so this one is for the upright chat.
        val chat = ui?.upright == true && ui?.chat == true && beacon?.window == false
        if (chat) toggleChat() else target.tap(Chord(emptyList(), XKeycode.KEY_ESC))
        target.hideKeyboard()

        return true
    }

    private fun apply(step: SessionStep, notify: Boolean = true) {
        val target = sink ?: return
        val reduced = reducer ?: return
        // The sink stays enabled in every mode: taps must still click the game UI while a controller is connected.
        if (step.changed) {
            if (mode != reduced.mode) Log.i(TAG, "mode ${mode} -> ${reduced.mode}")
            if (BuildConfig.DEV && mode != reduced.mode) DevLog.session("mode $mode -> ${reduced.mode}")
            if (virtualPad != reduced.virtualPad) {
                Log.i(TAG, "virtualPad $virtualPad -> ${reduced.virtualPad}")
                if (BuildConfig.DEV) DevLog.session("virtualPad $virtualPad -> ${reduced.virtualPad}")
            }
            mode = reduced.mode
            virtualPad = reduced.virtualPad
            // The layout is the touch addon's.
            if (mode != SessionMode.TOUCH) PortraitMode.set(false)
            target.releaseAll()
        }
        step.send?.let(target::control)
        if (step.changed && notify) listeners.toList().forEach { it() }
    }
}
