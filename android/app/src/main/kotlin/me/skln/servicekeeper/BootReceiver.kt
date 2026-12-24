package me.skln.servicekeeper

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED ||
            intent.action == "android.intent.action.QUICKBOOT_POWERON" ||
            intent.action == Intent.ACTION_MY_PACKAGE_REPLACED
        ) {
            if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) RelaunchHolds.clearAll(context)
            MonitorWorker.scheduleAllFromPrefs(context)
            KeeperForegroundService.start(context)
        }
    }
}
