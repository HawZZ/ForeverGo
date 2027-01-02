package app.gamenative.wow

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.ui.screen.wow.GpuProfile
import app.gamenative.wow.M80Runtime.Config
import app.gamenative.wow.M80Runtime.Entry
import app.gamenative.wow.M80Runtime.Send
import app.gamenative.wow.debug.M80LabTrace
import com.winlator.core.envvars.EnvVars
import java.io.File
import java.nio.file.Files
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config as AndroidTestConfig

@RunWith(RobolectricTestRunner::class)
@AndroidTestConfig(sdk = [34])
class M80RuntimeTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val gpu = GpuProfile.forRenderer("Maleoon 920", 36, "hisilicon kirin")

    private fun installedWine(): File {
        val root = File(context.filesDir.canonicalFile, "imagefs_shared/proton/proton-11.0-3-arm64ec")
        val real = File(root, "lib/wine/aarch64-unix/wine")
        real.parentFile!!.mkdirs()
        context.assets.open("M80WineStock").use { real.writeBytes(it.readBytes()) }
        real.setExecutable(true, true)
        val bin = File(root, "bin/wine")
        bin.parentFile!!.mkdirs()
        Files.createSymbolicLink(bin.toPath(), File("../lib/wine/aarch64-unix/wine").toPath())
        return real
    }

    @Test fun restoreStockAndRunIsolatedProbesWithoutTouchingIt() {
        val target = installedWine()
        val stock = target.readBytes()
        val config = Config(Entry.RECOVER, Send.SAFE)
        M80Runtime.choose(context, config)
        assertEquals(config, M80Runtime.prepare(context, gpu))
        assertEquals(M80Runtime.SAFE, M80Runtime.known(target))
        val env = EnvVars("M80_WINE_ROUND=3")
        config.apply(context, env)
        assertEquals("recover", env.get("M80_WINE_START"))
        assertEquals("safe", env.get("M80_WINDOW_MODE"))
        assertEquals(target.absolutePath, env.get("M80_WINE_ENTRY"))
        assertFalse(env.has("M80_WINE_ROUND"))
        val (control, alternate) = M80Runtime.probes(context)
        assertArrayEquals(stock, control.readBytes())
        assertArrayEquals(target.readBytes(), alternate.readBytes())
        assertNotEquals(target, alternate)
        M80Runtime.choose(context, Config())
        M80Runtime.prepare(context, gpu).apply(context, env)
        assertFalse(env.has("M80_WINE_ENTRY"))
        assertFalse(env.has("M80_WINDOW_MODE"))
        assertArrayEquals(stock, target.readBytes())
        assertEquals(target, M80Runtime.target(M80Runtime.root(context)))
    }

    @Test fun alteredOrUnknownWineMustNotBeReplaced() {
        val target = installedWine()
        target.writeText("foreign build")
        M80Runtime.choose(context, Config(Entry.RESERVE, Send.TILED))
        assertTrue(runCatching { M80Runtime.prepare(context, gpu) }.isFailure)
        assertEquals("foreign build", target.readText())
    }

    @Test fun rejectLinksOutsideTheExpectedTree() {
        val target = installedWine()
        val stock = target.readBytes()
        val other = File(context.filesDir.canonicalFile, "elsewhere")
        assertTrue(target.renameTo(other))
        Files.createSymbolicLink(target.toPath(), other.toPath())
        M80Runtime.choose(context, Config(Entry.RECOVER))
        assertTrue(runCatching { M80Runtime.prepare(context, gpu) }.isFailure)
        assertEquals(M80Runtime.STOCK, M80Runtime.known(other))
        assertArrayEquals(stock, other.readBytes())
        assertTrue(Files.isSymbolicLink(target.toPath()))
    }

    @Test fun originalIsDefaultAndUnsupportedGpuDoesNotInstallAnything() {
        assertEquals(Config(), M80Runtime.choices(context))
        M80Runtime.choose(context, Config(Entry.RESERVE, Send.DIRECT))
        assertEquals(Config(), M80Runtime.prepare(context, GpuProfile.ADRENO_740))
        assertFalse(File(context.filesDir, "imagefs_shared/proton").exists())
    }

    @Test fun onlyTheChosenWrapperAndOfflineControlUseTheLocalLibrary() {
        val config = Config(Entry.RECOVER, Send.TRACE)
        assertEquals(Send.AUTO, config.forPlan(GAMENATIVE_NEXT_WRAPPER, false).send)
        assertEquals(Send.TRACE, config.forPlan(GAMENATIVE_NEXT_WRAPPER, true).send)
        assertEquals(Send.AUTO, config.copy(send = Send.SAFE).forPlan(STANDARD_WRAPPER, true).send)
        assertEquals(WrapperArchive.M80_LOCAL, config.archive(WrapperArchive.GAMENATIVE_NEXT))
        assertEquals(WrapperArchive.GAMENATIVE, config.archive(WrapperArchive.GAMENATIVE))
        assertNull(config.archive(null))
        assertEquals(WrapperArchive.GAMENATIVE_NEXT, Config().archive(WrapperArchive.GAMENATIVE_NEXT))
    }

    @Test fun flagsRoundTripAndDoNotAcceptArbitraryValues() {
        for (entry in Entry.entries) for (send in Send.entries) {
            val config = Config(entry, send)
            assertEquals(config, M80Runtime.parse(config.flags()))
        }
        assertEquals(Config(), M80Runtime.parse(listOf("m80_entry:xyz", "m80_x11:trap")))
        assertEquals(Config(), M80Runtime.parse(listOf("m80_entry:reserve", "m80_entry:recover")))
        assertEquals(Config(), M80Runtime.parse(listOf("m80_x11:direct", "m80_x11:direct")))
    }

    @Test fun displayChangesAreScopedAndRetainSyncIfEnabled() {
        val env = EnvVars("MESA_VK_WSI_DEBUG=forcesync MESA_VK_WSI_PRESENT_MODE=mailbox")
        Config(send = Send.SAFE).apply(context, env)
        assertEquals("forcesync", env.get("MESA_VK_WSI_DEBUG"))
        assertEquals("mailbox", env.get("MESA_VK_WSI_PRESENT_MODE"))
        Config(send = Send.DIRECT).apply(context, env)
        assertEquals("sw,noshm,buffer,forcesync", env.get("MESA_VK_WSI_DEBUG"))
        assertFalse(env.has("MESA_VK_WSI_PRESENT_MODE"))
        assertEquals("1", env.get("WRAPPER_DISABLE_PRESENT_WAIT"))
        val tiled = EnvVars()
        Config(send = Send.TILED).apply(context, tiled)
        assertEquals("tiled", tiled.get("M80_WINDOW_MODE"))
        assertFalse(tiled.has("WRAPPER_DISABLE_PRESENT_WAIT"))
        assertFalse(tiled.has("MESA_VK_WSI_DEBUG"))
        val fresh = EnvVars()
        Config().apply(context, fresh)
        assertFalse(fresh.has("MESA_VK_WSI_DEBUG"))
    }

    @Test fun directDoesNotBlockOnAnEventAbsentFromTheXPutImagePath() {
        val env = EnvVars("WRAPPER_DISABLE_PRESENT_WAIT=0 MESA_VK_WSI_PRESENT_MODE=fifo WINEESYNC=1")
        Config(send = Send.DIRECT).apply(context, env)
        assertEquals("sw,noshm,buffer", env.get("MESA_VK_WSI_DEBUG"))
        assertEquals("1", env.get("WRAPPER_DISABLE_PRESENT_WAIT"))
        assertEquals("1", env.get("WINEESYNC"))
        assertFalse(env.has("MESA_VK_WSI_PRESENT_MODE"))
    }

    @Test fun fixedMarkersRejectArbitraryLinesAndCountRealEndsOnly() {
        val events = M80StartEvents()
        events.observe("M80Wine slot occupied outside")
        assertNull(events.summary())
        listOf("slot occupied", "same entry", "slot reserved").forEach { events.observe("M80Wine $it") }
        assertEquals("Wine slots 1/1/1/0/0", events.summary())
        val trace = M80LabTrace()
        for (stage in listOf(101, 102, 110, 133, 133, 190, 199, 101, 112, 126)) trace.observe("M80WSI $stage")
        trace.observe("M80WSI 199 extra")
        trace.observe("M80WSI 298")
        assertTrue(trace.describe().contains("WSI release 2/1 images 2 last 190/199/101/112/126"))
        assertFalse(trace.describe().contains("extra"))
    }
}
