package me.skln.servicekeeper

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import rikka.shizuku.Shizuku
import java.io.BufferedReader
import java.io.InputStreamReader

object ShizukuExecutor {

    data class StartResult(val ok: Boolean, val detail: String?)

    private val broadcastStartActionCache = mutableMapOf<String, List<String>>()

    fun isReady(): Boolean = try {
        Shizuku.pingBinder() && Shizuku.checkSelfPermission() == android.content.pm.PackageManager.PERMISSION_GRANTED
    } catch (e: Exception) {
        false
    }

    fun exec(command: String): String? {
        if (!isReady()) return null
        return try {
            val process = ShizukuHelper.newProcess(
                arrayOf("sh", "-c", "$command 2>&1"),
                null,
                "/"
            )
            val reader = BufferedReader(InputStreamReader(process.inputStream))
            val output = StringBuilder()
            var line: String?
            while (reader.readLine().also { line = it } != null) {
                output.appendLine(line)
            }
            process.waitFor()
            output.toString()
        } catch (e: Exception) {
            null
        }
    }

    fun isServiceRunning(packageName: String, serviceClass: String): Boolean {
        val output = exec("dumpsys activity services $packageName") ?: return false
        return parseDumpsysServices(output).any { (pkg, cls) ->
            pkg == packageName && cls == serviceClass
        }
    }

    internal fun parseDumpsysServices(output: String): List<Pair<String, String>> {
        val re = Regex(
            """ServiceRecord\{(?:0x)?[0-9a-f]+ +u\d+ +([^\s/}]+)/([^\s}]+)""",
            RegexOption.IGNORE_CASE
        )
        val matches = re.findAll(output).toList()
        val deadRe = Regex("""^\s*app=null\b""", RegexOption.MULTILINE)
        return matches.mapIndexedNotNull { i, match ->
            // app=null means the record has no live process.
            val blockEnd = if (i + 1 < matches.size) matches[i + 1].range.first else output.length
            if (deadRe.containsMatchIn(output.substring(match.range.last + 1, blockEnd))) return@mapIndexedNotNull null
            val pkg = match.groupValues[1]
            var cls = match.groupValues[2]
            if (cls.startsWith(".")) cls = pkg + cls
            Pair(pkg, cls)
        }
    }

    fun startServiceDetailed(
        context: Context,
        service: PendingRelaunchQueue.Entry,
        appRestartEnabled: Boolean = false,
        allowAppRestartNow: Boolean = true
    ): StartResult {
        val packageName = service.packageName
        val serviceClass = service.serviceClass
        val component = "$packageName/$serviceClass"
        val result = exec("am start-foreground-service -n $component")
        if (result == null || result.contains("Error", ignoreCase = true)) {
            // Fallback for older APIs or non-foreground services
            val fallback = exec("am startservice -n $component")
            if (fallback != null && !fallback.contains("Error", ignoreCase = true)) {
                return StartResult(true, "restart method: direct startservice")
            }

            var noRelaunch: String? = null
            if (appRestartEnabled) {
                if (allowAppRestartNow) {
                    val quick = tryBroadcastStartFallback(packageName, serviceClass, quick = true)
                    if (quick.ok) return quick
                    val relaunch = relaunchAutomatically(context, service)
                    // Keep behavior consistent with manual restart path in Dart.
                    // App launch fallback is considered a successful recovery trigger
                    // even when service visibility in dumpsys is delayed.
                    if (relaunch == Relaunch.LAUNCHED) {
                        return StartResult(true, "restart method: app launch")
                    }
                    noRelaunch = relaunch.heldBecause?.let { "app relaunch held: $it" } ?: "app relaunch failed"
                } else {
                    noRelaunch = "app relaunch skipped: device in active use or playing media"
                }
            }

            val broadcast = tryBroadcastStartFallback(packageName, serviceClass, quick = false)
            if (broadcast.ok) return broadcast

            // Accessibility services cannot be started via am, toggle the settings key instead.
            val a11y = tryAccessibilityToggle(packageName, serviceClass)
            if (a11y.ok) return a11y

            val reason = if (fallback == null) {
                parseAmError(result) ?: "Shizuku returned null"
            } else {
                parseAmError(fallback) ?: fallback.trim()
            }
            val parts = listOfNotNull(
                noRelaunch,
                broadcast.detail?.takeIf { it.isNotBlank() }?.let { "broadcast fallback failed: $it" },
                a11y.detail?.takeIf { it.isNotBlank() }
            )
            val detail = if (parts.isEmpty()) reason else "$reason; ${parts.joinToString("; ")}"
            return StartResult(false, detail)
        }
        return StartResult(true, "restart method: direct start-foreground-service")
    }

    /** Returns (packageName, className) of the currently foregrounded activity, or null. */
    fun getForegroundApp(): Pair<String, String>? {
        val output = exec("dumpsys activity activities") ?: return null
        val re = Regex(
            """ResumedActivity: ActivityRecord\{(?:0x)?[0-9a-f]+ +u\d+ +([^\s/]+)/([^\s}]+)""",
            RegexOption.IGNORE_CASE
        )
        val match = re.find(output) ?: return null
        val pkg = match.groupValues[1]
        var cls = match.groupValues[2]
        if (cls.startsWith(".")) cls = pkg + cls
        return Pair(pkg, cls)
    }

    private val relauncher =
        AppRelauncher(::exec, ::getForegroundApp, android.os.SystemClock::sleep, android.os.SystemClock::elapsedRealtime)

    /** Opens the app, says why in a toast, and returns to the previous one. Blocking. */
    fun relaunchApp(context: Context, packageName: String): Boolean =
        relauncher.relaunch(packageName) {
            // Android 12+ cuts toasts off after two lines, so keep this text short.
            val text = context.appString(R.string.relaunch_toast, context.getAppName(packageName))
            Handler(Looper.getMainLooper()).post {
                Toast.makeText(context, text, Toast.LENGTH_LONG).show()
            }
        }

    private val automaticRelaunch = Any()

    /**
     * Relaunches the app unless the user stops the countdown or media is playing. If it is held
     * back, [service] is queued to try again later. Blocking, one countdown at a time.
     */
    internal fun relaunchAutomatically(context: Context, service: PendingRelaunchQueue.Entry): Relaunch {
        val pkg = service.packageName
        fun media() = Relaunch.MEDIA.takeIf { DeviceIdleChecker.isWaitingForMedia(context) }
        val outcome = synchronized(automaticRelaunch) {
            if (relauncher.launchedRecently(pkg)) Relaunch.LAUNCHED
            else RelaunchHolds.of(context, pkg)
                ?: media()
                ?: RelaunchCountdown.ask(context, pkg, service.serviceClass)
                ?: media()
                ?: if (relaunchApp(context, pkg)) Relaunch.LAUNCHED else Relaunch.FAILED
        }
        if (outcome.heldBecause != null) PendingRelaunchQueue.enqueue(context, service)
        return outcome
    }

    private fun tryAccessibilityToggle(packageName: String, serviceClass: String): StartResult {
        val current = exec("settings get secure enabled_accessibility_services")?.trim()
            ?: return StartResult(false, null)
        if (current == "null" || current.isEmpty()) return StartResult(false, null)

        val entries = current.split(":")
        val target = "$packageName/$serviceClass"
        // Entries may use short-form (pkg/.Class); expand before comparing
        val found = entries.firstOrNull { entry ->
            val slash = entry.indexOf('/')
            if (slash < 0) return@firstOrNull false
            val pkg = entry.substring(0, slash)
            var cls = entry.substring(slash + 1)
            if (cls.startsWith(".")) cls = pkg + cls
            "$pkg/$cls" == target
        } ?: return StartResult(false, null) // not an accessibility service

        // Disable: remove from settings list
        val without = entries.filter { it != found }
        if (without.isEmpty()) {
            exec("settings delete secure enabled_accessibility_services")
        } else {
            exec("settings put secure enabled_accessibility_services ${without.joinToString(":")}")
        }
        Thread.sleep(1000)

        // Re-enable: add back in original format (preserves short-form if that's how it was stored)
        val afterDisable = exec("settings get secure enabled_accessibility_services")?.trim()
        val restored = if (afterDisable == null || afterDisable == "null" || afterDisable.isEmpty()) {
            found
        } else {
            "$afterDisable:$found"
        }
        exec("settings put secure enabled_accessibility_services $restored")
        Thread.sleep(2000)

        return if (isServiceRunning(packageName, serviceClass)) {
            StartResult(true, "restart method: accessibility toggle")
        } else {
            StartResult(false, "accessibility toggle attempted but service not detected running")
        }
    }

    /**
     * [quick] tries only the two likeliest start actions (2s each). Used when an app launch can
     * follow, since apps with many matching actions would otherwise delay it by 20s or more.
     */
    private fun tryBroadcastStartFallback(packageName: String, serviceClass: String, quick: Boolean): StartResult {
        val all = getBroadcastStartActions(packageName)
        val actions = if (quick) all.filter { it.contains("START_SERVICE", ignoreCase = true) }.take(2) else all
        if (actions.isEmpty()) {
            return StartResult(false, "no matching exported start/toggle broadcast actions found")
        }

        val tried = mutableListOf<String>()
        for (action in actions) {
            tried += action
            exec(
                "am broadcast --user 0 --include-stopped-packages " +
                    "-a $action -p $packageName"
            )

            Thread.sleep(2000)
            if (isServiceRunning(packageName, serviceClass)) {
                return StartResult(true, "restart method: broadcast fallback ($action)")
            }
        }

        return StartResult(false, "tried actions: ${tried.joinToString(", ")}")
    }

    private fun getBroadcastStartActions(packageName: String): List<String> {
        broadcastStartActionCache[packageName]?.let { return it }

        val discovered = mutableListOf<String>()
        val output = exec("dumpsys package $packageName")
        if (!output.isNullOrBlank()) {
            val re = Regex("Action: \"([^\"]+)\"")
            for (match in re.findAll(output)) {
                val action = match.groupValues.getOrNull(1) ?: continue
                val upper = action.uppercase()
                if (!upper.startsWith("${packageName.uppercase()}.")) continue
                if (upper.contains("START") || upper.contains("TOGGLE") || upper.contains("RESTART")) {
                    discovered += action
                }
            }
        }

        val guesses = listOf(
            "$packageName.INTENT_START_SERVICE",
            "$packageName.INTENT_RESTART_SERVICE",
            "$packageName.INTENT_TOGGLE_SERVICE",
            "$packageName.ACTION_START_SERVICE",
            "$packageName.ACTION_RESTART_SERVICE",
            "$packageName.ACTION_TOGGLE_SERVICE",
        )

        val deduped = linkedSetOf<String>()
        deduped.addAll(discovered)
        deduped.addAll(guesses)

        val result = deduped.toList()
        broadcastStartActionCache[packageName] = result
        return result
    }

    private fun parseAmError(output: String?): String? {
        if (output.isNullOrBlank()) return null
        val line = output.lineSequence().firstOrNull { it.trimStart().startsWith("Error:") }
            ?: return output.trim().ifBlank { null }
        return line.substringAfter("Error:", line).trim().ifBlank { null }
    }
}
