package app.gamenative.wow.product

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.BuildConfig
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assume.assumeFalse
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class GameRegionTest {

    @Test
    fun eachEditionHasOnlyItsOwnRegions() {
        val own = if (BuildConfig.CHINA) listOf(GameRegion.CN) else GameRegion.entries - GameRegion.CN
        assertEquals(own, GameRegion.available)
        GameRegion.entries.forEach {
            assertEquals(it.takeIf { it in own }, GameRegion.fromCode(it.code))
            if (it !in own) assertNull(GameRegions.forPortal(it.portal))
        }
    }

    @Test
    fun aSavedRegionOfTheOtherEditionIsIgnored() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val saved = context.getSharedPreferences("wow_settings", Context.MODE_PRIVATE)
        saved.edit().putString("region", if (BuildConfig.CHINA) "us" else "cn").commit()
        GameRegions.load(context)
        assertEquals(GameRegion.available.singleOrNull(), GameRegions.chosen)
        assertEquals(GameRegion.available.first(), GameRegions.effective(if (BuildConfig.CHINA) "us" else "cn"))
        assertEquals(GameRegion.available.first(), GameRegions.shown(null, if (BuildConfig.CHINA) "US" else "CN"))
        saved.edit().clear().commit()
    }

    @After
    fun reset() {
        GameRegions.chosen = null
    }

    @Test
    fun codesMapToRegions() {
        assumeFalse(BuildConfig.CHINA)
        assertEquals(GameRegion.EU, GameRegion.fromCode("eu"))
        assertEquals(GameRegion.TW, GameRegion.fromCode("TW"))
        assertNull(GameRegion.fromCode(null))
    }

    @Test
    fun effectiveRegionFollowsTheInstallUntilOneIsChosen() {
        assumeFalse(BuildConfig.CHINA)
        assertEquals(GameRegion.US, GameRegions.effective(null))
        assertEquals(GameRegion.EU, GameRegions.effective("eu"))
        GameRegions.chosen = GameRegion.KR
        assertEquals(GameRegion.KR, GameRegions.effective("eu"))
    }

    @Test
    fun settingsShowsTheRegionTheGameLogsInto() {
        assumeFalse(BuildConfig.CHINA)
        // a US install whose Config.wtf still logs into Europe shows Europe, not Americas (#46)
        assertEquals(GameRegion.EU, GameRegions.shown("us", "EU"))
        assertEquals(GameRegion.KR, GameRegions.shown("tw", "KR"))
        // no portal yet, or one that isn't a region (the beta's "test"): the install's region
        assertEquals(GameRegion.US, GameRegions.shown("us", null))
        assertEquals(GameRegion.EU, GameRegions.shown("eu", "test"))
        // a picked region is what the game uses
        GameRegions.chosen = GameRegion.US
        assertEquals(GameRegion.US, GameRegions.shown("us", "EU"))
    }

    @Test
    fun taiwanLogsInThroughTheKoreanPortal() {
        assertEquals("KR", GameRegion.TW.portal)
        assertEquals("tw", GameRegion.TW.code)
        assertEquals("US", GameRegion.US.portal)
    }
}
