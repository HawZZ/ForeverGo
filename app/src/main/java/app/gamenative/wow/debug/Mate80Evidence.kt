package app.gamenative.wow.debug

/**
 * One launch, one object. Only fixed markers can reach launch history. No raw lines, command
 * arguments, URLs, window titles, usernames, or browser messages are retained by this object.
 */
internal class Mate80Evidence(
    val displayTest: Boolean = false,
    val displayMode: Int = 0,
    val power60: Boolean = false,
    val followApp: Boolean = false,
    val runtime: app.gamenative.wow.M80Runtime.Config = app.gamenative.wow.M80Runtime.Config(),
) {
    init { require(displayMode in 0..3 && (displayTest || displayMode == 0)) }
    internal val frames = M80Frames()
    internal val lab = if (displayTest) M80LabTrace() else null
    @Volatile internal var registryState: app.gamenative.wow.M80Registry.State? = null
    @Volatile internal var helperResult: String? = null
    @Volatile internal var displayResult: String? = null
    @Volatile internal var clientMarkers: M80ClientStatus? = null
    @Volatile internal var logResult: String? = null
    @Volatile private var inBrowser = false
    private var servicesFailed = false
    private var rpcFailed = false
    private var serviceManager = false
    private var dxvkLost = false
    private var allocationFail = false
    private var unhandled = false
    private var d3dFail = false
    private var chains = 0
    private var firstFailure: String? = null
    private var unmapped = false
    private var windowAt = 0L
    private var lifetime: Long? = null
    private var page = false
    @Volatile private var handedOff = false
    internal fun allowSurface() = !inBrowser && (handedOff || displayTest)
    private val slots = app.gamenative.wow.M80StartEvents()
    private var sharedData = false
    private var alignment = false
    private var swapFault = false
    private var deviceLost = false
    private var d3d = false
    private var chain = false
    private var window = false
    private var mode: String? = null
    private var monitored = false
    private var restarts = 0
    private var afterRequestConflict = false
    private var content = false
    private var surfaceLost = false
    private var tearFree = false
    private var syncRequest = false
    private var dynamic: Boolean? = null

    @Synchronized
    fun beforeLogin() = !page && !handedOff && !window && !chain && !d3d

    @Synchronized
    fun watching() {
        monitored = true
    }

    @Synchronized
    fun restarting() {
        restarts++
        sharedData = false
    }

    @Synchronized
    fun gameContent() {
        if (window) content = true
    }

    @Synchronized
    fun webStage(browserVisible: Boolean, launchRequested: Boolean) {
        inBrowser = browserVisible
        if (browserVisible) page = true
        if (launchRequested) handedOff = true
    }

    @Synchronized
    fun mapped() {
        if (!window) windowAt = System.nanoTime()
        window = true
    }

    @Synchronized
    fun unmapped() {
        if (window && !unmapped) {
            unmapped = true
            lifetime = ((System.nanoTime() - windowAt) / 1_000_000L).coerceIn(0L, 86_400_000L)
        }
    }

    @Synchronized
    fun observe(line: String) {
        if (line.startsWith("M80Wine ")) slots.observe(line)
        when {
            line.contains("virtual_alloc_first_teb") && line.contains("c0000018", true) -> {
                sharedData = true
                if (handedOff) afterRequestConflict = true
            }
            line.contains("Couldn\'t start services.exe: error 1359", true) -> servicesFailed = true
            line.contains("Failed to open service manager", true) -> serviceManager = true
            line.contains("failed to open RPC handle, error 1722", true) -> rpcFailed = true
            line.contains("VK_ERROR_SURFACE_LOST_KHR") -> surfaceLost = true
            line.contains("VK_ERROR_OUT_OF_DEVICE_MEMORY") || line.contains("VK_ERROR_OUT_OF_HOST_MEMORY") -> allocationFail = true
            line.contains("DXGI_ERROR_DEVICE_REMOVED") || line.contains("DXGI_ERROR_DEVICE_HUNG") -> dxvkLost = true
            line.contains("Unhandled exception", true) || line.contains("Unhandled page fault", true) -> unhandled = true
            line.contains("Failed to create", true) && ("D3D11" in line || "Dxvk" in line || "swapchain" in line) -> d3dFail = true
            line.contains("dxvk.tearFree = True", ignoreCase = true) -> tearFree = true
            line.contains("dxgi.syncInterval = 1") -> syncRequest = true
            line.contains("vk_default_alloc") && line.contains("MAX_ALIGN") -> alignment = true
            line.contains("err:vulkan:vkDestroySwapchainKHR Exception 0xc0000005 in Unix call.", true) -> swapFault = true
            line.contains("VK_ERROR_DEVICE_LOST") -> deviceLost = true
            line.contains("Using feature level D3D_FEATURE_LEVEL_11_0") -> d3d = true
            line.contains("Actual swap chain") -> {
                chain = true
                chains++
            }
            line.contains("Present mode:") -> {
                dynamic = when {
                    line.contains("(dynamic: yes)") -> true
                    line.contains("(dynamic: no)") -> false
                    else -> null
                }
                mode = when {
                    line.contains("VK_PRESENT_MODE_FIFO_KHR") -> "FIFO"
                    line.contains("VK_PRESENT_MODE_MAILBOX_KHR") -> "Mailbox"
                    line.contains("VK_PRESENT_MODE_IMMEDIATE_KHR") -> "Immediate"
                    line.contains("VK_PRESENT_MODE_FIFO_RELAXED_KHR") -> "FIFO relaxed"
                    else -> null
                }
            }
        }
        if (firstFailure == null && (handedOff || displayTest)) {
            firstFailure = when {
                deviceLost -> "device lost"
                dxvkLost -> "DXGI device"
                surfaceLost -> "surface lost"
                allocationFail -> "allocation"
                d3dFail -> "create"
                unhandled -> "unhandled"
                else -> null
            }
        }
    }

    /** A failed child may precede successful rendering. Never call that a failure of the whole game. */
    @Synchronized
    fun summary(guestStatus: Int?): String? {
        val fields = buildList {
            slots.summary()?.let(::add)
            registryState?.let { add("REG scratch ${it.name}") }
            if (monitored) add("Wine startup monitored")
            if (restarts > 0) add("Wine pre-login restarts $restarts")
            if (page) add("browser opened")
            if (handedOff) add("game launch requested")
            if (afterRequestConflict) add("Wine address conflict after request")
            if (syncRequest) add("DXVK config sync 1")
            if (tearFree) add("DXVK config tearFree")
            if (d3d) add("D3D11")
            if (chain) add("swapchain")
            mode?.let { add("DXVK $it") }
            if (mode != null) dynamic?.let { add(if (it) "dynamic present on" else "dynamic present off") }
            if (chains > 1) add("swapchain count $chains")
            if (window) add(if (displayTest) "test window mapped" else "game window mapped")
            if (content) add(if (displayTest) "test window updated" else "game window updated")
            lifetime?.let { add("first window ms $it") }
            if (servicesFailed) add("services start 1359")
            if (serviceManager) add("service manager unavailable")
            if (rpcFailed) add("RPC 1722")
            if (allocationFail) add("Vulkan out of memory")
            if (dxvkLost) add("DXGI device error")
            if (unhandled) add("unhandled exception")
            if (d3dFail) add("graphics creation failed")
            firstFailure?.let { add("first error $it") }
            frames.summary(displayTest)?.let(::add)
            if (displayTest) add(displayResult ?: "RGB no exit")
            lab?.describe()?.let(::add)
            if (!displayTest) helperResult?.let(::add)
            if (!displayTest) logResult?.let(::add)
            if (surfaceLost) add("VK_ERROR_SURFACE_LOST_KHR")
            if (sharedData && !page && !handedOff && !window && !chain && !d3d && guestStatus == 1) add("Wine shared data 0xC0000018")
            if (alignment) add("vk_default_alloc MAX_ALIGN")
            if (deviceLost) add("VK_ERROR_DEVICE_LOST")
            if (swapFault) add("vkDestroySwapchainKHR exception 0xC0000005")
        }
        return fields.takeIf { it.isNotEmpty() }?.joinToString(", ")
    }
}
