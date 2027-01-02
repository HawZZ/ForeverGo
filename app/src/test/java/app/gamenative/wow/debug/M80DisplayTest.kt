package app.gamenative.wow.debug

import app.gamenative.R
import app.gamenative.wow.ui.m80StageLabel
import java.io.File
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class M80DisplayTest {
    @get:Rule val folder = TemporaryFolder()
    private val exe = M80Display.COMMAND
    private val game = "G:\\sample\\ExampleARM64.exe"
    private fun image(rgb: Int) = IntArray(M80Frames.WIDTH * M80Frames.HEIGHT) { rgb }
    private fun result(s: String) = M80Display.result(folder.newFile().canonicalFile.apply { writeText(s) })

    @Test fun deadlineIsNeverASuccessAndOnlyReportsThePriorFixedStep() {
        val timed = result("started 00000001\nlabMode 00000000\nresize 00000000\ntimeout 0000001e\n")
        assertTrue(timed.contains("RGB end timeout 0x0000001e"))
        assertTrue(timed.contains("RGB stalled resize 0x00000000"))
        assertFalse(timed.contains("finished"))
        assertEquals("RGB incomplete", result("started 00000001\nunknown 00000000\ntimeout 0000001e\n"))
    }

    @Test fun newModesAreOnlyForAnExplicitOfflineRequest() {
        assertEquals(0, M80Display.mode(listOf("m80_wine:minimal")))
        for (v in 0..3) assertEquals(v, M80Display.mode(listOf(M80Display.OPTION, "m80_lab:$v")))
        for (bad in listOf(listOf(M80Display.OPTION), listOf("m80_lab:1"),
            listOf(M80Display.OPTION, "m80_lab:5"), listOf(M80Display.OPTION,"m80_lab:0","m80_lab:1"))) {
            assertTrue(runCatching { M80Display.mode(bad) }.isFailure)
        }
        assertTrue(runCatching { Mate80Evidence(false, 2) }.isFailure)
        assertTrue(runCatching { Mate80Evidence(true, 4) }.isFailure)
    }

    @Test fun nativeResultsSeparateRenderingAndReleaseAndDropUnknownContent() {
        val h = "started 00000001\nlabMode 00000002\nwinSize 02800140\nvkSize 02800140\nvkFormat 0000002c\nvkCount 00000004\n"
        val shown = h + "vkAcquire 3b9acdeb\nvkPresent 7fffffff\nvkPresent 00000000\nvkDestroy 7fffffff\n"
        val line = result(shown)
        assertTrue(line.contains("mode 2, winSize 640x320, vkSize 640x320"))
        assertTrue(line.contains("VK shown 1 destroyed 0"))
        assertTrue(line.contains("VK suboptimal vkAcquire"))
        assertTrue(line.contains("VK last vkDestroy 0x7fffffff"))
        assertFalse(line.contains("VK error"))
        val closed = result(shown + "vkDestroy 00000000\nvkClose 00000000\nfinished 00000000\n")
        assertTrue(closed.contains("VK shown 1 destroyed 1"))
        assertTrue(result(h + "vkAcquire fffffffc\nvkClose 00000000\n").contains("VK error vkAcquire 0xfffffffc"))
        assertEquals("RGB incomplete",result(h + "vkSensitive 00000000\n"))
        assertEquals("RGB incomplete",result(h + "labMode 00000003\n"))
        assertEquals("RGB incomplete",result(h + "https://example.invalid\n"))
    }

    @Test fun onlyRecognisedGeometryAndWsiResultsCanBeReported() {
        val l = M80LabTrace()
        l.observe("  Buffer size:  640x320 private")
        l.observe("  Format:       VK_FORMAT_B8G8R8A8_UNORM")
        l.observe("warn:vulkan:vkAcquireNextImageKHR Swapchain size 1x1 does not match client rect private VK_SUBOPTIMAL_KHR")
        val line = l.describe()
        assertTrue(line.contains("client size mismatch"))
        assertTrue(line.contains("chain size 640x320"))
        assertTrue(line.contains("chain format B8G8R8A8_UNORM"))
        assertTrue(line.contains("WSI suboptimal"))
        assertFalse(line.contains("private"))
    }

    @Test fun isolatedRouteNeverFallsThroughToGame() {
        assertTrue(M80Display.route(exe, "", true))
        assertFalse(M80Display.route(game, " -d3d11", false))
        for (request in listOf(
            Triple(exe, "", false), Triple(exe, " -d3d11", true), Triple(exe, " extra", false),
            Triple(game, "", true), Triple(game, "", null), Triple(exe, "", null),
            Triple(exe.lowercase(), "", false), Triple("C:\\M80Lab\\other.exe", "", false),
        )) assertTrue(runCatching { M80Display.route(request.first, request.second, request.third) }.isFailure)
    }

    @Test fun appLogReadsOnlyKnownNewFlags() {
        val dir = folder.newFolder().canonicalFile
        val logs = File(dir, "Logs").apply { mkdirs() }
        File(logs, "BrowserLogin.log").writeText("out of memory")
        File(logs, "WowConnection.log").writeText("ERROR #132")
        val gx = File(logs, "gx.log").apply { writeText("old D3D11\n") }
        val m = M80ClientStatus.watch(dir, 100)
        assertNull(m.summary())
        gx.appendText("ACCESS_VIOLATION secret\n")
        File(logs, "Client.log").writeText("ERROR #132 confidential\n")
        File(logs, "Tact.log").writeText("failed to download https://example.invalid/?secret\n")
        assertEquals("GX log access violation, client log ERROR #132, data log download failed", m.summary())
        gx.writeText("D3D11")
        assertFalse(m.summary()!!.contains("GX"))
    }

    @Test fun eventCountersKeepNoRawArguments() {
        assertNull(Mate80Evidence(false).lab)
        val lab = checkNotNull(Mate80Evidence(true).lab)
        lab.buffer(true)
        lab.buffer(false)
        lab.pixel(true)
        lab.pixel(false)
        for (call in listOf("CreateSwapchainKHR", "GetSwapchainImagesKHR", "AcquireNextImageKHR", "QueueSubmit", "QueuePresentKHR", "DestroySwapchainKHR")) {
            lab.observe("002c:trace:vulkan:vk$call private text not to be retained")
        }
        lab.observe("002c:trace:seh:dispatch_exception code=c0000005 flags=0 addr=private")
        lab.observe("002c:trace:seh:dispatch_exception code=80000003 flags=0 addr=private")
        lab.observe("002c:trace:vulkan:vkFakeNeverPrintThis private")
        val result = lab.describe()
        assertTrue(result.contains("X11 buffers 2 invalid 1 present 1 missing 1"))
        assertTrue(result.contains("Vulkan create 1 images 1 acquire 1 submit 1 present 1 destroy 1"))
        assertTrue(result.contains("preDestroy QueuePresentKHR"))
        assertTrue(result.contains("lab exception 0xC0000005 at DestroySwapchainKHR"))
        assertFalse(result.contains("private"))
        assertFalse(result.contains("FakeNever"))
        assertFalse(result.contains("80000003"))
    }

    @Test fun knownWrapperModesAndErrorsHaveFixedLabels() {
        val lab = M80LabTrace()
        lab.observe("wsi_get_ahardware_buffer_blit_type: WSI_SWAPCHAIN_NO_BLIT")
        lab.observe("Bypassing EXT_map_memory_placed emulation for swapchain image")
        lab.observe("Disabling VK_EXT_map_memory_placed")
        lab.observe("Failed to get ahardware buffer properties, blitting")
        val s = lab.describe()
        assertTrue(s.contains("wrapper flags 15"))
        assertTrue(s.contains("lab error AHB props at unknown"))
        assertTrue(result("started 00000001\ncleared 00000000\n").contains("RGB end cleared 0x00000000"))
    }

    @Test fun browserVisibilityDoesNotPermitSampling() {
        val evidence = Mate80Evidence()
        assertFalse(evidence.allowSurface())
        evidence.mapped()
        assertFalse(evidence.allowSurface())
        evidence.webStage(true, false)
        assertFalse(evidence.allowSurface())
        evidence.webStage(true, true)
        assertFalse(evidence.allowSurface())
        evidence.webStage(false, true)
        assertTrue(evidence.allowSurface())
        evidence.webStage(true, false)
        assertFalse(evidence.allowSurface())
        val test = Mate80Evidence(true)
        assertTrue(test.allowSurface())
        test.webStage(true, false)
        assertFalse(test.allowSurface())
    }

    @Test fun tinyCursorUnchangedBackgroundAndBlackDoNotBecomeMotion() {
        val f = M80Frames()
        assertNull(f.summary(false))
        f.add(image(0), 0)
        f.add(image(0).apply { this[52] = 0xffffff }, 160)
        f.add(image(0), 330)
        f.add(IntArray(2) { 0xffffff }, 500)
        assertEquals("surface frames 3 dark 3 changed 0, frames ms 0-330", f.summary(false))
    }

    @Test fun colorChangesDetectedButNoColorLabelsRetainedForGame() {
        val f = M80Frames()
        listOf(0, 0xb01010, 0xb01010, 0x10b010, 0x1010b0).forEachIndexed { i, color -> f.add(image(color), 160L * i) }
        val summary = "surface frames 5 dark 1 changed 3, frames ms 0-640"
        assertEquals(summary, f.summary(false))
        assertEquals("$summary, test colors 7", f.summary(true))
        f.close()
        f.add(image(0), 800)
        assertEquals(summary, f.summary(false))
    }

    @Test fun samplesAreBoundedAndSeparateForEachLaunch() {
        val f = M80Frames()
        repeat(40) { f.add(image(0x202020), it.toLong()) }
        assertEquals("surface frames 27 dark 0 changed 0, frames ms 0-26, test colors 0", f.summary(true))
        assertNull(M80Frames().summary(true))
    }

    @Test fun completedProbeAndTeardownAreDistinct() {
        val s = buildString {
            appendLine("started 00000001")
            repeat(2) {
                appendLine("create 00000000")
                repeat(6) { appendLine("present 00000000") }
                appendLine("resize 00000000")
                appendLine("cycle 00000000")
            }
            appendLine("finished 00000000")
        }
        val line = result(s)
        assertEquals("RGB presents 12 resize 2 cycles 2, RGB end finished 0x00000000", line)
        val ev = Mate80Evidence(true)
        ev.displayResult = line
        ev.mapped()
        ev.gameContent()
        assertEquals(R.string.m80_rgb_details, m80StageLabel(ev.summary(0)))
        for (c in listOf(0xc01010,0x10c010,0x1010c0)) ev.frames.add(image(c), 1L)
        assertEquals(R.string.m80_rgb_pass, m80StageLabel(ev.summary(0)))
        ev.observe("err:vulkan:vkDestroySwapchainKHR Exception 0xc0000005 in Unix call.")
        assertNotEquals(R.string.m80_rgb_pass, m80StageLabel(ev.summary(0)))
        assertFalse(ev.summary(0)!!.contains("game window"))
    }

    @Test fun diagnosticResultsNeverEchoArbitraryText() {
        val h = "started 00000001\n"
        for (line in listOf("bad 00000001", "create 8000FFFG", "present https://example.invalid", "private", "started 00000001"))
            assertEquals("RGB incomplete", result(h + line + "\n"))
        assertEquals("RGB no result", result(h + "X".repeat(4096)))
        assertEquals("RGB no result", M80Display.result(File(folder.root, "missing")))
        assertTrue(result(h + "create 80004005\ncycle 00000003\n").endsWith("RGB error create 0x80004005"))
    }

    @Test fun hostErrorsStayFixedAndDoNotImplyGameExit() {
        val e = Mate80Evidence()
        e.observe("Couldn't start services.exe: error 1359 never echo")
        e.observe("failed to open RPC handle, error 1722 never echo")
        e.observe("Failed to open service manager never echo")
        assertEquals("services start 1359, service manager unavailable, RPC 1722", e.summary(0))
        e.webStage(false, true)
        e.observe("DXGI_ERROR_DEVICE_REMOVED <discard>")
        e.observe("VK_ERROR_OUT_OF_HOST_MEMORY <discard>")
        val text = e.summary(0)!!
        assertTrue(text.endsWith("first error DXGI device"))
        assertFalse(text.contains("discard"))
    }
}
