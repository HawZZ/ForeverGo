package app.gamenative.wow.debug

/** Named milestones in the isolated, offline display program. Nothing from the game or the WebView. */
internal class M80LabTrace {
    private val releases = ArrayDeque<Int>()
    private var starts = 0
    private var ends = 0
    private var imagesRetired = 0
    private var imports = 0
    private var badImports = 0
    private var presents = 0
    private var missing = 0
    private var last: String? = null
    private var beforeDestroy: String? = null
    private var firstCall: String? = null
    private var fault: String? = null
    private var beforeFault: String? = null
    private var beforeFailure: String? = null
    private var requestModes = 0
    private var resize = false
    private var firstWsi: String? = null
    private var format: String? = null
    private var geometry: String? = null
    private var wrapper = 0
    private var firstMarker: String? = null
    private var acquire = 0
    private var present = 0
    private var destroy = 0
    private var create = 0
    private var submit = 0
    private var imageCount = 0
    private var active = false
    companion object {
        private val code = Regex("""\bcode=(?:0x)?(c0000005|c0000017|c000001d|c0000409|80000002|80000003)\b""",RegexOption.IGNORE_CASE)
        private val api = Regex(""":(?:trace|warn|err):vulkan:(?:wine_)?vk(CreateSwapchainKHR|GetSwapchainImagesKHR|AcquireNextImage2?KHR|QueueSubmit2?(?:KHR)?|QueuePresentKHR|DestroySwapchainKHR|DeviceWaitIdle|QueueWaitIdle|CreateImageView|BindImageMemory2?(?:KHR)?|AllocateMemory|FreeMemory|DestroyImageView|CreateWin32SurfaceKHR|DestroySurfaceKHR)\b""")
        @JvmStatic fun imported(valid: Boolean) { LaunchHistory.evidence?.lab?.buffer(valid) }
        @JvmStatic fun presented(valid: Boolean) { LaunchHistory.evidence?.lab?.pixel(valid) }
    }

    @Synchronized fun buffer(valid: Boolean) {
        imports++
        if (!valid) badImports++
    }
    @Synchronized fun pixel(valid: Boolean) {
        if (valid) presents++ else missing++
    }

    @Synchronized fun observe(line: String) {
        if (line.length > 4096) return
        if (line.startsWith("M80WSI ")) {
            val stage = line.removePrefix("M80WSI ").trim().takeIf { it.length == 3 }?.toIntOrNull() ?: return
            if (stage !in 101..199) return
            if (releases.size >= 5) releases.removeFirst()
            releases.addLast(stage)
            if (stage == 101) starts++
            if (stage == 133) imagesRetired++
            if (stage == 199) ends++
            return
        }
        if (firstWsi == null) firstWsi = when {
            "VK_SUBOPTIMAL_KHR" in line -> "suboptimal"
            "VK_ERROR_OUT_OF_DATE_KHR" in line -> "outdated"
            "VK_ERROR_DEVICE_LOST" in line -> "lost"
            "VK_ERROR_SURFACE_LOST_KHR" in line -> "surface"
            "Failed to recreate swap chain" in line -> "rebuild"
            "VK_ERROR_FORMAT_NOT_SUPPORTED" in line -> "format"
            "Failed to create swap chain" in line -> "create"
            "Failed to compile shader" in line -> "shader"
            else -> null
        }
        if ("does not match client rect" in line) resize = true
        if ("Buffer size:" in line && geometry == null)
            geometry = Regex("""Buffer size:\s+(\d{1,4}x\d{1,4})\b""").find(line)?.groupValues?.get(1)
        if ("Format:" in line && format == null)
            format = Regex("""Format:\s+VK_FORMAT_([BR]8G8[RB]8A8_(?:UNORM|SRGB))\b""").find(line)?.groupValues?.get(1)
        if (":trace:vulkan:" in line || ":warn:vulkan:" in line || ":err:vulkan:" in line) {
            val name = api.find(line)?.groupValues?.get(1)
            if (name != null) {
                if (firstCall == null) firstCall = name
                when {
                    name == "CreateSwapchainKHR" -> { create++; active = true }
                    name == "GetSwapchainImagesKHR" -> imageCount++
                    name.startsWith("AcquireNextImage") -> acquire++
                    name.startsWith("QueueSubmit") -> submit++
                    name == "QueuePresentKHR" -> present++
                    name == "DestroySwapchainKHR" -> {
                        if (destroy == 0) beforeDestroy = last
                        destroy++
                    }
                }
                last = name
            }
            return
        }
        if (":trace:seh:" in line) {
            if (active && fault == null && "dispatch_exception" in line) {
                fault = code.find(line)?.groupValues?.get(1)?.uppercase()
                if (fault != null) beforeFault = last
            }
            return
        }
        when {
            "wsi_get_ahardware_buffer_blit_type: WSI_SWAPCHAIN_NO_BLIT" in line -> wrapper = wrapper or 1
            "Bypassing EXT_map_memory_placed emulation for swapchain image" in line -> wrapper = wrapper or 2
            "Disabling VK_EXT_map_memory_placed" in line -> wrapper = wrapper or 4
            "Failed to allocate ahardware buffer, blitting" in line ||
                "Failed to get ahardware buffer properties, blitting" in line ||
                "not supported, blitting" in line || "importable, blitting" in line -> wrapper = wrapper or 8
            "Present mode:" in line -> requestModes++
        }
        if (firstMarker == null) {
            firstMarker = when {
                line.contains("failed to create blit image", true) -> "blit image"
                line.contains("failed to allocate ahardware buffer", true) -> "AHB alloc"
                line.contains("failed to bind image memory", true) -> "image bind"
                line.contains("failed to allocate image memory", true) -> "image alloc"
                line.contains("failed to get ahardware buffer properties", true) -> "AHB props"
                line.contains("failed to create image", true) -> "image create"
                line.contains("failed to acquire", true) -> "acquire"
                line.contains("failed to present", true) -> "present"
                "VK_ERROR_OUT_OF_DATE_KHR" in line -> "outdated"
                "VK_ERROR_FORMAT_NOT_SUPPORTED" in line -> "format"
                "VK_ERROR_INITIALIZATION_FAILED" in line -> "initialization"
                else -> null
            }
            if (firstMarker != null) beforeFailure = last
        }
    }

    @Synchronized fun describe(): String = buildList {
        if (releases.isNotEmpty()) add("WSI release $starts/$ends images $imagesRetired last ${releases.joinToString("/")}")
        add("X11 buffers $imports invalid $badImports present $presents missing $missing")
        if (resize) add("client size mismatch")
        firstWsi?.let { add("WSI $it") }
        geometry?.let { add("chain size $it") }
        format?.let { add("chain format $it") }
        if (wrapper > 0) add("wrapper flags $wrapper")
        if (requestModes > 0) add("modes $requestModes")
        if (firstCall != null) add("Vulkan create $create images $imageCount acquire $acquire submit $submit present $present destroy $destroy")
        beforeDestroy?.let { add("preDestroy $it") }
        last?.let { add("lastCall $it") }
        fault?.let { add("lab exception 0x$it at ${beforeFault ?: "unknown"}") }
        firstMarker?.let { add("lab error $it at ${beforeFailure ?: "unknown"}") }
    }.joinToString(", ")
}
