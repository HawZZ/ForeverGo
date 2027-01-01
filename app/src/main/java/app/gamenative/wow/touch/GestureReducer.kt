package app.gamenative.wow.touch

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.tanh

sealed interface Out {
    data class MoveTo(val x: Float, val y: Float) : Out
    data class MoveBy(val dx: Float, val dy: Float) : Out
    data class Button(val button: MouseButton, val down: Boolean) : Out
    data class Wheel(val steps: Int) : Out
    data object Keyboard : Out
    data object QuickMenu : Out
    data object Haptic : Out
    data object AfterClick : Out
    /** A finger landed on a button of the addon's: the tick for its press. And the click that follows was sent: [PressEcho]. */
    data object Press : Out
    data object Pressed : Out
}

/**
 * Pure finger-to-mouse decisions (D9-D11, D23). Feed it pointer events and clock ticks; it returns what to do to the
 * cursor. Coordinates are view px, times are uptime ms. Callers run [tick] at [wakeAt] and when the beacon changes.
 * [taps]: what a tap with that many fingers does; missing = nothing.
 */
class GestureReducer(private val density: Float, var twoFingerTurn: Boolean = true, var taps: Map<Int, Out> = Openers().taps, private val gain: Float = TouchSpec.CAMERA_GAIN) {
    /** Latest beacon facts; `at` is the uptime of the sample, compared with a finger's down time. */
    /** [dockRight]: right edge of the open panel or bags as a fraction of the view width (0 = none). [areas]: windows and lists of other addons, in fractions. */
    /**
     * [arch]: heal mode's friends are open. They lie under every finger and take the left button; the right one goes through them.
     * [portrait]: the pointer is on the pet portrait, which is the other way round. [nudge]: a drag turns the view only so far: [look].
     */
    data class Beacon(val uiHover: Boolean, val window: Boolean, val at: Long, val dockRight: Float = 0f, val areas: List<BeaconUi.Box> = emptyList(), val arch: Boolean = false, val portrait: Boolean = false, val nudge: Boolean = false)

    private enum class Phase { IDLE, PENDING, WAIT, UI, WORLD, TWO, THREE, HELD, IGNORE }

    private enum class Two { UNDECIDED, PINCH, TURN, SCROLL }

    private class Finger(val downX: Float, val downY: Float, val downT: Long) {
        var x = downX
        var y = downY
        /** It landed on a button: [onButton]. */
        var pressed = false
    }

    var beacon: Beacon? = null

    /** False: one-finger drags never move the camera, they are always UI drags. */
    var camera = true

    /** Whether a tap there is a press on one of the addon's buttons. Only for the tick: what the game is sent never depends on it. */
    var onButton: (Float, Float) -> Boolean = { _, _ -> false }

    private val out = ArrayList<Out>()
    private val fingers = LinkedHashMap<Int, Finger>()
    private val buffered = ArrayList<Out.MoveTo>()
    private var phase = Phase.IDLE
    private var two = Two.UNDECIDED
    private var pid = -1
    private var sid = -1
    private var cand: Int? = null
    /** True while auto-run is on: a camera drag then turns the character too (right-button mouselook), so the run follows it. */
    var steer: () -> Boolean = { false }
    private var dragButton = MouseButton.LEFT
    /** The camera's button went down in the middle of the view: [pressLook]. */
    private var middle = false
    /** Where the camera finger was when a second finger's tap on the open arch ended: [resume]. */
    private var rest: Pair<Float, Float>? = null
    private val arch get() = beacon?.arch == true
    /** How far sideways the finger went in this drag while the view only takes a nudge, in px. */
    private var aside = 0f
    /** This drag is on the UI for certain, so the cursor goes to the finger itself. See [drag]. */
    private var sure = false
    /** What a drag was just taken as, for the debug log. The reader clears it. */
    var taken: String? = null

    /** Size of the touch view in px, for [Beacon.dockRight] and [Beacon.areas]. */
    var viewWidth = 0f
    var viewHeight = 0f
    private var leftDown = false
    private var rightDown = false
    private var holdAt = 0L
    /** The hold's right click fired for this touch: its release parks the cursor at once, which hides the held tooltip. */
    private var held = false
    private var waitUntil = 0L
    private var slopT = 0L
    private var releaseAt = 0L
    private var releaseButton = MouseButton.LEFT
    private var resumeAt = 0L
    private var parkAt = 0L
    private var startDist = 0f
    private var pinchRef = 0f
    private var startCx = 0f
    private var startCy = 0f
    private var lastCx = 0f
    private var lastCy = 0f
    private var scrollRef = 0f
    private var tapStart = 0L
    private var tapOk = false
    private var multi = false
    /** Still a clean two finger tap (TWO_TAP_*), and when its first finger lifted. */
    private var twoOk = false
    private var liftAt = 0L
    private var most = 0

    private val slop get() = TouchSpec.DRAG_SLOP_DP * density

    /** Next uptime a [tick] has something to do, or null. */
    val wakeAt: Long?
        get() {
            val due = listOf(if (phase == Phase.PENDING) holdAt else 0L, waitUntil, releaseAt, resumeAt, parkAt).filter { it != 0L }
            return due.minOrNull()
        }

    fun down(id: Int, x: Float, y: Float, t: Long) = run(t) {
        flushClick()
        parkAt = 0
        fingers[id] = Finger(x, y, t)
        if (fingers.size == 1) { tapStart = t; tapOk = true; multi = false; most = 0; twoOk = true; liftAt = 0L }
        most = maxOf(most, fingers.size)
        if (t - tapStart > TouchSpec.TAP_MAX_MS) tapOk = false
        if (fingers.size == 2 && (liftAt != 0L || t - tapStart > TouchSpec.TWO_TAP_GAP_MS || apart() > TouchSpec.TWO_TAP_APART_DP * density)) twoOk = false
        when (phase) {
            Phase.IDLE -> { begin(id, x, y, t); press(id) }
            Phase.PENDING, Phase.WAIT -> startTwo(id)
            Phase.WORLD -> if (cand == null && fingers.size == 2) { cand = id; press(id) }
            Phase.TWO -> if (fingers.size == 3) startThree()
            else -> Unit
        }
    }

    fun move(id: Int, x: Float, y: Float, t: Long) = run(t) {
        val f = fingers[id] ?: return@run
        val (px, py) = f.x to f.y
        f.x = x
        f.y = y
        if (travel(f) > TouchSpec.TAP_MAX_TRAVEL_DP * density) tapOk = false
        if (travel(f) > TouchSpec.TWO_TAP_TRAVEL_DP * density) twoOk = false
        when (phase) {
            Phase.PENDING -> if (id == pid && travel(f) > slop) startDrag(t)
            Phase.WAIT -> if (id == pid) { if (buffered.size < MAX_BUFFER) buffered.add(Out.MoveTo(x, y)) else buffered[MAX_BUFFER - 1] = Out.MoveTo(x, y); decide(t) }
            Phase.UI -> if (id == pid) out.add(if (sure) Out.MoveTo(x, y) else Out.MoveBy(x - px, y - py))
            // A held finger that then moves drags the UI (the book, a button) or turns the camera: the hold's right click is let go first.
            Phase.HELD -> if (id == pid && travel(f) > slop) heldDrag(f)
            Phase.WORLD -> when {
                id == pid -> if (resumeAt == 0L) turn(f, px, py)
                id == cand && travel(f) > slop -> cand = null
            }
            Phase.TWO -> if (id == pid || id == sid) moveTwo()
            else -> Unit
        }
    }

    fun up(id: Int, x: Float, y: Float, t: Long) = run(t) {
        val f = fingers[id] ?: return@run
        f.x = x
        f.y = y
        if (t - f.downT > TouchSpec.TAP_MAX_MS || travel(f) > TouchSpec.TAP_MAX_TRAVEL_DP * density) tapOk = false
        if (t - tapStart > TouchSpec.TWO_TAP_MAX_MS || travel(f) > TouchSpec.TWO_TAP_TRAVEL_DP * density || (liftAt != 0L && t - liftAt > TouchSpec.TWO_TAP_GAP_MS)) twoOk = false
        if (liftAt == 0L) liftAt = t
        when (phase) {
            Phase.PENDING -> if (id == pid) {
                holdAt = 0
                phase = Phase.IGNORE
                // due() promotes a hold first. Every still single-finger release before that is a tap.
                if (travel(f) <= TouchSpec.TAP_MAX_TRAVEL_DP * density) { click(MouseButton.LEFT, t); pressed(f) }
            }
            Phase.WAIT -> if (id == pid) {
                decide(t, force = true)
                finishDrag()
            }
            Phase.UI -> if (id == pid) finishDrag()
            Phase.WORLD -> when {
                id == pid -> finishDrag()
                id == cand -> { cand = null; if (t - f.downT <= TouchSpec.PREEMPT_TAP_MS && travel(f) <= slop) preempt(f, t) }
            }
            Phase.TWO -> if (id == pid || id == sid) { button(MouseButton.RIGHT, false); phase = Phase.IGNORE }
            Phase.THREE -> phase = Phase.IGNORE
            else -> Unit
        }
        fingers.remove(id)
        if (fingers.isNotEmpty()) return@run
        if (if (most == 2) twoOk else multi && tapOk) multiTap()
        val parkNow = held && (phase == Phase.HELD || beacon?.window != true)
        reset()
        // A stationary hold must leave its slot to disarm pickup, even with the book open.
        parkAt = if (parkNow) 0L else t + TouchSpec.PARK_MS
        if (parkNow) out.add(Out.MoveTo(0f, 0f))
    }

    /** CANCEL, detach, focus loss: nothing stays pressed. */
    fun cancel(): List<Out> {
        out.clear()
        button(MouseButton.LEFT, false)
        button(MouseButton.RIGHT, false)
        if (phase == Phase.HELD) out.add(Out.MoveTo(0f, 0f))
        releaseAt = 0
        reset()
        parkAt = 0
        return drain()
    }

    fun tick(now: Long) = run(now) { }

    private fun run(t: Long, block: () -> Unit): List<Out> {
        out.clear()
        due(t)
        block()
        return drain()
    }

    private fun drain() = if (out.isEmpty()) emptyList() else out.toList()

    private fun due(now: Long) {
        if (phase == Phase.PENDING && holdAt != 0L && now >= holdAt) {
            holdAt = 0
            phase = Phase.HELD
            held = true
            // Through the open arch it would be a right click on whatever stands behind it.
            if (!arch) { click(MouseButton.RIGHT, now); out.add(Out.Haptic) }
        }
        if (phase == Phase.WAIT) decide(now)
        if (releaseAt != 0L && now >= releaseAt) flushClick()
        if (resumeAt != 0L && now >= resumeAt) resume()
        if (parkAt != 0L && now >= parkAt) {
            parkAt = 0
            if (beacon?.window != true) out.add(Out.MoveTo(0f, 0f))
        }
    }

    private fun begin(id: Int, x: Float, y: Float, t: Long) {
        pid = id
        phase = Phase.PENDING
        holdAt = t + TouchSpec.HOLD_RIGHT_CLICK_MS
        out.add(Out.MoveTo(x, y))
    }

    private fun press(id: Int) {
        val f = fingers[id] ?: return
        f.pressed = onButton(f.downX, f.downY)
        if (f.pressed) out.add(Out.Press)
    }

    private fun pressed(f: Finger) { if (f.pressed) out.add(Out.Pressed) }

    private fun reset() {
        fingers.clear()
        buffered.clear()
        phase = Phase.IDLE
        two = Two.UNDECIDED
        cand = null
        holdAt = 0
        waitUntil = 0
        resumeAt = 0
        rest = null
        aside = 0f
        held = false
        pid = -1
        sid = -1
    }

    private fun button(button: MouseButton, down: Boolean) {
        val held = if (button == MouseButton.LEFT) leftDown else rightDown
        if (held == down) return
        if (button == MouseButton.LEFT) leftDown = down else rightDown = down
        out.add(Out.Button(button, down))
    }

    private fun click(button: MouseButton, now: Long) {
        button(button, true)
        releaseButton = button
        releaseAt = now + TouchSpec.CLICK_MS
    }

    private fun flushClick() {
        if (releaseAt == 0L) return
        releaseAt = 0
        button(releaseButton, false)
        out.add(Out.AfterClick)
    }

    private fun travel(f: Finger) = hypot(f.x - f.downX, f.y - f.downY)

    private fun apart() = fingers.values.toList().let { (a, b) -> hypot(a.x - b.x, a.y - b.y) }

    private fun heldDrag(f: Finger) {
        val b = beacon
        flushClick()
        val certain = certain(f)
        drag(f, ui = certain || b != null && b.at > f.downT && b.uiHover, certain)
    }

    /**
     * Presses the button and catches up with the finger. Unless [certain], the drag can be on the world even when [ui]: the
     * hover answer is newer than the finger, but the game may have painted it before it saw the cursor there. While a button
     * turns the camera the game puts its cursor back after every move, so a place on the screen would turn it by the whole way
     * again each time. A step is right on both.
     */
    private fun drag(f: Finger, ui: Boolean, certain: Boolean) {
        if (ui) { dragButton = MouseButton.LEFT; button(dragButton, true) } else pressLook(lookButton())
        sure = certain
        phase = if (ui) Phase.UI else Phase.WORLD
        taken = (if (certain) "UI" else if (ui) "UI, if the hover answer is not old" else "camera") + if (held) ", after a hold" else ""
        // A camera drag parks the cursor as late as any other.
        if (!ui) held = false
        if (certain) out.addAll(buffered.ifEmpty { listOf(Out.MoveTo(f.x, f.y)) })
        else if (ui) out.add(Out.MoveBy(f.x - f.downX, f.y - f.downY))
        else look(f.x - f.downX, f.y - f.downY)
        buffered.clear()
    }

    /**
     * Camera drags are off, or the finger landed inside the open panel or bags: a UI drag (spell or item pickup) whatever the
     * hover sample says, as that sample can be older than the cursor move to the finger.
     */
    private fun certain(f: Finger): Boolean {
        val b = beacon
        return !camera || b != null && viewWidth > 0f && (b.dockRight > 0f && f.downX < b.dockRight * viewWidth ||
            b.areas.any { f.downX / viewWidth in it.left..it.right && viewHeight > 0f && f.downY / viewHeight in it.top..it.bottom })
    }

    private fun startDrag(t: Long) {
        holdAt = 0
        slopT = t
        waitUntil = t + TouchSpec.HOVER_WAIT_MS
        phase = Phase.WAIT
        buffered.clear()
        fingers[pid]?.let { buffered.add(Out.MoveTo(it.x, it.y)) }
        decide(t)
    }

    /**
     * UI when the first beacon sample after the finger landed says so; no beacon, or none in time: the rest rule. A moving
     * finger waits for that even without a beacon, so the other fingers of a sloppy three or four finger tap still count.
     */
    private fun decide(now: Long, force: Boolean = false) {
        val f = fingers[pid] ?: return
        val b = beacon
        val rested = slopT - f.downT >= TouchSpec.REST_DRAG_MS
        val certain = certain(f)
        val ui = when {
            certain -> true
            b != null && b.at > f.downT -> b.uiHover
            (b == null && rested) || force || now >= waitUntil -> rested
            else -> return
        }
        waitUntil = 0
        drag(f, ui, certain)
    }

    /** Auto-run can start (stick released) or stop while the camera finger is already down: the drag follows it at once. */
    private fun reSteer() {
        val want = lookButton()
        if (want == dragButton && (middle || !arch)) return
        liftLook()
        pressLook(want)
    }

    /** The right button turns the character too, and it is the one that reaches the world through the open arch. */
    private fun lookButton() = if (steer() || arch) MouseButton.RIGHT else MouseButton.LEFT

    /**
     * Where the finger is, the right button can meet something of ours: the pet portrait, or the button under a friend of the arch. It then
     * goes down in the middle of the view, on the world. That changes nothing for the turn: the game holds the pointer still during one.
     */
    private fun pressLook(want: MouseButton) {
        middle = want == MouseButton.RIGHT && (arch || beacon?.portrait == true)
        if (middle) out.add(Out.MoveTo(viewWidth / 2, viewHeight / 2))
        dragButton = want
        // Pressed and let go without a way in between it would be a click on the world.
        aside = 0f
        button(want, true)
    }

    /**
     * A left button that is down while the arch is open went down on it, before the app knew: it turned nothing, and let go where it was
     * pressed it would be a tap beside the friends, which closes them.
     */
    private fun liftLook() {
        if (arch && leftDown) out.add(Out.MoveTo(viewWidth / 2, viewHeight / 2))
        button(dragButton, false)
    }

    /**
     * Turns the view by that much. Where it only takes a nudge, sideways comes to rest at [TouchSpec.NUDGE_DP] however far the finger goes, and
     * the way back counts as well. Up and down is free, and in auto-run the drag steers.
     */
    private fun look(dx: Float, dy: Float) {
        val limit = TouchSpec.NUDGE_DP * density
        fun shown(way: Float) = limit * tanh(way / limit)
        val free = beacon?.nudge != true || steer()
        val was = shown(aside)
        aside = if (free) 0f else aside + dx * gain
        out.add(Out.MoveBy(if (free) dx * gain else shown(aside) - was, dy * gain))
    }

    /** The camera finger moved on from [px], [py]. */
    private fun turn(f: Finger, px: Float, py: Float) {
        val from = rest
        if (from == null) {
            reSteer()
            look(f.x - px, f.y - py)
        } else if (hypot(f.x - from.first, f.y - from.second) > slop) {
            rest = null
            pressLook(lookButton())
            look(f.x - from.first, f.y - from.second)
        }
    }

    private fun finishDrag() {
        // During a second-finger tap the camera button is already up. Finish the tap
        // even if the steering finger lifts before resume() (the camera may use RIGHT).
        val tapping = resumeAt != 0L
        resumeAt = 0
        if (tapping) button(MouseButton.LEFT, false) else if (phase == Phase.WORLD) liftLook() else button(dragButton, false)
        if (tapping || phase == Phase.UI) out.add(Out.AfterClick)
        // A tap that slipped: most buttons take it for a click. A longer way is a swipe, and the page it turns has a tick of its own.
        if (phase == Phase.UI) fingers[pid]?.takeIf { travel(it) <= TouchSpec.TAP_MAX_TRAVEL_DP * density }?.let(::pressed)
        phase = Phase.IGNORE
    }

    /** D11: a quick tap of a second finger during a camera drag clicks there, then the drag carries on. */
    private fun preempt(tap: Finger, t: Long) {
        liftLook()
        rest = null
        out.add(Out.MoveTo(tap.x, tap.y))
        button(MouseButton.LEFT, true)
        pressed(tap)
        resumeAt = t + TouchSpec.CLICK_MS
    }

    private fun resume() {
        resumeAt = 0
        button(MouseButton.LEFT, false)
        out.add(Out.AfterClick)
        val f = fingers[pid] ?: return
        out.add(Out.MoveTo(f.x, f.y))
        // Pressed once the finger moves on: pressed now and let go without a move, it would be a right click on the world.
        if (arch) rest = f.x to f.y else pressAgain()
    }

    private fun pressAgain() {
        aside = 0f
        button(dragButton, true)
    }

    private fun startTwo(id: Int) {
        holdAt = 0
        waitUntil = 0
        buffered.clear()
        phase = Phase.TWO
        two = Two.UNDECIDED
        sid = id
        val (a, b) = fingers[pid]!! to fingers[sid]!!
        startDist = hypot(a.x - b.x, a.y - b.y)
        pinchRef = startDist
        startCx = (a.x + b.x) / 2
        startCy = (a.y + b.y) / 2
        lastCx = startCx
        lastCy = startCy
    }

    private fun moveTwo() {
        val (a, b) = (fingers[pid] ?: return) to (fingers[sid] ?: return)
        val d = hypot(a.x - b.x, a.y - b.y)
        val (cx, cy) = (a.x + b.x) / 2 to (a.y + b.y) / 2
        if (two == Two.UNDECIDED) {
            val spread = abs(d - startDist)
            val common = hypot(cx - startCx, cy - startCy)
            val moved = common > TouchSpec.TWO_FINGER_SLOP_DP * density && spread < common
            if (spread >= TouchSpec.PINCH_STEP_DP * density) two = Two.PINCH
            else if (moved && abs(cy - startCy) > abs(cx - startCx)) { two = Two.SCROLL; scrollRef = startCy }
            else if (twoFingerTurn && moved) {
                two = Two.TURN
                pressLook(MouseButton.RIGHT)
                lastCx = startCx
                lastCy = startCy
            }
        }
        if (two == Two.PINCH) pinch(d)
        if (two == Two.SCROLL) scroll(cy)
        if (two == Two.TURN) look(cx - lastCx, cy - lastCy)
        lastCx = cx
        lastCy = cy
    }

    private fun pinch(d: Float) {
        val step = TouchSpec.PINCH_STEP_DP * density
        while (d - pinchRef >= step) { out.add(Out.Wheel(1)); pinchRef += step }
        while (pinchRef - d >= step) { out.add(Out.Wheel(-1)); pinchRef -= step }
    }

    /** Fingers up = wheel down: the content follows the fingers, as on a phone screen. */
    private fun scroll(cy: Float) {
        val step = TouchSpec.SCROLL_STEP_DP * density
        while (scrollRef - cy >= step) { out.add(Out.Wheel(-1)); scrollRef -= step }
        while (cy - scrollRef >= step) { out.add(Out.Wheel(1)); scrollRef += step }
    }

    private fun startThree() {
        button(MouseButton.RIGHT, false)
        phase = Phase.THREE
        multi = true
    }

    /** The most fingers that were down at once count: a gesture that ever had 4 is never a three finger tap. */
    private fun multiTap() {
        val tap = taps[most.coerceAtMost(4)] ?: return
        out.add(tap)
        out.add(Out.Haptic)
    }

    private companion object {
        const val MAX_BUFFER = 64
    }
}
