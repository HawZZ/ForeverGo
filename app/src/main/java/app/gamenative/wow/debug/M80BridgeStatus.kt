package app.gamenative.wow.debug

import android.content.Context
import app.gamenative.BuildConfig
import java.io.File
import java.io.RandomAccessFile

/**
 * The helper appends a failure step or, only after the child terminated, its exit value.
 * Record only a position, before this launcher starts it. An older or ambiguous log is ignored.
 * No raw lines, app request identifiers, game paths or names are added to any report.
 */
internal class M80BridgeStatus internal constructor(
    private val file: File,
    private val offset: Long,
    private val startedAt: Long,
) {
    companion object {
        private const val LIMIT = 32768L
        private const val CLOCK = """\d{2}:\d{2}:\d{2}"""
        private val first = Regex(
            """$CLOCK app: \[[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\] browser login started \(app ${Regex.escape(BuildConfig.VERSION_NAME)}, portal CN, [a-zA-Z]{4}, build [0-9]{3,9}\)""",
        )
        private val fail = Regex("""$CLOCK helper: stopped at step ([2-9]|1[0-2]) \(Windows error ([0-9]{1,10})\)""")
        private val read = Regex("""$CLOCK helper: read the launch request""")
        private val began = Regex("""$CLOCK helper: started the game""")
        private val codeLine = Regex("""$CLOCK helper: game exit code (0x[0-9A-F]{8})""")
        private val ended = Regex("""$CLOCK helper: the game exited""")

        fun before(context: Context, at: Long): M80BridgeStatus? = runCatching {
            val game = DebugReport.gameFolder(context)?.canonicalFile ?: return null
            val privateRoots = context.getExternalFilesDirs(null).filterNotNull() + context.filesDir
            if (privateRoots.none { game.toPath().startsWith(it.canonicalFile.toPath()) }) return null
            val file = File(game, "Logs/BrowserLogin.log")
            if (file.canonicalFile != file || (file.exists() && !file.isFile)) return null
            M80BridgeStatus(file, file.length(), at)
        }.getOrNull()
    }

    fun describe(launchTime: Long): String? = runCatching {
        if (launchTime != startedAt || !file.isFile || file.canonicalFile != file || offset < 0L) return null
        if (file.lastModified() + 2000L < startedAt) return null
        RandomAccessFile(file, "r").use { input ->
            val count = input.length() - offset
            if (count !in 1..LIMIT) return null
            input.seek(offset)
            val data = ByteArray(count.toInt()).also { input.readFully(it) }
            if (data.last() != '\n'.code.toByte() || input.length() != offset + count) return null
            val lines = data.toString(Charsets.UTF_8).lines()
            if (!first.matches(lines.first()) || lines.drop(1).any { "browser login started (" in it }) return null
            if (lines.count { read.matches(it) } > 1) return null
            val failures = lines.mapNotNull { fail.matchEntire(it) }
            val launches = lines.count { began.matches(it) }
            val exits = lines.count { ended.matches(it) }
            val codes = lines.withIndex().filter { "helper: game exit code" in it.value }
            if (codes.size > 1) return null
            if (failures.size == 1 && launches == 0 && exits == 0 && codes.isEmpty()) {
                val (step, rawCode) = failures.single().destructured
                val code = rawCode.toUIntOrNull() ?: return null
                return "helper step $step Windows error $code"
            }
            if (failures.isNotEmpty() || launches != 1 || exits > 1) return null
            val startIndex = lines.indexOfFirst { began.matches(it) }
            val endIndex = lines.indexOfFirst { ended.matches(it) }
            if (exits == 1 && endIndex <= startIndex) return null
            if (codes.isEmpty()) return if (exits == 1) "helper saw game exit" else "helper started game"
            val code = codes.single()
            if (code.index <= startIndex || code.index >= endIndex) return null
            val exit = codeLine.matchEntire(code.value)?.groupValues?.get(1) ?: return null
            "helper saw game exit, game exit code $exit"
        }
    }.getOrNull()
}
