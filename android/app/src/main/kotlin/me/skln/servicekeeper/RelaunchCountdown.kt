package me.skln.servicekeeper

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.widget.Toast
import androidx.core.app.NotificationCompat

/** Counts down in one pop-up notification before apps are relaunched, so the user can stop it. */
internal object RelaunchCountdown {
    private const val CHANNEL_ID = "relaunch_countdown"
    private const val NOTIF_ID = 998
    private const val SECONDS = 10
    private const val ANSWER_CHECK_MS = 100L

    @Volatile var answer: RelaunchAnswer? = null

    /**
     * Blocks until the user answers or the time is up, which counts as [RelaunchAnswer.NOW].
     * [waiting] is read every second, so apps found stopped meanwhile join the same countdown.
     */
    fun ask(context: Context, waiting: () -> List<PendingRelaunchQueue.Entry>): RelaunchAnswer {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID, context.appString(R.string.relaunch_countdown_channel), NotificationManager.IMPORTANCE_HIGH
            ).apply { setSound(null, null) }
        )
        if (!canBeSeen(context, nm)) return RelaunchAnswer.NOW
        answer = null
        try {
            for (left in SECONDS downTo 1) {
                val apps = waiting()
                if (apps.isEmpty()) return RelaunchAnswer.NOW // nothing left to ask about
                // Posting again every second also keeps the pop-up open. It closes after about 5 s.
                nm.notify(NOTIF_ID, build(context, apps, left))
                if (left == SECONDS && !popsUp(context, nm)) showHint(context, apps)
                repeat((1000 / ANSWER_CHECK_MS).toInt()) {
                    Thread.sleep(ANSWER_CHECK_MS)
                    answer?.let { return it }
                }
            }
            return RelaunchAnswer.NOW
        } finally {
            nm.cancel(NOTIF_ID)
        }
    }

    private fun canBeSeen(context: Context, nm: NotificationManager): Boolean =
        nm.areNotificationsEnabled() &&
            nm.getNotificationChannel(CHANNEL_ID)?.importance != NotificationManager.IMPORTANCE_NONE &&
            context.getSystemService(PowerManager::class.java).isInteractive &&
            !context.getSystemService(KeyguardManager::class.java).isKeyguardLocked

    /** False if the countdown is only listed in the notification shade. */
    private fun popsUp(context: Context, nm: NotificationManager): Boolean {
        // Hidden setting without a public constant. Some apps switch it off to show their own pop-ups.
        val allowed = try {
            Settings.Global.getInt(context.contentResolver, "heads_up_notifications_enabled", 1) != 0
        } catch (_: SecurityException) {
            true
        }
        return allowed &&
            nm.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL &&
            (nm.getNotificationChannel(CHANNEL_ID)?.importance ?: 0) >= NotificationManager.IMPORTANCE_HIGH
    }

    private fun showHint(context: Context, waiting: List<PendingRelaunchQueue.Entry>) {
        val text = context.appString(R.string.relaunch_countdown_hint, title(context, appNames(context, waiting), SECONDS))
        Handler(Looper.getMainLooper()).post { Toast.makeText(context, text, Toast.LENGTH_LONG).show() }
    }

    private fun appNames(context: Context, waiting: List<PendingRelaunchQueue.Entry>): List<String> =
        waiting.map { it.packageName }.distinct().map { context.getAppName(it) }

    private fun title(context: Context, names: List<String>, left: Int): String =
        if (names.size == 1) context.appString(R.string.relaunch_countdown_title, names[0], left)
        else context.appString(R.string.relaunch_countdown_title_apps, names.size, left)

    private fun build(context: Context, waiting: List<PendingRelaunchQueue.Entry>, left: Int): Notification {
        val names = appNames(context, waiting)
        val text = context.appString(R.string.relaunch_countdown_text, names.joinToString(", "))
        return NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_manage)
            .setContentTitle(title(context, names, left))
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setProgress(SECONDS, left, false)
            .setTimeoutAfter(3_000) // in case this process is killed during the countdown
            .addAction(0, context.appString(R.string.relaunch_now), intent(context, waiting, RelaunchAnswer.NOW))
            .addAction(0, context.appString(R.string.relaunch_postpone), intent(context, waiting, RelaunchAnswer.POSTPONED))
            .addAction(0, context.appString(R.string.relaunch_cancel), intent(context, waiting, RelaunchAnswer.CANCELLED))
            .setDeleteIntent(intent(context, waiting, RelaunchAnswer.POSTPONED)) // swiped away
            .build()
    }

    private fun intent(context: Context, waiting: List<PendingRelaunchQueue.Entry>, answer: RelaunchAnswer) =
        PendingIntent.getBroadcast(
            context, 0,
            Intent(context, RelaunchAnswerReceiver::class.java)
                .setAction(answer.name)
                .putExtra("services", waiting.map { "${it.packageName} ${it.serviceClass}" }.toTypedArray()),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
}

class RelaunchAnswerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val answer = RelaunchAnswer.entries.find { it.name == intent.action } ?: return
        if (answer != RelaunchAnswer.NOW) {
            val apps = intent.getStringArrayExtra("services").orEmpty()
                .groupBy({ it.substringBefore(' ') }, { it.substringAfter(' ') })
            apps.forEach { (pkg, classes) -> RelaunchHolds.hold(context, pkg, classes, answer) }
            val message = if (answer == RelaunchAnswer.POSTPONED) R.string.relaunch_postponed_toast
                          else R.string.relaunch_cancelled_toast
            val names = apps.keys.joinToString(", ") { context.getAppName(it) }
            Toast.makeText(context, context.appString(message, names), Toast.LENGTH_LONG).show()
        }
        RelaunchCountdown.answer = answer
    }
}
