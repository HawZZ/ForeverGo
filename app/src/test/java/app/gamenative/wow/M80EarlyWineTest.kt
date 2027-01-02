package app.gamenative.wow

import app.gamenative.wow.debug.Mate80Evidence
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.concurrent.TimeUnit
import org.junit.Assert.*
import org.junit.Test

class M80EarlyWineTest {
    private val conflict = "000c:err:virtual:virtual_alloc_first_teb wine: failed to map the shared user data: c0000018"

    private class Exit(private val result: Int, private val fast: Boolean = true) : Process() {
        override fun getOutputStream() = ByteArrayOutputStream()
        override fun getInputStream() = ByteArrayInputStream(byteArrayOf())
        override fun getErrorStream() = ByteArrayInputStream(byteArrayOf())
        override fun waitFor() = result
        override fun exitValue() = result
        override fun waitFor(time: Long, unit: TimeUnit): Boolean {
            assertTrue(unit.toMillis(time) in 1..350)
            return fast
        }
        override fun destroy() = fail("A run should never kill the active child")
    }
    private fun output(out: M80EarlyWine.Output, line: String = conflict, clean: Boolean = true) {
        out.line(line)
        out.end(true)
        out.end(clean)
    }

    @Test fun neverInterpretsUnrelatedCommandLines() {
        val name = "request-00000000-0000-4000-a000-000000000000.txt"
        val launch = "C:\\wow-session\\wow-session-bridge.exe C:\\wow-session\\$name G:\\_forever_\\Wow-arm64.exe -launcherlogin -uid TEST"
        assertEquals(name, M80EarlyWine.requestName(launch))
        assertNull(M80EarlyWine.requestName(launch.substringAfter(".txt ")))
        assertNull(M80EarlyWine.requestName(launch.replace(name, "..\\$name")))
        assertNull(M80EarlyWine.requestName(launch.replace(name, "a.txt")))
        assertNull(M80EarlyWine.requestName(launch.replace("bridge.exe", "other.exe")))
        assertNull(M80EarlyWine.requestName(launch.replace(".txt ", ".txt.older ")))
    }

    @Test fun oneConfirmedConflictThenSuccessReturnsTheLiveChild() {
        val ev = Mate80Evidence()
        val good = Exit(0, false)
        var calls = 0
        val process = M80EarlyWine(ev::beforeLogin, ev::restarting, ev::watching).start { out ->
            if (calls++ == 0) {
                ev.observe(conflict)
                output(out)
                Exit(1)
            } else good
        }
        assertSame(good, process)
        assertEquals(2, calls)
        ev.webStage(true, true)
        assertEquals("Wine startup monitored, Wine pre-login restarts 1, browser opened, game launch requested", ev.summary(0))
    }

    @Test fun stopsAtThreeColdStartsEvenOnIdenticalErrors() {
        var runs = 0
        var restarts = 0
        val returned = M80EarlyWine({ true }, { restarts++ }).start {
            runs++
            output(it)
            Exit(1)
        }
        assertEquals(3,runs)
        assertEquals(2,restarts)
        assertEquals(1, returned.exitValue())
    }

    @Test fun blockedOnAnyOtherExitEvenWithTheSameMessage() {
        for (code in listOf(0, -1, 12, 137, 9)) {
            val original = Exit(code)
            val only = M80EarlyWine({ true }, { fail("Bad restart") }).start {
                output(it)
                original
            }
            assertSame(original,only)
        }
    }

    @Test fun rejectsGenericOrUnconfirmedFailures() {
        for (line in listOf("", "error c0000018", "err:virtual:virtual_alloc_first_teb error c0000018",
            conflict.replace("0018","0017"), "wine: could not load library")) {
            M80EarlyWine({ true }, { fail("Bad restart") }).start { output(it,line); Exit(1) }
        }
        M80EarlyWine({true},{fail("Broken stream")}).start { output(it, clean = false); Exit(1) }
        M80EarlyWine({true},{fail("Missing stream")}).start { it.line(conflict);it.end(true);Exit(1) }
    }

    @Test fun rejectsASlowExitAndAChangedRequest() {
        M80EarlyWine({true},{fail("Slow launch")}).start { output(it);Exit(1,false) }
        M80EarlyWine({false},{fail("Changed request")}).start { output(it);Exit(1) }
        M80EarlyWine({error("cancelled")},{fail("Cancelled")}).start { output(it);Exit(1) }
    }

    @Test fun doesNotReuseAConflictFromAPreviousProcess() {
        var restarts = 0
        val returned = M80EarlyWine({true}, {restarts++}).start {
            output(it, if (restarts == 0) conflict else "")
            Exit(1)
        }
        assertEquals(1,restarts)
        assertEquals(1,returned.exitValue())
    }

    @Test fun noRestartAfterBrowserOrHandoffOrGameActivity() {
        val actions = listOf<(Mate80Evidence) -> Unit>(
            {it.webStage(true,false)}, {it.webStage(false,true)}, {it.mapped()},
            {it.observe("Actual swap chain")}, {it.observe("Using feature level D3D_FEATURE_LEVEL_11_0")},
        )
        for (action in actions) {
            val ev = Mate80Evidence()
            M80EarlyWine(ev::beforeLogin, {fail("Late restart")}).start {
                output(it)
                action(ev)
                Exit(1)
            }
            assertFalse(ev.beforeLogin())
        }
    }

    @Test fun stageFlagsAndConfigAreSeparateFromRuntimeMode() {
        val ev = Mate80Evidence()
        ev.webStage(true,true)
        ev.observe(conflict)
        ev.observe("info:  dxgi.syncInterval = 1")
        ev.observe("info:  dxvk.tearFree = True")
        ev.observe("Present mode: VK_PRESENT_MODE_MAILBOX_KHR (dynamic: yes)")
        ev.gameContent()
        assertFalse(ev.summary(null)!!.contains("window updated"))
        ev.mapped()
        ev.gameContent()
        assertEquals(
            "browser opened, game launch requested, Wine address conflict after request, DXVK config sync 1, DXVK config tearFree, DXVK Mailbox, dynamic present on, game window mapped, game window updated",
            ev.summary(null),
        )
    }
}
