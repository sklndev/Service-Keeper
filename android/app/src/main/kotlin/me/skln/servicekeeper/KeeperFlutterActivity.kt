package me.skln.servicekeeper

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import rikka.shizuku.Shizuku

class KeeperFlutterActivity : FlutterActivity() {
    companion object {
        /** True in a new process and after the app was swiped away. Outlives the activity. */
        @Volatile var splashDue = true
    }

    /** Back leaves the app open in recents, so coming back does not start it all over. */
    override fun popSystemNavigator(): Boolean = moveTaskToBack(true)

    private val notifPermCode = 1002
    private var pendingNotifResult: MethodChannel.Result? = null
    private val folderCode = 1003
    private val iconThread = java.util.concurrent.Executors.newSingleThreadExecutor()
    private var pendingFolder: Pair<String, MethodChannel.Result>? = null

    private val shizukuPermListener = Shizuku.OnRequestPermissionResultListener { _, result ->
        // Permission result handled; Flutter side will re-check via checkPermission
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        Shizuku.addRequestPermissionResultListener(shizukuPermListener)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            DartWorker.CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "execCommand" -> {
                    val command = call.argument<String>("command")
                    if (command == null) {
                        result.error("INVALID_ARGS", "command required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        val output = ShizukuExecutor.exec(command)
                        runOnUiThread {
                            if (output != null) result.success(output)
                            else result.error("EXEC_FAILED", "Shizuku exec returned null", null)
                        }
                    }.start()
                }
                "relaunchApp" -> {
                    val pkg = call.argument<String>("packageName").orEmpty()
                    RelaunchHolds.clear(applicationContext, pkg)
                    Thread {
                        val launched = ShizukuExecutor.relaunchApp(applicationContext, pkg)
                        runOnUiThread { result.success(launched) }
                    }.start()
                }
                "queueRelaunch" -> {
                    val service = PendingRelaunchQueue.Entry(
                        packageName = call.argument<String>("packageName").orEmpty(),
                        serviceClass = call.argument<String>("serviceClass").orEmpty(),
                        label = call.argument<String>("label").orEmpty(),
                        notifEnabled = call.argument<Boolean>("notificationsEnabled") ?: true
                    )
                    PendingRelaunchQueue.enqueue(applicationContext, service)
                    result.success(null)
                }
                "unstartableServices" -> Thread {
                    val all = UnstartableServices.all(applicationContext)
                    runOnUiThread { result.success(all) }
                }.start()
                "noteFailedStart" -> Thread {
                    val unstartable = UnstartableServices.noteFailure(
                        applicationContext,
                        call.argument<String>("packageName").orEmpty(),
                        call.argument<String>("serviceClass").orEmpty(),
                        call.argument<Boolean>("appRestartEnabled") ?: false
                    )
                    runOnUiThread { result.success(unstartable) }
                }.start()
                "takeSplash" -> {
                    result.success(splashDue)
                    splashDue = false
                }
                "isOldAppInstalled" -> result.success(OldAppMigration.isOldAppInstalled(this))
                "importLabel" -> result.success(getString(R.string.import_into_new_app))
                "openOldApp" -> result.success(OldAppMigration.openOldApp(this))
                "requestOldAppSystemRemoval" -> result.success(OldAppMigration.requestSystemRemoval(this))
                "removeOldApp" -> Thread {
                    val removed = OldAppMigration.removeOldApp(applicationContext)
                    runOnUiThread { result.success(removed) }
                }.start()
                "incomingBackupId" -> result.success(OldAppMigration.incomingBackupId(this))
                "readIncomingBackup" -> Thread {
                    val content = try {
                        OldAppMigration.incomingBackup(applicationContext).readText()
                    } catch (_: Exception) { null }
                    runOnUiThread { result.success(content) }
                }.start()
                "clearIncomingBackup" -> {
                    val id = call.argument<Number>("id")?.toLong()
                    val same = id == OldAppMigration.incomingBackupId(this)
                    result.success(same && OldAppMigration.incomingBackup(this).delete())
                }
                "getInstalledServices" -> {
                    val includeSystem = call.argument<Boolean>("includeSystem") ?: false
                    Thread {
                        val pm = packageManager
                        val packages = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                            pm.getInstalledPackages(android.content.pm.PackageManager.PackageInfoFlags.of(android.content.pm.PackageManager.GET_SERVICES.toLong()))
                        } else {
                            @Suppress("DEPRECATION")
                            pm.getInstalledPackages(android.content.pm.PackageManager.GET_SERVICES)
                        }
                        val serviceList = mutableListOf<Map<String, Any?>>()
                        for (pkg in packages) {
                            val services = pkg.services
                            if (services.isNullOrEmpty()) continue
                            val appInfo = pkg.applicationInfo ?: continue
                            val isSystem = appInfo.flags and android.content.pm.ApplicationInfo.FLAG_SYSTEM != 0
                            if (!includeSystem && isSystem) continue
                            val appName = try {
                                pm.getApplicationLabel(appInfo).toString()
                            } catch (e: Exception) { pkg.packageName }
                            for (svc in services) {
                                serviceList.add(mapOf(
                                    "p" to pkg.packageName,
                                    "c" to svc.name,
                                    "n" to appName,
                                    "e" to svc.exported,
                                    "pm" to (svc.permission ?: ""),
                                ))
                            }
                        }
                        runOnUiThread { result.success(serviceList) }
                    }.start()
                }
                "getAppName" -> {
                    val pkgName = call.argument<String>("packageName")
                    if (pkgName == null) { result.error("INVALID_ARGS", "packageName required", null); return@setMethodCallHandler }
                    try {
                        val info = packageManager.getApplicationInfo(pkgName, 0)
                        result.success(packageManager.getApplicationLabel(info).toString())
                    } catch (e: Exception) { result.success(null) }
                }
                "getAppIcon" -> {
                    val pkgName = call.argument<String>("packageName").orEmpty()
                    // Off the main thread: the app lists ask for many of these.
                    iconThread.execute {
                        val png = try { iconPng(pkgName) } catch (_: Exception) { null }
                        runOnUiThread { result.success(png) }
                    }
                }
                "getForceStop" -> Thread {
                    val stop = try { ForceStop.last(applicationContext) } catch (_: Exception) { null }
                    runOnUiThread { result.success(stop) }
                }.start()

                "openApp" -> {
                    val pkg = call.argument<String>("packageName").orEmpty()
                    packageManager.getLaunchIntentForPackage(pkg)?.let(::startActivity)
                    result.success(null)
                }

                "isBatteryOptimizationExempt" -> {
                    val pm = getSystemService(POWER_SERVICE) as PowerManager
                    result.success(pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestBatteryOptimizationExemption" -> {
                    val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                        data = Uri.parse("package:$packageName")
                    }
                    startActivity(intent)
                    result.success(null)
                }
                "startKeeperService" -> {
                    val count = call.argument<Int>("count") ?: 0
                    KeeperForegroundService.start(applicationContext, count)
                    result.success(null)
                }
                "stopKeeperService" -> {
                    KeeperForegroundService.stop(applicationContext)
                    result.success(null)
                }
                "scheduleMonitorWork" -> {
                    val pkg = call.argument<String>("packageName")
                    val cls = call.argument<String>("serviceClass")
                    val label = call.argument<String>("displayLabel")
                    val interval = call.argument<Int>("intervalMinutes") ?: 15
                    val appRestartEnabled = call.argument<Boolean>("appRestartEnabled") ?: false
                    if (pkg == null || cls == null || label == null) {
                        result.error("INVALID_ARGS", "packageName/serviceClass/displayLabel required", null)
                        return@setMethodCallHandler
                    }

                    val tag = "${pkg}_${cls.replace('.', '_')}"
                    val data = androidx.work.Data.Builder()
                        .putString("packageName", pkg)
                        .putString("serviceClass", cls)
                        .putString("displayLabel", label)
                        .putLong("intervalMinutes", interval.toLong())
                        .putBoolean("selfChain", interval < 15)
                        .putBoolean("appRestartEnabled", appRestartEnabled)
                        .build()

                    if (interval >= 15) {
                        MonitorWorker.schedule(applicationContext, tag, interval.toLong(), data)
                    } else {
                        MonitorWorker.scheduleOnce(applicationContext, tag, interval.toLong(), data)
                    }
                    result.success(null)
                }
                "cancelMonitorWork" -> {
                    val workTag = call.argument<String>("workTag")
                    if (workTag == null) {
                        result.error("INVALID_ARGS", "workTag required", null)
                        return@setMethodCallHandler
                    }
                    MonitorWorker.cancel(applicationContext, workTag)
                    result.success(null)
                }
                "rescheduleAllMonitorWork" -> {
                    MonitorWorker.scheduleAllFromPrefs(applicationContext)
                    result.success(null)
                }
                "runMonitorNowForAll" -> {
                    val prefs = applicationContext.getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
                    val raw = prefs.getString(SERVICES_KEY, null)
                    if (raw == null) {
                        result.success(0)
                        return@setMethodCallHandler
                    }

                    var count = 0
                    try {
                        val arr = org.json.JSONArray(raw)
                        for (i in 0 until arr.length()) {
                            val obj = arr.getJSONObject(i)
                            if (!obj.optBoolean("enabled", true)) continue
                            val pkg = obj.getString("packageName")
                            val cls = obj.getString("serviceClass")
                            val label = obj.getString("displayLabel")
                            val tag = "${pkg}_${cls.replace('.', '_')}"

                            val data = androidx.work.Data.Builder()
                                .putString("packageName", pkg)
                                .putString("serviceClass", cls)
                                .putString("displayLabel", label)
                                .putLong("intervalMinutes", obj.optInt("intervalMinutes", 15).toLong())
                                .putBoolean("selfChain", false)
                                .putBoolean("appRestartEnabled", obj.optBoolean("appRestartEnabled", false))
                                .build()

                            MonitorWorker.runNow(applicationContext, tag, data)
                            count++
                        }
                    } catch (_: Exception) {
                        // Return how many jobs were enqueued before failure.
                    }
                    result.success(count)
                }
                "getEnabledAccessibilityServices" -> {
                    val raw = android.provider.Settings.Secure.getString(
                        contentResolver, "enabled_accessibility_services"
                    )
                    result.success(raw ?: "")
                }
                "getEnabledNotificationListeners" -> {
                    val raw = android.provider.Settings.Secure.getString(
                        contentResolver, "enabled_notification_listeners"
                    )
                    result.success(raw ?: "")
                }
                "checkNotificationPermission" -> {
                    result.success(
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU)
                            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                        else true
                    )
                }
                "requestNotificationPermission" -> {
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
                        pendingNotifResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                            notifPermCode
                        )
                    } else {
                        result.success(true)
                    }
                }
                "postShizukuOfflineNotification" -> {
                    val nm = getSystemService(NOTIFICATION_SERVICE) as android.app.NotificationManager
                    val channelId = RESTART_CHANNEL_ID
                    val ch = android.app.NotificationChannel(
                        channelId, appString(R.string.service_restarts), android.app.NotificationManager.IMPORTANCE_DEFAULT
                    )
                    nm.createNotificationChannel(ch)
                    val tapIntent = android.app.PendingIntent.getActivity(
                        this, 9999,
                        Intent(this, MainActivity::class.java).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                        },
                        android.app.PendingIntent.FLAG_IMMUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT
                    )
                    val notif = androidx.core.app.NotificationCompat.Builder(this, channelId)
                        .setSmallIcon(android.R.drawable.ic_menu_manage)
                        .setContentTitle(appString(R.string.shizuku_offline))
                        .setContentText(appString(R.string.shizuku_stopped))
                        .setPriority(androidx.core.app.NotificationCompat.PRIORITY_DEFAULT)
                        .setContentIntent(tapIntent)
                        .setAutoCancel(true)
                        .build()
                    nm.notify(9000, notif)
                    result.success(null)
                }
                "openAccessibilitySettings" -> {
                    val pkg = call.argument<String>("packageName")
                    val cls = call.argument<String>("serviceClass")
                    val fallback = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                    val intent = if (pkg != null && cls != null && android.os.Build.VERSION.SDK_INT >= 33) {
                        try {
                            val comp = android.content.ComponentName(pkg, cls)
                            Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS").apply {
                                putExtra("android.provider.extra.ACCESSIBILITY_SHORTCUT_SERVICE", comp.flattenToString())
                            }
                        } catch (e: Exception) { fallback }
                    } else fallback
                    try { startActivity(intent) } catch (e: Exception) { startActivity(fallback) }
                    result.success(null)
                }
                "getWallpaperSeedColor" -> {
                    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O_MR1) {
                        try {
                            val wm = android.app.WallpaperManager.getInstance(applicationContext)
                            val colors = wm.getWallpaperColors(android.app.WallpaperManager.FLAG_SYSTEM)
                            result.success(colors?.primaryColor?.toArgb())
                        } catch (e: Exception) {
                            result.success(null)
                        }
                    } else {
                        result.success(null)
                    }
                }
                "openNotificationListenerSettings" -> {
                    val pkg = call.argument<String>("packageName")
                    val cls = call.argument<String>("serviceClass")
                    val fallback = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                    val intent = if (pkg != null && cls != null && android.os.Build.VERSION.SDK_INT >= 30) {
                        try {
                            val comp = android.content.ComponentName(pkg, cls)
                            Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).apply {
                                putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME, comp.flattenToString())
                            }
                        } catch (e: Exception) { fallback }
                    } else fallback
                    try { startActivity(intent) } catch (e: Exception) { startActivity(fallback) }
                    result.success(null)
                }
                "pickBackupFolder" -> {
                    pendingFolder?.second?.success(false)
                    pendingFolder = call.argument<String>("target").orEmpty() to result
                    try {
                        @Suppress("DEPRECATION")
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), folderCode)
                    } catch (_: android.content.ActivityNotFoundException) {
                        pendingFolder = null
                        result.error("NO_PICKER", "This device has no folder picker", null)
                    }
                }
                else -> if (!KeeperTools.handle(applicationContext, call, result)) result.notImplemented()
            }
        }
    }

    @Deprecated("FlutterActivity is not a ComponentActivity, so there is no newer way")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != folderCode) {
            @Suppress("DEPRECATION")
            return super.onActivityResult(requestCode, resultCode, data)
        }
        val (target, result) = pendingFolder ?: return
        pendingFolder = null
        val tree = data?.data
        if (resultCode != RESULT_OK || tree == null) return result.success(false)
        try {
            BackupFolders.set(applicationContext, target, tree)
            result.success(true)
        } catch (e: SecurityException) {
            result.error("NO_ACCESS", e.message, null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notifPermCode) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifResult?.success(granted)
            pendingNotifResult = null
        }
    }

    /** Some apps ship icons many times larger than any place that shows them. */
    private fun iconPng(pkg: String): ByteArray {
        val drawable = packageManager.getApplicationIcon(pkg)
        val size = 144
        val bitmap = android.graphics.Bitmap.createBitmap(size, size, android.graphics.Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(android.graphics.Canvas(bitmap))
        return java.io.ByteArrayOutputStream().also {
            bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it)
        }.toByteArray()
    }

    override fun onDestroy() {
        super.onDestroy()
        iconThread.shutdown()
        Shizuku.removeRequestPermissionResultListener(shizukuPermListener)
    }
}
