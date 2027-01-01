package com.apppronox.reveil_combat

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** Programmation des alertes sur le téléphone. */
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

    private val textKeys = listOf(
        EXTRA_TITLE, EXTRA_BODY, EXTRA_MODE, EXTRA_RED, EXTRA_BLUE, EXTRA_RED_PHOTO, EXTRA_BLUE_PHOTO
    )

    fun prefs(c: Context): SharedPreferences = c.getSharedPreferences("native", Context.MODE_PRIVATE)

    /** L'adresse unique distingue les alertes entre elles ; les textes ne comptent pas. */
    private fun pending(c: Context, alert: JSONObject): PendingIntent {
        val intent = Intent(c, AlarmReceiver::class.java)
            .setData(Uri.parse("reveil://alerte/" + Uri.encode(alert.getString("id"))))
        for (key in textKeys) if (!alert.isNull(key)) intent.putExtra(key, alert.getString(key))
        return PendingIntent.getBroadcast(c, 2, intent, IMMUTABLE)
    }

    fun schedule(c: Context, alert: JSONObject) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val at = alert.getLong("at")
        if (alert.optString(EXTRA_MODE) == MODE_ALARM) {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(at, openApp(c)), pending(c, alert))
        } else {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pending(c, alert))
        }
    }

    /** Remplace toutes les alertes et les garde pour les reprogrammer après un redémarrage. */
    fun sync(c: Context, json: String) {
        val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val fresh = JSONArray(json)
        val old = JSONArray(prefs(c).getString("alerts", "[]"))
        val kept = (0 until fresh.length()).map { fresh.getJSONObject(it).getString("id") }.toSet()
        for (i in 0 until old.length()) {
            val alert = old.getJSONObject(i)
            if (alert.getString("id") !in kept) am.cancel(pending(c, alert))
        }
        prefs(c).edit().putString("alerts", json).apply()
        for (i in 0 until fresh.length()) schedule(c, fresh.getJSONObject(i))
    }

    fun restore(c: Context) {
        val saved = JSONArray(prefs(c).getString("alerts", "[]"))
        for (i in 0 until saved.length()) {
            val alert = saved.getJSONObject(i)
            if (alert.getLong("at") > System.currentTimeMillis()) schedule(c, alert)
        }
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
            Alerts.manager(c).notify(intent.dataString.hashCode(), n.build())
        }
    }
}

/** Android oublie les alarmes au redémarrage et à la mise à jour de l'app. */
class RestoreReceiver : BroadcastReceiver() {
    override fun onReceive(c: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED || intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            Alerts.restore(c)
        }
    }
}
