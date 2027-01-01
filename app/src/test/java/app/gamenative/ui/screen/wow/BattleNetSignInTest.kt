package app.gamenative.ui.screen.wow

import android.app.Application
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.SessionCleanupJob
import app.gamenative.ui.screen.xserver.GameLaunch
import app.gamenative.wow.product.WowProduct
import io.mockk.mockk
import java.io.File
import java.nio.file.Files
import kotlinx.coroutines.Job
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class, sdk = [34])
class BattleNetSignInTest {
    private val app: Application = ApplicationProvider.getApplicationContext()
    private val root = Files.createTempDirectory("login").toFile()
    private val flavor = File(root, WowProduct.FOREVER.flavorDir)
    private val file = File(flavor, "login.txt")
    private val login = BattleNetSignIn.Login("player@example.com", "secret")

    private fun write(root: File = this.root) = BattleNetSignIn.writeLoginFile(app, root, WowProduct.FOREVER, login)

    /** What is left when Android ends the app: the file and the stored list, without the watcher. */
    private fun endApp() {
        val watcher = BattleNetSignIn::class.java.getDeclaredField("watcher").apply { isAccessible = true }
        (watcher.get(BattleNetSignIn) as Job).cancel()
        watcher.set(BattleNetSignIn, null)
    }

    private fun waitUntilGone() {
        val end = System.currentTimeMillis() + 5_000
        while (file.exists() && System.currentTimeMillis() < end) Thread.sleep(50)
        assertFalse(file.exists())
    }

    @Before
    fun setUp() = GameLaunch.end()

    @After
    fun tearDown() {
        flavor.setWritable(true)
        BattleNetSignIn.removeLoginFile(app, root)
        BattleNetSignIn.lifetimeMs = 600_000L
        root.deleteRecursively()
    }

    @Test
    fun aNormalLoginWipesTheFile() {
        write()
        assertEquals("player@example.com\nsecret\n", file.readText())
        Thread.sleep(1_500)
        assertTrue("the game may still need it", file.exists())

        File(flavor, "Logs").mkdirs()
        File(flavor, "Logs/Hotfix.log").writeBytes(ByteArray(50_001))
        waitUntilGone()
        assertFalse(BattleNetSignIn.wipeLeftLoginFile(app))
    }

    @Test
    fun aWrongPasswordAndASecondTryKeepTheFileUntilTheLimit() {
        BattleNetSignIn.lifetimeMs = 3_000L
        write()
        // The client logs little before the login has gone through.
        File(flavor, "Logs").mkdirs()
        File(flavor, "Logs/Hotfix.log").writeBytes(ByteArray(1_000))
        Thread.sleep(1_500)
        assertTrue(file.exists())
        assertTrue("the job leaves a start of this process alone", BattleNetSignIn.wipeLeftLoginFile(app))
        assertTrue(file.exists())
        waitUntilGone()
    }

    @Test
    fun aSecondAttemptKeepsItsFileUntilItsOwnWatcherEnds() {
        BattleNetSignIn.lifetimeMs = 3_000L
        write()
        Thread.sleep(1_000)
        write()

        Thread.sleep(2_500)
        assertTrue("the first attempt's watcher took the second attempt's file", file.exists())
        Thread.sleep(1_500)
        assertFalse(file.exists())
    }

    @Test
    fun theJobWipesWhatAnAppEndedBeforeTheLoginLeft() {
        write()
        val waiting = app.getSystemService(JobScheduler::class.java).allPendingJobs.single()
        assertEquals("a job is waiting from the start", SessionCleanupJob.DURING_LOGIN_MS, waiting.minLatencyMillis)
        val other = File(flavor, "notes.txt").apply { writeText("mine") }
        val otherLogin = File(root, "${WowProduct.BETA.flavorDir}/login.txt").apply { parentFile?.mkdirs(); writeText("not the app's") }
        endApp()

        val job = Robolectric.buildService(SessionCleanupJob::class.java).create().get()
        assertTrue(job.onStartJob(mockk<JobParameters>(relaxed = true)))
        waitUntilGone()
        assertEquals("mine", other.readText())
        assertEquals("the job only takes what the app wrote", "not the app's", otherLogin.readText())
    }

    @Test
    fun anAppEndedAfterTheLoginLeavesNothing() {
        write()
        BattleNetSignIn.removeLoginFile(app, root)
        assertFalse(BattleNetSignIn.isHandingOver)
        file.writeText("the player's own")

        assertFalse(BattleNetSignIn.wipeLeftLoginFile(app))
        assertTrue("no longer on the list", file.exists())
    }

    @Test
    fun aFileInAnEarlierGameFolderIsStillFound() {
        write()
        endApp()
        BattleNetSignIn.removeLoginFile(app, File(root, "another"))
        assertFalse(file.exists())
    }

    @Test
    fun aFolderThatIsAwayIsLookedAtAgainWhenItIsBack() {
        write()
        endApp()
        val away = File(root.path + "-away")
        assertTrue(root.renameTo(away))
        assertFalse("nothing to do while the card is out", BattleNetSignIn.wipeLeftLoginFile(app))

        assertTrue(away.renameTo(root))
        assertTrue(file.exists())
        assertFalse(BattleNetSignIn.wipeLeftLoginFile(app))
        assertFalse(file.exists())
    }

    @Test
    fun aReadOnlyFolderIsTriedAgain() {
        write()
        endApp()
        assertTrue(flavor.setWritable(false))
        assertTrue("the job has to look again", BattleNetSignIn.wipeLeftLoginFile(app))
        assertFalse("the login itself is gone already", file.readText().contains("secret"))

        flavor.setWritable(true)
        assertFalse(BattleNetSignIn.wipeLeftLoginFile(app))
        assertFalse(file.exists())
    }

    @Test
    fun aGameFolderThatCannotBeWrittenLeavesNoFile() {
        val blocked = File(root, "blocked").apply { writeText("a file, not a folder") }
        write(blocked)
        BattleNetSignIn.removeLoginFile(app, blocked)
        assertEquals("a file, not a folder", blocked.readText())
    }

    @Test
    fun theListHoldsPathsOnly() {
        write()
        val stored = app.getSharedPreferences("battle_net_login_file", Context.MODE_PRIVATE).all.toString()
        assertTrue(stored.contains(file.path))
        assertFalse(stored.contains("player@example.com") || stored.contains("secret"))
    }
}
