package com.shaunkleyn.service_keeper

/** Turns ActivityManager log lines into stop events. No Android dependencies, so it is unit-testable. */
object StopLogParser {

    sealed interface Event {
        data class ServiceStopped(val packageName: String, val serviceClass: String) : Event
        data class ProcessDied(val packageName: String) : Event
        /** Logged when the kill is requested, so the process may still be alive for a moment. */
        data class ProcessKilled(val packageName: String) : Event
    }

    // "Force stopping service" (am force-stop) and "Stopping service:" (graceful/crash)
    private val serviceStopRe = Regex(
        """(?:Force stopping service|Stopping service:?)\s+ServiceRecord\{[^}]* u\d+ ([^\s/}]+)/([^\s}]+)""",
        RegexOption.IGNORE_CASE
    )

    // "Stopping service due to app idle: u0a128 -59s747ms pkg/.Class"
    private val idleStopRe = Regex(
        """Stopping service due to app idle: \S+ \S+ ([^\s/]+)/(\S+)""",
        RegexOption.IGNORE_CASE
    )

    // "Process pkg:proc (pid 123) has died"
    private val processDeathRe = Regex(
        """Process ([^\s(:]+)\S* \(pid \d+\) has died""",
        RegexOption.IGNORE_CASE
    )

    // "Killing 123:pkg:proc/u0a1 (adj 905): reason". Android logs no "has died" line for these.
    private val processKillRe = Regex("""Killing \d+:([^\s/:]+)[^\s/]*/\S+ \(adj """)

    // Runs on every ActivityManager line, so a plain text check comes before each regex.
    fun parse(line: String): Event? = when {
        line.contains("stopping service", ignoreCase = true) ->
            (serviceStopRe.find(line) ?: idleStopRe.find(line))?.let {
                val (pkg, cls) = it.destructured
                Event.ServiceStopped(pkg, if (cls.startsWith(".")) pkg + cls else cls)
            }
        line.contains("has died", ignoreCase = true) ->
            processDeathRe.find(line)?.let { Event.ProcessDied(it.groupValues[1]) }
        line.contains("Killing ") ->
            processKillRe.find(line)?.let { Event.ProcessKilled(it.groupValues[1]) }
        else -> null
    }
}
