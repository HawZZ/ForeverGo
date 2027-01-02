package app.gamenative.wow

import android.content.Context
import app.gamenative.BuildConfig
import com.winlator.xconnector.UnixSocketConfig
import com.winlator.xenvironment.ImageFs
import java.io.File
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

/** Alternates the original Wine loader and the M80 loader with identical redirect libraries.
 * Runs entirely inside the M80 sandbox. Does not open a port, create a game container, or start auth. */
object M80Wine {
    private const val PREF = "m80_wine"
    private const val COMPACT = "minimal"
    private const val MINI_LIB = "libredirect-bionic-wx-minimal.so"
    private const val WINE_FOLDER = "proton-11.0-3-arm64ec"
    private const val RUNS = 16
    private val running = AtomicBoolean(false)

    internal enum class Outcome { REACHED_PREFIX, CONFLICT, LOADER, OTHER, TIMED_OUT }
    internal data class Score(val passed: Int, val conflict: Int, val other: Int) {
        companion object {
            fun of(rows: List<Outcome>) = Score(
                rows.count { it == Outcome.REACHED_PREFIX },
                rows.count { it == Outcome.CONFLICT },
                rows.count { it != Outcome.REACHED_PREFIX && it != Outcome.CONFLICT },
            )
        }
    }
    internal data class Check(val normal: Score, val candidate: Score, val slots: List<Int>, val entry: M80Runtime.Entry)
    internal fun selected(context: Context) = mate80Build && BuildConfig.MODERN_ANDROID &&
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE).getBoolean(COMPACT, false)
    internal fun choose(context: Context, compact: Boolean) {
        if (!mate80Build || !BuildConfig.MODERN_ANDROID) return
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit().putBoolean(COMPACT, compact).apply()
    }

    /** Never suppress the upstream Android 17 / disabled-redirect decisions. */
    @JvmStatic
    fun preferMinimal(context: Context, lib: File): Boolean = selected(context) && File(lib, MINI_LIB).isFile

    internal fun observe(line: String, marker: String): Outcome? = when {
        line.contains("virtual_alloc_first_teb") && line.contains("failed to map the shared user data") &&
            line.contains("c0000018", ignoreCase = true) -> Outcome.CONFLICT
        marker.isNotEmpty() && line.contains("cannot use directory ") && line.contains(marker) -> Outcome.REACHED_PREFIX
        line.contains("CANNOT LINK EXECUTABLE") || line.contains("could not load ntdll") -> Outcome.LOADER
        else -> null
    }

    internal fun classify(exit: Int?, seen: Outcome?): Outcome = when {
        exit == null -> Outcome.TIMED_OUT
        exit == 1 && seen == Outcome.CONFLICT -> Outcome.CONFLICT
        exit == 1 && seen == Outcome.REACHED_PREFIX -> Outcome.REACHED_PREFIX
        seen == Outcome.LOADER -> Outcome.LOADER
        else -> Outcome.OTHER
    }

    /** Wine first allocates its shared page. server.c then calls chdir(WINEPREFIX).
     * Make a unique regular file the parent of this deliberately unusable directory.
     * ENOTDIR is our positive marker. It occurs before starting a wineserver or loading any PE.
     * Do not inherit account, game, process-tracing or server socket variables. */
    internal suspend fun check(context: Context): Check? = withContext(Dispatchers.IO) {
        if (!mate80Build || !BuildConfig.MODERN_ANDROID || !running.compareAndSet(false, true)) return@withContext null
        try {
            val ctx = context.applicationContext
            val image = ImageFs.find(ctx)
            val root = image.rootDir
            val lib = image.libDir
            val wine = File(ctx.filesDir, "imagefs_shared/proton/$WINE_FOLDER")
            val bin = File(wine, "bin/wine")
            val standard = File(lib, BuildConfig.PRELOAD_BIONIC_SO)
            val minimal = File(lib, MINI_LIB)
            if (!bin.isFile || !standard.isFile || !minimal.isFile || !root.isDirectory ||
                !bin.canonicalFile.toPath().startsWith(ctx.filesDir.canonicalFile.toPath())) return@withContext null
            val nativeDir = ctx.applicationInfo.nativeLibraryDir?.takeIf { it.isNotBlank() } ?: return@withContext null
            val native = File(nativeDir)
            val preload = listOf(
                File(lib, "libandroid-sysvshm.so"), File(native, "libevshim.so"),
                File(native, "libgamenative_dns_v4mapped.so"),
            ).filter { it.isFile }
            val normalRows = mutableListOf<Outcome>()
            val candidateRows = mutableListOf<Outcome>()
            val events = M80StartEvents()
            val redirect = if (selected(ctx)) minimal else standard
            val (stock, safe) = M80Runtime.probes(ctx)
            val entry = M80Runtime.choices(ctx).entry.takeUnless { it == M80Runtime.Entry.STOCK } ?: M80Runtime.Entry.RECOVER
            val marker = File.createTempFile("m80-wine-", ".check", ctx.noBackupFilesDir)
            try {
                val prefix = File(marker, "stop").absolutePath
                val base = linkedMapOf(
                    "HOME" to ctx.noBackupFilesDir.absolutePath, "USER" to ImageFs.USER,
                    "WINEPREFIX" to prefix, "WINEDEBUG" to "-all,err+virtual",
                    "PATH" to "$wine/bin:$root/usr/bin", "TMPDIR" to "$root/usr/tmp",
                    "PREFIX" to "$root/usr", "LD_LIBRARY_PATH" to "$lib:/system/lib64:$wine/lib",
                    // Both probes have alternate file names. Stop at the private prefix, without
                    // autoselecting a matching builtin PE or switching back to the live entry.
                    "WINELOADERNOEXEC" to "1",
                    "ANDROID_SYSVSHM_SERVER" to root.path + UnixSocketConfig.SYSVSHM_SERVER_PATH,
                    "EVSHIM_WINE" to "1", "EVSHIM_BASE_PATH" to ctx.noBackupFilesDir.absolutePath,
                    "WINEMU_HOST_PKG" to ctx.packageName, "HOST_PKG" to ctx.packageName,
                    "WINE_NO_DUPLICATE_EXPLORER" to "1", "WINE_DISABLE_FULLSCREEN_HACK" to "1",
                    "DISPLAY" to ":0",
                )
                for (round in 0 until RUNS) {
                    // Alternate the order, using the very same redirect for each test.
                    for (candidate in listOf(round % 2 == 1, round % 2 != 1)) {
                        currentCoroutineContext().ensureActive()
                        if (!marker.isFile || marker.length() != 0L) return@withContext null
                        val probe = if (candidate) safe else stock
                        val builder = ProcessBuilder("/system/bin/linker64", probe.absolutePath, "Z:\\__m80_wine_preflight__\\unused.exe")
                            .directory(root).redirectErrorStream(true)
                        builder.environment().apply {
                            clear()
                            putAll(base)
                            put("REDIRECT_EXEC__PROC_SELF_EXE", probe.absolutePath)
                            if (candidate) {
                                put("M80_WINE_START", entry.name.lowercase())
                                put("M80_WINE_ENTRY", probe.absolutePath)
                            }
                            put("LD_PRELOAD", (preload + redirect).joinToString(":") { it.absolutePath })
                        }
                        val outcome = runProbe(builder, prefix, if (candidate) events else null)
                        if (candidate) candidateRows.add(outcome) else normalRows.add(outcome)
                    }
                    if (candidateRows.last() == Outcome.TIMED_OUT || normalRows.last() == Outcome.TIMED_OUT) break
                }
                Check(Score.of(normalRows), Score.of(candidateRows), events.counts(), entry)
            } finally {
                marker.delete()
            }
        } catch (e: java.io.IOException) {
            null
        } catch (e: IllegalStateException) {
            null
        } catch (e: SecurityException) {
            null
        } finally {
            running.set(false)
        }
    }

    internal fun runProbe(builder: ProcessBuilder, prefix: String, events: M80StartEvents? = null): Outcome {
        val process = builder.start()
        val hit = AtomicReference<Outcome?>(null)
        val stream = process.inputStream
        val reader = Thread({
            try {
                stream.bufferedReader().useLines { lines ->
                    lines.forEach { line ->
                        events?.observe(line)
                        observe(line, prefix)?.let { hit.compareAndSet(null, it) }
                    }
                }
            } catch (_: java.io.IOException) {
                // Closing the pipe on timeout.
            }
        }, "m80-local-wine-check").apply { isDaemon = true }
        return try {
            reader.start()
            process.outputStream.close()
            val exit = if (process.waitFor(4, TimeUnit.SECONDS)) process.exitValue() else null
            if (exit == null) process.destroyForcibly()
            reader.join(500)
            classify(exit, hit.get())
        } finally {
            if (process.isAlive) process.destroyForcibly()
            runCatching { stream.close() }
        }
    }
}
