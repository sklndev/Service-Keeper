package me.skln.servicekeeper

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.widget.Toast

/** Finds a labelled element in a `uiautomator dump`. No Android dependencies, so it is unit-testable. */
object UiDump {
    data class Point(val x: Int, val y: Int)

    private val nodeRe = Regex("""<node [^>]*>""")
    private val boundsRe = Regex("""bounds="\[(\d+),(\d+)]\[(\d+),(\d+)]"""")
    private val packageRe = Regex(""" package="([^"]*)"""")

    /** Center of the element whose whole text or description is [label], in a package [allowed] accepts. */
    fun find(xml: String, label: String, allowed: (String) -> Boolean): Point? {
        val escaped = label.replace("&", "&amp;").replace("\"", "&quot;")
            .replace("<", "&lt;").replace(">", "&gt;")
        for (match in nodeRe.findAll(xml)) {
            val node = match.value
            if (!node.contains(" text=\"$escaped\"") && !node.contains(" content-desc=\"$escaped\"")) continue
            if (!allowed(packageRe.find(node)?.groupValues?.get(1) ?: continue)) continue
            val (left, top, right, bottom) = boundsRe.find(node)
                ?.groupValues?.drop(1)?.map { it.toInt() } ?: continue
            if (right > left && bottom > top) return Point((left + right) / 2, (top + bottom) / 2)
        }
        return null
    }
}

/**
 * Opens the old app and presses its Backup button through Shizuku, up to the share menu.
 * Shizuku cannot read the old app's data, but it can use its screens. Only exact labels inside
 * the old app are tapped. The share menu differs per phone and a wrong tap there would hand the
 * backup to another app, so that choice is always left to the user.
 *
 * Opening the old app can make it relaunch the apps it monitors, which then cover it at any
 * moment. So this looks at the screen again before every step and starts over when interrupted.
 */
class OldAppBackupDriver(private val context: Context, private val oldPackage: String) {

    /** Returns whether a new backup arrived. Blocking, up to [TIMEOUT_MS]. */
    fun run(): Boolean {
        if (!ShizukuExecutor.isReady()) return false
        val before = OldAppMigration.incomingBackupId(context)
        val received = try {
            requestBackup { OldAppMigration.incomingBackupId(context) != before }
        } catch (_: Exception) { false }
        ShizukuExecutor.exec("rm -f $DUMP_FILE")
        if (!received) {
            ShizukuExecutor.exec("am start -n ${context.packageName}/${MainActivity::class.java.name}")
        }
        return received
    }

    private fun requestBackup(received: () -> Boolean): Boolean {
        val oldApp = context.packageManager.getLaunchIntentForPackage(oldPackage)?.component ?: return false
        // NEW_TASK and CLEAR_TASK, to start on the main screen whatever was open before.
        val open = "am start -f 0x10008000 -n ${oldApp.flattenToString()}"
        ShizukuExecutor.exec(open) ?: return false

        val deadline = SystemClock.elapsedRealtime() + TIMEOUT_MS
        var coveredSince = 0L
        var shareMenuShown = false
        var interrupted = false
        while (SystemClock.elapsedRealtime() < deadline) {
            if (received()) return true
            val front = ShizukuExecutor.getForegroundApp()
            val now = SystemClock.elapsedRealtime()
            if (front?.first == oldPackage) {
                coveredSince = 0L
                // The menu was closed without choosing anything.
                if (shareMenuShown && !interrupted) return false
                shareMenuShown = false
                interrupted = false
                val xml = dumpScreen()
                // The old app has no translations, so its labels are always English.
                val target = UiDump.find(xml, "Backup") { it == oldPackage }
                    ?: UiDump.find(xml, "Show menu") { it == oldPackage }
                // Something may have covered the screen while it was being read.
                if (target != null && ShizukuExecutor.getForegroundApp() == front) {
                    ShizukuExecutor.exec("input tap ${target.x} ${target.y}")
                }
            } else if (front != null && shareMenuRe.containsMatchIn(front.second)) {
                coveredSince = 0L
                if (!shareMenuShown) showHint()
                shareMenuShown = true
            } else {
                // The old app normally returns by itself after relaunching another app.
                interrupted = true
                if (coveredSince == 0L) coveredSince = now
                if (shareMenuShown && now - coveredSince > CHOSEN_MS) return false
                if (!shareMenuShown && now - coveredSince > COVERED_MS) {
                    coveredSince = 0L
                    ShizukuExecutor.exec(open)
                }
            }
            SystemClock.sleep(400)
        }
        return received()
    }

    private fun showHint() {
        Handler(Looper.getMainLooper()).post {
            Toast.makeText(context, R.string.choose_import_hint, Toast.LENGTH_LONG).show()
        }
    }

    /** Empty if the screen could not be read, for example while it animates. */
    private fun dumpScreen(): String = ShizukuExecutor.exec(
        "rm -f $DUMP_FILE && uiautomator dump $DUMP_FILE >/dev/null && cat $DUMP_FILE"
    ).orEmpty()

    private companion object {
        const val DUMP_FILE = "/data/local/tmp/service_keeper_ui.xml"
        const val TIMEOUT_MS = 180_000L
        const val COVERED_MS = 4_000L
        // Another app this long after the share menu means it was chosen there, so do not interfere.
        const val CHOSEN_MS = 15_000L
        val shareMenuRe = Regex("chooser|resolver|share", RegexOption.IGNORE_CASE)
    }
}
