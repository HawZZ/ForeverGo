package app.gamenative.wow.debug

import android.content.Context
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

/** An explicitly selected, one-run D3D11 or Vulkan calibration. It has no login, client or session interface. */
internal object M80Display {
    const val OPTION = "m80_test:rgb"
    const val FILE = "M80DisplayARM64.exe"
    const val COMMAND = "C:\\M80Lab\\$FILE"
    private const val DIGEST = "78bf1b9d8a46f1b5408704c776415b97602036616da3deea4d221dc8977af695"

    fun mode(flags: List<String>): Int {
        val requested = flags.filter { it.startsWith("m80_lab:") }
        if (OPTION !in flags) {
            require(requested.isEmpty())
            return 0
        }
        require(requested.size == 1 && requested.single().matches(Regex("m80_lab:[0-3]")))
        return requested.single().last().digitToInt()
    }

    /** A stale container, changed path or interrupted preparation must never turn a test into a game launch. */
    fun route(path: String, args: String, test: Boolean?): Boolean {
        val lab = COMMAND == path && args.isEmpty()
        check(test != null && lab == test)
        if (!lab) check(!path.contains("M80Lab", ignoreCase = true) && !path.contains(FILE, ignoreCase = true))
        return lab
    }

    fun stage(context: Context, root: File): File {
        val parent = root.canonicalFile
        val dir = File(parent, ".wine/drive_c/M80Lab")
        check(dir.canonicalFile == dir && (dir.isDirectory || dir.mkdirs()))
        val result = File(dir, "result.txt")
        check(result.canonicalFile == result)
        Files.deleteIfExists(result.toPath())
        val target = File(dir, FILE)
        check(target.canonicalFile == target)
        val payload = context.assets.open(FILE).use { it.readBytes() }
        val hash = MessageDigest.getInstance("SHA-256").digest(payload).joinToString("") { "%02x".format(it) }
        check(hash == DIGEST)
        val tmp = File.createTempFile("rgb", ".tmp", dir)
        try {
            tmp.writeBytes(payload)
            Files.move(tmp.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE)
        } finally {
            tmp.delete()
        }
        return result
    }

    private val step = Regex("""(started|regCreate|regWrite|regFlush|regClear|regDelete|regFinish|register|window|effect|beforeDevice|beginClear|cleared|beforeResize|create|feature|buffer|view|presentInterval|present|device|windowSize|resize|beforeRelease|swapReleased|deviceReleased|windowDestroyed|cycle|finished|manualClose|timeout|timerError|exception|labMode|winSize|invalidMode|vkAcquire|vkBegin|vkBuffer|vkCaps|vkClose|vkCount|vkCreate|vkDestroy|vkDevice|vkEnd|vkFence|vkFormat|vkFormats|vkGPUs|vkIdle|vkImages|vkInstance|vkLoad|vkPool|vkPresent|vkProc|vkReset|vkReuse|vkSemaphore|vkSize|vkStop|vkSubmit|vkSurface|vkUnsupported|vkView|vkWait) ([0-9a-f]{8})""")

    /** Only report fixed steps, two counts, and a numeric status. Never publish arbitrary file contents. */
    fun result(file: File): String = runCatching {
        if (!file.isFile || file.canonicalFile != file || file.length() !in 1..4096) return "RGB no result"
        val lines = file.inputStream().bufferedReader().use { it.lineSequence().take(201).toList() }
        if (lines.size !in 1..200 || lines.first() != "started 00000001") return "RGB incomplete"
        val rows = lines.map { line ->
            val (name, status) = step.matchEntire(line)?.destructured ?: return "RGB incomplete"
            name to status
        }
        if (rows.count { it.first == "started" } != 1 || rows.dropLast(1).any { it.first == "finished" }) return "RGB incomplete"
        val ok = "00000000"
        val presented = rows.count { it == ("present" to ok) }
        val resized = rows.count { it == ("resize" to ok) }
        val cycles = rows.count { it == ("cycle" to ok) }
        val fault = rows.firstOrNull { (name, code) ->
            name in listOf("create", "buffer", "view", "present", "resize", "windowSize", "register", "window") && code != ok
        }
        val details = buildList {
            val lab = rows.filter { it.first == "labMode" }
            if (lab.size > 1 || lab.any { it.second !in setOf("00000000","00000001","00000002","00000003") })
                return "RGB incomplete"
            lab.singleOrNull()?.let { add("mode ${it.second.last()}") }
            fun number(k: String) = rows.firstOrNull { it.first == k }?.second?.toUIntOrNull(16)
            val names = listOf("regCreate", "regWrite", "regFlush", "regClear", "regDelete", "regFinish")
            val registry = rows.filter { it.first in names }
            if (registry.isNotEmpty()) {
                if (registry.map { it.first }.distinct().size != registry.size ||
                    registry.map { names.indexOf(it.first) } != registry.map { names.indexOf(it.first) }.sorted())
                    return "RGB incomplete"
                add("REG check " + names.joinToString("/") { number(it)?.toString() ?: "-" })
            }
            for (k in listOf("winSize", "vkSize")) number(k)?.let {
                val w = (it shr 16).toInt()
                val h = (it and 65535u).toInt()
                if (w in 1..4096 && h in 1..4096) add("$k ${w}x$h")
            }
            if (rows.any { it.first.startsWith("vk") }) {
                val pending = "7fffffff"
                val secondary = "3b9acdeb" // VK_SUBOPTIMAL_KHR
                val normal = listOf("vkFormat","vkSize","vkCount")
                val vk = rows.filter { it.first.startsWith("vk") }
                val fail = vk.firstOrNull { (k, v) -> k !in normal && v != ok && v != pending && v != secondary }
                val sub = vk.firstOrNull { it.second == secondary }
                val shown = vk.count { it.first == "vkPresent" && (it.second == ok || it.second == secondary) }
                val destroyed = vk.count { it == ("vkDestroy" to ok) }
                add("VK shown $shown destroyed $destroyed")
                number("vkFormat")?.takeIf { it <= 255u }?.let { add("VK format $it") }
                number("vkCount")?.takeIf { it <= 16u }?.let { add("VK count $it") }
                sub?.let { add("VK suboptimal ${it.first}") }
                fail?.let { add("VK error ${it.first} 0x${it.second}") }
                vk.lastOrNull()?.let { add("VK last ${it.first} 0x${it.second}") }
            }
        }
        val last = rows.last()
        buildList {
            add("RGB presents $presented resize $resized cycles $cycles")
            add("RGB end ${last.first} 0x${last.second}")
            if (last.first == "timeout") {
                rows.dropLast(1).lastOrNull()?.let { add("RGB stalled ${it.first} 0x${it.second}") }
            }
            addAll(details)
            if (fault != null) add("RGB error ${fault.first} 0x${fault.second}")
        }.joinToString(", ")
    }.getOrDefault("RGB incomplete")
}
