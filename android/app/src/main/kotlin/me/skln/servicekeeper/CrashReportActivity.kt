package me.skln.servicekeeper

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import android.widget.Toast

/** Offers the last crash as a GitHub issue or an email. Native, because Flutter itself may be what crashes. */
class CrashReportActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_crash_report)
        title = appString(R.string.crash_title)
        findViewById<TextView>(R.id.crash_title).text = title
        findViewById<TextView>(R.id.crash_message).text = appString(R.string.crash_message)

        val github = findViewById<Button>(R.id.crash_github)
        github.text = appString(R.string.crash_github)
        github.isEnabled = false
        val email = findViewById<Button>(R.id.crash_email)
        email.text = appString(R.string.crash_email)
        email.isEnabled = false
        findViewById<Button>(R.id.crash_continue).apply {
            text = appString(R.string.crash_continue)
            setOnClickListener {
                CrashReporter.clear(this@CrashReportActivity)
                startActivity(Intent(this@CrashReportActivity, MainActivity::class.java))
                finish()
            }
        }

        Thread {
            val report = CrashReporter.read(applicationContext)
            runOnUiThread {
                findViewById<TextView>(R.id.crash_log).text = report
                github.isEnabled = true
                github.setOnClickListener { openIssue(report) }
                email.isEnabled = true
                email.setOnClickListener { openEmail(report) }
            }
        }.start()
    }

    private fun copy(report: String) {
        getSystemService(ClipboardManager::class.java)
            .setPrimaryClip(ClipData.newPlainText("Service Keeper crash log", report))
    }

    private fun openEmail(report: String) {
        try {
            startActivity(Intent(Intent.ACTION_SENDTO, CrashReporter.emailUri(report)))
        } catch (_: ActivityNotFoundException) {
            copy(report)
            Toast.makeText(this, appString(R.string.crash_no_email), Toast.LENGTH_LONG).show()
        }
    }

    private fun openIssue(report: String) {
        copy(report)
        val message = try {
            startActivity(Intent(Intent.ACTION_VIEW, CrashReporter.issueUri(report)))
            R.string.crash_copied
        } catch (_: ActivityNotFoundException) {
            R.string.crash_no_browser
        }
        Toast.makeText(this, appString(message), Toast.LENGTH_LONG).show()
    }
}
