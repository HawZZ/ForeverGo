package app.gamenative.wow

import android.content.Context
import android.os.Process
import android.system.Os
import android.system.OsConstants
import app.gamenative.BuildConfig
import app.gamenative.ui.screen.wow.CONTAINER_ID
import com.winlator.xenvironment.ImageFs
import com.winlator.core.ProcessHelper
import java.io.File
import java.nio.file.Files
import java.nio.file.LinkOption
import java.nio.file.StandardCopyOption

/**
 * Wine saves via open("savereg.tmp", O_CREAT | O_EXCL). A hard stop mid-save may leave
 * that scratch name occupied. Inspect metadata only, before any process uses this prefix.
 * Never open, copy, replace or import a registry or the scratch file. Keep any abandoned
 * inode outside the prefix in private, excluded-from-backup storage.
 */
internal object M80Registry {
    // Reuse exactly the same folder name as ContainerManager.activateContainer.
    internal const val FOLDER = ImageFs.USER + "-" + CONTAINER_ID
    enum class State { CLEAR, SEEN, MOVED, BUSY, RECENT, UNSAFE, FAILED, PACKAGE, ROOT, PRIVATE, PARTIAL, MOVE }
    internal data class Stamp(val dev: Long, val inode: Long, val size: Long, val changed: Long, val modified: Long)

    private fun local(file: File): Stamp? {
        val s = Os.lstat(file.absolutePath)
        if (s.st_uid != Process.myUid() || !OsConstants.S_ISREG(s.st_mode) || s.st_nlink != 1L) return null
        return Stamp(s.st_dev, s.st_ino, s.st_size, s.st_ctime, s.st_mtime)
    }

    /**
     * ImageFsInstaller.ensureSharedHomeRoot intentionally aliases imagefs/home to
     * imagefs_shared/home. Accept just these two private roots. Use the resolved
     * path for every subsequent check and move, never traverse xuser or a user link.
     */
    internal fun resolveHome(files: File, container: File): File? {
        if (files != files.canonicalFile || container.name != FOLDER) return null
        val direct = File(files, "imagefs/home")
        val shared = File(files, "imagefs_shared/home")
        if (direct.parentFile != direct.parentFile?.canonicalFile) return null
        val resolved = direct.canonicalFile
        if (resolved != direct && resolved != shared) return null
        if (!resolved.isDirectory || resolved != resolved.canonicalFile) return null
        val expected = File(resolved, container.name)
        if (expected != expected.canonicalFile || expected != container.canonicalFile) return null
        if (!expected.isDirectory || Files.isSymbolicLink(expected.toPath())) return null
        val active = File(resolved, ImageFs.USER)
        // An activated prefix may be reached through xuser. Never trust an alias to a different container.
        if (Files.isSymbolicLink(active.toPath()) && active.canonicalFile != expected) return null
        return resolved
    }

    fun prepare(context: Context, container: File, observe: Boolean): State = runCatching {
        if (!mate80Build || !BuildConfig.MODERN_ANDROID || context.packageName != "app.wowforeverytouch.m80")
            return State.PACKAGE
        val files = context.filesDir.canonicalFile
        val home = resolveHome(files, container) ?: return State.ROOT
        val privateDir = context.noBackupFilesDir.canonicalFile
        if (files.parentFile != privateDir.parentFile || files == privateDir) return State.PRIVATE
        val expected = File(home, container.name)
        val active = { ProcessHelper.listWineProcesses().isNotEmpty() }
        before(home, expected, privateDir, observe, active, ::local)
    }.getOrDefault(State.FAILED)

    @Synchronized
    internal fun before(
        home: File,
        container: File,
        privateDir: File,
        observe: Boolean,
        busy: () -> Boolean,
        stamp: (File) -> Stamp?,
        seconds: Long = System.currentTimeMillis() / 1000L,
    ): State = try {
        inspect(home, container, privateDir, observe, busy, stamp, seconds)
    } catch (_: Exception) {
        State.FAILED
    }

    private fun inspect(
        home: File, container: File, privateDir: File, observe: Boolean,
        busy: () -> Boolean, stamp: (File) -> Stamp?, seconds: Long,
    ): State {
        val prefix = File(container, ".wine")
        if (container.parentFile != home || container.name != FOLDER ||
            home != home.canonicalFile || container != container.canonicalFile ||
            prefix != prefix.canonicalFile || privateDir != privateDir.canonicalFile ||
            !privateDir.isDirectory || privateDir.toPath().startsWith(home.toPath())) return State.UNSAFE
        val orphan = File(prefix, "savereg.tmp")
        val path = orphan.toPath()
        if (Files.notExists(path, LinkOption.NOFOLLOW_LINKS)) return State.CLEAR
        if (!Files.isRegularFile(path, LinkOption.NOFOLLOW_LINKS) || orphan != orphan.canonicalFile) return State.UNSAFE
        val first = stamp(orphan) ?: return State.UNSAFE
        if (observe) return State.SEEN
        if (busy()) return State.BUSY
        if (first.size < 0 || first.modified <= 0 || first.changed <= 0 ||
            maxOf(first.modified, first.changed) > seconds - 8L) return State.RECENT
        // Only an established prefix qualifies. The three live files are left completely alone.
        for (name in listOf("user.reg", "system.reg", "userdef.reg")) {
            val regular = File(prefix, name)
            if (!Files.isRegularFile(regular.toPath(), LinkOption.NOFOLLOW_LINKS) ||
                regular != regular.canonicalFile || regular.length() <= 0L) return State.PARTIAL
        }
        val folder = Files.createTempDirectory(privateDir.toPath(), "m80-interrupted-")
        val target = folder.resolve("incomplete")
        try {
            if (busy()) return State.BUSY
            if (orphan != orphan.canonicalFile || first != stamp(orphan) ||
                !Files.notExists(target, LinkOption.NOFOLLOW_LINKS)) return State.UNSAFE
            // No copy or delete fallback. An unsupported atomic rename is a diagnostic.
            try {
                Files.move(path, target, StandardCopyOption.ATOMIC_MOVE)
            } catch (_: java.io.IOException) {
                return State.MOVE
            }
            val after = stamp(target.toFile())
            return if (after != null && after.dev == first.dev && after.inode == first.inode &&
                after.size == first.size && Files.notExists(path, LinkOption.NOFOLLOW_LINKS)) State.MOVED else State.FAILED
        } finally {
            // Only remove our own empty directory if the move did not take place.
            if (Files.notExists(target, LinkOption.NOFOLLOW_LINKS)) runCatching { Files.deleteIfExists(folder) }
        }
    }
}
