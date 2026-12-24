package me.skln.servicekeeper

import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.PowerManager
import androidx.core.app.NotificationCompat

/** Counts down in a pop-up notification before an app is relaunched, so the user can stop it. */
internal object RelaunchCountdown {
    private const val CHANNEL_ID = "relaunch_countdown"
    private const val NOTIF_ID = 998
    private const val SECONDS = 10
    private const val ANSWER_CHECK_MS = 100L

    /** Blocks until the countdown ends. Returns the user's choice, or null to go ahead. */
    fun ask(context: Context, pkg: String, cls: String): Relaunch? {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID, context.appString(R.string.relaunch_countdown_channel), NotificationManager.IMPORTANCE_HIGH
            ).apply { setSound(null, null) }
        )
        if (!canBeSeen(context, nm)) return null
        val name = context.getAppName(pkg)
        try {
            for (left in SECONDS downTo 1) {
                // Posting again every second also keeps the pop-up open, it closes after about 5 s.
                nm.notify(NOTIF_ID, build(context, pkg, cls, name, left))
                repeat((1000 / ANSWER_CHECK_MS).toInt()) {
                    Thread.sleep(ANSWER_CHECK_MS)
                    RelaunchHolds.of(context, pkg)?.let { return it }
                }
            }
            return null
        } finally {
            nm.cancel(NOTIF_ID)
        }
    }

    private fun canBeSeen(context: Context, nm: NotificationManager): Boolean =
        nm.areNotificationsEnabled() &&
            nm.getNotificationChannel(CHANNEL_ID)?.importance != NotificationManager.IMPORTANCE_NONE &&
            context.getSystemService(PowerManager::class.java).isInteractive &&
            !context.getSystemService(KeyguardManager::class.java).isKeyguardLocked

    private fun build(context: Context, pkg: String, cls: String, name: String, left: Int) =
        NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_manage)
            .setContentTitle(context.appString(R.string.relaunch_countdown_title, name, left))
            .setContentText(context.appString(R.string.relaunch_countdown_text, name))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setProgress(SECONDS, left, false)
            .setTimeoutAfter(3_000) // in case this process is killed during the countdown
            .addAction(0, context.appString(R.string.relaunch_postpone), answer(context, pkg, cls, Relaunch.POSTPONED))
            .addAction(0, context.appString(R.string.relaunch_cancel), answer(context, pkg, cls, Relaunch.CANCELLED))
            .setDeleteIntent(answer(context, pkg, cls, Relaunch.POSTPONED)) // swiped away
            .build()

    private fun answer(context: Context, pkg: String, cls: String, choice: Relaunch): PendingIntent =
        PendingIntent.getBroadcast(
            context, 0,
            Intent(context, RelaunchAnswerReceiver::class.java)
                .setAction(choice.name).putExtra("pkg", pkg).putExtra("cls", cls),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
}

class RelaunchAnswerReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pkg = intent.getStringExtra("pkg") ?: return
        val cls = intent.getStringExtra("cls") ?: return
        val choice = Relaunch.entries.find { it.name == intent.action } ?: return
        RelaunchHolds.hold(context, pkg, cls, choice)
    }
}
