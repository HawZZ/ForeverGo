package app.gamenative.wow.product

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.GamePath
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class EditionTest {
    @get:Rule
    val storage = TemporaryFolder()
    private val context = ApplicationProvider.getApplicationContext<Context>()

    private fun game(name: String, branch: String, product: String = "wowf") = storage.newFolder(name).apply {
        File(this, BuildInfo.FILE_NAME).writeText("Branch!STRING:0|Active!DEC:1|Version!STRING:0|Product!STRING:0\n$branch|1|1.60.1|$product\n")
        File(this, "Data").mkdirs()
        File(this, "Data/index").writeText("x")
    }

    private val own = if (BuildConfig.CHINA) "cn" else "eu"
    private val other = if (BuildConfig.CHINA) "eu" else "cn"

    @Test
    fun aGameFolderBelongsToOneEdition() {
        listOf("us", "eu", "kr", "tw", "sg").forEach {
            val root = game(it, it)
            assertFalse(it, Edition.isForeign(root, china = false))
            assertTrue(it, Edition.isForeign(root, china = true))
        }
        val china = game("cn", "CN")
        assertTrue(Edition.isForeign(china, china = false))
        assertFalse(Edition.isForeign(china, china = true))
    }

    @Test
    fun aFolderWithoutWowForeverIsNobodys() {
        listOf(storage.newFolder("empty"), File(storage.root, "missing"), game("era", "us", "wow_classic_era")).forEach { root ->
            listOf(false, true).forEach { assertFalse("${root.name} $it", Edition.isForeign(root, it)) }
        }
    }

    @Test
    fun theTwoEditionsNeverShareAFolder() {
        val first = Edition.gameFolder(storage.root)
        assertEquals("WoW Forever", first.name)
        game("WoW Forever", other)
        val beside = Edition.gameFolder(storage.root)
        assertEquals("WoW Forever ${Edition.label}", beside.name)
        game(beside.name, own)
        assertEquals(beside, Edition.gameFolder(storage.root))
        assertEquals(first, Edition.gameFolder(storage.root, china = !BuildConfig.CHINA))
    }

    @Test
    fun theOtherEditionsGameIsNotFoundListedOrOpened() {
        val theirs = game("theirs", other)
        val ours = game("ours", own)
        assertNull(detectProduct(theirs))
        assertEquals(WowProduct.FOREVER, detectProduct(ours))

        val registry = InstallRegistry(context)
        listOf(theirs, ours).forEach { registry.add(GameInstall(it.absolutePath, WowProduct.FOREVER, "1.60.1")) }
        assertEquals(listOf(ours.absolutePath), registry.all().map { it.root })

        GamePath.save(context, theirs.absolutePath)
        assertNotEquals(theirs.absolutePath, GamePath.load(context))
        GamePath.save(context, ours.absolutePath)
        assertEquals(ours.absolutePath, GamePath.load(context))
    }
}
