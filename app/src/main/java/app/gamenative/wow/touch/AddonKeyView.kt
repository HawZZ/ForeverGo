package app.gamenative.wow.touch

import android.annotation.SuppressLint
import android.content.Context
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import android.view.View
import com.winlator.xserver.XKeycode

/**
 * Lies unseen over the addon's button of an [AddonKey]. One finger that lands on it is one tap of the key: holding does not repeat it, and
 * a second finger is nothing. It keeps every finger, so one that does not count ([AddonKeyGuard]) does nothing at all.
 */
@SuppressLint("ViewConstructor")
class AddonKeyView(context: Context, private val sink: TouchSink, private val counts: (AddonKey) -> Boolean) : View(context) {
    /** What it was laid over, or null when the size or the turn of the screen was wrong. */
    var laid: AddonKey? = null

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked != MotionEvent.ACTION_DOWN) return true
        val key = laid ?: return true
        // The finger can have waited in the queue: it is judged as of now, not as of when it landed.
        if (SystemClock.uptimeMillis() - event.eventTime > AddonKeyGuard.FRESH_MS || !counts(key)) return true

        tick(HapticFeedbackConstants.KEYBOARD_TAP)
        sink.tap(CHORD)
        return true
    }

    companion object {
        /** Bound by InteractKey.lua, to a button that does nothing whenever Interact is not allowed. */
        val CHORD = Chord(listOf(XKeycode.KEY_CTRL_L, XKeycode.KEY_SHIFT_L), XKeycode.KEY_F2)
    }
}
