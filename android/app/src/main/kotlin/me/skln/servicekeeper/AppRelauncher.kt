package me.skln.servicekeeper

/**
 * Opens an app so that it starts its own services, then returns to what was on screen before.
 * Every relaunch goes through one instance: two at once would each see the other's app as the
 * one to return to.
 */
internal class AppRelauncher(
    private val exec: (String) -> String?,
    private val foreground: () -> Pair<String, String>?,
    private val sleep: (Long) -> Unit,
    private val now: () -> Long,
) {
    private val launchedAt = mutableMapOf<String, Long>()

    @Synchronized
    fun relaunch(packageName: String, apk: String, onLaunched: () -> Unit = {}): Boolean {
        // One launch covers all services of an app that are found stopped around the same time.
        launchedAt[packageName]?.let { if (now() - it < SAME_LAUNCH_MS) return true }

        val previous = foreground()
        val tasks = TaskOrder.parse(exec("dumpsys activity activities").orEmpty(), packageName)
        val target = launcherOf(packageName) ?: return false
        if (!start(target)) return false
        launchedAt[packageName] = now()
        onLaunched()
        val returnAt = now() + SETTLE_MS
        if (tasks.isNotEmpty() &&
            exec(TaskOrder.restoreCommand(apk, returnAt, tasks))?.contains(TaskOrder.DONE) == true) return true

        // Fallback if this phone does not allow that.
        sleep((returnAt - now()).coerceAtLeast(0))
        if (previous?.first == packageName) return true // the user is already there
        val returned = previous != null &&
            // Most screens are private to their app. Its launcher brings the open app back instead.
            (start("${previous.first}/${previous.second}") ||
                launcherOf(previous.first)?.let { start(it, "-a $MAIN -c $LAUNCHER") } == true)
        if (!returned) exec("input keyevent 3") // HOME
        return true
    }

    private fun launcherOf(packageName: String): String? =
        exec("cmd package resolve-activity --brief -a $MAIN -c $LAUNCHER $packageName")
            ?.lineSequence()?.map { it.trim() }?.lastOrNull { it.contains('/') }

    private fun start(component: String, options: String = ""): Boolean {
        val output = exec("am start $options -n '$component'") ?: return false
        // A refusal is reported as an exception, without the word "error".
        return !output.contains("error", ignoreCase = true) && !output.contains("SecurityException")
    }

    private companion object {
        const val MAIN = "android.intent.action.MAIN"
        const val LAUNCHER = "android.intent.category.LAUNCHER"
        const val SETTLE_MS = 1_200L
        const val SAME_LAUNCH_MS = 15_000L
    }
}
