package app.gamenative.wow

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import app.gamenative.wow.M80Wine.Outcome
import java.io.File
import kotlinx.coroutines.runBlocking
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class M80WineTest {
    private val context: Context = ApplicationProvider.getApplicationContext()
    private val prefix = "/isolated/unique-private-file.check/stop"

    @Test fun recordingErrorCodeAloneCannotPassProbe() {
        assertNull(M80Wine.observe("app said c0000018", prefix))
        assertNull(M80Wine.observe("wine: cannot use directory /different/prefix", prefix))
        assertNull(M80Wine.observe("wine: cannot use directory /other", ""))
        assertEquals(Outcome.OTHER, M80Wine.classify(1, null))
        assertEquals(Outcome.OTHER, M80Wine.classify(0, Outcome.REACHED_PREFIX))
        assertEquals(Outcome.OTHER, M80Wine.classify(137, Outcome.CONFLICT))
        assertEquals(Outcome.TIMED_OUT, M80Wine.classify(null, Outcome.REACHED_PREFIX))
    }

    @Test fun distinguishConflictingAddressesAndTheIntentionalStop() {
        val failure = "000c:err:virtual:virtual_alloc_first_teb wine: failed to map the shared user data: c0000018"
        val reached = "wine: cannot use directory $prefix : Not a directory"
        assertEquals(Outcome.CONFLICT, M80Wine.classify(1, M80Wine.observe(failure, prefix)))
        assertEquals(Outcome.REACHED_PREFIX, M80Wine.classify(1, M80Wine.observe(reached, prefix)))
        assertEquals(Outcome.LOADER, M80Wine.classify(1, M80Wine.observe("CANNOT LINK EXECUTABLE", prefix)))
        assertNull(M80Wine.observe(failure.replace("c0000018", "c0000017"), prefix))
    }

    @Test fun aPrivateRegularFileIsNotAValidPrefix() {
        val marker = File.createTempFile("test-m80-wine-", ".check", context.noBackupFilesDir)
        try {
            assertTrue(marker.isFile)
            assertFalse(File(marker, "stop").mkdirs())
            assertFalse(File(marker, "stop").exists())
            assertEquals(0L, marker.length())
        } finally { marker.delete() }
    }

    @Test fun lossOfRuntimeDoesNotCreateAnyWineOrLoginState() = runBlocking {
        M80Wine.choose(context, false)
        assertFalse(M80Wine.selected(context))
        assertNull(M80Wine.check(context))
        assertFalse(File(context.filesDir, "imagefs_shared/proton/proton-11.0-3-arm64ec").exists())
        assertTrue(context.noBackupFilesDir.listFiles().orEmpty().none { it.name.startsWith("m80-wine-") })
        assertFalse(M80Wine.selected(context))
    }

    @Test fun onlyTheCompactOptionUsesAnInstalledMinimalLibrary() {
        val lib = File(context.cacheDir, "private-wine-test").also { it.mkdirs() }
        M80Wine.choose(context, true)
        assertFalse(M80Wine.preferMinimal(context, lib))
        File(lib, "libredirect-bionic-wx-minimal.so").writeText("test")
        assertTrue(M80Wine.preferMinimal(context, lib))
        M80Wine.choose(context, false)
        assertFalse(M80Wine.preferMinimal(context, lib))
    }

    @Test fun outcomeCountsDoNotDependOnOrder() {
        val hits = listOf(Outcome.CONFLICT, Outcome.REACHED_PREFIX, Outcome.LOADER, Outcome.TIMED_OUT, Outcome.OTHER, Outcome.REACHED_PREFIX)
        assertEquals(M80Wine.Score(2, 1, 3), M80Wine.Score.of(hits))
        assertEquals(M80Wine.Score.of(hits), M80Wine.Score.of(hits.reversed()))
    }
}
