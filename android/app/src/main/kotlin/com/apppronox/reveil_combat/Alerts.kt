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
    const val EXTRA_RED_LOOK = "redLook"
    const val EXTRA_BLUE_LOOK = "blueLook"
    const val EXTRA_NEXT = "next"
    const val EXTRA_AFTER = "after"
    const val MODE_ALARM = "alarm"
    const val MODE_WATCH = "watch"
    const val CHANNEL_ALARM = "alarm"
    const val CHANNEL_INFO = "info"
    const val CHANNEL_WATCH = "watch"
    private const val IMMUTABLE = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    fun manager(c: Context): NotificationManager =
        c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    fun createChannels(c: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val alarm = NotificationChannel(CHANNEL_ALARM, "Réveil", NotificationManager.IMPORTANCE_HIGH)
        alarm.setSound(null, null) // le son est joué par AlarmService
        alarm.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        val info = NotificationChannel(CHANNEL_INFO, "Notifications", NotificationManager.IMPORTANCE_HIGH)
        val watch = NotificationChannel(CHANNEL_WATCH, "Suivi de la soirée", NotificationManager.IMPORTANCE_LOW)
        manager(c).createNotificationChannels(listOf(alarm, info, watch))
    }

    fun openApp(c: Context): PendingIntent =
        PendingIntent.getActivity(c, 1, Intent(c, MainActivity::class.java), IMMUTABLE)

    private val textKeys = listOf(
        EXTRA_TITLE, EXTRA_BODY, EXTRA_MODE, EXTRA_RED, EXTRA_BLUE, EXTRA_RED_LOOK, EXTRA_BLUE_LOOK,
        EXTRA_NEXT, EXTRA_AFTER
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

    fun cancel(c: Context, alert: JSONObject) =
        (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending(c, alert))

    fun saved(c: Context): List<JSONObject> {
        val a = JSONArray(prefs(c).getString("alerts", "[]"))
        return (0 until a.length()).map { a.getJSONObject(it) }
    }

    private fun save(c: Context, list: List<JSONObject>) =
        prefs(c).edit().putString("alerts", JSONArray(list).toString()).commit()

    private fun fired(c: Context): Set<String> = prefs(c).getStringSet("fired", emptySet())!!.toSet()

    /** Remplace toutes les alertes et les garde pour les reprogrammer après un redémarrage. */
    fun sync(c: Context, json: String) = synchronized(this) {
        val all = JSONArray(json)
        val done = fired(c)
        val fresh = (0 until all.length()).map { all.getJSONObject(it) }.filter { it.getString("id") !in done }
        val kept = fresh.map { it.getString("id") }.toSet()
        saved(c).filter { it.getString("id") !in kept }.forEach { cancel(c, it) }
        save(c, fresh)
        fresh.forEach { schedule(c, it) }
        fresh.map { it.optString("event") }.toSet().forEach { id -> Live.event(c, id)?.let { if (Live.running(it)) Live.apply(c, it) } }
        Live.arm(c)
    }

    /** Une alerte partie ne doit ni repartir, ni garder le suivi en marche. */
    fun markFired(c: Context, id: String) = synchronized(this) {
        prefs(c).edit().putStringSet("fired", (fired(c).toList().takeLast(60) + id).toSet()).commit()
        save(c, saved(c).filter { it.getString("id") != id })
    }

    /** « Me réveiller aussi pour le suivant », depuis l'écran de réveil. */
    fun add(c: Context, alert: JSONObject) = synchronized(this) {
        val id = alert.getString("id")
        alert.put("at", maxOf(alert.getLong("at"), System.currentTimeMillis() + 8 * 60_000L))
        save(c, saved(c).filter { it.getString("id") != id } + alert)
        // Même réglage que si le choix avait été fait dans l'app.
        c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).edit().putLong("flutter.mode_$id", 2L).commit()
        schedule(c, alert)
        Live.event(c, alert.optString("event"))?.let { if (Live.running(it)) Live.apply(c, it) }
        Live.arm(c)
    }

    fun scheduleWatch(c: Context, event: String, at: Long) {
        val intent = Intent(c, AlarmReceiver::class.java)
            .setData(Uri.parse("reveil://soiree/" + Uri.encode(event)))
            .putExtra(EXTRA_MODE, MODE_WATCH).putExtra("event", event)
        (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).setExactAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP, at, PendingIntent.getBroadcast(c, 6, intent, IMMUTABLE)
        )
    }

    fun restore(c: Context) {
        saved(c).filter { it.getLong("at") > System.currentTimeMillis() }.forEach { schedule(c, it) }
        Live.arm(c)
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
        val mode = intent.getStringExtra(Alerts.EXTRA_MODE)
        if (mode == Alerts.MODE_WATCH) {
            val id = intent.getStringExtra("event")
            if (Alerts.saved(c).none { it.optString("event") == id }) return
            val service = Intent(c, WatchService::class.java).putExtra("event", id)
            try {
                if (Build.VERSION.SDK_INT >= 26) c.startForegroundService(service) else c.startService(service)
            } catch (e: Exception) {
                // Suivi refusé par le téléphone : le réveil à l'heure estimée reste programmé.
            }
            return
        }
        intent.data?.lastPathSegment?.let { if (it != "test") Alerts.markFired(c, it) }
        if (mode == Alerts.MODE_ALARM) {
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
            RefreshJob.plan(c)
        }
    }
}
