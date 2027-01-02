package app.gamenative.wow

import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.DXVK_CACHED
import app.gamenative.ui.screen.wow.DXVK_PATCHED
import app.gamenative.ui.screen.wow.DXVK_STANDARD
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.ui.screen.wow.graphicsDriverConfig
import app.gamenative.ui.screen.wow.graphicsEnvironment
import java.io.File
import org.json.JSONObject

internal val mate80Build get() = BuildConfig.APPLICATION_ID == "app.wowforeverytouch.m80"
private val MALEOON_920 = Regex("""\bMaleoon\s+920\b""", RegexOption.IGNORE_CASE)
internal fun isMaleoon920(gpu: GpuProfile) = mate80Build && MALEOON_920.containsMatchIn(gpu.label)

/** The Vulkan wrapper the game's DXVK talks to. Automatic picks per GPU, see [resolveWrapper]. */
enum class GraphicsWrapper {
    AUTO, STANDARD, GAMENATIVE,

    /** GameNative's build of 27 December 2026, to try before it replaces [GAMENATIVE]. The CN 268 archive is also bundled in the local M80 package. */
    GAMENATIVE_NEXT;

    companion object {
        fun choices(dev: Boolean = BuildConfig.DEV || mate80Build) = if (dev) entries else entries - GAMENATIVE_NEXT
    }
}

internal const val STANDARD_WRAPPER = "Wrapper"
internal const val GAMENATIVE_WRAPPER = "wrapper-gamenative"
internal const val GAMENATIVE_NEXT_WRAPPER = "wrapper-gamenative-20261227.1"

/** Both GameNative builds take the same settings. */
internal fun isGameNativeWrapper(id: String) = id.equals(GAMENATIVE_WRAPPER, true) || id.equals(GAMENATIVE_NEXT_WRAPPER, true)

// Labels of non-Adreno, non-Mali profiles are the GL renderer string, see GpuProfile.forRenderer.
private val GAMENATIVE_VENDORS = Regex("""\b(Xclipse|PowerVR)\b""", RegexOption.IGNORE_CASE)

/** Default to the newer GameNative only on the measured Maleoon 920 system driver. */
internal fun resolveWrapper(gpu: GpuProfile, choice: GraphicsWrapper): String = when (choice) {
    GraphicsWrapper.STANDARD -> STANDARD_WRAPPER
    GraphicsWrapper.GAMENATIVE -> GAMENATIVE_WRAPPER
    GraphicsWrapper.GAMENATIVE_NEXT -> GAMENATIVE_NEXT_WRAPPER
    GraphicsWrapper.AUTO -> when {
        isMaleoon920(gpu) && gpu.driver == GraphicsDrivers.SYSTEM -> GAMENATIVE_NEXT_WRAPPER
        !gpu.isAdreno && (gpu.isMali || gpu.isPowerVr || GAMENATIVE_VENDORS.containsMatchIn(gpu.label)) -> GAMENATIVE_WRAPPER
        else -> STANDARD_WRAPPER
    }
}

/**
 * PowerVR (Pixel 10 and 11) can't show the world on the standard DXVK. [choice] is a saved [GraphicsOption.DXVK] value; null is
 * Automatic. Turnip and PanVK keep compiled shaders themselves, so only the other drivers get the DXVK that does it for them.
 */
internal fun resolveDxvk(gpu: GpuProfile, choice: String?, kind: DriverKind): String {
    if (choice == "standard" && isMaleoon920(gpu) && gpu.driver == GraphicsDrivers.SYSTEM) return DXVK_STANDARD
    if (choice == "patched" || (choice != "standard" && gpu.isPowerVr)) return DXVK_PATCHED

    return if (kind == DriverKind.OTHER) DXVK_CACHED else DXVK_STANDARD
}

/** PanVK only for the Mali models [PanVk.profile] marked supported on Android 12+. */
internal fun canUsePanVk(gpu: GpuProfile): Boolean = gpu.isMali && gpu.supported

/** Turnip, its TU_DEBUG and Samsung's freedreno hint only exist for Adreno. */
internal fun canUseTurnip(gpu: GpuProfile): Boolean = gpu.isAdreno

private val SNAPDRAGON = Regex("""adreno|snapdragon|qualcomm|qcom|\bQTI\b""", RegexOption.IGNORE_CASE)

/**
 * Whether Settings says this phone isn't a Snapdragon. A Snapdragon whose GPU we don't support isn't [GpuProfile.isAdreno]
 * either, so the GPU's name and the [soc] are asked too.
 */
internal fun showsNotSnapdragonNotice(gpu: GpuProfile, soc: String): Boolean =
    !gpu.isAdreno && !SNAPDRAGON.containsMatchIn("${gpu.label} ${gpu.edition} $soc")

/** Which flags a driver understands. Turnip and PanVK are Mesa drivers; OTHER is the device's own or another vendor build. */
internal enum class DriverKind { TURNIP, PANVK, OTHER }

/** The kind of [gpu]'s driver, from its name and, for an added one, its meta.json. */
internal fun driverKind(gpu: GpuProfile, metadata: JSONObject? = null): DriverKind {
    val library = metadata?.optString("libraryName").orEmpty()
    val names = listOf(gpu.driver) + listOf("name", "description").map { metadata?.optString(it).orEmpty() }
    return when {
        gpu.driver == GraphicsDrivers.SYSTEM -> DriverKind.OTHER
        gpu.driver == GraphicsDrivers.PANVK || library == PanVk.LIBRARY -> DriverKind.PANVK
        !canUseTurnip(gpu) -> DriverKind.OTHER
        library.contains("freedreno", true) || metadata?.optString("vendor").equals("Mesa", true) ||
            names.any { it.contains("turnip", true) || TurnipCatalog.isKnown(it) } -> DriverKind.TURNIP
        else -> DriverKind.OTHER
    }
}

private const val VULKAN_1_3 = (1 shl 22) or (3 shl 12)

/**
 * Whether the game would only end in "Unable to find a suitable graphics card": DXVK needs Vulkan 1.3 and [driver], the one the
 * launch will use, is the phone's own with less. [api] is that driver's packed version, 0 when unknown.
 * Turnip and PanVK bring their own Vulkan, and an added driver's is unknown.
 */
internal fun isDriverTooOld(driver: String, api: Int): Boolean = driver == GraphicsDrivers.SYSTEM && api in 1 until VULKAN_1_3

/** Mesa's low-resolution Z pass misrenders on the Gen8 builds, so they always run without it. */
internal fun needsNoLrz(driver: String): Boolean = driver.contains("gen8", true)

/**
 * Settings, Advanced graphics. [overrides] are the values a player can pick over Automatic; an option that isn't
 * in the saved map is Automatic.
 */
internal enum class GraphicsOption(val key: String, vararg values: String) {
    RENDER("render", "sysmem", "gmem"),
    LRZ("lrz", "off"),
    UBWC("ubwc", "off"),
    BCN("bcn", "full", "none"),
    TEXTURE_CACHE("texture_cache", "off"),
    MEMORY("memory", "1024", "1536", "2048", "3072", "4096"),
    SHADER_CACHE("shader_cache", "off"),
    SHADER_HUD("shader_hud", "on"),
    DXVK("dxvk", "standard", "patched"),
    M80_SYNC("m80_sync", "on", "off", "fixed", "app"),
    M80_BCN("m80_bcn", "wrapper"),
    M80_TRANSFER("m80_transfer", "blit", "release", "bgra"),
    M80_MAP("m80_map", "swap", "plain");

    val overrides: List<String> = values.toList()
}

/** The overrides of [option] that work on this device with this driver and wrapper. Anything else stays Automatic. */
internal fun supportedOverrides(
    driversDir: File,
    option: GraphicsOption,
    gpu: GpuProfile,
    driver: String,
    kind: DriverKind,
    wrapper: String,
    manufacturer: String,
): List<String> {
    val turnip = kind == DriverKind.TURNIP
    val m80 = isMaleoon920(gpu) && driver == GraphicsDrivers.SYSTEM && kind == DriverKind.OTHER && isGameNativeWrapper(wrapper)
    return option.overrides.filter { value ->
        when (option) {
            // The 8xx profiles need sysmem, and the launch forces gmem on the 710, 720 and 732. Other chips are unknown.
            GraphicsOption.RENDER -> turnip && TurnipCatalog.supportsRenderModes(driversDir, gpu, driver)
            GraphicsOption.LRZ -> turnip && !needsNoLrz(driver)
            GraphicsOption.UBWC -> turnip && manufacturer.equals("samsung", true)
            // Only Adreno is known to read BC textures itself. Without conversion other GPUs can't show the game.
            GraphicsOption.BCN -> value == "full" || gpu.isAdreno
            GraphicsOption.TEXTURE_CACHE -> isGameNativeWrapper(wrapper)
            GraphicsOption.MEMORY -> gpu.maxDeviceMemory == 0 || value.toInt() < gpu.maxDeviceMemory
            // Mesa's own cache, or DXVK's for the other drivers.
            GraphicsOption.SHADER_CACHE, GraphicsOption.SHADER_HUD -> true
            // Only offer the bundled newer build here as an explicit comparison. Keep auto unchanged.
            GraphicsOption.DXVK -> gpu.isPowerVr || m80
            GraphicsOption.M80_BCN, GraphicsOption.M80_SYNC, GraphicsOption.M80_TRANSFER, GraphicsOption.M80_MAP -> m80
        }
    }
}

/** Everything graphics-related the container gets. Settings shows it and the launch writes it, so they can't disagree. */
internal data class GraphicsPlan(
    val driver: String,
    val wrapper: String,
    val dxvk: String,
    val env: String,
    val config: String,
    val summary: String,
    /** What Advanced can offer for this driver and wrapper. */
    val choices: Map<GraphicsOption, List<String>> = emptyMap(),
    /** The saved overrides that take effect. */
    val overrides: Map<GraphicsOption, String> = emptyMap(),
    val kind: DriverKind = DriverKind.OTHER,
)

/**
 * Builds the plan without Android state, see [resolveGraphics]. [gpu] is the detected profile, before any driver choice.
 * [ramCapMb] is the default memory limit for this phone's RAM, 0 for none.
 */
internal fun planGraphics(
    driversDir: File,
    gpu: GpuProfile,
    driver: String?,
    wrapper: GraphicsWrapper,
    saved: Map<GraphicsOption, String>,
    manufacturer: String,
    ramCapMb: Int = 0,
): GraphicsPlan {
    val selected = GraphicsDrivers.applyTo(driversDir, gpu, driver)
    val metadata = runCatching { JSONObject(File(driversDir, "${selected.driver}/meta.json").readText()) }.getOrNull()
    val kind = driverKind(selected, metadata)
    val wrapperId = resolveWrapper(selected, wrapper)
    val choices = GraphicsOption.entries.associateWith {
        supportedOverrides(driversDir, it, gpu, selected.driver, kind, wrapperId, manufacturer)
    }
    val (used, unused) = saved.entries.partition { (option, value) -> value in choices.getValue(option) }
    val overrides = used.associate { it.key to it.value }
    val dxvk = resolveDxvk(selected, overrides[GraphicsOption.DXVK], kind)
    val m80 = choices.getValue(GraphicsOption.M80_SYNC).isNotEmpty()
    val sync = m80 && when (overrides[GraphicsOption.M80_SYNC]) {
        "on", "fixed" -> true
        "off", "app" -> false
        else -> wrapperId == GAMENATIVE_NEXT_WRAPPER
    }
    val wrapperOnly = overrides[GraphicsOption.M80_BCN] == "wrapper"
    val config = graphicsDriverConfig(selected, wrapper, overrides, ramCapMb)
    // These are stock options of the bundled GameNative wrapper. Never carry them between launches.
    val env = graphicsEnvironment(selected, manufacturer, overrides, kind) + when (overrides[GraphicsOption.M80_TRANSFER]) {
        "blit" -> " WRAPPER_BLIT=1"
        "release" -> " WRAPPER_AHB_OWNERSHIP_RELEASE=true"
        "bgra" -> " WRAPPER_EMULATE_BGRA8=1"
        else -> ""
    } + when (overrides[GraphicsOption.M80_MAP]) {
        "swap" -> " WRAPPER_BYPASS_SWAPCHAIN_PLACED=1"
        "plain" -> " WRAPPER_DISABLE_PLACED=1"
        else -> ""
    }
    // The container environment is applied after the renderer sets the driver flags.
    // Set matching values in both places and rebuild the entire plan on every launch.
    // Request the normal DXVK non-dynamic present path only for this specific manual test.
    val fixed = m80 && overrides[GraphicsOption.M80_SYNC] == "fixed"
    val display = if (sync) ",syncFrame=1,presentMode=fifo,disablePresentWait=1" +
        (if (fixed) ",blacklistedExtensions=VK_EXT_swapchain_maintenance1" else "") else ""
    val report = if (m80) " m80Sync=$sync m80WrapperOnly=$wrapperOnly" else ""
    fun label(entries: List<Map.Entry<GraphicsOption, String>>) =
        entries.sortedBy { it.key }.joinToString(",") { "${it.key.key}:${it.value}" }.ifEmpty { "none" }
    return GraphicsPlan(
        driver = selected.driver,
        wrapper = wrapperId,
        dxvk = dxvk,
        env = if (sync) {
            env.replace("MESA_VK_WSI_PRESENT_MODE=mailbox", "MESA_VK_WSI_PRESENT_MODE=fifo") + " MESA_VK_WSI_DEBUG=forcesync"
        } else if (m80 && overrides[GraphicsOption.M80_SYNC] == "app") {
            env.split(" ").filterNot { it.startsWith("MESA_VK_WSI_PRESENT_MODE=") }.joinToString(" ")
        } else env,
        config = (if (wrapperOnly) config.replace(",bcnEmulationType=compute", "") else config) + display,
        summary = "driver=${selected.driver} kind=$kind wrapper=$wrapperId dxvk=$dxvk overrides=${label(used)} unused=${label(unused)}$report",
        choices = choices,
        overrides = overrides,
        kind = kind,
    )
}
