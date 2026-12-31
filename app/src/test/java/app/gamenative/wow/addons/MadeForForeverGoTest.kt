package app.gamenative.wow.addons

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MadeForForeverGoTest {
    @Test
    fun theWordCountsOnItsOwn() {
        listOf("Bags for ForeverGo", "ForeverGo Bags", "Bags (ForeverGo)", "ForeverGo_Bags", "Bags_ForeverGo", "bags for forevergo", "ForeverGo", "ForeverGo: Bags")
            .forEach { assertTrue(it, isMadeForForeverGo(it)) }
    }

    @Test
    fun theWordInsideAnotherDoesNot() {
        listOf("ForeverGold", "ForeverGoing", "ForeverGoldTracker", "TitanForeverGold", "WoWForeverGo", "ForeverGo2", "ForeverGoé", "Forever Go", "Bags", "")
            .forEach { assertFalse(it, isMadeForForeverGo(it)) }
    }

    @Test
    fun aTocTitleCountsWithoutItsColours() {
        fun title(text: String) = TocParser.parse("Bags", "Bags.toc", "## Title: $text\n").title!!
        assertTrue(isMadeForForeverGo(title("|cff33ff99Bags|r for |cffffd100Forever|r|cff00ccffGo|r")))
        assertFalse(isMadeForForeverGo(title("|cffffd100ForeverGo|rld")))
    }
}
