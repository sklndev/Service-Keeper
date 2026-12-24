package me.skln.servicekeeper

import android.annotation.SuppressLint
import android.os.SystemClock

/**
 * Remembers which windows (tasks) are in front and puts them back exactly as they were.
 * `am start` cannot do that: it refuses private screens and leaves a relaunched app right
 * behind the user's app, where the Back button then leads.
 */
internal object TaskOrder {
    /** Ids to pass to [restoreCommand]: the task to end up in front comes last. */
    fun parse(dumpsys: String, relaunching: String): List<Int> {
        val mainDisplay = dumpsys.substringAfter("Display #0").substringBefore("\nDisplay #")
        val tasks = Regex("""^  \* Task\{\S+ #(\d+) .*""", RegexOption.MULTILINE).findAll(mainDisplay)
            // Leaves out floating windows, and the empty split screen that is always listed.
            .filter { "mode=fullscreen" in it.value }
            .filter { "type=undefined" !in it.value || "visible=true" in it.value }
            .take(2).toList()
        val front = tasks.firstOrNull() ?: return emptyList()
        val frontIsEnough = "type=home" in front.value || relaunching in front.value
        return (if (frontIsEnough) listOf(front) else tasks.reversed()).map { it.groupValues[1].toInt() }
    }

    /** Runs [main] with Shizuku's rights at [at] (elapsedRealtime), as starting it takes up to a second. */
    fun restoreCommand(apk: String, at: Long, tasks: List<Int>): String =
        "CLASSPATH='$apk' app_process / ${TaskOrder::class.java.name} $at ${tasks.joinToString(" ")}"

    const val DONE = "tasks restored"

    @SuppressLint("PrivateApi", "BlockedPrivateApi") // allowed for the shell user this runs as
    @JvmStatic
    fun main(args: Array<String>) {
        val manager = Class.forName("android.app.ActivityTaskManager").getMethod("getService").invoke(null)!!
        val focus = manager.javaClass.getMethod("setFocusedTask", Int::class.javaPrimitiveType)
        Thread.sleep((args[0].toLong() - SystemClock.elapsedRealtime()).coerceIn(0, 5_000))
        args.drop(1).forEach { focus.invoke(manager, it.toInt()) }
        println(DONE)
    }
}
