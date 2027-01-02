package app.gamenative.wow.product

import app.gamenative.BuildConfig
import app.gamenative.wow.install.CHINA_MARKER
import app.gamenative.wow.install.GameInstaller
import java.io.File

/**
 * The app comes in two editions from the same code, picked with `-Pedition` (see tools/build_editions.sh): World has every region but
 * mainland China, China has mainland China only. China has a game client of its own under the same file names, so a game folder
 * belongs to one edition, and the other leaves it as it is.
 */
object Edition {
    val label = labelOf(BuildConfig.CHINA)

    private fun labelOf(china: Boolean) = if (china) "China" else "World"

    /** Whether the game in [root], finished or only begun, is the other edition's. */
    fun isForeign(root: File, china: Boolean = BuildConfig.CHINA): Boolean {
        val rows = BuildInfo.read(root)?.rows.orEmpty().filter { row -> GameVersion.FOREVER.products.any { it.code == row["Product"] } }
        val isChina = File(root, CHINA_MARKER).isFile || rows.any { it["Branch"].equals(GameRegion.CN.code, ignoreCase = true) }
        if (!china) return isChina

        return !isChina && (rows.isNotEmpty() || File(root, GameInstaller.STATE_FILE).isFile)
    }

    /** Where the game goes on [storage]. The other edition's game keeps its folder; this one's then gets a name of its own. */
    fun gameFolder(storage: File, china: Boolean = BuildConfig.CHINA): File {
        val folder = File(storage, GameVersion.FOREVER.defaultFolder)
        return if (isForeign(folder, china)) File(storage, "${folder.name} ${labelOf(china)}") else folder
    }
}
