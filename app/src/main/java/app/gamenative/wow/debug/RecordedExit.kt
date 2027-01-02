package app.gamenative.wow.debug

import java.io.File
import java.util.Locale

/** Summarize signalrecorder's EXIT line. Never use the command line to determine the executable. */
internal object RecordedExit {
    private val exit = Regex(
        """^(\d{13}) EXIT status=(-?\d{1,10}) \(0x([\da-fA-F]{1,8})\) pid=\d+ ppid=\d+ pgrp=\d+ name=\((Wow-arm64\.exe|wineboot\.exe|linker64|wow-session-bri(?:dge\.exe)?)\)(?: |$)""",
        RegexOption.IGNORE_CASE,
    )
    // DebugTimeline's on-disk format, not the display clock or the device-wide flight recorder.
    private val swapchain = Regex(
        """^\d+ (\d{13}) wine [A-Z] (?:[0-9.]+:)?[a-f0-9]+:[a-f0-9]+:err:vulkan:vkDestroySwapchainKHR Exception 0xc0000005 in Unix call\.$""",
        RegexOption.IGNORE_CASE,
    )

    /** Only the file from this launch is eligible. A removed or incomplete file is normal. */
    fun read(file: File, launchedAt: Long): String? = runCatching {
        if (!file.isFile || file.length() !in 1L..4_194_304L) return null
        val process = file.bufferedReader().useLines { summarize(it, launchedAt) }
        if (file.name != "signals.log" || file.parentFile == null) return process
        // Only name the observed exception. It is not the game's exit code or necessarily its cause.
        val fault = runCatching {
            listOf("wine.log", "wine.previous.log", "wine.first.log").any { name ->
                val part = File(file.parentFile, name)
                part.isFile && part.length() in 1L..4_194_304L && part.bufferedReader().useLines { lines ->
                    lines.any { line ->
                        val time = swapchain.matchEntire(line)?.groupValues?.get(1)?.toLongOrNull()
                        time != null && time >= launchedAt
                    }
                }
            }
        }.getOrDefault(false)
        if (!fault) return process
        val game = process?.takeIf { it.startsWith("Wow-arm64.exe exit ") }
        listOfNotNull(game, "vkDestroySwapchainKHR exception 0xC0000005").joinToString(", ")
    }.getOrNull()

    internal fun summarize(lines: Sequence<String>, launchedAt: Long): String? {
        var game: Int? = null
        var helperReturnedZero = false
        val failures = linkedMapOf<String, Int>()
        for (line in lines) {
            val (at, decimal, hex, image) = exit.find(line)?.destructured ?: continue
            if (at.toLong() < launchedAt) continue
            val status = decimal.toIntOrNull() ?: continue
            if (status.toUInt() != hex.toUIntOrNull(16)) continue
            if (image.equals("Wow-arm64.exe", true)) {
                if (game != null && game != status) return null
                game = status
            } else if (status == 0 && image.startsWith("wow-session-bri", ignoreCase = true)) {
                helperReturnedZero = true
            } else if (status != 0) {
                // Some children exit before Wine changes the process name from linker64.
                val imageName = when {
                    image.equals("linker64", true) -> "linker64"
                    image.equals("wineboot.exe", true) -> "wineboot.exe"
                    else -> "wow-session-bri"
                }
                failures[imageName] = status
            }
        }
        // Early failures can also occur during a successful start. Prefer the actual game process.
        if (game != null) return describe("Wow-arm64.exe", game)
        if (helperReturnedZero) return null
        return failures.takeIf { it.isNotEmpty() }?.entries?.joinToString(", ") { describe(it.key, it.value) }
    }

    private fun describe(name: String, code: Int) =
        "%s exit 0x%08X".format(Locale.US, name, code)
}
