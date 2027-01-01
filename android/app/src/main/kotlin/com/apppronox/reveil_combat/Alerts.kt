package com.apppronox.reveil_combat

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/** Programmation des alertes. Un futur message du serveur appellera aussi [schedule]. */
object Alerts {
    const val EXTRA_TITLE = "title"
    const val EXTRA_BODY = "body"
    const val EXTRA_MODE = "mode"
    const val EXTRA_RED = "red"
    const val EXTRA_BLUE = "blue"
    const val EXTRA_RED_PHOTO = "redPhoto"
    const val EXTRA_BLUE_PHOTO = "bluePhoto"
    const val MODE_ALARM = "alarm"
    const val CHANNEL_ALARM = "alarm"
    const val CHANNEL_INFO = "info"
    private const val IMMUTABLE = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    fun manager(c: Context): NotificationManager =
        c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun createChannels(c: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val alarm = NotificationChannel(CHANNEL_ALARM, "Réveil", NotificationManager.IMPORTANCE_HIGH)
        alarm.setSound(null, null) // le son est joué par AlarmService
        alarm.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        val info = NotificationChannel(CHANNEL_INFO, "Notifications", NotificationManager.IMPORTANCE_HIGH)
        manager(c).createNotificationChannels(listOf(alarm, info))
    }

    fun openApp(c: Context): PendingIntent =
        PendingIntent.getActivity(c, 1, Intent(c, MainActivity::class.java), IMMUTABLE)

    private fun pending(c: Context, extras: Map<String, String>): PendingIntent {
        val intent = Intent(c, AlarmReceiver::class.java)
        extras.forEach { (key, value) -> intent.putExtra(key, value) }
        return PendingIntent.getBroadcast(c, 2, intent, IMMUTABLE)
    }

    fun schedule(c: Context, extras: Map<String, String>, delaySeconds: Int) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = System.currentTimeMillis() + delaySeconds * 1000L
        am.setAlarmClock(AlarmManager.AlarmClockInfo(at, openApp(c)), pending(c, extras))
    }

    fun cancel(c: Context) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(c, emptyMap()))
    }

    fun builder(c: Context, channel: String): Notification.Builder {
        @Suppress("DEPRECATION")
        return if (Build.VERSION.SDK_INT >= 26) Notification.Builder(c, channel)
        else Notification.Builder(c).setPriority(Notification.PRIORITY_MAX)
    }
}

class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        Alerts.createChannels(c)
        if (intent.getStringExtra(Alerts.EXTRA_MODE) == Alerts.MODE_ALARM) {
            val service = Intent(c, AlarmService::class.java).putExtras(intent)
            if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(service) else c.startService(service)
        } else {
            val n = Alerts.builder(c, Alerts.CHANNEL_INFO)
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle(intent.getStringExtra(Alerts.EXTRA_TITLE))
                .setContentText(intent.getStringExtra(Alerts.EXTRA_BODY))
                .setContentIntent(Alerts.openApp(c))
                .setAutoCancel(true)
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT < 26) n.setDefaults(Notification.DEFAULT_ALL)
            Alerts.manager(c).notify(20, n.build())
        }
    }
}
