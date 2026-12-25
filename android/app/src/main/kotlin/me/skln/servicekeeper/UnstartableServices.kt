package me.skln.servicekeeper

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.provider.Settings

/**
 * Services that Android lets only their own app start, and that every other way failed to
 * bring back. They are left alone until they run again, instead of failing at each check.
 *
 * Stored per "pkg/cls": true if opening the app did not help either. Without that, turning
 * on "app relaunch" makes the service worth another try.
 */
internal object UnstartableServices {
    private fun prefs(context: Context) =
        context.getSharedPreferences("unstartable_services", Context.MODE_PRIVATE)

    /** Call after a failed start. Returns true if there is no point in trying again. */
    fun noteFailure(context: Context, pkg: String, cls: String, appRestartEnabled: Boolean): Boolean {
        val useless = RelaunchHolds.wasUseless(context, pkg, cls)
        if (appRestartEnabled && !useless) return false
        if (!isRefused(context, pkg, cls)) return false
        prefs(context).edit().putBoolean("$pkg/$cls", useless).apply()
        return true
    }

    fun contains(context: Context, pkg: String, cls: String, appRestartEnabled: Boolean): Boolean =
        applies(prefs(context).all["$pkg/$cls"] as? Boolean, appRestartEnabled) && isRefused(context, pkg, cls)

    internal fun applies(relaunchTried: Boolean?, appRestartEnabled: Boolean) =
        relaunchTried != null && (relaunchTried || !appRestartEnabled)

    /** Checked again each time, since an app update can open a service up. */
    fun all(context: Context): Map<String, Boolean> =
        prefs(context).all.mapNotNull { (key, tried) ->
            val pkg = key.substringBefore('/')
            if (tried is Boolean && isRefused(context, pkg, key.substringAfter('/'))) key to tried else null
        }.toMap()

    fun keys(context: Context): Set<String> = prefs(context).all.keys

    fun onServiceRan(context: Context, pkg: String, cls: String) {
        val prefs = prefs(context)
        if (prefs.contains("$pkg/$cls")) prefs.edit().remove("$pkg/$cls").apply()
    }

    /**
     * Shizuku acts as the shell, so what the shell may not start, this app cannot either.
     * Nobody can start what is switched off.
     */
    private fun isRefused(context: Context, pkg: String, cls: String): Boolean = try {
        val pm = context.packageManager
        val component = ComponentName(pkg, cls)
        val info = pm.getServiceInfo(component, PackageManager.MATCH_DISABLED_COMPONENTS)
        val refused = !context.isServiceAvailable(pkg, cls) || !info.exported || info.permission?.let {
            pm.checkPermission(it, "com.android.shell") != PackageManager.PERMISSION_GRANTED
        } == true
        // Accessibility services come back through their setting.
        refused && component !in enabledAccessibilityServices(context)
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun enabledAccessibilityServices(context: Context): List<ComponentName> =
        Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            .orEmpty().split(':').mapNotNull { ComponentName.unflattenFromString(it) }
}
