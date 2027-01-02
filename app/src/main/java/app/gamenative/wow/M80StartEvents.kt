package app.gamenative.wow

/** Counts allowlisted pre-ntdll events, never retains a process line. */
internal class M80StartEvents {
    private var reserved = 0
    private var occupied = 0
    private var restarted = 0
    private var failed = 0
    private var unsupported = 0

    @Synchronized
    fun observe(line: String) {
        when (line.trim()) {
            "M80Wine slot reserved" -> reserved++
            "M80Wine slot occupied" -> occupied++
            "M80Wine same entry" -> restarted++
            "M80Wine exec failed" -> failed++
            "M80Wine slot unsupported" -> unsupported++
        }
    }

    @Synchronized
    fun counts() = listOf(reserved, occupied, restarted, failed, unsupported)
    fun summary() = counts().takeIf { it.any { n -> n > 0 } }?.joinToString("/", prefix = "Wine slots ")
}
