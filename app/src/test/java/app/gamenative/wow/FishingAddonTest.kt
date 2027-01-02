package app.gamenative.wow

import android.content.Context
import app.gamenative.wow.addons.AddonScanner
import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** With the addon as it is in the app's assets. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FishingAddonTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val face = Files.createTempDirectory("Interface").toFile()
    private val addOns = File(face, "AddOns").apply { mkdirs() }
    private val dir = File(addOns, "ForeverGoFishing")
    private val toc = File(dir, "ForeverGoFishing.toc")
    private val onDemand get() = "## LoadOnDemand: 1" in toc.readLines()
    private val kept get() = face.listFiles()!!.filter { it.name.startsWith("ForeverGoFishing-kept-") }
    private val prefs get() = context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE)

    @Before
    fun setUp() { prefs.edit().clear().commit() }

    private fun install() = FishingAddon.install(context, addOns)
    private fun theirs(text: String = "## Interface: 16001\n## Version: 0.8.0\n\nCore.lua\n") {
        dir.mkdirs()
        toc.writeText(text)
        File(dir, "Mine.lua").writeText("mine")
        File(dir, "Art").mkdirs()
        File(dir, "Art/a.blp").writeText("art")
    }

    @Test
    fun aNewPlayerHasItInstalledAndOff() {
        install()
        assertFalse(FishingAddon.wanted(context))
        assertTrue(onDemand && File(dir, "Core.lua").exists() && File(dir, "LICENSE").exists())
        assertTrue("every file the .toc names", toc.readLines().filter { it.endsWith(".lua") }.all { File(dir, it).isFile })
        assertTrue("only what the game and the licence need", dir.list()!!.all { it.endsWith(".lua") || it.endsWith(".toc") || it == "LICENSE" })
        assertTrue(kept.isEmpty())
    }

    @Test
    fun theSwitchTurnsItOnAndOffAndKeepsNoCopyOfOurOwn() {
        install()
        FishingAddon.setWanted(context, true)
        install()
        assertFalse(onDemand)
        FishingAddon.setWanted(context, false)
        install()
        assertTrue(onDemand && kept.isEmpty())
    }

    @Test
    fun beta6sFishingModeCarriesOver() {
        prefs.edit().putBoolean("fishingMode", true).commit()
        assertTrue("the switch shows it before the first game", FishingAddon.wanted(context))
        install()
        assertFalse(onDemand)
        prefs.edit().remove("fishingMode").commit()
        assertTrue("its own from now on", FishingAddon.wanted(context))

        prefs.edit().clear().putBoolean("fishingMode", true).commit()
        FishingAddon.setWanted(context, false)
        install()
        assertTrue("the player's choice comes first", onDemand)
        prefs.edit().clear().putBoolean("fishingMode", false).commit()
        assertFalse(FishingAddon.wanted(context))
    }

    @Test
    fun aFolderOfThePlayersIsKeptAndCountsAsOn() {
        theirs()
        install()
        assertTrue(FishingAddon.wanted(context) && !onDemand)
        assertEquals("replaced as a whole", false, File(dir, "Mine.lua").exists() || File(dir, "Art").exists())
        val copy = kept.single()
        assertEquals(listOf("mine", "art"), listOf("Mine.lua", "Art/a.blp").map { File(copy, it).readText() })
        assertTrue(File(copy, "ForeverGoFishing.toc").readText().contains("0.8.0"))
        install()
        assertEquals("once", 1, kept.size)
    }

    @Test
    fun aFileChangedInOursMakesItThePlayers() {
        install()
        File(dir, "Core.lua").appendText("-- mine")
        install()
        assertTrue(File(kept.single(), "Core.lua").readText().endsWith("-- mine"))
        assertFalse(File(dir, "Core.lua").readText().endsWith("-- mine"))
        assertFalse("and is no switch", FishingAddon.wanted(context))
    }

    @Test
    fun withoutACopyNothingIsTouched() {
        theirs()
        face.setWritable(false)
        try { runCatching { install() } } finally { face.setWritable(true) }
        assertEquals("mine", File(dir, "Mine.lua").readText())
        assertTrue(toc.readText().contains("0.8.0") && kept.isEmpty())
    }

    /** The app's data is gone, or another ForeverGo app starts the same game. */
    @Test
    fun ourOwnFolderIsKnownWithoutTheAppsMemory() {
        install()
        prefs.edit().clear().commit()
        install()
        assertTrue("still off", onDemand && !FishingAddon.wanted(context) && kept.isEmpty())
    }

    @Test
    fun theAddonListShowsItAsBuiltIn() {
        install()
        val addon = AddonScanner.scan(addOns, emptyList()).single()
        assertTrue(addon.bundled && addon.name == "ForeverGo Fishing" && addon.folders == listOf("ForeverGoFishing"))
    }
}
