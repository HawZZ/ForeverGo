package app.gamenative.wow

import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.DXVK_CACHED
import app.gamenative.ui.screen.wow.DXVK_STANDARD
import app.gamenative.ui.screen.wow.DXVK_PATCHED
import app.gamenative.utils.AppUpdater
import com.winlator.core.KeyValueSet
import com.winlator.core.envvars.EnvVars
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.ui.screen.wow.dxwrapperConfig
import app.gamenative.ui.screen.wow.renderSize
import app.gamenative.wow.product.RenderSize
import org.junit.Assert.*
import org.junit.Test
import org.junit.Rule
import org.junit.rules.TemporaryFolder

/** CN 268 launcher policy for the observed Mate 80, without starting a GPU or a game. */
class Mate80ProfileTest {
    @get:Rule val root = TemporaryFolder()
    private val gpu = GpuProfile.forRenderer("Maleoon 920", 36, "hisilicon kirin")
    private fun plan(which: GraphicsWrapper, values: Map<GraphicsOption, String> = emptyMap()) =
        planGraphics(root.root, gpu, null, which, values, "HUAWEI", GpuProfile.ramMemoryCapMb(12_200_000_000L))

    @Test fun localPackageIsNotAnUpdateOrDeveloperBuild() {
        assertEquals(26812, BuildConfig.VERSION_CODE)
        assertEquals("app.wowforeverytouch.m80", BuildConfig.APPLICATION_ID)
        assertNotEquals(BuildConfig.APPLICATION_ID, BuildConfig.NEW_PACKAGE)
        assertTrue(AppUpdater.isTestBuild())
        assertFalse(BuildConfig.DEV)
        assertFalse(gpu.supported)
        assertFalse(canUseTurnip(gpu))
        assertFalse(canUsePanVk(gpu))
    }

    @Test fun choiceSurvivesDecoding() {
        assertTrue(GraphicsWrapper.choices().contains(GraphicsWrapper.GAMENATIVE_NEXT))
        assertEquals(GraphicsWrapper.GAMENATIVE_NEXT, WrapperSettings.decode("GAMENATIVE_NEXT"))
        val options = mapOf(GraphicsOption.M80_SYNC to "off", GraphicsOption.M80_BCN to "wrapper", GraphicsOption.DXVK to "standard")
        assertEquals(options, GraphicsTuning.decode(GraphicsTuning.encode(options)))
        assertTrue(GraphicsTuning.decode("m80_sync=unknown;m80_bcn=none").isEmpty())
    }

    @Test fun automaticPicksOnlyVerifiedAssetsAndTheSystemDriver() {
        val auto = plan(GraphicsWrapper.AUTO)
        assertEquals(GAMENATIVE_NEXT_WRAPPER, auto.wrapper)
        assertEquals(GraphicsDrivers.SYSTEM, auto.driver)
        assertEquals(DXVK_CACHED, auto.dxvk)
        assertEquals(WrapperArchive.GAMENATIVE_NEXT, WrapperArchive.forSelection(auto.wrapper))
        assertEquals(listOf("standard", "patched"), auto.choices[GraphicsOption.DXVK])
        assertEquals("fifo", EnvVars(auto.env).get("MESA_VK_WSI_PRESENT_MODE"))
        assertEquals("forcesync", EnvVars(auto.env).get("MESA_VK_WSI_DEBUG"))
        assertEquals("1", KeyValueSet(auto.config).get("disablePresentWait"))
        assertEquals("fifo", KeyValueSet(auto.config).get("presentMode"))
        assertEquals("1", KeyValueSet(dxwrapperConfig(auto)).get("m80Vsync"))
        assertEquals("compute", KeyValueSet(auto.config).get("bcnEmulationType"))
        assertTrue(auto.summary.contains("m80Sync=true"))
    }

    @Test fun pathsCanBeIsolatedAndClearedIndependently() {
        val transfer = GraphicsOption.M80_TRANSFER
        val mapping = GraphicsOption.M80_MAP
        val knobs = mapOf(
            "blit" to "WRAPPER_BLIT=1",
            "release" to "WRAPPER_AHB_OWNERSHIP_RELEASE=true",
            "bgra" to "WRAPPER_EMULATE_BGRA8=1",
            "swap" to "WRAPPER_BYPASS_SWAPCHAIN_PLACED=1",
            "plain" to "WRAPPER_DISABLE_PLACED=1",
        )
        for (tx in listOf(null) + transfer.overrides) for (mem in listOf(null) + mapping.overrides) {
            val values = buildMap {
                if (tx != null) put(transfer, tx)
                if (mem != null) put(mapping, mem)
            }
            val p = plan(GraphicsWrapper.AUTO, values)
            val other = plan(GraphicsWrapper.STANDARD, values)
            val reset = plan(GraphicsWrapper.AUTO)
            for ((key, param) in knobs) {
                assertEquals(key == tx || key == mem, param in p.env.split(" "))
                assertFalse(param in other.env)
                assertFalse(param in reset.env)
            }
            assertEquals(values, GraphicsTuning.decode(GraphicsTuning.encode(values)))
            assertEquals(reset.dxvk, p.dxvk)
            assertEquals(reset.config, p.config)
        }
        assertTrue(plan(GraphicsWrapper.AUTO, mapOf(mapping to "bad")).overrides.isEmpty())
    }

    @Test fun fixedPresentPathIsOnlyExplicitAndReversible() {
        val fixed = mapOf(GraphicsOption.M80_SYNC to "fixed")
        val p = plan(GraphicsWrapper.AUTO, fixed)
        assertEquals(fixed, GraphicsTuning.decode(GraphicsTuning.encode(fixed)))
        assertEquals("VK_EXT_swapchain_maintenance1", KeyValueSet(p.config).get("blacklistedExtensions"))
        assertEquals("fifo", KeyValueSet(p.config).get("presentMode"))
        assertEquals("1", KeyValueSet(dxwrapperConfig(p)).get("m80Vsync"))
        assertFalse(plan(GraphicsWrapper.AUTO).config.contains("blacklistedExtensions"))
        assertFalse(plan(GraphicsWrapper.STANDARD, fixed).config.contains("blacklistedExtensions"))
        assertFalse(plan(GraphicsWrapper.AUTO, mapOf(GraphicsOption.M80_SYNC to "on")).config.contains("blacklistedExtensions"))
    }

    @Test fun syncCanBeTurnedOffWithoutChangingTheWrapper() {
        val off = plan(GraphicsWrapper.GAMENATIVE_NEXT, mapOf(GraphicsOption.M80_SYNC to "off"))
        assertEquals(GAMENATIVE_NEXT_WRAPPER, off.wrapper)
        assertEquals("mailbox", EnvVars(off.env).get("MESA_VK_WSI_PRESENT_MODE"))
        assertFalse(off.env.contains("forcesync"))
        assertFalse(off.config.contains("syncFrame="))
        assertFalse(off.config.contains("disablePresentWait="))
        assertFalse(dxwrapperConfig(off).contains("m80Vsync"))
        assertEquals(DXVK_CACHED, off.dxvk)
        assertEquals("compute", KeyValueSet(off.config).get("bcnEmulationType"))
    }

    @Test fun oldWrapperRemainsAnIndependentControl() {
        val old = plan(GraphicsWrapper.GAMENATIVE)
        val on = plan(GraphicsWrapper.GAMENATIVE, mapOf(GraphicsOption.M80_SYNC to "on"))
        assertEquals(GAMENATIVE_WRAPPER, old.wrapper)
        assertEquals(old.wrapper, on.wrapper)
        assertEquals(DXVK_CACHED, old.dxvk)
        assertFalse(old.env.contains("forcesync"))
        assertTrue(on.env.contains("forcesync"))
        assertFalse(old.config.contains("syncFrame="))
        assertEquals("1", KeyValueSet(on.config).get("syncFrame"))
    }

    @Test fun selectingStandardResetsLabFlagsEvenWithSavedOverrides() {
        val values = mapOf(GraphicsOption.M80_SYNC to "on", GraphicsOption.M80_BCN to "wrapper", GraphicsOption.DXVK to "standard")
        val p = plan(GraphicsWrapper.STANDARD, values)
        assertEquals(STANDARD_WRAPPER, p.wrapper)
        assertEquals(DXVK_CACHED, p.dxvk)
        assertTrue(p.overrides.isEmpty())
        assertFalse(p.env.contains("forcesync"))
        assertTrue(p.choices.getValue(GraphicsOption.M80_SYNC).isEmpty())
        assertTrue(p.choices.getValue(GraphicsOption.M80_BCN).isEmpty())
    }

    @Test fun standardDxvkIsIndependentOfTextureConversion() {
        val p = plan(GraphicsWrapper.AUTO)
        val standard = plan(GraphicsWrapper.AUTO, mapOf(GraphicsOption.DXVK to "standard"))
        val bcn = plan(GraphicsWrapper.AUTO, mapOf(GraphicsOption.M80_BCN to "wrapper"))
        assertEquals(DXVK_STANDARD, standard.dxvk)
        assertEquals(p.config, standard.config)
        assertEquals(p.dxvk, bcn.dxvk)
        assertEquals(p.env, bcn.env)
        assertFalse(bcn.config.contains("bcnEmulationType=compute"))
        assertTrue(bcn.config.contains("bcnEmulation=auto"))
        assertFalse(bcn.choices.getValue(GraphicsOption.BCN).contains("none"))
        val newer = plan(GraphicsWrapper.AUTO, mapOf(GraphicsOption.DXVK to "patched"))
        assertEquals(DXVK_PATCHED, newer.dxvk)
        assertFalse(newer.env.contains("IMAGINATION_TILER"))
        assertEquals(p.driver, newer.driver)
        assertEquals(p.wrapper, newer.wrapper)
        assertEquals(DXVK_CACHED, plan(GraphicsWrapper.STANDARD, mapOf(GraphicsOption.DXVK to "patched")).dxvk)
    }

    @Test fun followApplicationOnlyRemovesTheModeOverrideForTheTargetDriver() {
        val opt = mapOf(GraphicsOption.M80_SYNC to "app")
        val follow = plan(GraphicsWrapper.AUTO, opt)
        assertEquals("app", follow.overrides[GraphicsOption.M80_SYNC])
        assertFalse(follow.env.contains("MESA_VK_WSI_PRESENT_MODE"))
        assertFalse(follow.env.contains("forcesync"))
        assertFalse(follow.config.contains("syncFrame"))
        assertFalse(dxwrapperConfig(follow).contains("m80Vsync"))
        assertTrue(plan(GraphicsWrapper.STANDARD, opt).overrides.isEmpty())
        assertTrue(plan(GraphicsWrapper.AUTO).env.contains("MESA_VK_WSI_PRESENT_MODE=fifo"))
    }

    @Test fun otherRenderersNeverAcquireM80Defaults() {
        for (name in listOf("Maleoon 9200", "Maleoon 910", "SwiftShader", "Unknown", "Mali-G78", "Adreno (TM) 740")) {
            val other = GpuProfile.forRenderer(name, 35)
            assertFalse(name, isMaleoon920(other))
            val p = planGraphics(root.root, other, null, GraphicsWrapper.AUTO, mapOf(GraphicsOption.M80_SYNC to "on"), "other")
            assertFalse(name, p.config.contains("syncFrame="))
            assertFalse(name, p.wrapper == GAMENATIVE_NEXT_WRAPPER)
            assertTrue(name, p.choices.getValue(GraphicsOption.M80_BCN).isEmpty())
        }
        assertTrue(isMaleoon920(GpuProfile.forRenderer("Wrapper(Maleoon 920)", 36)))
    }

    @Test fun automaticAnd720pSelectTheSameActualWindow() {
        for (choice in listOf(RenderSize.AUTO, RenderSize.P720)) {
            assertEquals("1428x646", renderSize(choice, gpu.screenSize, 2832, 1280))
        }
    }

    @Test fun memoryCapChangesWrapperParameterOnly() {
        val base = plan(GraphicsWrapper.GAMENATIVE)
        val cap = plan(GraphicsWrapper.GAMENATIVE, mapOf(GraphicsOption.MEMORY to "2048"))
        assertFalse(base.config.contains("maxDeviceMemory="))
        assertTrue(cap.config.contains("maxDeviceMemory=2048"))
        assertEquals(base.env, cap.env)
        assertEquals(dxwrapperConfig(base), dxwrapperConfig(cap))
    }

    @Test fun cacheSwitchesAreIndependentOfTheMemoryCap() {
        val base = plan(GraphicsWrapper.GAMENATIVE)
        val dx = plan(GraphicsWrapper.GAMENATIVE, mapOf(GraphicsOption.SHADER_CACHE to "off"))
        val tx = plan(GraphicsWrapper.GAMENATIVE, mapOf(GraphicsOption.TEXTURE_CACHE to "off"))
        assertTrue(base.env.contains("DXVK_VK_PIPELINE_CACHE=1"))
        assertTrue(base.config.contains("bcnEmulationCache=1"))
        assertFalse(dx.env.contains("DXVK_VK_PIPELINE_CACHE=1"))
        assertEquals(dx.config, base.config)
        assertTrue(tx.config.contains("bcnEmulationCache=0"))
        assertEquals(tx.env, base.env)
        assertEquals(dxwrapperConfig(base), dxwrapperConfig(tx))
    }
}
