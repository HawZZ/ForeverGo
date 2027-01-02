package app.gamenative.wow.debug

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RecordedExitTest {
    private val start = 1800000000000L
    private fun row(name: String, code: Int, time: Long = start) =
        "$time EXIT status=$code (0x${code.toUInt().toString(16)}) pid=125 ppid=123 pgrp=121 name=($name) cmd=[abc]"

    @Test
    fun reportsFailedChildWhenTheHelperAndLauncherBothReturnedZero() {
        val lines = sequenceOf(
            row("Wow-arm64.exe", -2147483391),
            row("wow-session-bri", 0) + " Wow-arm64.exe",
            row("explorer.exe", 0),
        )
        assertEquals("Wow-arm64.exe exit 0x80000101", RecordedExit.summarize(lines, start))
    }

    @Test
    fun ignoresCommandLineMatchesAndTextOutsideTheHeader() {
        assertNull(RecordedExit.summarize(sequenceOf(row("start.exe", 0) + " name=(Wow-arm64.exe)", "not an exit"), start))
    }

    @Test
    fun doesNotReuseAnOldFailureWhenTheNextLaunchHasNoRecording() {
        assertNull(RecordedExit.summarize(sequenceOf(row("Wow-arm64.exe", -1, start - 1)), start))
    }

    @Test
    fun bootFailureHasItsOwnLabel() {
        assertEquals("wineboot.exe exit 0x00000001", RecordedExit.summarize(sequenceOf(row("wineboot.exe", 1)), start))
        assertNull(RecordedExit.summarize(sequenceOf(row("wineboot.exe", 0)), start))
    }

    @Test
    fun zeroChildExitTakesPriorityOverBootAndNeverIncludesArguments() {
        val lines = sequenceOf(row("wineboot.exe", 1), row("WOW-ARM64.EXE", 0) + " private text")
        assertEquals("Wow-arm64.exe exit 0x00000000", RecordedExit.summarize(lines, start))
    }

    @Test
    fun declinesAmbiguousOrMalformedRecords() {
        assertNull(RecordedExit.summarize(sequenceOf(row("Wow-arm64.exe", 0), row("Wow-arm64.exe", 1)), start))
        assertNull(RecordedExit.summarize(sequenceOf(row("Wow-arm64.exe", 1).replace("0x1", "0xabcd")), start))
        assertNull(RecordedExit.summarize(sequenceOf(row("Wow-arm64.exe", 1).replace("status=1", "status=8888888888")), start))
        assertNull(RecordedExit.summarize(emptySequence(), start))
    }

    @Test
    fun identifiesAndroidLoaderByTheActualNameAndKeepsTheBridgeStatus() {
        val lines = sequenceOf(
            row("linker64", 1) + " wineboot.exe",
            row("wow-session-bri", 7) + " Wow-arm64.exe",
            row("linker64", 1) + " explorer.exe",
        )
        assertEquals("linker64 exit 0x00000001, wow-session-bri exit 0x00000007", RecordedExit.summarize(lines, start))
    }

    @Test
    fun avoidsReportingUnrelatedEarlyFailuresWhenThereIsAGameExit() {
        val lines = sequenceOf(row("linker64", 1), row("Wow-arm64.exe", -1073741819))
        assertEquals("Wow-arm64.exe exit 0xC0000005", RecordedExit.summarize(lines, start))
    }

    @Test
    fun helperSuccessDoesNotPromoteAnUnrelatedEarlyFailureToGameExit() {
        val lines = sequenceOf(row("linker64", 1), row("wineboot.exe", 0), row("wow-session-bri", 0))
        assertNull(RecordedExit.summarize(lines, start))
    }

    private fun fault(at: Long = start) =
        "100 $at wine I 123.456:0060:0064:err:vulkan:vkDestroySwapchainKHR Exception 0xc0000005 in Unix call."

    @Test
    fun labelsTheSwapchainExceptionSeparatelyEvenWhenNoGameExitWasWritten() {
        val directory = java.nio.file.Files.createTempDirectory("exit-report").toFile()
        try {
            val signals = File(directory, "signals.log")
            signals.writeText(row("linker64", 1) + "\n" + row("wow-session-bri", 0))
            File(directory, "wine.log").writeText(fault())
            val label = "vkDestroySwapchainKHR exception 0xC0000005"
            assertEquals(label, RecordedExit.read(signals, start))
            signals.writeText(row("Wow-arm64.exe", -1))
            assertEquals("Wow-arm64.exe exit 0xFFFFFFFF, $label", RecordedExit.read(signals, start))
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun ignoresOlderOrInjectedWineTextAndSupportsRotatedRecordings() {
        val directory = java.nio.file.Files.createTempDirectory("rotated-report").toFile()
        try {
            val signals = File(directory, "signals.log").apply { writeText(row("wow-session-bri", 0)) }
            File(directory, "wine.log").writeText(fault(start - 1) + "\n" + fault() + " private\n\t" + fault())
            File(directory, "wine_flight.log").writeText(fault())
            assertNull(RecordedExit.read(signals, start))
            val previous = File(directory, "wine.previous.log")
            previous.writeText(fault())
            assertEquals("vkDestroySwapchainKHR exception 0xC0000005", RecordedExit.read(signals, start))
            previous.delete()
            assertNull(RecordedExit.read(signals, start))
        } finally {
            directory.deleteRecursively()
        }
    }

    @Test
    fun onlyReadsAnExistingBoundedSignalFile() {
        val file = File.createTempFile("recorded-exit", ".log")
        try {
            file.writeText(row("Wow-arm64.exe", -1))
            assertEquals("Wow-arm64.exe exit 0xFFFFFFFF", RecordedExit.read(file, start))
            java.io.RandomAccessFile(file, "rw").use { it.setLength(4_194_305L) }
            assertNull(RecordedExit.read(file, start))
            file.delete()
            assertNull(RecordedExit.read(file, start))
        } finally {
            file.delete()
        }
    }
}
