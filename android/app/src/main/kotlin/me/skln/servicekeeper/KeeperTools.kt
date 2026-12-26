package me.skln.servicekeeper

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Channel methods that need no screen, so [DartWorker] can answer them too. */
internal object KeeperTools {
    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "backupFolders" -> background(result) { BackupFolders.labels(context) }
            "clearBackupFolder" -> background(result) {
                BackupFolders.clear(context, call.argument<String>("target").orEmpty())
                null
            }
            "saveBackup" -> background(result) {
                BackupFolders.save(
                    context,
                    call.argument<String>("content")!!,
                    call.argument<String>("stamp")!!,
                    call.argument<Boolean>("automatic") == true
                )
            }
            "scheduleTask" -> {
                DartWorker.schedule(context, call.argument<String>("task")!!, call.argument<String>("every").orEmpty())
                result.success(null)
            }
            "notifyUpdate" -> {
                notifyUpdate(context, call.argument<String>("version").orEmpty())
                result.success(null)
            }
            "installApk" -> {
                val apk = FileProvider.getUriForFile(
                    context, "${context.packageName}.fileprovider", File(call.argument<String>("path")!!)
                )
                // Android checks that the file is signed like the installed app, and asks the user.
                context.startActivity(
                    Intent(Intent.ACTION_VIEW)
                        .setDataAndType(apk, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                result.success(null)
            }
            "saveToDownloads" -> background(result) {
                saveToDownloads(context, File(call.argument<String>("path")!!), call.argument<String>("name")!!)
            }
            "openNotificationSettings" -> {
                context.startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
                result.success(null)
            }
            "abis" -> result.success(Build.SUPPORTED_ABIS.toList())
            else -> return false
        }
        return true
    }

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val answer = runCatching(work)
            Handler(Looper.getMainLooper()).post {
                answer.fold(result::success) { result.error("FAILED", it.message ?: it.javaClass.simpleName, null) }
            }
        }.start()
    }

    /** False on Android 9 and older, where this needs a storage permission. */
    private fun saveToDownloads(context: Context, file: File, name: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val resolver = context.contentResolver
        val target = resolver.insert(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            ContentValues().apply {
                put(MediaStore.Downloads.DISPLAY_NAME, name)
                put(MediaStore.Downloads.MIME_TYPE, "application/vnd.android.package-archive")
                put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            }
        ) ?: return false
        resolver.openOutputStream(target)?.use { out -> file.inputStream().use { it.copyTo(out) } } ?: return false
        return true
    }

    private fun notifyUpdate(context: Context, version: String) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel("service_keeper_updates", context.appString(R.string.updates), NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(
            context, 9001, Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        manager.notify(
            9001,
            NotificationCompat.Builder(context, "service_keeper_updates")
                .setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle(context.appString(R.string.update_available, version))
                .setContentText(context.appString(R.string.update_available_text))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }
}
