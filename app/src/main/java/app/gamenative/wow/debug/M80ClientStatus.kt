package app.gamenative.wow.debug

import android.content.Context
import java.io.File
import java.io.RandomAccessFile

/**
 * A short, local classification of new graphics / client log entries. No raw text, player details,
 * filenames, URLs, user errors or values from the login or connection logs enter the summary.
 */
internal class M80ClientStatus private constructor(
    private val selected: List<Pair<File, Long>>,
    private val start: Long,
) {
    companion object {
        private const val LIMIT = 65536L
        private val logs = mapOf("gx.log" to "GX", "Client.log" to "client", "Tact.log" to "data")
        private val wowError = Regex("""\bERROR #(?:132|134|138)\b""")
        private val disconnect = Regex("""\bWOW51900(?:319|328|323|331)\b""")

        fun before(context: Context, start: Long): M80ClientStatus? = runCatching {
            val game = DebugReport.gameFolder(context)?.canonicalFile ?: return null
            val privateRoots = context.getExternalFilesDirs(null).filterNotNull() + context.filesDir
            if (privateRoots.none { game.toPath().startsWith(it.canonicalFile.toPath()) }) return null
            watch(game, start)
        }.getOrNull()

        internal fun watch(root: File, start: Long): M80ClientStatus {
            val paths = logs.keys.mapNotNull { name ->
                val file = File(root, "Logs/$name")
                if (file.canonicalFile != file || (file.exists() && !file.isFile)) null else file to file.length()
            }
            return M80ClientStatus(paths, start)
        }
    }

    fun summary(): String? = selected.mapNotNull { (file, offset) ->
        runCatching {
            if (!file.isFile || file.canonicalFile != file || file.lastModified() + 2000 < start) return@runCatching null
            val size = file.length()
            if (size <= offset) return@runCatching null
            val contents = RandomAccessFile(file, "r").use { src ->
                val count = minOf(LIMIT, size - offset).toInt()
                src.seek(size - count)
                val bytes = ByteArray(count)
                src.readFully(bytes)
                if (src.length() != size) return@runCatching null
                bytes.toString(Charsets.UTF_8)
            }
            val types = buildList {
                if (contents.contains("D3D11", true)) add("D3D11")
                if (contents.contains("DXGI_ERROR_DEVICE", true)) add("device lost")
                if (contents.contains("ACCESS_VIOLATION", true)) add("access violation")
                if (contents.contains("out of memory", true) || contents.contains("not enough memory", true)) add("memory")
                if (contents.contains("failed to initialize", true)) add("init failed")
                if (contents.contains("failed to create", true)) add("create failed")
                if (contents.contains("failed to open", true)) add("open failed")
                if (contents.contains("failed to download", true)) add("download failed")
                if (contents.contains("connection timed out", true)) add("timeout")
                if (contents.contains("shutdown", true)) add("shutdown")
                wowError.find(contents)?.let { add(it.value) }
                disconnect.find(contents)?.let { add(it.value) }
            }
            val label = logs.getValue(file.name)
            if (types.isEmpty()) "$label log advanced" else types.joinToString(", ") { "$label log $it" }
        }.getOrNull()
    }.takeIf { it.isNotEmpty() }?.joinToString(", ")
}
