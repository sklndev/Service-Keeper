package me.skln.servicekeeper

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import java.io.File

/** Moves users over from the app's previous ID, com.shaunkleyn.service_keeper. */
object OldAppMigration {
    // Fixed on purpose: removal must never be usable on any other app.
    private const val OLD_PACKAGE = "com.shaunkleyn.service_keeper"

    fun isOldAppInstalled(context: Context): Boolean = try {
        context.packageManager.getApplicationInfo(OLD_PACKAGE, 0)
        true
    } catch (_: Exception) { false }

    fun openOldApp(context: Context): Boolean = try {
        context.startActivity(context.packageManager.getLaunchIntentForPackage(OLD_PACKAGE)!!)
        true
    } catch (_: Exception) { false }

    /** Removes the old app through Shizuku, without a system prompt. Blocking. */
    fun removeOldApp(context: Context): Boolean {
        // This user only. A work profile may have its own copy with its own data.
        val user = android.os.Process.myUid() / 100_000
        ShizukuExecutor.exec("pm uninstall --user $user $OLD_PACKAGE")
        return !isOldAppInstalled(context)
    }

    /** Opens Android's own uninstall prompt, for when Shizuku is not available. */
    fun requestSystemRemoval(context: Context): Boolean = try {
        context.startActivity(Intent(Intent.ACTION_DELETE, Uri.parse("package:$OLD_PACKAGE")))
        true
    } catch (_: Exception) { false }

    fun requestBackup(context: Context): Boolean = OldAppBackupDriver(context, OLD_PACKAGE).run()

    fun incomingBackup(context: Context) = File(context.filesDir, "incoming_backup.json")

    /** Identifies the received backup, so a newer one is never mistaken for it. 0 if there is none. */
    fun incomingBackupId(context: Context): Long = incomingBackup(context).lastModified()
}

/**
 * Share target for the old app's Backup action. Android does not let one app read another's
 * data, so the user shares the backup here. Only stores the file: importing needs confirmation.
 */
class ImportBackupActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val target = OldAppMigration.incomingBackup(this)
        val partial = File(filesDir, "incoming_backup.part")
        try {
            @Suppress("DEPRECATION")
            val uri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            // Other apps can start this, so never read a file:// path with our own access.
            require(uri?.scheme == "content")
            contentResolver.openInputStream(uri!!)!!.use { input ->
                partial.outputStream().use { output -> copyLimited(input, output) }
            }
        } catch (_: Exception) {
            // An empty file tells the import screen that receiving the backup failed.
            partial.writeText("")
        }
        partial.renameTo(target)
        target.setLastModified(System.currentTimeMillis())
        startActivity(
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        finish()
    }

    private fun copyLimited(input: java.io.InputStream, output: java.io.OutputStream) {
        val buffer = ByteArray(64 * 1024)
        var total = 0L
        while (true) {
            val read = input.read(buffer)
            if (read < 0) return
            total += read
            require(total <= MAX_BYTES)
            output.write(buffer, 0, read)
        }
    }

    private companion object {
        const val MAX_BYTES = 64L * 1024 * 1024
    }
}
