package me.skln.servicekeeper

import android.app.Application
import android.content.Context

internal const val PREFS_NAME = "FlutterSharedPreferences"

class KeeperApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        CrashReporter.install(this)
        // Must finish before Flutter starts, which loads all preferences at once (#11).
        try {
            AuditQueue.trimStored(this)
            removeStoredIcons()
        } catch (_: Throwable) {}
    }

    /** Up to v1.1.0 app icons were stored as preferences. They are files in the cache now. */
    private fun removeStoredIcons() {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val icons = prefs.all.keys.filter { it.startsWith("flutter.app_icon_v1_") }
        if (icons.isEmpty()) return
        val editor = prefs.edit()
        icons.forEach(editor::remove)
        editor.apply()
    }
}
