package app.gamenative.wow.touch

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.os.Build
import android.view.OrientationEventListener
import android.view.Surface
import android.view.WindowManager
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import timber.log.Timber
import kotlin.math.roundToInt

/**
 * Viewport split geometry for Virtual pad mode.
 * When [split] is true, the game occupies `(0, 0, w, gameBottom)` and the OLED virtual controller sits in `(0, deckTop, w, h)`.
 * When [split] is false (wide landscape phone without a horizontal hinge), the game fills `(0, 0, w, h)` and the controller
 * draws as a translucent edge overlay on top.
 */
data class VirtualPadBounds(
    val split: Boolean,
    val gameBottom: Int,
    val deckTop: Int,
)

/** Horizontal half-open hinge coordinates in window pixels (null when flat or non-foldable). */
data class HingeBand(val top: Int, val bottom: Int)

/**
 * Fold posture observed from Jetpack WindowManager.
 * - [tabletop]: suitable for *entering* auto Virtual pad — either a horizontal half-opened crease (Z Fold, Pixel 9 Pro Fold,
 *   OnePlus Open in landscape) or a vertical half-opened crease while physically held upright (clamshell Z Flip / Razr and
 *   landscape-native Pixel Fold before orientation unlocks from sensorLandscape).
 * - [halfOpened]: any half-opened crease — used to *stay* in Virtual pad once entered, so rotating the device doesn't loop.
 * - [horizontalHinge]: horizontal crease band in window pixels when half-opened horizontally.
 */
data class FoldPosture(
    val tabletop: Boolean = false,
    val halfOpened: Boolean = false,
    val horizontalHinge: HingeBand? = null,
)

/**
 * Whether a physical device orientation angle (clockwise degrees from natural ROTATION_0) holds the physical crease horizontally.
 * [naturalHorizontal] is true when the crease is horizontal at ROTATION_0 (e.g. Z Flip / Razr), and false when vertical at
 * ROTATION_0 (e.g. Z Fold, Pixel Fold 1st gen, Pixel 9 Pro Fold). Pure, unit-tested.
 */
fun isHingePhysicallyHorizontal(degrees: Int, naturalHorizontal: Boolean): Boolean {
    if (degrees < 0) return false
    val norm = degrees % 360
    val nearNatural = norm <= 35 || norm >= 325 || norm in 145..215
    val nearRotated90 = norm in 55..125 || norm in 235..305
    return if (naturalHorizontal) nearNatural else nearRotated90
}

/**
 * Extracts [FoldPosture] from Jetpack WindowManager folding features, current [displayRotation] (`Surface.ROTATION_*`),
 * and optional physical [deviceOrientationDeg] (from [OrientationEventListener]). Pure, unit-tested.
 */
fun foldPosture(
    features: List<FoldingFeature>,
    displayRotation: Int = Surface.ROTATION_0,
    deviceOrientationDeg: Int = OrientationEventListener.ORIENTATION_UNKNOWN,
): FoldPosture {
    val half = features.filter { it.state == FoldingFeature.State.HALF_OPENED }
    if (half.isEmpty()) return FoldPosture()
    val horizontal = half.firstOrNull { it.orientation == FoldingFeature.Orientation.HORIZONTAL }
        ?.bounds?.let { HingeBand(it.top, it.bottom) }
    if (horizontal != null) {
        return FoldPosture(tabletop = true, halfOpened = true, horizontalHinge = horizontal)
    }
    val rotated90 = displayRotation == Surface.ROTATION_90 || displayRotation == Surface.ROTATION_270
    // In window coordinates the hinge is VERTICAL, so at ROTATION_0 it is horizontal iff the window is rotated 90°.
    val tabletop = isHingePhysicallyHorizontal(deviceOrientationDeg, naturalHorizontal = rotated90)
    return FoldPosture(tabletop = tabletop, halfOpened = true, horizontalHinge = null)
}

/** Pure layout rules for Virtual pad mode, unit-tested without Android. */
object VirtualPadLayout {
    /** Landscape screens wider than this aspect (without a horizontal hinge) use translucent overlay instead of crushing the game. */
    const val WIDE_OVERLAY_ASPECT = 1.55f

    /** Top game viewport aspect cap (matches WoWForeverScreen.largestScreenSize's 2.5:1 limit with margin). */
    const val MAX_GAME_ASPECT = 2.45f

    /** In portrait, cap game height to 0.80 * width so WoW always gets a crisp landscape (>= 1.25:1) viewport. */
    private const val PORTRAIT_MAX_HEIGHT_RATIO = 0.80f
    private const val PORTRAIT_TARGET_FRACTION = 0.45f
    private const val SQUARE_TARGET_FRACTION = 0.49f
    private const val MIN_DECK_DP = 200f
    private const val MIN_GAME_DP = 140f

    fun computeBounds(
        w: Int,
        h: Int,
        density: Float,
        hinge: HingeBand? = null,
        config: VirtualPadConfig = VirtualPadConfig(),
    ): VirtualPadBounds {
        if (w <= 0 || h <= 0) return VirtualPadBounds(split = false, gameBottom = h.coerceAtLeast(0), deckTop = 0)
        val c = config.clamped()
        val safeDensity = density.coerceAtLeast(1f)
        val minDeckPx = (MIN_DECK_DP * safeDensity).roundToInt().coerceAtMost((h * 0.52f).roundToInt())
        val minGamePx = minOf((MIN_GAME_DP * safeDensity).roundToInt(), (h * 0.35f).roundToInt())

        // 1. Half-folded horizontal tabletop hinge: align game above and controller below the fold.
        if (c.followHinge && hinge != null && hinge.bottom >= hinge.top) {
            val topSpace = hinge.top
            val bottomSpace = h - hinge.bottom
            if (topSpace >= minGamePx && bottomSpace >= minDeckPx) {
                return VirtualPadBounds(split = true, gameBottom = hinge.top, deckTop = hinge.bottom)
            }
        }

        // 2. Portrait (regular phones and unfolded foldables held vertically): handheld top-screen / bottom-pad split.
        if (h > w) {
            val target = (h * c.gameHeightFraction).roundToInt()
            val maxByAspect = (w * PORTRAIT_MAX_HEIGHT_RATIO).roundToInt()
            val maxByDeck = (h - minDeckPx).coerceAtLeast(0)
            val gameBottom = target
                .coerceAtMost(maxByAspect)
                .coerceAtMost(maxByDeck)
                .coerceAtLeast(minGamePx.coerceAtMost(h / 2))
            return VirtualPadBounds(split = true, gameBottom = gameBottom, deckTop = gameBottom)
        }

        // 3. Wide landscape without a horizontal hinge: respect the player's wideMode (Split vs Overlay).
        if (w.toFloat() / h >= WIDE_OVERLAY_ASPECT && c.wideMode == VirtualPadWideMode.OVERLAY) {
            return VirtualPadBounds(split = false, gameBottom = h, deckTop = 0)
        }

        // 4. Landscape split (Fold unfolded or wide landscape in Split mode): game on top, OLED controller below.
        val maxByDeck = (h - minDeckPx).coerceAtLeast(minGamePx)
        val gameBottom = (h * c.gameHeightFraction)
            .roundToInt()
            .coerceIn(minGamePx, maxByDeck)
        return VirtualPadBounds(split = true, gameBottom = gameBottom, deckTop = gameBottom)
    }
}

/** Observes Jetpack WindowManager for half-opened fold postures so Flex/Tabletop auto-switches and snaps cleanly to the crease. */
internal class VirtualPadHingeTracker(
    context: Context,
    private val onPostureChanged: (FoldPosture) -> Unit,
) {
    private val appContext = context.applicationContext
    private val activity = findActivity(context)
    private var scope: CoroutineScope? = null
    private var job: Job? = null
    private var lastFeatures: List<FoldingFeature> = emptyList()
    private var deviceOrientationDeg = OrientationEventListener.ORIENTATION_UNKNOWN
    private var allowOrientationSensor = false
    private var last: FoldPosture? = null
    private var orientationListener: OrientationEventListener? = null

    val running: Boolean get() = job?.isActive == true
    val lastHorizontalHinge: HingeBand? get() = last?.horizontalHinge

    fun setOrientationSensorAllowed(allowed: Boolean) {
        if (allowOrientationSensor == allowed) return
        allowOrientationSensor = allowed
        syncOrientationListener()
    }

    fun start() {
        val act = activity ?: return
        if (running) return
        val s = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
        scope = s
        var currentJob: Job? = null
        currentJob = s.launch {
            try {
                WindowInfoTracker.getOrCreate(act).windowLayoutInfo(act).collect { info ->
                    lastFeatures = info.displayFeatures.filterIsInstance<FoldingFeature>()
                    syncOrientationListener()
                    emit()
                }
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (t: Throwable) {
                Timber.w(t, "WindowLayoutInfo fold tracking failed")
            } finally {
                if (job === currentJob) {
                    stopOrientationListener()
                    job = null
                    scope = null
                }
            }
        }
        job = currentJob.takeIf { it.isActive }
        if (job == null) {
            stopOrientationListener()
            scope = null
        }
    }

    private fun needsOrientationSensor() =
        allowOrientationSensor &&
            lastFeatures.any { it.state == FoldingFeature.State.HALF_OPENED && it.orientation == FoldingFeature.Orientation.VERTICAL } &&
            lastFeatures.none { it.state == FoldingFeature.State.HALF_OPENED && it.orientation == FoldingFeature.Orientation.HORIZONTAL }

    private fun syncOrientationListener() {
        if (!needsOrientationSensor()) {
            stopOrientationListener()
            return
        }
        if (orientationListener != null) return
        val listener = object : OrientationEventListener(appContext) {
            override fun onOrientationChanged(orientation: Int) {
                if (orientation == ORIENTATION_UNKNOWN) return
                val prev = deviceOrientationDeg
                deviceOrientationDeg = orientation
                if (prev != orientation) emit()
            }
        }
        if (listener.canDetectOrientation()) {
            listener.enable()
            orientationListener = listener
        }
    }

    private fun stopOrientationListener() {
        orientationListener?.disable()
        orientationListener = null
        deviceOrientationDeg = OrientationEventListener.ORIENTATION_UNKNOWN
    }

    @Suppress("DEPRECATION")
    private fun displayRotation(): Int {
        val act = activity ?: return Surface.ROTATION_0
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            act.display?.rotation ?: Surface.ROTATION_0
        } else {
            (act.getSystemService(Context.WINDOW_SERVICE) as? WindowManager)?.defaultDisplay?.rotation ?: Surface.ROTATION_0
        }
    }

    private fun emit() {
        val next = foldPosture(lastFeatures, displayRotation(), deviceOrientationDeg)
        if (next != last) {
            last = next
            onPostureChanged(next)
        }
    }

    fun stop() {
        stopOrientationListener()
        job?.cancel()
        job = null
        scope = null
        lastFeatures = emptyList()
        last = null
    }

    private fun findActivity(context: Context): Activity? {
        var c: Context? = context
        while (c is ContextWrapper) {
            if (c is Activity) return c
            c = c.baseContext
        }
        return null
    }
}
