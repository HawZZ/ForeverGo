package app.gamenative.wow.ui.addons

import android.app.Application
import app.gamenative.wow.addons.provider.CurseForgeProvider
import app.gamenative.wow.addons.provider.Fixtures
import app.gamenative.wow.addons.provider.Fixtures.base
import app.gamenative.wow.product.GameVersion
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.cancel
import mockwebserver3.MockResponse
import mockwebserver3.MockWebServer
import okhttp3.OkHttpClient
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config

/** When the category row offers "Made for ForeverGo", and what it then lists. */
@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class MadeForForeverGoFilterTest {
    @get:Rule
    val temp = TemporaryFolder()

    private val scope = CoroutineScope(Dispatchers.Unconfined)
    private val server = MockWebServer()
    private val asked = CopyOnWriteArrayList<String>()
    private var made = listOf("ForeverGold")
    private var refuseMade = false
    private var now = 1_000L
    private lateinit var addonsDir: File
    private lateinit var controller: AddonsController

    @Before
    fun setUp() {
        server.dispatcher = Fixtures.dispatcher { request ->
            val byName = request.url.queryParameter("sortField") == "1"
            asked += if (byName) "made" else "list"
            if (byName && refuseMade) MockResponse(code = 503) else mods(if (byName) made else listOf("Questie", "Masque"))
        }
        server.start()
        addonsDir = temp.newFolder("Interface", "AddOns")
        val provider = CurseForgeProvider("", OkHttpClient(), apiBase = server.base(), proxy = true)
        controller = AddonsController(addonsDir, GameVersion.FOREVER, scope, RuntimeEnvironment.getApplication(), listOf(provider))
        controller.clockMs = { now }
    }

    @After
    fun tearDown() {
        scope.cancel()
        server.close()
    }

    private fun mods(names: List<String>) = names.joinToString(",", """{"data":[""", "]}") {
        """{"id":${it.hashCode().toUInt()},"name":"$it","latestFilesIndexes":[{"fileId":1,"filename":"a.zip","gameVersionTypeId":88568}]}"""
    }.let { Fixtures.json(it) }

    private fun waitFor(what: String, condition: () -> Boolean) {
        val end = System.nanoTime() + 10_000_000_000L
        while (!condition()) {
            assertTrue("timed out: $what", System.nanoTime() < end)
            Thread.sleep(10)
        }
    }

    private fun visit() {
        controller.switchMode(AddonsController.Mode.INSTALLED)
        controller.switchMode(AddonsController.Mode.BROWSE)
        waitFor("list") { !controller.loading }
        // The question about the made ones follows the list.
        Thread.sleep(300)
    }

    private fun later() { now += AddonsBrowseCache.DEFAULT_TTL_MS + 1 }

    private val names get() = controller.listings.map { it.remote.name }

    private fun installAddon(folder: String, title: String) =
        File(addonsDir, folder).apply { mkdirs() }.resolve("$folder.toc").writeText("## Interface: 16001\n## Title: $title\n")

    private fun readInstalled() {
        controller.refreshInstalled()
        waitFor("installed") { !controller.reading }
    }

    @Test
    fun nothingMadeIsNotOfferedAndNotAskedAgainOnEveryVisit() {
        repeat(3) { visit() }
        assertFalse(controller.madeOffered)
        assertEquals(listOf("list", "made"), asked)

        made = listOf("ForeverGold", "Bags for ForeverGo")
        later()
        visit()
        assertTrue(controller.madeOffered)
    }

    @Test
    fun itListsTheMadeOnesAndTypedTextNarrowsThemWithoutAskingAgain() {
        made = listOf("ForeverGold", "Bags for ForeverGo", "ForeverGo_Maps")
        visit()
        assertEquals("the usual list stays as it is", setOf("Questie", "Masque"), names.toSet())

        controller.selectMade()
        assertEquals(setOf("Bags for ForeverGo", "ForeverGo_Maps"), names.toSet())
        controller.search("map")
        assertEquals(listOf("ForeverGo_Maps"), names)
        controller.search("")
        assertEquals(2, names.size)
        assertEquals(listOf("list", "made"), asked)

        controller.selectCategory(null)
        assertFalse(controller.made)
        assertEquals(setOf("Questie", "Masque"), names.toSet())
    }

    @Test
    fun aFailedRequestHidesNothing() {
        made = listOf("Bags for ForeverGo")
        visit()
        refuseMade = true
        later()
        visit()
        assertEquals(listOf("list", "made", "list", "made"), asked)
        assertTrue(controller.madeOffered)

        controller.selectMade()
        waitFor("refusal") { controller.browseError != null }
        assertTrue(controller.madeOffered && controller.made)
    }

    @Test
    fun whenTheLastOneIsGoneAllCategoriesComeBack() {
        made = listOf("Bags for ForeverGo")
        visit()
        made = emptyList()
        later()
        controller.selectMade()
        waitFor("all") { !controller.madeOffered && !controller.loading && names.isNotEmpty() }
        assertFalse(controller.made)
        assertEquals(setOf("Questie", "Masque"), names.toSet())
    }

    @Test
    fun installedOffersItForAPlayersOwnAddonAndNotForTheBundledOnes() {
        installAddon("ForeverGo", "ForeverGo")
        installAddon("Questie", "Questie")
        readInstalled()
        assertEquals(2, controller.installed?.size)
        assertFalse(controller.madeOffered)

        installAddon("Bags", "|cff33ff99Bags|r for |cffffd100ForeverGo|r")
        readInstalled()
        assertTrue(controller.madeOffered)
        controller.selectMade()
        assertEquals(listOf("Bags for ForeverGo"), names)

        File(addonsDir, "Bags").deleteRecursively()
        readInstalled()
        assertFalse(controller.made || controller.madeOffered)
        assertEquals(2, names.size)
    }

    @Test
    fun theChoiceIsLeftBehindWhereTheOtherListHasNone() {
        installAddon("Bags", "Bags (ForeverGo)")
        readInstalled()
        controller.selectMade()
        visit()
        assertFalse(controller.made)
        assertEquals(setOf("Questie", "Masque"), names.toSet())
    }
}
