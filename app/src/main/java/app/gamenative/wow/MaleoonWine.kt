package app.gamenative.wow

import android.content.Context
import app.gamenative.BuildConfig
import com.winlator.core.envvars.EnvVars
import java.io.File
import java.io.FileOutputStream
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

/** Only the bundled Proton entry in the app's shared image. Never replace an unknown loader. */
internal object MaleoonWine {
    private const val STOCK = "140eae7b4530c63eb9c5e215bbccdd9282fa448c0da7e10225d6fb037add32ee"
    private const val PREVIOUS = "849a49153c3dab3b780e6202c0ac5bdc0fc8cdd5d1d7bfdd60ea83d894b875a5"
    private const val RECOVERY = "0eb9e0611cc9999f9542d8327f4eaf8fc86ecf60d2c3f63faf5811dbcd8548a6"
    private const val ENTRY = "imagefs_shared/proton/proton-11.0-3-arm64ec/lib/wine/aarch64-unix/wine"

    private fun digest(bytes: ByteArray) =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }

    private fun hash(file: File): String {
        check(file == file.canonicalFile && Files.isRegularFile(file.toPath(), LinkOption.NOFOLLOW_LINKS))
        check(file.length() in 1..65536)
        return digest(file.readBytes())
    }

    @Synchronized
    fun prepare(context: Context) {
        check(BuildConfig.CHINA && BuildConfig.MODERN_ANDROID)
        val files = context.filesDir.canonicalFile
        install(files) { context.assets.open("wine-maleoon").use { it.readBytes() } }
    }

    internal fun install(files: File, asset: () -> ByteArray) {
        val file = File(files, ENTRY)
        check(File(files, ENTRY.substringBefore("/lib/") + "/bin/wine").canonicalFile == file)
        val current = hash(file)
        if (current == RECOVERY && file.canExecute()) return
        check(current == STOCK || current == PREVIOUS || current == RECOVERY)
        val bytes = asset()
        check(digest(bytes) == RECOVERY)
        val tmp = File.createTempFile("wine-entry-", ".new", file.parentFile)
        try {
            FileOutputStream(tmp).use { stream -> stream.write(bytes); stream.fd.sync() }
            check(tmp.setReadable(true, true) && tmp.setExecutable(true, true) && tmp.setWritable(false, false))
            check(hash(tmp) == RECOVERY && hash(file) == current)
            Files.move(tmp.toPath(), file.toPath(), StandardCopyOption.ATOMIC_MOVE, StandardCopyOption.REPLACE_EXISTING)
            check(hash(file) == RECOVERY)
        } finally {
            tmp.delete()
        }
    }

    // These names are the ABI of the existing native loader and Mesa build. The loader only
    // retries an occupied Wine shared-data slot, at most nine times, before normal startup.
    fun apply(context: Context, env: EnvVars) {
        val file = File(context.filesDir.canonicalFile, ENTRY)
        check(hash(file) == RECOVERY)
        env.remove("M80_WINE_ROUND")
        env.put("M80_WINE_ENTRY", file.absolutePath)
        env.put("M80_WINE_START", "recover")
    }
}
