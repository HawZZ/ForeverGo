package app.gamenative.wow

import android.content.Context
import android.os.Build
import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.GpuProfile
import com.winlator.core.GPUInformation

/** The host can advertise Vulkan 1.1 to Android while its system driver exposes 1.2 or newer. */
internal enum class Maleoon {
    WINE_ONLY, VULKAN_12, VULKAN_13_PLUS;

    companion object {
        const val WRAPPER = "wrapper-gamenative-maleoon"
        const val DXVK = "2.6.2-wow-aarch64-maleoon1"
        private val renderer = Regex("""\bMaleoon\s+\d{3,4}[A-Z]?\b""", RegexOption.IGNORE_CASE)
        private val harmony = Regex("""\b(?:OpenHarmony|HarmonyOS|OHOS)\b""", RegexOption.IGNORE_CASE)
        private val version = Regex("""1\.(\d{1,2})\.\d{1,4}""")

        // Some HarmonyOS guests expose only the Huawei vendor and Android 16+. No device model list.
        fun matches(gpu: GpuProfile, manufacturer: String, brand: String, api: Int, os: String): Boolean {
            if (gpu.driver != GraphicsDrivers.SYSTEM || gpu.supported || gpu.isMali || gpu.isPowerVr ||
                !renderer.containsMatchIn(gpu.label)
            ) return false
            val huawei = manufacturer.equals("HUAWEI", true) || brand.equals("HUAWEI", true)
            return harmony.containsMatchIn(os) || (huawei && api >= 36)
        }

        fun forVersion(vk: String?) = when (version.matchEntire(vk.orEmpty())?.groupValues?.get(1)?.toIntOrNull()) {
            2 -> VULKAN_12
            in 3..99 -> VULKAN_13_PLUS
            else -> WINE_ONLY
        }

        private var detected: Maleoon? = null

        @Synchronized
        fun detect(context: Context, gpu: GpuProfile): GpuProfile {
            if (!BuildConfig.CHINA || !BuildConfig.MODERN_ANDROID ||
                !matches(gpu, Build.MANUFACTURER.orEmpty(), Build.BRAND.orEmpty(), Build.VERSION.SDK_INT,
                    listOf(Build.DISPLAY, Build.VERSION.BASE_OS, Build.VERSION.INCREMENTAL).joinToString(" "))
            ) return gpu
            // Do not persist the result across driver or OS updates.
            val profile = detected ?: forVersion(runCatching {
                GPUInformation.getVulkanVersion(null, context.applicationContext)
            }.getOrNull()).also { detected = it }
            return gpu.copy(maleoon = profile)
        }
    }
}
