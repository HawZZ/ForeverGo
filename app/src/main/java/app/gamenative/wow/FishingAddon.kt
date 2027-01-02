package app.gamenative.wow

import android.content.Context
import app.gamenative.wow.touch.TouchSpec
import com.winlator.core.FileUtils
import java.io.File
import java.security.MessageDigest
import timber.log.Timber

/**
 * ForeverGo Fishing, an addon of its own (`ForeverGoFishing`, on ForeverGoAPI only) that the app installs beside ForeverGo at every start.
 * With its switch off it is installed as load on demand, and as nothing asks for it the game never loads it.
 */
object FishingAddon {
    private const val PREFS = "wow_settings"
    internal const val KEY = "fishingAddon"
    // Beta 6's fishing mode, which was both this and Portrait mode. Left as it is, see PortraitMode.
    private const val OLD_KEY = "fishingMode"
    private const val TOC = "${TouchSpec.FISHING_FOLDER}.toc"
    private const val SUM = "## X-ForeverGo-Sum: "
    private const val ON_DEMAND = "## LoadOnDemand: 1"

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun wanted(context: Context) = prefs(context).let { it.getBoolean(KEY, it.getBoolean(OLD_KEY, false)) }

    fun setWanted(context: Context, wanted: Boolean) = prefs(context).edit().putBoolean(KEY, wanted).apply()

    /**
     * A folder the app didn't write, or that was changed since, is the player's: it is replaced only once a checked copy of it lies beside
     * AddOns, and until the switch was used it counts as on. Without that copy nothing is touched.
     */
    fun install(context: Context, addOns: File) {
        val dir = File(addOns, TouchSpec.FISHING_FOLDER)
        val asset = "wow/addons/${TouchSpec.FISHING_FOLDER}"
        val shipped = context.assets.list(asset).orEmpty().associateWith { name -> context.assets.open("$asset/$name").use { it.readBytes() } }
        if (TOC !in shipped) return Timber.w("$asset missing")

        val there = read(dir)
        val theirs = there.isNotEmpty() && !fromApp(there)
        if (KEY !in prefs(context)) setWanted(context, wanted(context) || theirs && ON_DEMAND !in there[TOC].text().lines())
        val files = stamped(if (wanted(context)) shipped else shipped + (TOC to "$ON_DEMAND\n${shipped[TOC].text()}".toByteArray()))
        if (same(there, files)) return
        if (theirs && !keep(there, addOns)) return Timber.w("No copy of the player's ${dir.name}, left alone")

        // First gone as a whole, so that nothing is written through a link.
        FileUtils.delete(dir)
        dir.mkdirs()
        files.forEach { (name, bytes) -> File(dir, name).writeBytes(bytes) }
    }

    private fun ByteArray?.text() = this?.decodeToString().orEmpty()

    /** Every file by its path in [dir]. */
    private fun read(dir: File) = dir.walkTopDown().filter { it.isFile }.associate { it.relativeTo(dir).invariantSeparatorsPath to it.readBytes() }

    private fun same(a: Map<String, ByteArray>, b: Map<String, ByteArray>) = a.keys == b.keys && a.all { (name, bytes) -> bytes.contentEquals(b[name]) }

    private fun sum(files: Map<String, ByteArray>): String {
        val digest = MessageDigest.getInstance("SHA-256")
        files.toSortedMap().forEach { (name, bytes) -> digest.update("$name ${bytes.size}\n".toByteArray() + bytes) }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** The .toc's first line says what the app wrote. In the folder, so that every ForeverGo app on this phone knows the others' work. */
    private fun stamped(files: Map<String, ByteArray>) = files + (TOC to "$SUM${sum(files)}\n${files[TOC].text()}".toByteArray())

    private fun fromApp(files: Map<String, ByteArray>): Boolean {
        val toc = files[TOC].text()
        return toc.startsWith(SUM) && same(files, stamped(files + (TOC to toc.substringAfter('\n').toByteArray())))
    }

    private fun keep(files: Map<String, ByteArray>, addOns: File): Boolean {
        val copy = File(addOns.parentFile, "${TouchSpec.FISHING_FOLDER}-kept-${sum(files).take(8)}")
        if (!same(read(copy), files)) files.forEach { (name, bytes) -> File(copy, name).apply { parentFile?.mkdirs() }.writeBytes(bytes) }
        return same(read(copy), files)
    }
}
