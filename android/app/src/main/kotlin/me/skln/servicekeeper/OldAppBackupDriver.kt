package me.skln.servicekeeper

import android.content.ComponentName
import android.content.Context
import android.os.SystemClock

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
 * Presses the old app's own Backup button through Shizuku and shares the result with this app.
 * Shizuku cannot read the old app's data, but it can use its screens. Only exact labels are
 * tapped, never fixed positions, so an unexpected screen ends in the manual steps instead.
 */
class OldAppBackupDriver(private val context: Context, private val oldPackage: String) {

    /** Returns whether a new backup arrived. Blocking, up to about a minute. */
    fun run(): Boolean {
        if (!ShizukuExecutor.isReady()) return false
        val before = OldAppMigration.incomingBackupId(context)
        val received = try {
            requestBackup() && waitFor(15_000) { OldAppMigration.incomingBackupId(context) != before }
        } catch (_: Exception) { false }
        ShizukuExecutor.exec("rm -f $DUMP_FILE")
        if (!received) {
            ShizukuExecutor.exec("am start -n ${context.packageName}/${MainActivity::class.java.name}")
        }
        return received
    }

    private fun requestBackup(): Boolean {
        val launcher = context.packageManager.getLaunchIntentForPackage(oldPackage)?.component ?: return false
        // NEW_TASK and CLEAR_TASK, to start on the main screen whatever was open before.
        ShizukuExecutor.exec("am start -f 0x10008000 -n ${launcher.flattenToString()}") ?: return false
        // The old app has no translations, so its labels are always English.
        val inOldApp = { pkg: String -> pkg == oldPackage }
        if (!tap("Show menu", 20_000, inOldApp)) return false
        if (!tap("Backup", 6_000, inOldApp)) return false

        val importLabel = context.packageManager
            .getActivityInfo(ComponentName(context, ImportBackupActivity::class.java), 0)
            .loadLabel(context.packageManager).toString()
        val inShareMenu = { pkg: String -> pkg != oldPackage && pkg != context.packageName }
        if (tap(importLabel, 6_000, inShareMenu)) return true
        // Long share menus list more apps further down.
        val metrics = context.resources.displayMetrics
        val x = metrics.widthPixels / 2
        repeat(4) {
            ShizukuExecutor.exec(
                "input swipe $x ${metrics.heightPixels * 3 / 4} $x ${metrics.heightPixels / 3} 300"
            )
            if (tap(importLabel, 2_500, inShareMenu)) return true
        }
        return false
    }

    private fun tap(label: String, timeoutMs: Long, allowed: (String) -> Boolean): Boolean {
        var point: UiDump.Point? = null
        waitFor(timeoutMs) {
            // Dumping fails while the screen animates. The next attempt usually works.
            val xml = ShizukuExecutor.exec(
                "rm -f $DUMP_FILE && uiautomator dump $DUMP_FILE >/dev/null && cat $DUMP_FILE"
            )
            point = xml?.let { UiDump.find(it, label, allowed) }
            point != null
        }
        val target = point ?: return false
        ShizukuExecutor.exec("input tap ${target.x} ${target.y}")
        SystemClock.sleep(500)
        return true
    }

    private fun waitFor(timeoutMs: Long, condition: () -> Boolean): Boolean {
        val deadline = SystemClock.elapsedRealtime() + timeoutMs
        while (true) {
            if (condition()) return true
            if (SystemClock.elapsedRealtime() >= deadline) return false
            SystemClock.sleep(300)
        }
    }

    private companion object {
        const val DUMP_FILE = "/data/local/tmp/service_keeper_ui.xml"
    }
}
