package me.skln.servicekeeper

import android.os.Build
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.database.ContentObserver
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import java.util.Collections
import java.util.concurrent.atomic.AtomicBoolean
import android.provider.Settings
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import rikka.shizuku.Shizuku
import java.io.BufferedReader
import java.io.InputStreamReader

class KeeperForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "keeper_persistent"
        private const val NOTIF_ID = 1
        private const val EXTRA_COUNT = "serviceCount"
        private const val A11Y_KEY = "flutter.a11y_monitored"
        private const val NOTIF_LISTENER_KEY = "flutter.notif_monitored"
        private const val A11Y_NOTIF_OFF_KEY = "flutter.a11y_notif_off"
        private const val NOTIF_LISTENER_NOTIF_OFF_KEY = "flutter.notif_listener_notif_off"
        private const val RELAUNCH_POLL_INTERVAL_MS = 10_000L
        private const val KILL_CHECK_SPACING_MS = 60_000L
        // The kill is logged before the process is gone; checking too early still sees it running.
        private const val KILL_SETTLE_MS = 2_000L
        private const val RELAUNCH_CHECK_MS = 30_000L
        private var notifId = 2000

        fun start(context: Context, serviceCount: Int? = null) {
            val count = serviceCount ?: readCountFromPrefs(context)
            val intent = Intent(context, KeeperForegroundService::class.java)
                .putExtra(EXTRA_COUNT, count)
            context.startForegroundService(intent)
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, KeeperForegroundService::class.java))
        }

        private fun readCountFromPrefs(context: Context): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(SERVICES_KEY, null) ?: return 0
            return try { JSONArray(raw).length() } catch (_: Exception) { 0 }
        }
    }

    private var currentCount = 0
    private var foregroundStarted = false
    private val languagePreferences by lazy {
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }
    private val languageListener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == APP_LANGUAGE_KEY) refreshLocalizedNotification()
        NewAccess.onWatchedChanged(applicationContext, key)
        if (key == SERVICES_KEY) KeeperWidget.refresh(applicationContext)
        if (key == MonitorWorker.LAST_CHECK_KEY || key == MonitorWorker.CHECKS_ON_KEY) redrawNotification()
    }

    private fun redrawNotification() {
        if (foregroundStarted) getSystemService(NotificationManager::class.java).notify(NOTIF_ID, buildNotification())
    }

    private fun refreshLocalizedNotification() {
        if (!foregroundStarted) return
        ensureChannel()
        val nm = getSystemService(NotificationManager::class.java)
        // Refresh the existing channel without changing its ID or user settings.
        nm.getNotificationChannel(RESTART_CHANNEL_ID)?.let { channel ->
            channel.name = appString(R.string.service_restarts)
            channel.description = appString(R.string.service_restart_notifications)
            nm.createNotificationChannel(channel)
        }
        nm.notify(NOTIF_ID, buildNotification())
    }

    @Volatile private var logcatProcess: Process? = null
    private var logcatThread: Thread? = null
    private var a11yObserver: ContentObserver? = null
    private var notifObserver: ContentObserver? = null
    private var unlockReceiver: android.content.BroadcastReceiver? = null

    private val relaunchPollHandler = Handler(Looper.getMainLooper())
    private var pollCount = 0
    private val relaunchPollRunnable: Runnable = object : Runnable {
        override fun run() {
            // pollPendingRelaunches() does its own cheap-check-then-maybe-spawn-thread.
            // No need to unconditionally spawn a thread every tick here too.
            pollPendingRelaunches()
            if (++pollCount % 6 == 0) {
                KeeperGaps.beat(applicationContext)
                noticeRecovered()
            }
            // Its hand is a clock's, and the dial turns by the quarter hour.
            if (pollCount % 30 == 0) KeeperWidget.refresh(applicationContext)
            relaunchPollHandler.postDelayed(this, RELAUNCH_POLL_INTERVAL_MS)
        }
    }

    // Debounced grouped notification for logcat-triggered service restarts
    private val pendingServiceNotifs: MutableList<String> = Collections.synchronizedList(mutableListOf())
    private val notifDebounceHandler = Handler(Looper.getMainLooper())
    private val flushServiceNotifs = Runnable {
        val items = synchronized(pendingServiceNotifs) {
            val copy = pendingServiceNotifs.toList()
            pendingServiceNotifs.clear()
            copy
        }
        if (items.isEmpty()) return@Runnable
        val distinct = items.distinct()
        if (items.size == 1) {
            sendNotification(distinct[0], appString(R.string.service_restarted))
        } else if (distinct.size == 1) {
            sendNotification(distinct[0], appString(R.string.services_restarted, items.size))
        } else {
            sendNotification(appString(R.string.app_name), appString(R.string.multiple_apps_restarted, items.size, distinct.joinToString(", ")))
        }
    }

    private val binderReceivedListener = Shizuku.OnBinderReceivedListener {
        startLogcatMonitor()
        checkAccessibilityServices()
        checkNotificationListeners(askAndroid = true)
        KeeperWidget.refresh(applicationContext)
    }
    private val binderDeadListener = Shizuku.OnBinderDeadListener { KeeperWidget.refresh(applicationContext) }

    override fun onCreate() {
        super.onCreate()
        KeeperGaps.onStart(applicationContext)
        languagePreferences.registerOnSharedPreferenceChangeListener(languageListener)
        Shizuku.addBinderReceivedListenerSticky(binderReceivedListener)
        Shizuku.addBinderDeadListener(binderDeadListener)
        startA11yObserver()
        startNotifObserver()
        startUnlockReceiver()
        relaunchPollHandler.postDelayed(relaunchPollRunnable, RELAUNCH_POLL_INTERVAL_MS)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        currentCount = intent?.getIntExtra(EXTRA_COUNT, currentCount) ?: currentCount
        ensureChannel()
        startForeground(NOTIF_ID, buildNotification())
        foregroundStarted = true
        startLogcatMonitor()
        return START_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        refreshLocalizedNotification()
    }

    /** Swiped away from recents, so the next opening is a fresh start. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        KeeperFlutterActivity.splashDue = true
    }

    override fun onDestroy() {
        KeeperGaps.beat(applicationContext)
        foregroundStarted = false
        languagePreferences.unregisterOnSharedPreferenceChangeListener(languageListener)
        super.onDestroy()
        Shizuku.removeBinderReceivedListener(binderReceivedListener)
        Shizuku.removeBinderDeadListener(binderDeadListener)
        stopLogcatMonitor()
        stopA11yObserver()
        stopNotifObserver()
        stopUnlockReceiver()
        relaunchPollHandler.removeCallbacksAndMessages(null) // poll and pending kill checks
    }

    override fun onBind(intent: Intent?): IBinder? = null

    // ── Deferred relaunch on unlock ("locked" idle mode) ───────────────────────

    private fun startUnlockReceiver() {
        if (unlockReceiver != null) return
        val receiver = object : android.content.BroadcastReceiver() {
            override fun onReceive(ctx: Context, intent: Intent) {
                // Only the "locked" mode treats unlock itself as the idle signal - for
                // other modes, unlocking means the user is now active, so let the
                // periodic poll re-evaluate isIdle() normally instead of draining blind.
                if (DeviceIdleChecker.getConfiguredMode(applicationContext) != "locked") return
                Thread { relaunchWaitingApps() }.start()
            }
        }
        unlockReceiver = receiver
        registerReceiver(receiver, android.content.IntentFilter(Intent.ACTION_USER_PRESENT))
    }

    private fun stopUnlockReceiver() {
        unlockReceiver?.let { unregisterReceiver(it) }
        unlockReceiver = null
    }

    private fun pollPendingRelaunches() {
        if (PendingRelaunchQueue.waiting(applicationContext).isEmpty()) return
        Thread {
            if (DeviceIdleChecker.isIdleFromPrefs(applicationContext)) relaunchWaitingApps()
        }.start()
    }

    private val relaunching = AtomicBoolean()

    /** Relaunches every app in the queue after one shared countdown. */
    private fun relaunchWaitingApps() {
        if (!relaunching.compareAndSet(false, true)) return // a countdown is already running
        try {
            // A broadcast or the app itself may have recovered a service since it was queued.
            PendingRelaunchQueue.remove(applicationContext, waitingApps().filter {
                ShizukuExecutor.isServiceRunning(it.packageName, it.serviceClass)
            })
            if (waitingApps().isEmpty()) return
            if (RelaunchCountdown.ask(applicationContext, ::waitingApps) != RelaunchAnswer.NOW) return

            val entries = waitingApps()
            PendingRelaunchQueue.remove(applicationContext, entries)
            for ((pkg, services) in entries.groupBy { it.packageName }) {
                val started = ShizukuExecutor.relaunchApp(applicationContext, pkg)
                if (started) relaunchPollHandler.postDelayed({
                    Thread { checkRelaunched(pkg, services) }.start()
                }, RELAUNCH_CHECK_MS)
                for (service in services) {
                    appendAuditEvent(
                        pkg, service.serviceClass, service.label,
                        if (started) "RESTART_SUCCESS" else "RESTART_FAILED", "AUTOMATIC",
                        if (started) "restart method: app launch" else "app relaunch failed"
                    )
                    if (started && service.notifEnabled) {
                        queueRestartNotice(pkg)
                    }
                }
            }
        } finally {
            relaunching.set(false)
        }
    }

    /** Restarts close together share one notification. */
    private fun queueRestartNotice(pkg: String) {
        pendingServiceNotifs.add(getAppName(pkg))
        notifDebounceHandler.removeCallbacks(flushServiceNotifs)
        notifDebounceHandler.postDelayed(flushServiceNotifs, 1500)
    }

    /** Keeps services that the relaunch did not start from opening the app again at every check. */
    private fun checkRelaunched(pkg: String, services: List<PendingRelaunchQueue.Entry>) {
        val running = ShizukuExecutor.runningServices(pkg) ?: return
        services.filter { Pair(pkg, it.serviceClass) !in running }
            .forEach {
                RelaunchHolds.relaunchWasUseless(applicationContext, pkg, it.serviceClass)
                UnstartableServices.noteFailure(applicationContext, pkg, it.serviceClass, appRestartEnabled = true)
            }
    }

    /** A service that was cancelled or given up on is watched again once it is seen running. */
    private fun noticeRecovered() {
        val keys = RelaunchHolds.untilRun(applicationContext).filter { mayBeMonitored(it.substringBefore('/')) }
        if (keys.isEmpty() || !ShizukuExecutor.isReady()) return
        Thread {
            for ((pkg, services) in keys.groupBy({ it.substringBefore('/') }, { it.substringAfter('/') })) {
                val running = ShizukuExecutor.runningServices(pkg) ?: continue
                services.filter { Pair(pkg, it) in running }
                    .forEach { RelaunchHolds.onServiceRan(applicationContext, pkg, it) }
            }
        }.start()
    }

    /** Nothing while media plays, if the user chose to wait for that. */
    private fun waitingApps(): List<PendingRelaunchQueue.Entry> =
        if (DeviceIdleChecker.isWaitingForMedia(applicationContext)) emptyList()
        else PendingRelaunchQueue.waiting(applicationContext)

    // ── Accessibility service guardian ────────────────────────────────────────

    private fun startA11yObserver() {
        val uri = Settings.Secure.getUriFor("enabled_accessibility_services")
        a11yObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                checkAccessibilityServices()
            }
        }
        contentResolver.registerContentObserver(uri, false, a11yObserver!!)
    }

    private fun stopA11yObserver() {
        a11yObserver?.let { contentResolver.unregisterContentObserver(it) }
        a11yObserver = null
    }

    private val accessGuard = AccessGuard()
    private val accessLock = Any()

    private fun checkAccessibilityServices() {
        if (!ShizukuExecutor.isReady()) return
        // One at a time, or quick changes would each put the same service back.
        Thread { synchronized(accessLock) {
            try {
                val current = ShizukuExecutor.exec(
                    "settings get secure enabled_accessibility_services"
                )?.trim()?.let { if (it == "null") "" else it } ?: return@synchronized
                NewAccess.check(applicationContext, AccessKind.ACCESSIBILITY, componentsIn(current))
                if (current.isEmpty()) return@synchronized

                val enabledSet = componentsIn(current)

                val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(A11Y_KEY, null) ?: return@synchronized
                val arr = JSONArray(raw)

                val notifOffRaw = prefs.getString(A11Y_NOTIF_OFF_KEY, "[]")
                val notifOffArr = JSONArray(notifOffRaw)
                val notifOffSet = (0 until notifOffArr.length()).map { notifOffArr.getString(it) }.toSet()

                var updated = current
                val a11yNotifApps = mutableListOf<String>()
                val uninstalledKeys = mutableListOf<String>()
                for (i in 0 until arr.length()) {
                    val key = arr.getString(i)
                    val slash = key.indexOf('/'); if (slash < 0) continue
                    val pkg = key.substring(0, slash)
                    val cls = key.substring(slash + 1)

                    if (!isInstalled(pkg)) {
                        uninstalledKeys.add(key)
                        continue
                    }

                    if (enabledSet.contains("$pkg/$cls")) continue
                    if (!isServiceAvailable(pkg, cls)) continue // Android would only drop it again
                    val answer = accessGuard.ask(key, android.os.SystemClock.elapsedRealtime())
                    if (answer == AccessGuard.Answer.WAIT) continue

                    val label = cls.substringAfterLast('.')
                    updated = "$updated:$pkg/$cls"
                    appendAuditEvent(pkg, cls, label, "DETECTED_STOPPED", "AUTOMATIC",
                        stoppedNote("accessibility disabled by system", answer))
                    appendAuditEvent(pkg, cls, label, "RESTART_ATTEMPTED", "AUTOMATIC", null)
                    appendAuditEvent(pkg, cls, label, "RESTART_SUCCESS", "AUTOMATIC", "re-added to enabled_accessibility_services")
                    if (!notifOffSet.contains("$pkg/$cls")) {
                        a11yNotifApps.add(getAppName(pkg))
                    }
                }

                if (updated != current) {
                    ShizukuExecutor.exec("settings put secure enabled_accessibility_services '$updated'")
                }

                forgetUninstalled(prefs, A11Y_KEY, arr, uninstalledKeys)

                val a11yDistinct = a11yNotifApps.distinct()
                when {
                    a11yNotifApps.size == 1 -> sendNotification(a11yDistinct[0], appString(R.string.accessibility_reenabled))
                    a11yNotifApps.size > 1 && a11yDistinct.size == 1 -> sendNotification(a11yDistinct[0], appString(R.string.accessibility_services_reenabled, a11yNotifApps.size))
                    a11yNotifApps.size > 1 -> sendNotification(appString(R.string.app_name), appString(R.string.accessibility_apps_reenabled, a11yDistinct.joinToString(", ")))
                }
            } catch (_: Exception) {}
        } }.start()
    }

    /** What a "pkg/cls:pkg/.Cls" setting lists, with full class names. */
    private fun componentsIn(setting: String): Set<String> = setting.split(":").mapNotNull { entry ->
        val pkg = entry.substringBefore('/', "").ifEmpty { return@mapNotNull null }
        val cls = entry.substringAfter('/')
        if (cls.startsWith(".")) "$pkg/$pkg$cls" else "$pkg/$cls"
    }.toSet()

    private fun forgetUninstalled(prefs: SharedPreferences, key: String, all: JSONArray, gone: List<String>) {
        if (gone.isEmpty()) return
        val left = (0 until all.length()).map(all::getString) - gone.toSet()
        prefs.edit().putString(key, JSONArray(left).toString()).apply()
    }

    private fun stoppedNote(reason: String, answer: AccessGuard.Answer): String =
        if (answer == AccessGuard.Answer.LAST) "$reason; removed again each time, trying again in an hour" else reason

    // ── Notification listener guardian ───────────────────────────────────────

    private fun startNotifObserver() {
        val uri = Settings.Secure.getUriFor("enabled_notification_listeners")
        notifObserver = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                checkNotificationListeners()
            }
        }
        contentResolver.registerContentObserver(uri, false, notifObserver!!)
    }

    private fun stopNotifObserver() {
        notifObserver?.let { contentResolver.unregisterContentObserver(it) }
        notifObserver = null
    }

    /**
     * Android keeps its own list of listeners and writes it over the setting, so since 8.1 only
     * this command really gives access. Writing the setting looked right until the next change.
     */
    private fun allowListener(component: String, current: String): Boolean {
        ShizukuExecutor.exec(
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) "cmd notification allow_listener '$component'"
            else "settings put secure enabled_notification_listeners '$current:$component'"
        )
        return (listenersInUse() ?: return true).contains(component)
    }

    /** The listeners Android really lets in, or null if it did not say. Slow, about a second. */
    private fun listenersInUse(): Set<String>? =
        ShizukuExecutor.exec("dumpsys notification")?.let(ShizukuExecutor::parseListeners)

    /** The setting can claim an access that Android does not give, so [askAndroid] once at start. */
    private fun checkNotificationListeners(askAndroid: Boolean = false) {
        if (!ShizukuExecutor.isReady()) return
        Thread { synchronized(accessLock) {
            try {
                val current = ShizukuExecutor.exec(
                    "settings get secure enabled_notification_listeners"
                )?.trim()?.let { if (it == "null") "" else it } ?: return@synchronized
                NewAccess.check(applicationContext, AccessKind.LISTENER, componentsIn(current))
                if (current.isEmpty()) return@synchronized

                val enabledSet = (if (askAndroid) listenersInUse() else null) ?: componentsIn(current)

                val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(NOTIF_LISTENER_KEY, null) ?: return@synchronized
                val arr = JSONArray(raw)

                val nlNotifOffRaw = prefs.getString(NOTIF_LISTENER_NOTIF_OFF_KEY, "[]")
                val nlNotifOffArr = JSONArray(nlNotifOffRaw)
                val nlNotifOffSet = (0 until nlNotifOffArr.length()).map { nlNotifOffArr.getString(it) }.toSet()

                val notifListenerApps = mutableListOf<String>()
                val uninstalledKeys = mutableListOf<String>()
                for (i in 0 until arr.length()) {
                    val key = arr.getString(i)
                    val slash = key.indexOf('/'); if (slash < 0) continue
                    val pkg = key.substring(0, slash)
                    val cls = key.substring(slash + 1)

                    if (!isInstalled(pkg)) {
                        uninstalledKeys.add(key)
                        continue
                    }

                    if (enabledSet.contains("$pkg/$cls")) continue
                    if (!isServiceAvailable(pkg, cls)) continue // Android would only drop it again
                    val answer = accessGuard.ask(key, android.os.SystemClock.elapsedRealtime())
                    if (answer == AccessGuard.Answer.WAIT) continue

                    val label = cls.substringAfterLast('.')
                    appendAuditEvent(pkg, cls, label, "DETECTED_STOPPED", "AUTOMATIC",
                        stoppedNote("notification listener disabled by system", answer))
                    appendAuditEvent(pkg, cls, label, "RESTART_ATTEMPTED", "AUTOMATIC", null)
                    val allowed = allowListener("$pkg/$cls", current)
                    appendAuditEvent(pkg, cls, label, if (allowed) "RESTART_SUCCESS" else "RESTART_FAILED", "AUTOMATIC",
                        if (allowed) "allowed as a notification listener" else "Android did not accept the listener")
                    if (allowed && !nlNotifOffSet.contains("$pkg/$cls")) {
                        notifListenerApps.add(getAppName(pkg))
                    }
                }

                forgetUninstalled(prefs, NOTIF_LISTENER_KEY, arr, uninstalledKeys)

                val nlDistinct = notifListenerApps.distinct()
                when {
                    notifListenerApps.size == 1 -> sendNotification(nlDistinct[0], appString(R.string.notification_reenabled))
                    notifListenerApps.size > 1 && nlDistinct.size == 1 -> sendNotification(nlDistinct[0], appString(R.string.notification_listeners_reenabled, notifListenerApps.size))
                    notifListenerApps.size > 1 -> sendNotification(appString(R.string.app_name), appString(R.string.notification_apps_reenabled, nlDistinct.joinToString(", ")))
                }
            } catch (_: Exception) {}
        } }.start()
    }

    // ── Logcat service monitor ────────────────────────────────────────────────

    @Synchronized
    private fun startLogcatMonitor() {
        if (logcatThread?.isAlive == true) return
        if (!ShizukuExecutor.isReady()) return

        logcatThread = Thread { runLogcatLoop() }.also {
            it.isDaemon = true
            it.start()
        }
    }

    @Synchronized
    private fun stopLogcatMonitor() {
        logcatThread?.interrupt()
        logcatProcess?.destroy()
        logcatThread = null
        logcatProcess = null
    }

    private fun runLogcatLoop() {
        while (!Thread.currentThread().isInterrupted) {
            try {
                val process = ShizukuHelper.newProcess(
                    arrayOf("logcat", "-s", "ActivityManager:I", "-v", "brief"),
                    null,
                    "/"
                )
                logcatProcess = process
                val reader = BufferedReader(InputStreamReader(process.inputStream))
                var line: String?
                while (reader.readLine().also { line = it } != null) {
                    if (Thread.currentThread().isInterrupted) return
                    line?.let { handleLogLine(it) }
                }
            } catch (_: InterruptedException) {
                return
            } catch (_: Exception) {}

            // Process exited or failed — wait before retrying
            try {
                Thread.sleep(10_000)
            } catch (_: InterruptedException) {
                return
            }
        }
    }

    // Latest scheduled kill check per package. Only touched from the logcat thread.
    private val killCheckAt = mutableMapOf<String, Long>()

    // One kill can log several stop lines; without this each would run its own recovery.
    private val recoveringServices: MutableSet<String> = Collections.synchronizedSet(mutableSetOf())

    private fun handleLogLine(line: String) {
        when (val event = StopLogParser.parse(line)) {
            is StopLogParser.Event.ServiceStopped -> {
                // No proof that it ran: a force stop logs this for dead services too. See noticeRecovered().
                triggerRestartForService(event.packageName, event.serviceClass)
            }
            is StopLogParser.Event.ProcessDied -> triggerRestartForPackage(event.packageName)
            is StopLogParser.Event.ProcessKilled -> {
                // Most kills are unrelated cached apps; skip them before scheduling anything.
                if (!mayBeMonitored(event.packageName)) return
                val now = android.os.SystemClock.uptimeMillis()
                val previous = killCheckAt[event.packageName] ?: 0L
                if (previous > now) return // the pending check covers this kill
                // Space checks out, or an app the system keeps killing would restart in a tight loop.
                val next = maxOf(now + KILL_SETTLE_MS, previous + KILL_CHECK_SPACING_MS)
                killCheckAt[event.packageName] = next
                relaunchPollHandler.postAtTime({ triggerRestartForPackage(event.packageName) }, next)
            }
            null -> {}
        }
    }

    private fun mayBeMonitored(pkg: String): Boolean =
        getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(SERVICES_KEY, null)?.contains("\"$pkg\"") == true

    private fun triggerRestartForService(pkg: String, cls: String) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(SERVICES_KEY, null) ?: return
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (!obj.optBoolean("enabled", true)) continue
                if (obj.getString("packageName") != pkg || obj.getString("serviceClass") != cls) continue
                val label = obj.optString("displayLabel", pkg)
                val notifEnabled = obj.optBoolean("notificationsEnabled", true)
                val appRestartEnabled = obj.optBoolean("appRestartEnabled", false)
                Thread { handleServiceStopped(pkg, cls, label, notifEnabled, appRestartEnabled) }.start()
                break
            }
        } catch (_: Exception) {}
    }

    private fun triggerRestartForPackage(pkg: String) {
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(SERVICES_KEY, null) ?: return
        try {
            val arr = JSONArray(raw)
            for (i in 0 until arr.length()) {
                val obj = arr.getJSONObject(i)
                if (!obj.optBoolean("enabled", true)) continue
                if (obj.getString("packageName") != pkg) continue
                val cls = obj.getString("serviceClass")
                val label = obj.optString("displayLabel", pkg)
                val notifEnabled = obj.optBoolean("notificationsEnabled", true)
                val appRestartEnabled = obj.optBoolean("appRestartEnabled", false)
                Thread { handleServiceStopped(pkg, cls, label, notifEnabled, appRestartEnabled) }.start()
            }
        } catch (_: Exception) {}
    }

    private fun handleServiceStopped(pkg: String, cls: String, label: String, notifEnabled: Boolean, appRestartEnabled: Boolean) {
        if (!recoveringServices.add("$pkg/$cls")) return
        try {
            Thread.sleep(500)
            // Skip if service already recovered on its own
            if (ShizukuExecutor.isServiceRunning(pkg, cls)) return
            if (UnstartableServices.contains(applicationContext, pkg, cls, appRestartEnabled)) return

            appendAuditEvent(pkg, cls, label, "DETECTED_STOPPED", "AUTOMATIC", "logcat")
            appendAuditEvent(pkg, cls, label, "RESTART_ATTEMPTED", "AUTOMATIC", null)

            val service = PendingRelaunchQueue.Entry(pkg, cls, label, notifEnabled)
            val result = ShizukuExecutor.startServiceDetailed(applicationContext, service, appRestartEnabled)
            if (result.ok) {
                appendAuditEvent(pkg, cls, label, "RESTART_SUCCESS", "AUTOMATIC", result.detail)
                if (notifEnabled) {
                    queueRestartNotice(pkg)
                }
            } else {
                appendAuditEvent(pkg, cls, label, "RESTART_FAILED", "AUTOMATIC", result.detail)
            }
        } catch (_: Exception) {
        } finally {
            recoveringServices.remove("$pkg/$cls")
        }
    }

    private fun appendAuditEvent(pkg: String, cls: String, lbl: String, evt: String, trg: String, notes: String?) {
        AuditQueue.append(this, pkg, cls, lbl, evt, trg, notes)
    }

    private fun sendNotification(title: String, text: String) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            RESTART_CHANNEL_ID, appString(R.string.service_restarts), NotificationManager.IMPORTANCE_DEFAULT
        ).apply { description = appString(R.string.service_restart_notifications) }
        nm.createNotificationChannel(channel)

        val tapIntent = PendingIntent.getActivity(
            this, notifId,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            },
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val notif = NotificationCompat.Builder(this, RESTART_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_keeper)
            .setContentTitle(title)
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setContentIntent(tapIntent)
            .setAutoCancel(true)
            .build()

        nm.notify(notifId++, notif)
    }

    private fun ensureChannel() {
        val nm = getSystemService(NotificationManager::class.java)
        val channel = NotificationChannel(
            CHANNEL_ID, appString(R.string.app_name), NotificationManager.IMPORTANCE_LOW
        ).apply { description = appString(R.string.monitor_description) }
        nm.createNotificationChannel(channel)
    }

    private fun buildNotification() = run {
        val tapIntent = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val count = if (currentCount == 0) appString(R.string.no_services_configured)
                    else appLanguageResources().getQuantityString(R.plurals.monitoring_service_count, currentCount, currentCount)
        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val checked = prefs.getLong(MonitorWorker.LAST_CHECK_KEY, 0)
        val text = if (currentCount == 0 || checked == 0L || !prefs.getBoolean(MonitorWorker.CHECKS_ON_KEY, true)) count
                   else "$count · " + appString(R.string.last_check_at,
                       android.text.format.DateFormat.getTimeFormat(this).format(java.util.Date(checked)))
        NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_keeper)
            .setContentTitle(appString(R.string.app_name))
            .setContentText(text)
            .setContentIntent(tapIntent)
            .setOngoing(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }
}

/** The app's display name, or its package name when it is not installed. */
internal fun Context.getAppName(pkg: String): String =
    try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (_: Exception) { pkg }
