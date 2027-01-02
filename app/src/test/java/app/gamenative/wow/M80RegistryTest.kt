package app.gamenative.wow

import app.gamenative.wow.debug.M80Display
import app.gamenative.wow.debug.Mate80Evidence
import app.gamenative.wow.M80Registry.State
import app.gamenative.wow.M80Registry.Stamp
import java.io.File
import java.nio.file.Files
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class M80RegistryTest {
    @get:Rule val temp = TemporaryFolder()
    private val home by lazy { temp.newFolder("imagefs", "home").canonicalFile }
    private val container by lazy { File(home, "xuser-wow_forever").apply { mkdir() } }
    private val prefix by lazy { File(container, ".wine").apply { mkdir() } }
    private val hold by lazy { temp.newFolder("no_backup").canonicalFile }
    private val file by lazy { File(prefix, "savereg.tmp") }
    private val branches = listOf("user.reg", "system.reg", "userdef.reg")
    private fun setup() {
        branches.forEach { File(prefix, it).writeText("fixture-$it") }
        file.writeText("standalone fixture")
    }
    private fun meta(f: File) = Stamp(5L, 15L, f.length(), 110L, 115L)
    private fun checkNow(observe: Boolean = false, busy: () -> Boolean = { false },
        seconds: Long = 150L, stat: (File) -> Stamp? = ::meta) =
        M80Registry.before(home, container, hold, observe, busy, stat, seconds)
    private fun unchanged() {
        assertTrue(file.exists())
        assertEquals(0, hold.listFiles()!!.size)
    }
    @Test fun absentIsACheapNoOp() {
        assertEquals(State.CLEAR, checkNow(stat = { error("nothing to stat") }))
        assertEquals(0, hold.listFiles()!!.size)
    }
    @Test fun controlNeverMovesAnOrphan() {
        setup()
        assertEquals(State.SEEN, checkNow(observe = true))
        unchanged()
    }
    @Test fun onlyAbandonedTemporaryNameIsMovedOnce() {
        setup()
        assertEquals(State.MOVED, checkNow())
        assertFalse(file.exists())
        assertEquals("standalone fixture", hold.listFiles()!!.single().listFiles()!!.single().readText())
        branches.forEach { assertEquals("fixture-$it", File(prefix, it).readText()) }
        assertEquals(State.CLEAR, checkNow())
        assertEquals(1, hold.listFiles()!!.size)
    }
    @Test fun currentOrFutureTimestampsAreHandsOff() {
        setup()
        for (time in listOf(90L, 115L, 122L)) assertEquals(State.RECENT, checkNow(seconds = time))
        unchanged()
    }
    @Test fun noMoveWithLiveOrJustStartedWine() {
        setup()
        assertEquals(State.BUSY, checkNow(busy = { true }))
        var calls = 0
        assertEquals(State.BUSY, checkNow(busy = { ++calls == 2 }))
        unchanged()
    }
    @Test fun statOrEnumerationFailuresDoNotAllowChanges() {
        setup()
        assertEquals(State.FAILED, checkNow(busy = { error("unavailable") }))
        assertEquals(State.FAILED, checkNow(stat = { error("unavailable") }))
        assertEquals(State.UNSAFE, checkNow(stat = { null }))
        unchanged()
    }
    @Test fun changedSizeOrInodeIsRefused() {
        setup()
        var calls = 0L
        assertEquals(State.UNSAFE, checkNow(stat = { meta(it).copy(inode = calls++) }))
        unchanged()
    }
    @Test fun incompleteWinePrefixIsLeftAlone() {
        setup()
        val missing = File(prefix, "user.reg")
        missing.writeText("")
        assertEquals(State.PARTIAL, checkNow())
        missing.delete()
        assertEquals(State.PARTIAL, checkNow())
        unchanged()
    }
    @Test fun symbolicLinksAreNeverFollowed() {
        setup()
        file.delete()
        Files.createSymbolicLink(file.toPath(), File(prefix, "user.reg").toPath())
        assertEquals(State.UNSAFE, checkNow())
        unchanged()
        assertEquals("fixture-user.reg", File(prefix, "user.reg").readText())
    }
    @Test fun wrongContainersAndDestinationAreRejected() {
        setup()
        val outside = temp.newFolder("elsewhere")
        for (bad in listOf(outside, File(home, "xuser-foo"), File(home, "xuser-2"))) {
            if (bad.name == "xuser-2") Files.createSymbolicLink(bad.toPath(), container.toPath())
            assertEquals(State.UNSAFE, M80Registry.before(home, bad, hold, false, { false }, ::meta, 150L))
        }
        assertEquals(State.UNSAFE, M80Registry.before(home, container, prefix, false, { false }, ::meta, 150L))
        unchanged()
    }
    @Test fun statesAreFixedAndLaunchScoped() {
        val actual = Mate80Evidence()
        actual.registryState = State.MOVED
        assertEquals("REG scratch MOVED", actual.summary(null))
        assertNull(Mate80Evidence().summary(null))
    }
    private fun report(probe: String) = M80Display.result(temp.newFile().canonicalFile.apply {
        writeText("started 00000001\nlabMode 00000003\n"+probe+"finished 00000000\n")
    })
    @Test fun onlyNumericalStepsAreAdmitted() {
        val line = "regCreate 00000000\nregWrite 00000000\nregFlush 000000b7\nregClear 00000000\nregDelete 00000000\nregFinish 000000b7\n"
        assertTrue(report(line).contains("REG check 0/0/183/0/0/183"))
        assertTrue(report(line.replace("000000b7", "00000000")).contains("REG check 0/0/0/0/0/0"))
        assertTrue(report("regCreate 00000005\n").contains("REG check 5/-/-/-/-/-"))
        assertEquals("RGB incomplete", report(line+line))
        assertEquals("RGB incomplete", report("regFlush 00000000\nregWrite 00000000\n"))
        assertEquals("RGB incomplete", report("regCreate untrusted\n"))
        assertEquals("RGB incomplete", report("untrusted 00000000\n"))
    }

    private fun sharedLayout(): Triple<File, File, File> {
        val files = temp.newFolder("files").canonicalFile
        val direct = File(files, "imagefs/home")
        val shared = File(files, "imagefs_shared/home")
        shared.mkdirs()
        direct.parentFile!!.mkdirs()
        File(shared, "xuser-wow_forever").mkdir()
        Files.createSymbolicLink(direct.toPath(), shared.toPath())
        return Triple(files, direct, shared)
    }
    @Test fun acceptsActualSharedHomeForWowContainer() {
        val (files, direct, shared) = sharedLayout()
        assertEquals(shared, M80Registry.resolveHome(files, File(direct,"xuser-wow_forever")))
        assertEquals(shared, M80Registry.resolveHome(files, File(shared,"xuser-wow_forever")))
    }
    @Test fun ordinaryDirectoryStillWorks() {
        val files = home.parentFile!!.parentFile!!
        assertEquals(home, M80Registry.resolveHome(files, container))
    }
    @Test fun externalHomesAreRejectedEvenIfTheFolderNameMatches() {
        val (files, direct, _) = sharedLayout()
        Files.delete(direct.toPath())
        val outside = temp.newFolder("outside")
        File(outside, "xuser-wow_forever").mkdir()
        Files.createSymbolicLink(direct.toPath(), outside.toPath())
        assertNull(M80Registry.resolveHome(files, File(direct,"xuser-wow_forever")))
    }
    @Test fun otherPrivateApplicationFoldersAreNotWineHomes() {
        val (files, direct, _) = sharedLayout()
        Files.delete(direct.toPath())
        val folder = File(files,"some-other-folder")
        File(folder,"xuser-wow_forever").mkdirs()
        Files.createSymbolicLink(direct.toPath(), folder.toPath())
        assertNull(M80Registry.resolveHome(files, File(direct,"xuser-wow_forever")))
    }
    @Test fun sharedContainersMayNotLinkElsewhereOrUseActiveAlias() {
        val (files, direct, shared) = sharedLayout()
        Files.createSymbolicLink(File(shared,"xuser-2").toPath(), File(shared,"xuser-wow_forever").toPath())
        Files.createSymbolicLink(File(shared,"xuser").toPath(), File(shared,"xuser-wow_forever").toPath())
        for (name in listOf("xuser-2","xuser","xuser-0","xuser-here"))
            assertNull(M80Registry.resolveHome(files, File(direct,name)))
    }
    @Test fun recoveryOnTheSharedLayoutOnlyMovesTheInterruptedWrite() {
        val (files, direct, shared) = sharedLayout()
        val root = File(shared, "xuser-wow_forever")
        val wine = File(root, ".wine").apply { mkdir() }
        branches.forEach { File(wine,it).writeText("fixture") }
        val tmp = File(wine,"savereg.tmp").apply { writeText("unfinished") }
        val resolved = requireNotNull(M80Registry.resolveHome(files, File(direct,"xuser-wow_forever")))
        val actual = File(resolved, "xuser-wow_forever")
        assertEquals(State.SEEN, M80Registry.before(resolved,actual,hold,true,{false},::meta,150L))
        assertTrue(tmp.isFile)
        assertEquals(State.MOVED, M80Registry.before(resolved,actual,hold,false,{false},::meta,150L))
        assertFalse(tmp.exists())
        assertTrue(Files.isSymbolicLink(direct.toPath()))
        branches.forEach { assertEquals("fixture",File(wine,it).readText()) }
        assertEquals(State.CLEAR, M80Registry.before(resolved,actual,hold,false,{false},::meta,150L))
    }

    @Test fun onlyTheActualGameContainerQualifies() {
        val (files, direct, shared) = sharedLayout()
        assertEquals("xuser-wow_forever", M80Registry.FOLDER)
        for (id in listOf("xuser-1", "xuser-00000", "xuser-STEAM_1", "xuser-wow_other")) {
            val foreign = File(shared, id).apply { mkdir() }
            assertNull(M80Registry.resolveHome(files, File(direct, id)))
            assertEquals(State.UNSAFE, M80Registry.before(shared,foreign,hold,false,{ false },::meta))
        }
    }

    @Test fun actualSharedHomeWithActiveAliasAndLinkedDrivesIsSafe() {
        val (files, direct, shared) = sharedLayout()
        val root = File(shared, "xuser-wow_forever")
        val alias = File(shared, "xuser")
        Files.createSymbolicLink(alias.toPath(), File("./xuser-wow_forever").toPath())
        val wine = File(root, ".wine").apply { mkdir() }
        val drives = File(wine, "dosdevices").apply { mkdir() }
        val storage = temp.newFolder("storage")
        val game = File(storage, "WoW Forever").apply { mkdir() }
        val gameMarker = File(game,"unchanged").apply { writeText("ok") }
        Files.createSymbolicLink(File(drives,"g:").toPath(),game.toPath())
        Files.createSymbolicLink(File(drives,"z:").toPath(),files.parentFile!!.toPath())
        branches.forEach { File(wine,it).writeText("fixture") }
        val tmp = File(wine,"savereg.tmp").apply { writeText("fixture") }
        val resolved = requireNotNull(M80Registry.resolveHome(files, File(direct,"xuser-wow_forever")))
        assertEquals(shared, resolved)
        assertEquals(State.MOVED, M80Registry.before(resolved, root, hold, false, {false}, ::meta,150L))
        assertFalse(tmp.exists())
        assertTrue(Files.isSymbolicLink(alias.toPath()))
        assertTrue(Files.isSymbolicLink(File(drives,"g:").toPath()))
        assertEquals("ok",gameMarker.readText())
    }

    @Test fun conflictingAliasOrLinkedActualFolderCannotRedirectRecovery() {
        val (files,direct,shared) = sharedLayout()
        val path = File(direct,"xuser-wow_forever")
        val alias = File(shared,"xuser")
        val other = temp.newFolder("foreign")
        Files.createSymbolicLink(alias.toPath(), other.toPath())
        assertNull(M80Registry.resolveHome(files, path))
        Files.delete(alias.toPath())
        val real = File(shared,"xuser-wow_forever").toPath()
        Files.delete(real)
        Files.createSymbolicLink(real, other.toPath())
        assertNull(M80Registry.resolveHome(files, path))
    }
}
