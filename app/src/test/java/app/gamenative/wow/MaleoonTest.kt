package app.gamenative.wow

import app.gamenative.ui.screen.wow.DXVK_CACHED
import app.gamenative.ui.screen.wow.DXVK_PATCHED
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.ui.screen.wow.dxwrapperConfig
import com.winlator.core.KeyValueSet
import com.winlator.core.envvars.EnvVars
import java.io.File
import java.nio.file.Files
import java.security.MessageDigest
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class MaleoonTest {
    @get:Rule val temp = TemporaryFolder()
    private val gpu = GpuProfile.forRenderer("Maleoon 910", 36)

    @Test fun matchesTheFamilyAndHostTogether() {
        for (renderer in listOf("Maleoon 910", "Maleoon 920", "Wrapper(Maleoon 930)", "maleoon 955A")) {
            val device = GpuProfile.forRenderer(renderer, 36)
            assertTrue(Maleoon.matches(device, "HUAWEI", "", 36, ""))
            assertTrue(Maleoon.matches(device, "", "Huawei", 36, ""))
            assertTrue(Maleoon.matches(device, "other", "", 35, "OpenHarmony-7"))
            assertTrue(Maleoon.matches(device, "other", "", 35, "HarmonyOS 7"))
            assertFalse(Maleoon.matches(device, "other", "", 36, ""))
            assertFalse(Maleoon.matches(device, "Huawei", "", 35, ""))
            assertFalse(device.supported)
        }
        for (name in listOf("Unknown", "Maleoon", "NotMaleoon 910", "Mali-G78", "Adreno 740", "PowerVR", "Maleoon 910fake")) {
            assertFalse(name, Maleoon.matches(GpuProfile.forRenderer(name, 36), "HUAWEI", "", 36, "HarmonyOS 7"))
        }
        assertFalse(Maleoon.matches(gpu.copy(driver = "Other"), "Huawei", "", 36, "OHOS"))
    }

    private fun plan(profile: Maleoon?, wrapper: GraphicsWrapper = GraphicsWrapper.AUTO) =
        planGraphics(temp.root, gpu.copy(maleoon = profile), null, wrapper, emptyMap(), "Huawei", 2048)

    @Test fun onlyThe12DriverGetsTranslationAndSynchronizedPresentation() {
        val plan = plan(Maleoon.forVersion("1.2.309"))
        val config = KeyValueSet(plan.config)
        val env = EnvVars(plan.env)
        assertEquals(GraphicsDrivers.SYSTEM, plan.driver)
        assertEquals(Maleoon.WRAPPER, plan.wrapper)
        assertEquals(Maleoon.DXVK, plan.dxvk)
        assertTrue(config.getBoolean("maleoonWine"))
        assertEquals("", config.get("bcnEmulationType"))
        assertTrue(config.getBoolean("disablePresentWait"))
        assertEquals("fifo", config.get("presentMode"))
        assertEquals("fifo", env.get("MESA_VK_WSI_PRESENT_MODE"))
        assertEquals("forcesync", env.get("MESA_VK_WSI_DEBUG"))
        assertEquals("DXVK", env.get("WRAPPER_ENGINE_NAME"))
        assertEquals("1.3.0", env.get("WRAPPER_ENGINE_VK_VERSION"))
        assertFalse(env.has("WRAPPER_VK_VERSION"))
        assertFalse(plan.sharesCopies)
        assertEquals("version=" + Maleoon.DXVK + "-1,maxDeviceMemory=2048,syncFrame=1", dxwrapperConfig(plan))
    }

    @Test fun native13KeepsTheRegularDxvkAndNoForcedSync() {
        for (version in listOf("1.3.296", "1.4.321")) {
            val plan = plan(Maleoon.forVersion(version))
            assertEquals(Maleoon.WRAPPER, plan.wrapper)
            assertEquals(DXVK_PATCHED, plan.dxvk)
            assertFalse("WRAPPER_ENGINE" in plan.env || "forcesync" in plan.env)
            assertFalse("bcnEmulationType=compute" in plan.config)
            assertTrue("maleoonWine=1" in plan.config)
            assertEquals("version=" + DXVK_PATCHED + "-1,maxDeviceMemory=2048", dxwrapperConfig(plan))
        }
    }

    @Test fun unknownApiOrAManualWrapperNeverTurnsOnTranslation() {
        val stock = plan(null)
        assertFalse("maleoonWine" in stock.config)
        assertEquals(STANDARD_WRAPPER, stock.wrapper)
        for (version in listOf(null, "", "1.1.309", "1.2", "1.2.3fake", "2.0.0")) {
            val result = plan(Maleoon.forVersion(version))
            assertEquals(stock.wrapper, result.wrapper)
            assertEquals(stock.dxvk, result.dxvk)
            assertEquals(stock.env, result.env)
            assertTrue("maleoonWine=1" in result.config)
        }
        for (manual in listOf(GraphicsWrapper.STANDARD, GraphicsWrapper.GAMENATIVE)) {
            val result = plan(Maleoon.VULKAN_12, manual)
            assertEquals(plan(null, manual).wrapper, result.wrapper)
            assertEquals(DXVK_CACHED, result.dxvk)
            assertEquals(stock.env, result.env)
            assertFalse("syncFrame=1" in result.config)
        }
        assertEquals(STANDARD_WRAPPER, resolveWrapper(gpu.copy(maleoon = Maleoon.VULKAN_12, driver = "Other"), GraphicsWrapper.AUTO))
    }

    @Test fun bundledArtifactsHaveTheVerifiedDigests() {
        val files = mapOf(
            "wine-maleoon" to "0eb9e0611cc9999f9542d8327f4eaf8fc86ecf60d2c3f63faf5811dbcd8548a6",
            "bundled_components/" + WrapperArchive.MALEOON.asset to "7a8c33890aa877c12ca0f77894e9bf8def910aa5a485b69eb12bd416ffcad6d1",
            "bundled_components/dxvk-" + Maleoon.DXVK + ".wcp" to "bb72d436d42667edd8d06a4cc6768ff67bcfbd07edc97905da0f02f4535d53e7",
        )
        for ((asset, expected) in files) {
            val bytes = File("src/china/assets", asset).readBytes()
            assertEquals(expected, MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) })
        }
    }

    @Test fun loaderChecksItsTargetAndIsIdempotent() {
        val files = temp.root.canonicalFile
        val root = File(files, "imagefs_shared/proton/proton-11.0-3-arm64ec")
        val binary = File(root, "lib/wine/aarch64-unix/wine")
        val link = File(root, "bin/wine")
        binary.parentFile!!.mkdirs()
        link.parentFile!!.mkdirs()
        Files.createSymbolicLink(link.toPath(), binary.toPath())
        val recovery = File("src/china/assets/wine-maleoon").readBytes()
        binary.writeText("unknown")
        assertThrows(IllegalStateException::class.java) { MaleoonWine.install(files) { recovery } }
        assertEquals("unknown", binary.readText())
        binary.writeBytes(recovery)
        assertTrue(binary.setExecutable(false, false))
        assertThrows(IllegalStateException::class.java) { MaleoonWine.install(files) { byteArrayOf(0) } }
        MaleoonWine.install(files) { recovery }
        assertTrue(link.canExecute())
        MaleoonWine.install(files) { error("already installed") }
        assertArrayEquals(recovery, link.readBytes())
        Files.delete(link.toPath())
        link.writeText("another loader")
        assertThrows(IllegalStateException::class.java) { MaleoonWine.install(files) { recovery } }
        assertEquals("another loader", link.readText())
    }
}
