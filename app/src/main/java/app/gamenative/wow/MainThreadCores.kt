package app.gamenative.wow

import app.gamenative.wow.debug.DevLog
import com.winlator.core.ProcessHelper
import java.io.File
import kotlin.concurrent.thread

/**
 * Dev builds, Fine tuning: keeps the game's main thread, which does most of the work for a frame, on the fastest cores. All other
 * threads stay where Android puts them. While this is on, XServerScreen doesn't set the cores of the whole game, since that
 * would undo it.
 *
 * After https://github.com/YoruDev-Ryland/WoWForeverywhere/pull/122 by grutamu.
 */
internal object MainThreadCores {
    /** In the container's environment while it is on, see graphicsEnvironment. The game doesn't read it. */
    const val ENV = "FOREVERGO_MAIN_THREAD_FAST"

    private const val LOADING_MS = 5_000L
    private const val CHECK_MS = 5_000L
    private const val TRIES = 3
    private const val MISSING_S = 30

    /** Waits for [exe] and looks after its main thread until it ends or [current] says that this launch is over. */
    fun watch(exe: String, current: () -> Boolean) = thread(isDaemon = true, name = "main-thread-cores", priority = Thread.MIN_PRIORITY) {
        runCatching {
            val speeds = generateSequence(0) { it + 1 }.map { File("/sys/devices/system/cpu/cpu$it") }.takeWhile { it.exists() }
                .map { runCatching { File(it, "cpufreq/cpuinfo_max_freq").readText().trim().toLong() }.getOrDefault(0) }.toList()
            val fast = fastCores(speeds)
            log("core speeds $speeds, fastest 0x${fast.toString(16)}" + if (fast == 0L) ", nothing to do on this phone" else "")
            if (fast == 0L) return@runCatching

            var seconds = 0
            while (current()) {
                Thread.sleep(1_000)
                val running = ProcessHelper.listRunningWineProcesses().associateWith { runCatching { File("/proc/$it/cmdline").readText() }.getOrDefault("") }
                val pid = running.keys.firstOrNull { runs(exe, running.getValue(it)) }
                if (pid != null && !look(pid, fast, current)) return@runCatching
                if (pid == null && ++seconds == MISSING_S) log("no $exe after $seconds s, only ${running.values.map(::program).filter { it.isNotEmpty() }.distinct().sorted()}")
            }
        }.onFailure { log("stopped: $it") }
    }

    /** False once it gives up. True when the process ended: it may only have been one that started the game. */
    private fun look(pid: String, fast: Long, current: () -> Boolean): Boolean {
        // Loading is spread over many threads anyway.
        Thread.sleep(LOADING_MS)
        val usual = cores(pid, pid) ?: return true.also { log("$pid ended before it was placed") }
        var tries = 0
        while (current()) {
            val now = cores(pid, pid) ?: return true.also { log("$pid ended") }
            if (now == fast) tries = 0
            // Android resets this when the app was in the background. Anything that does it every time has the last word.
            else if (tries++ < TRIES) log("main thread $pid from 0x${now.toString(16)} to 0x${fast.toString(16)}: ${place(pid, fast)}")
            else return false.also { log("something else keeps moving the main thread to 0x${now.toString(16)}, so it stays there") }

            // A thread starts with the cores of the one that made it.
            val inherited = File("/proc/$pid/task").list().orEmpty().filter { it != pid && cores(pid, it) == fast }
            if (inherited.isNotEmpty()) log("threads $inherited back to 0x${usual.toString(16)}: ${inherited.map { place(it, usual) }.distinct()}")
            Thread.sleep(CHECK_MS)
        }
        return false
    }

    /** The cores with the highest top speed as a mask, or 0 to leave it to Android: a single fast core also runs other work. */
    internal fun fastCores(speeds: List<Long>): Long {
        val fast = speeds.indices.filter { speeds[it] == speeds.max() }
        return if (fast.size in 2 until speeds.size) fast.sumOf { 1L shl it } else 0
    }

    /** Whether the program of this /proc cmdline is [exe]. Explorer and the sign-in helper only have it among their arguments. */
    internal fun runs(exe: String, cmdline: String) = program(cmdline).equals(exe.removeSuffix(".exe"), ignoreCase = true)

    /**
     * The name of the program in a /proc cmdline, without folders and ".exe". Never any of its arguments: the game's have the login.
     * Proton leaves its own name in front, in /proc with its folder: "/data/.../wine", "G:\_forever_\Wow-arm64.exe", "-launcherlogin", ...
     */
    internal fun program(cmdline: String): String {
        val arguments = cmdline.split('\u0000')
        val program = arguments[if (arguments[0].substringAfterLast('/') == "wine" && arguments.size > 1) 1 else 0]
        val path = program.indexOf(".exe", ignoreCase = true).let { if (it < 0) program.substringBefore(' ') else program.take(it) }
        return path.substringAfterLast('\\').substringAfterLast('/')
    }

    private fun cores(pid: String, tid: String): Long? = runCatching {
        File("/proc/$pid/task/$tid/status").readLines().first { it.startsWith("Cpus_allowed:") }.substringAfter(':').trim().replace(",", "").toLong(16)
    }.getOrNull()

    private fun place(tid: String, cores: Long): String {
        val taskset = ProcessBuilder("/system/bin/taskset", "-p", cores.toString(16), tid).redirectErrorStream(true).start()
        val output = taskset.inputStream.bufferedReader().readText().trim()
        return if (taskset.waitFor() == 0) "done" else "failed, $output"
    }

    private fun log(message: String) { DevLog.launch("main thread: $message") }
}
