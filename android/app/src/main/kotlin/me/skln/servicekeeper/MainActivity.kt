package me.skln.servicekeeper

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Opens the app, or the crash report if the last run crashed. Kept separate from the Flutter
 * activity because creating that one can already repeat the crash and close the report.
 */
class MainActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val next = if (CrashReporter.hasReport(this)) CrashReportActivity::class.java
        else KeeperFlutterActivity::class.java
        startActivity(
            Intent(this, next).addFlags(
                Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_NO_ANIMATION
            )
        )
        finish()
    }
}
