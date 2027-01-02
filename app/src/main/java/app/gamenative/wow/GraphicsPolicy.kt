package app.gamenative.wow

import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.ADRENO_8XX_DRIVER
import app.gamenative.ui.screen.wow.DXVK_CACHED
import app.gamenative.ui.screen.wow.DXVK_LAB
import app.gamenative.ui.screen.wow.DXVK_PATCHED
import app.gamenative.ui.screen.wow.DXVK_STANDARD
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.ui.screen.wow.graphicsDriverConfig
import app.gamenative.ui.screen.wow.graphicsEnvironment
import java.io.File
import org.json.JSONObject

/** The Vulkan wrapper the game's DXVK talks to. Automatic picks per GPU, see [resolveWrapper]. */
enum class GraphicsWrapper {
    AUTO, STANDARD, GAMENATIVE,

    /** GameNative's build of 27 December 2026, to try before it replaces [GAMENATIVE]. Its archive is only in Dev builds. */
    GAMENATIVE_NEXT;

    companion object {
        fun choices(dev: Boolean = BuildConfig.DEV) = if (dev) entries else entries - GAMENATIVE_NEXT
    }
}

internal const val STANDARD_WRAPPER = "Wrapper"
internal const val GAMENATIVE_WRAPPER = "wrapper-gamenative"
internal const val GAMENATIVE_NEXT_WRAPPER = "wrapper-gamenative-20261227.1"

/** GameNative builds take the same settings. */
internal fun isGameNativeWrapper(id: String) = id.equals(GAMENATIVE_WRAPPER, true) || id.equals(GAMENATIVE_NEXT_WRAPPER, true) || id.equals(Maleoon.WRAPPER, true)

// Labels of non-Adreno, non-Mali profiles are the GL renderer string, see GpuProfile.forRenderer.
private val GAMENATIVE_VENDORS = Regex("""\b(Xclipse|PowerVR)\b""", RegexOption.IGNORE_CASE)

/** Adreno keeps the standard wrapper; Mali, Immortalis, Xclipse and PowerVR get GameNative's; anything unknown stays standard. */
internal fun resolveWrapper(gpu: GpuProfile, choice: GraphicsWrapper): String = when (choice) {
    GraphicsWrapper.STANDARD -> STANDARD_WRAPPER
    GraphicsWrapper.GAMENATIVE -> GAMENATIVE_WRAPPER
    GraphicsWrapper.GAMENATIVE_NEXT -> GAMENATIVE_NEXT_WRAPPER
    GraphicsWrapper.AUTO -> when {
        gpu.driver == GraphicsDrivers.SYSTEM && gpu.maleoon != null && gpu.maleoon != Maleoon.WINE_ONLY -> Maleoon.WRAPPER
        !gpu.isAdreno && (gpu.isMali || gpu.isPowerVr || GAMENATIVE_VENDORS.containsMatchIn(gpu.label)) -> GAMENATIVE_WRAPPER
        else -> STANDARD_WRAPPER
    }
}

/**
 * PowerVR (Pixel 10 and 11) can't show the world on the standard DXVK. [choice] is a saved [GraphicsOption.DXVK] value; null is
 * Automatic. Turnip and PanVK keep compiled shaders themselves, so only the other drivers get the DXVK that does it for them.
 * [sharesCopies] needs the lab build. Only Dev builds also offer it without that, see [dxvkChoices].
 */
internal fun resolveDxvk(gpu: GpuProfile, choice: String?, kind: DriverKind, sharesCopies: Boolean = false): String {
    if (choice == "patched" || (choice != "standard" && gpu.isPowerVr)) return DXVK_PATCHED
    if (choice == "lab" || sharesCopies) return DXVK_LAB

    return if (kind == DriverKind.OTHER) DXVK_CACHED else DXVK_STANDARD
}

/**
 * Where Automatic shares copied buffers ([GraphicsOption.SHARE_COPIES]): the Snapdragon 8 Elite chips it was measured on, with the
 * Turnip V32 Automatic picks there. The 840 was measured with this build, the 830 with the patch it comes from and another Turnip.
 * The other 8xx, the FGfix build, added drivers and every other GPU were never run with it.
 */
internal fun sharesCopiesByDefault(gpu: GpuProfile, driver: String): Boolean =
    (gpu == GpuProfile.ADRENO_830 || gpu == GpuProfile.ADRENO_840) && (driver == ADRENO_8XX_DRIVER || driver == GraphicsDrivers.V32_LAB)

/** The [GraphicsOption.DXVK] values for this GPU and driver. The patched build has only run on PowerVR, and the lab build keeps no pipelines. */
private fun dxvkChoices(gpu: GpuProfile, kind: DriverKind, dev: Boolean): List<String> = when {
    gpu.isPowerVr -> listOf("standard", "patched")
    dev && kind != DriverKind.OTHER -> listOf("lab")
    else -> emptyList()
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
    DXVK("dxvk", "standard", "patched", "lab"),
    SHARE_UPLOADS("share_uploads", "on"),
    SMALL_CHUNKS("small_chunks", "on"),
    MEMORY_HUD("memory_hud", "on"),
    SHARE_COPIES("share_copies", "on", "off"),
    ADAPTIVE_SCHED("adaptive_sched", "on"),
    MAIN_THREAD("main_thread", "on");

    val overrides: List<String> = values.toList()
}

/**
 * The overrides of [option] that work on this device with this driver and wrapper. Anything else stays Automatic.
 * [dev] builds also offer what is only there to be measured. [labPicked] is whether the player picked the lab DXVK, and
 * [sharesByDefault] whether Automatic uses it here to share copied buffers.
 */
internal fun supportedOverrides(
    driversDir: File,
    option: GraphicsOption,
    gpu: GpuProfile,
    driver: String,
    kind: DriverKind,
    wrapper: String,
    manufacturer: String,
    dev: Boolean,
    labPicked: Boolean,
    sharesByDefault: Boolean,
): List<String> {
    val turnip = kind == DriverKind.TURNIP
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
            GraphicsOption.DXVK -> value in dxvkChoices(gpu, kind, dev)
            // Not for a lab DXVK that Automatic picked: a switch left on without effect would start to work.
            GraphicsOption.SHARE_UPLOADS, GraphicsOption.SMALL_CHUNKS -> labPicked
            GraphicsOption.MEMORY_HUD -> dev
            GraphicsOption.MAIN_THREAD -> dev
            GraphicsOption.ADAPTIVE_SCHED -> dev && driver == GraphicsDrivers.V32_LAB
            GraphicsOption.SHARE_COPIES -> sharesByDefault || labPicked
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
) {
    val sharesCopies get() = isSet(SHARE_COPIES_ENV)

    fun isSet(variable: String) = "$variable=1" in env.split(" ")
}

internal const val SHARE_COPIES_ENV = "DXVK_SHARE_COPIES"
internal const val ADAPTIVE_SCHED_ENV = "TU_SCHED_ADAPTIVE"

/** One log line: which speed settings this launch has, and why. [saved] and [chosenDriver] are the player's choices, used or not. */
internal fun speedReport(plan: GraphicsPlan, saved: Map<GraphicsOption, String>, chosenDriver: String?): String {
    fun why(option: GraphicsOption, offered: Boolean) = when {
        option in plan.overrides -> "player's choice"
        option in saved || !offered -> "not supported"
        else -> "default"
    }
    val driver = when (chosenDriver) {
        null -> "default"
        plan.driver -> "player's choice"
        else -> "not supported"
    }
    val switches = listOf(
        GraphicsOption.SHARE_COPIES to SHARE_COPIES_ENV,
        GraphicsOption.ADAPTIVE_SCHED to ADAPTIVE_SCHED_ENV,
        GraphicsOption.MAIN_THREAD to MainThreadCores.ENV,
    ).joinToString("") { (option, variable) ->
        ", ${option.key}=${if (plan.isSet(variable)) "on" else "off"} (${why(option, !plan.choices[option].isNullOrEmpty())})"
    }
    return "speed settings: driver=${plan.driver} ($driver), dxvk=${plan.dxvk} (${why(GraphicsOption.DXVK, offered = true)})$switches"
}

/**
 * Builds the plan without Android state, see [resolveGraphics]. [gpu] is the detected profile, before any driver choice.
 * [ramCapMb] is the default memory limit for this phone's RAM, 0 for none. [canShareCopies] is false when the DXVK for it
 * couldn't be unpacked.
 */
internal fun planGraphics(
    driversDir: File,
    gpu: GpuProfile,
    driver: String?,
    wrapper: GraphicsWrapper,
    saved: Map<GraphicsOption, String>,
    manufacturer: String,
    ramCapMb: Int = 0,
    dev: Boolean = BuildConfig.DEV,
    canShareCopies: Boolean = true,
): GraphicsPlan {
    val selected = GraphicsDrivers.applyTo(driversDir, gpu, driver)
    val metadata = runCatching { JSONObject(File(driversDir, "${selected.driver}/meta.json").readText()) }.getOrNull()
    val kind = driverKind(selected, metadata)
    val wrapperId = resolveWrapper(selected, wrapper)
    val dxvkPick = saved[GraphicsOption.DXVK]?.takeIf { it in dxvkChoices(gpu, kind, dev) }
    val labPicked = dxvkPick == "lab"
    val sharesByDefault = canShareCopies && sharesCopiesByDefault(gpu, selected.driver)
    val sharesCopies = when (saved[GraphicsOption.SHARE_COPIES]) {
        "off" -> false
        "on" -> sharesByDefault || labPicked
        else -> sharesByDefault
    }
    val dxvk = when {
        wrapperId != Maleoon.WRAPPER -> resolveDxvk(selected, dxvkPick, kind, sharesCopies)
        selected.maleoon == Maleoon.VULKAN_12 -> Maleoon.DXVK
        else -> DXVK_PATCHED
    }
    val choices = GraphicsOption.entries.associateWith {
        supportedOverrides(driversDir, it, gpu, selected.driver, kind, wrapperId, manufacturer, dev, labPicked, sharesByDefault)
    }
    val (used, unused) = saved.entries.partition { (option, value) -> value in choices.getValue(option) }
    val overrides = used.associate { it.key to it.value }
    fun label(entries: List<Map.Entry<GraphicsOption, String>>) =
        entries.sortedBy { it.key }.joinToString(",") { "${it.key.key}:${it.value}" }.ifEmpty { "none" }
    return GraphicsPlan(
        driver = selected.driver,
        wrapper = wrapperId,
        dxvk = dxvk,
        env = graphicsEnvironment(selected, manufacturer, if (sharesCopies) overrides + (GraphicsOption.SHARE_COPIES to "on") else overrides, kind, dxvk == Maleoon.DXVK),
        config = graphicsDriverConfig(selected, wrapper, overrides, ramCapMb),
        summary = "driver=${selected.driver} kind=$kind wrapper=$wrapperId dxvk=$dxvk overrides=${label(used)} unused=${label(unused)}",
        choices = choices,
        overrides = overrides,
        kind = kind,
    )
}
