package app.gamenative.wow

import android.content.Context
import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.GpuProfile
import com.winlator.core.envvars.EnvVars
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

/** Only the sandbox of ForeverGo M80. Never write the downloaded game, its prefix, or the WCP.
 * Restore the original entry byte for byte before a stock launch. No probing of other apps. */
internal object M80Runtime {
    const val STOCK = "140eae7b4530c63eb9c5e215bbccdd9282fa448c0da7e10225d6fb037add32ee"
    private const val VERSION_7 = "849a49153c3dab3b780e6202c0ac5bdc0fc8cdd5d1d7bfdd60ea83d894b875a5"
    const val SAFE = "0eb9e0611cc9999f9542d8327f4eaf8fc86ecf60d2c3f63faf5811dbcd8548a6"
    private const val PREF = "m80_wine"
    private const val FOLDER = "imagefs_shared/proton/proton-11.0-3-arm64ec"
    private const val NATIVE = "lib/wine/aarch64-unix"
    private const val ENTRY = "m80_entry"
    private const val SEND = "m80_x11"

    enum class Entry { STOCK, RESERVE, RECOVER }
    enum class Send { AUTO, TRACE, SAFE, TILED, DIRECT }
    data class Config(val entry: Entry = Entry.STOCK, val send: Send = Send.AUTO) {
        // The local library is derived from GameNative Next only. Trace is a lab-only control arm.
        fun forPlan(wrapper: String, display: Boolean) = when {
            !wrapper.equals(GAMENATIVE_NEXT_WRAPPER, true) -> copy(send = Send.AUTO)
            send == Send.TRACE && !display -> copy(send = Send.AUTO)
            else -> this
        }

        fun archive(upstream: WrapperArchive?) = if (send != Send.AUTO && upstream == WrapperArchive.GAMENATIVE_NEXT)
            WrapperArchive.M80_LOCAL else upstream

        fun flags() = buildList {
            if (entry != Entry.STOCK) add("$ENTRY:${entry.name.lowercase()}")
            if (send != Send.AUTO) add("$SEND:${send.name.lowercase()}")
        }

        /** Called after container variables, using the immutable choices saved for THIS launch. */
        fun apply(context: Context, env: EnvVars) {
            if (!mate80Build || !BuildConfig.MODERN_ANDROID) return
            listOf("M80_WINE_ENTRY", "M80_WINE_START", "M80_WINE_ROUND").forEach(env::remove)
            if (entry != Entry.STOCK) {
                val file = target(root(context))
                check(known(file) == SAFE)
                env.put("M80_WINE_ENTRY", file.absolutePath)
                env.put("M80_WINE_START", entry.name.lowercase())
            }
            env.remove("M80_WINDOW_MODE")
            if (send != Send.AUTO) env.put("M80_WINDOW_MODE", send.name.lowercase())
            if (send == Send.DIRECT) {
                val sync = "forcesync" in env.get("MESA_VK_WSI_DEBUG").split(',')
                // The unaccelerated X11 transport sends XPutImage, not PresentPixmap.
                // No PresentComplete event will advance the present ID on that path.
                // Keep Vulkan rendering and the regular fence waits, but don't advertise
                // the optional KHR_present_wait extension to DXVK for this launch.
                env.put("WRAPPER_DISABLE_PRESENT_WAIT", "1")
                val path = "sw,noshm,buffer"
                env.put("MESA_VK_WSI_DEBUG", path + if (sync) ",forcesync" else "")
                env.remove("MESA_VK_WSI_PRESENT_MODE")
            }
        }
    }

    fun parse(flags: List<String>): Config {
        val entry = flags.singleOrNull { it.startsWith("$ENTRY:") }?.substringAfter(':')
        val send = flags.singleOrNull { it.startsWith("$SEND:") }?.substringAfter(':')
        return Config(
            Entry.entries.firstOrNull { it.name.lowercase() == entry } ?: Entry.STOCK,
            Send.entries.firstOrNull { it.name.lowercase() == send } ?: Send.AUTO,
        )
    }

    fun choices(context: Context): Config {
        if (!mate80Build || !BuildConfig.MODERN_ANDROID) return Config()
        val prefs = context.getSharedPreferences(PREF, Context.MODE_PRIVATE)
        return parse(listOf("$ENTRY:${prefs.getString(ENTRY, null)}", "$SEND:${prefs.getString(SEND, null)}"))
    }

    fun choose(context: Context, config: Config) {
        if (!mate80Build || !BuildConfig.MODERN_ANDROID) return
        context.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit()
            .putString(ENTRY, config.entry.name.lowercase()).putString(SEND, config.send.name.lowercase()).apply()
    }

    internal fun root(context: Context): File {
        check(mate80Build && BuildConfig.MODERN_ANDROID)
        val path = File(context.filesDir.canonicalFile, FOLDER)
        check(path.isDirectory && path == path.canonicalFile)
        return path
    }

    internal fun target(root: File): File {
        val file = File(root, "$NATIVE/wine")
        check(file == file.canonicalFile && File(root, "bin/wine").canonicalFile == file)
        return file
    }

    private fun digest(bytes: ByteArray) =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    internal fun known(file: File): String {
        check(file == file.canonicalFile && Files.isRegularFile(file.toPath(), LinkOption.NOFOLLOW_LINKS))
        check(file.length() in 1..65536)
        return digest(file.readBytes()).also { check(it == STOCK || it == SAFE || it == VERSION_7) }
    }

    private fun install(context: Context, file: File, expected: String, extra: Boolean) {
        check(file == file.canonicalFile && expected in setOf(STOCK, SAFE))
        val current = if (extra && Files.notExists(file.toPath(), LinkOption.NOFOLLOW_LINKS)) null else known(file)
        if (current == expected && file.canExecute()) return
        val asset = if (expected == SAFE) "M80WineSafe" else "M80WineStock"
        val bytes = context.assets.open(asset).use { it.readBytes() }
        check(digest(bytes) == expected)
        val tmp = File.createTempFile("m80-entry-", ".new", file.parentFile)
        try {
            FileOutputStream(tmp).use { stream -> stream.write(bytes); stream.fd.sync() }
            check(tmp.setReadable(true, true) && tmp.setExecutable(true, true) && tmp.setWritable(false, false))
            check(known(tmp) == expected)
            if (current != null) check(known(file) == current)
            else check(Files.notExists(file.toPath(), LinkOption.NOFOLLOW_LINKS))
            Files.move(tmp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
            check(known(file) == expected)
        } finally {
            tmp.delete()
        }
    }

    @Synchronized
    fun prepare(context: Context, gpu: GpuProfile): Config {
        if (!BuildConfig.MODERN_ANDROID || !isMaleoon920(gpu)) return Config()
        val cfg = choices(context)
        val file = target(root(context))
        install(context, file, if (cfg.entry == Entry.STOCK) STOCK else SAFE, false)
        return cfg
    }

    /** Both probes run beside ntdll, independently of what the next Play will use. */
    @Synchronized
    fun probes(context: Context): Pair<File, File> {
        val dir = checkNotNull(target(root(context)).parentFile)
        val stock = File(dir, "m80-stock-check")
        val safe = File(dir, "m80-probe-check")
        install(context, stock, STOCK, true)
        install(context, safe, SAFE, true)
        return stock to safe
    }
}
