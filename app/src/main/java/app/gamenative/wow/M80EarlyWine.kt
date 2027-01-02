package app.gamenative.wow

import android.content.Context
import app.gamenative.BuildConfig
import app.gamenative.R
import app.gamenative.ui.screen.wow.auth.BattleNetBrowserLogin
import app.gamenative.ui.screen.xserver.GameLaunch
import app.gamenative.wow.debug.LaunchHistory
import java.io.File
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * One Play operation, one still-unclaimed launcher request. Never starts a second sign-in.
 * A retry is local to a short child-process startup, before the first Windows program runs.
 * The helper removes its private request as soon as it opens it. Only check for its existence.
 */
class M80EarlyWine internal constructor(
    private val pending: () -> Boolean,
    private val markRestart: () -> Unit,
    private val onStart: () -> Unit = {},
) {
    companion object {
        private const val SETTINGS = "m80_wine"
        private const val KEY = "early_retry"
        private const val MAX_RESTARTS = 2
        private const val HEAD_MS = 350L
        private const val DRAIN_MS = 90L
        private val requestPattern = Regex(
            """^C:\\wow-session\\wow-session-bridge\.exe C:\\wow-session\\(request-[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.txt) """,
        )

        internal fun enabled(ctx: Context) = mate80Build && BuildConfig.MODERN_ANDROID &&
            ctx.getSharedPreferences(SETTINGS, Context.MODE_PRIVATE).getBoolean(KEY, false)

        internal fun enable(ctx: Context, value: Boolean) {
            if (mate80Build && BuildConfig.MODERN_ANDROID) {
                ctx.getSharedPreferences(SETTINGS, Context.MODE_PRIVATE).edit().putBoolean(KEY, value).apply()
            }
        }

        internal fun requestName(command: String): String? = requestPattern.find(command)?.groupValues?.get(1)

        /** Local color check only. The probe writes its result file before creating any window. */
        internal fun display(ctx: Context, launch: Long, file: File): M80EarlyWine? {
            if (!enabled(ctx) || file.name != "result.txt" || file.exists()) return null
            val history = LaunchHistory.evidence?.takeIf { it.displayTest } ?: return null
            return M80EarlyWine(
                pending = {
                    GameLaunch.isCurrent(launch) && !GameCloser.closing && LaunchHistory.evidence === history &&
                        history.beforeLogin() && !file.exists()
                },
                markRestart = history::restarting,
                onStart = history::watching,
            )
        }

        internal fun prepare(ctx: Context, launch: Long, root: File, command: String): M80EarlyWine? {
            if (!enabled(ctx)) return null
            val initial = BattleNetBrowserLogin.ui.value as? BattleNetBrowserLogin.Ui.Waiting ?: return null
            if (initial.text != ctx.getString(R.string.fw_browser_login_starting)) return null
            val history = LaunchHistory.evidence ?: return null
            val request = File(File(root, ".wine/drive_c/wow-session"), requestName(command) ?: return null)
            return M80EarlyWine(
                pending = {
                    GameLaunch.isCurrent(launch) && !GameCloser.closing && LaunchHistory.evidence === history &&
                        BattleNetBrowserLogin.ui.value === initial && history.beforeLogin() && request.isFile
                },
                markRestart = history::restarting,
                onStart = history::watching,
            )
        }
    }

    /** Read only the known address-conflict marker. No strings are retained. Each process gets new flags. */
    class Output {
        private val done = CountDownLatch(2)
        @Volatile private var conflict = false
        @Volatile private var broken = false

        fun line(text: String) {
            if (text.contains("err:virtual:virtual_alloc_first_teb") &&
                text.contains("failed to map the shared user data: c0000018", ignoreCase = true)) conflict = true
        }
        fun end(clean: Boolean) {
            if (!clean) broken = true
            done.countDown()
        }

        internal fun confirmed() = done.await(DRAIN_MS, TimeUnit.MILLISECONDS) && !broken && conflict
    }

    fun interface Spawn {
        @Throws(java.io.IOException::class)
        fun run(output: Output): Process
    }

    /**
     * Called only by WineSetup off the UI thread. Stop at the first long-lived process, non-specific
     * failure, closed screen, incomplete stream or claimed request. The existing wait callback and PID
     * tracking remain attached to the one process returned to ProcessHelper.
     */
    @Throws(java.io.IOException::class)
    fun start(spawn: Spawn): Process {
        onStart()
        var count = 0
        while (true) {
            val output = Output()
            val child = spawn.run(output)
            if (count >= MAX_RESTARTS) return child
            val retry = try {
                child.waitFor(HEAD_MS, TimeUnit.MILLISECONDS) && child.exitValue() == 1 &&
                    output.confirmed() && !Thread.currentThread().isInterrupted && pending()
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                false
            } catch (_: RuntimeException) {
                false
            }
            if (!retry) return child
            count++
            markRestart()
        }
    }
}
