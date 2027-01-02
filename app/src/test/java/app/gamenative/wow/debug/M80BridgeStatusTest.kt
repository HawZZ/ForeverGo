package app.gamenative.wow.debug

import app.gamenative.BuildConfig
import java.io.File
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class M80BridgeStatusTest {
    @get:Rule val folder = TemporaryFolder()
    private val start = "12:00:00 app: [00000000-0000-4000-8000-000000000000] browser login started (app ${BuildConfig.VERSION_NAME}, portal CN, zhCN, build 71619)\n"
    private val read = "12:00:00 helper: read the launch request\r\n"
    private val failure = "12:00:03 helper: stopped at step 12 (Windows error 2)\r\n"
    private val began = "12:00:02 helper: started the game\r\n"
    private val ended = "12:00:20 helper: the game exited\r\n"
    private fun check(s: String): String? {
        val f = folder.newFile()
        f.writeText(s)
        return M80BridgeStatus(f.canonicalFile,0L,100L).describe(100L)
    }

    private val exit = "12:00:19 helper: game exit code 0xC0000005\r\n"

    @Test fun windowsExitIsIndependentFromTheLauncherStatus() {
        for (code in listOf("C0000005", "00000000", "FFFFFFFF", "00000103")) {
            assertEquals("helper saw game exit, game exit code 0x$code",
                check(start + read + began + exit.replace("C0000005", code) + ended))
        }
    }

    @Test fun noStaleUnfinishedDuplicatedReorderedOrArbitraryCode() {
        for (payload in listOf(exit + began + ended, began + ended + exit, began + exit,
            began + exit + exit + ended, exit + failure, ended + began, began + exit.replace("5", "5x") + ended,
            began + exit.replace("C0000005", "1234") + ended, began + exit + ended + start)) {
            assertNull(check(start + read + payload))
        }
    }

    @Test fun onlyTheConfirmedNumericCodeIsPublished() {
        assertEquals("helper step 12 Windows error 2", check(start+read+"discarded text\n"+failure))
        assertEquals("helper step 7 Windows error 5", check(start+read+failure.replace("step 12","step 7").replace("error 2","error 5")))
    }

    @Test fun canTellWhetherWindowsCreatedAProcess() {
        assertNull(check(start+read))
        assertEquals("helper started game",check(start+read+began))
        assertEquals("helper saw game exit",check(start+read+began+ended))
    }

    @Test fun rejectsOtherVersionsOverlapsInvalidCodesAndPartialReads() {
        for (case in listOf(
            start.replace("portal CN","portal EU")+failure,
            start.replace(BuildConfig.VERSION_NAME,"old-app")+failure,
            start+failure+start, start+read+read+failure, start+failure+failure, start+began+failure,
            start+failure.trimEnd(), start+failure.replace("step 12","step 99"), start+failure.replace("error 2","error 4294967296"),
            failure, "wrong"+start+failure, start+"z".repeat(40000)+"\n"+failure,
        )) assertNull(check(case))
    }

    @Test fun aNewLaunchCannotReuseThePreviousCode() {
        val file = folder.newFile().canonicalFile
        file.writeText(start+read+failure)
        val status = M80BridgeStatus(file,file.length(),200L)
        assertNull(status.describe(200L))
        file.appendText(start+read+began)
        assertEquals("helper started game",status.describe(200L))
        assertNull(status.describe(100L))
        file.writeText("")
        assertNull(status.describe(200L))
    }

    @Test fun symlinkIsNeverRead() {
        val file = folder.newFile().canonicalFile
        file.writeText(start+read+failure)
        val link = File(file.parentFile, "alternate")
        java.nio.file.Files.createSymbolicLink(link.toPath(),file.toPath())
        assertNull(M80BridgeStatus(link,0L,100L).describe(100L))
    }
}
