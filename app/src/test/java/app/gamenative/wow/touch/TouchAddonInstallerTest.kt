package app.gamenative.wow.touch

import io.mockk.every
import io.mockk.mockk
import io.mockk.slot
import io.mockk.verify
import java.io.File
import java.nio.file.Files
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TouchAddonInstallerTest {
    private fun saved(dir: File, name: String, text: String) = File(dir, "SavedVariables").apply { mkdirs() }.let { File(it, name).apply { writeText(text) } }

    @Test fun oldSavedVariablesAreRenamedForAccountAndCharacters() {
        val accounts = Files.createTempDirectory("wtf").toFile()
        val account = File(accounts, "ME")
        val char = File(account, "Realm/Hero")
        saved(account, "ForeverywhereTouch.lua", "old account")
        saved(account, "ForeverywhereTouch.lua.bak", "old bak")
        saved(char, "ForeverywhereTouch.lua", "old char")

        TouchAddonInstaller.renameSavedVariables(accounts)

        assertEquals("old account", File(account, "SavedVariables/ForeverGo.lua").readText())
        assertEquals("old bak", File(account, "SavedVariables/ForeverGo.lua.bak").readText())
        assertEquals("old char", File(char, "SavedVariables/ForeverGo.lua").readText())
        assertFalse(File(account, "SavedVariables/ForeverywhereTouch.lua").exists())
        assertFalse(File(char, "SavedVariables/ForeverywhereTouch.lua").exists())
    }

    @Test fun aMissingAddonFolderIsSkippedNotTheRest() {
        val addOns = Files.createTempDirectory("addons").toFile()
        val assets = mockk<android.content.res.AssetManager>()
        every { assets.list(any()) } returns emptyArray()
        every { assets.list("wow/addons/ForeverGo") } returns arrayOf("Core.lua")
        every { assets.list("wow/addons/ForeverGo_Controller") } returns arrayOf("Controller.lua")
        every { assets.open(any()) } answers { "-- ${firstArg<String>()}".byteInputStream() }
        val context = mockk<android.content.Context> { every { this@mockk.assets } returns assets }

        TouchAddonInstaller.installFolders(context, addOns)

        assertTrue(File(addOns, "ForeverGo/Core.lua").exists())
        assertFalse("no ForeverGo_Touch assets: skipped", File(addOns, "ForeverGo_Touch").exists())
        assertEquals("-- wow/addons/ForeverGo_Controller/Controller.lua", File(addOns, "ForeverGo_Controller/Controller.lua").readText())
    }

    /** Heal mode's preview is an asset of a Dev build only, and only then the .toc names it, once however often the addon is copied. */
    @Test fun theHealPreviewLoadsOnlyWhereItsFileIs() {
        fun toc(vararg files: String): String {
            val addOns = Files.createTempDirectory("addons").toFile()
            val assets = mockk<android.content.res.AssetManager>()
            every { assets.list(any()) } returns emptyArray()
            every { assets.list("wow/addons/ForeverGo_Touch") } returns arrayOf(*files)
            every { assets.open(any()) } answers { "Hub.lua".byteInputStream() }
            val context = mockk<android.content.Context> { every { this@mockk.assets } returns assets }
            repeat(2) { TouchAddonInstaller.installFolders(context, addOns) }
            return File(addOns, "ForeverGo_Touch/ForeverGo_Touch.toc").readText()
        }

        assertEquals("Hub.lua\nHealPreview.lua\n", toc("ForeverGo_Touch.toc", "HealPreview.lua"))
        assertEquals("Hub.lua", toc("ForeverGo_Touch.toc", "Hub.lua"))
        assertFalse("not in the release's assets", listOf("src/main", "app/src/main").any { File("$it/assets/wow/addons/ForeverGo_Touch/HealPreview.lua").exists() })
    }

    /** The folder as the app wrote it goes; anything of the player's in it, or a file gone, and it all stays. */
    @Test fun theOldFishingFolderGoesOnlyUnchanged() {
        fun addOns() = Files.createTempDirectory("addons").toFile().also { File(it, "ForeverGo_Fishing").mkdirs() }.also { addOns ->
            listOf("Button.lua", "ForeverGo_Fishing.toc").forEach { File(addOns, "ForeverGo_Fishing/$it").writeText("-- $it") }
            File(addOns, "ForeverGo").mkdirs()
        }
        val ours = setOf(TouchAddonInstaller.folderSum(File(addOns(), "ForeverGo_Fishing"))!!)
        fun left(ours: Set<String>, change: (File) -> Unit = {}): List<String>? {
            val addOns = addOns()
            change(File(addOns, "ForeverGo_Fishing"))
            TouchAddonInstaller.removeOldFishing(addOns, ours)
            assertTrue("nothing else goes", File(addOns, "ForeverGo").exists())
            return File(addOns, "ForeverGo_Fishing").list()?.sorted()
        }

        assertEquals(null, left(ours))
        assertEquals("a version we never shipped", 2, left(setOf("other"))!!.size)
        assertEquals("changed", 2, left(ours) { File(it, "Button.lua").appendText(" mine") }!!.size)
        assertEquals("a file of the player's", 3, left(ours) { File(it, "Mine.lua").writeText("") }!!.size)
        assertEquals("a folder in it", 3, left(ours) { File(it, "Art").mkdirs() }!!.size)
        assertEquals("a file gone", 1, left(ours) { File(it, "Button.lua").delete() }!!.size)
        TouchAddonInstaller.removeOldFishing(Files.createTempDirectory("none").toFile(), ours)
    }

    @Test fun existingForeverGoFileIsNeverOverwritten() {
        val accounts = Files.createTempDirectory("wtf").toFile()
        val account = File(accounts, "ME")
        val old = saved(account, "ForeverywhereTouch.lua", "old")
        val new = saved(account, "ForeverGo.lua", "new")

        TouchAddonInstaller.renameSavedVariables(accounts)

        assertEquals("new", new.readText())
        assertTrue(old.exists())
        assertEquals("old", old.readText())
    }

    @Test fun heartbeatRefreshesEvery480sUntilTheGameEnds() {
        val settings = File(Files.createTempDirectory("ForeverGo").toFile(), "Settings.lua").apply { writeText("ForeverGoAppSettings = {\n\theartbeat = 100,\n}\n") }
        val executor = mockk<ScheduledExecutorService>()
        val future = mockk<ScheduledFuture<Any>>(relaxed = true)
        val task = slot<Runnable>()
        every { executor.scheduleAtFixedRate(capture(task), any(), any(), any()) } returns future
        var clock = 500L

        TouchHeartbeat.start(settings, executor) { clock }
        verify { executor.scheduleAtFixedRate(any(), 480, 480, TimeUnit.SECONDS) }
        task.captured.run()
        assertTrue(settings.readText().contains("\theartbeat = 500,"))
        clock = 980
        task.captured.run()
        assertTrue(settings.readText().contains("\theartbeat = 980,"))

        TouchHeartbeat.stop()
        verify { future.cancel(false) }
    }

    @Test fun heartbeatRewritesOnlyItsLineAtomically() {
        val dir = Files.createTempDirectory("ForeverGo").toFile()
        val before = "-- GENERATED\r\nForeverGoAppSettings = {\n\tstamp = 7,\n\theartbeat = 100,\n\tkeys = { heartbeat = 3 },\n}\n"
        val settings = File(dir, "Settings.lua").apply { writeText(before) }

        TouchHeartbeat.beat(settings, 1765300000)

        assertEquals(before.replace("\theartbeat = 100,", "\theartbeat = 1765300000,"), settings.readText())
        assertEquals(listOf("Settings.lua"), dir.list()!!.toList())
        val neutral = File(dir, "Neutral.lua").apply { writeText("-- no settings\n") }
        TouchHeartbeat.beat(neutral, 1)
        assertEquals("-- no settings\n", neutral.readText())
    }
}
