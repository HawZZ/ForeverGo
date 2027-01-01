package app.gamenative.wow

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MainThreadCoresTest {
    @Test fun onlyTwoOrMoreFasterCoresAreUsed() {
        assertEquals("Snapdragon 8 Elite", 0b1100_0000L, MainThreadCores.fastCores(List(6) { 3_532_800L } + List(2) { 4_320_000L }))
        assertEquals("one prime core", 0L, MainThreadCores.fastCores(List(7) { 2_000_000L } + 3_300_000L))
        assertEquals("all the same, or hidden", 0L, MainThreadCores.fastCores(List(8) { 0L }))
        assertEquals(0L, MainThreadCores.fastCores(emptyList()))
    }

    @Test fun findsTheGameAndNotWhatStartsIt() {
        fun runs(cmdline: String) = MainThreadCores.runs("Wow-arm64.exe", cmdline)
        assertTrue(runs("D:\\World of Warcraft\\_forever_\\Wow-ARM64.exe\u0000-d3d11\u0000"))
        assertTrue(runs("D:\\_forever_\\Wow-arm64.exe"))
        assertTrue(runs("D:\\_forever_\\Wow-arm64.exe -d3d11 C:\\x"))
        assertFalse(runs("C:\\windows\\system32\\explorer.exe\u0000/desktop=shell,1280x720\u0000D:\\_forever_\\Wow-arm64.exe\u0000"))
        assertFalse(runs("C:\\windows\\system32\\explorer.exe /desktop=shell D:\\_forever_\\Wow-arm64.exe"))
        assertFalse(runs("Z:\\wow-session-bridge.exe\u0000D:\\_forever_\\Wow-arm64.exe\u0000"))
        assertFalse(runs(""))
    }

    /** The command lines of a Proton 11 arm64ec container on a phone, where Wine's own name comes first. */
    @Test fun findsTheGameBehindWinesOwnName() {
        val game = "G:\\_forever_\\Wow-arm64.exe\u0000-launcherlogin\u0000-uid\u0000wowf\u0000-d3d11\u0000"
        fun runs(cmdline: String) = MainThreadCores.runs("wow-arm64", cmdline)
        assertTrue(runs("wine\u0000$game"))
        assertTrue(runs("/data/data/app.wowforeverytouch.dev/files/imagefs_shared/proton/proton-11.0-3-arm64ec/lib/wine/aarch64-unix/wine\u0000$game"))
        assertFalse("starts the game and ends", runs("wine\u0000wine\u0000$game"))
        assertFalse(runs("wine\u0000C:\\windows\\system32\\explorer.exe\u0000/desktop=shell,1280x720\u0000C:\\wow-session\\wow-session-bridge.exe\u0000$game"))
        assertFalse(runs("wine\u0000C:\\wow-session\\wow-session-bridge.exe\u0000$game"))
        assertFalse(runs("wine\u0000start.exe\u0000/exec\u0000explorer\u0000$game"))
        assertFalse(runs("wine\u0000./Utils/WowVoiceProxy.exe\u0000"))
        assertFalse(runs("wine"))
    }

    @Test fun theLogNamesProgramsAndNotTheirArguments() {
        assertEquals("Wow-arm64", MainThreadCores.program("wine\u0000G:\\_forever_\\Wow-arm64.exe\u0000-launcherlogin\u0000-token\u0000secret\u0000"))
        assertEquals("Wow-arm64", MainThreadCores.program("G:\\_forever_\\Wow-arm64.exe -launcherlogin -token secret"))
        assertEquals("WowVoiceProxy", MainThreadCores.program("wine\u0000./Utils/WowVoiceProxy.exe\u0000"))
        assertEquals("wineserver", MainThreadCores.program("/data/imagefs/opt/proton/bin/wineserver -token secret"))
    }
}
