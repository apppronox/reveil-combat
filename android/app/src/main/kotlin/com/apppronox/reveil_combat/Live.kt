package com.apppronox.reveil_combat

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Suivi en direct, fait par le téléphone : recherche publique Bluesky, lue puis oubliée.
 * Ne garde que le nombre de combats terminés. Aucun post ni résultat n'est enregistré.
 */
object Live {
    private const val SEARCH = "https://api.bsky.app/xrpc/app.bsky.feed.searchPosts"

    private fun iso(pattern: String) = SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }

    fun event(c: Context, id: String): JSONObject? {
        val all = JSONArray(Alerts.prefs(c).getString("events", "[]"))
        return (0 until all.length()).map { all.getJSONObject(it) }.firstOrNull { it.getString("id") == id }
    }

    private fun card(ev: JSONObject): List<Bout> {
        val a = ev.getJSONArray("fights")
        return (0 until a.length()).map {
            val f = a.getJSONObject(it)
            Bout(f.getString("id"), f.getString("red"), f.getString("blue"), f.getString("section"))
        }
    }

    private fun times(ev: JSONObject): Map<String, Long> {
        val t = ev.getJSONObject("times")
        return t.keys().asSequence().associateWith { t.getLong(it) }
    }

    private fun progress(c: Context, ev: JSONObject): Progress {
        val saved = Alerts.prefs(c).getString("live", null)?.split('|')
        return if (saved != null && saved[0] == ev.getString("id")) Progress(saved[1].toInt(), saved[2].toLong())
        else Progress(0, ev.getLong("start"))
    }

    fun running(ev: JSONObject, now: Long = System.currentTimeMillis()) =
        !ev.isNull("start") && now >= ev.getLong("start") && now < ev.getLong("end")

    /** Interroge Bluesky une fois. À appeler hors du fil principal. Renvoie faux sans réseau. */
    fun poll(c: Context, id: String): Boolean {
        val ev = event(c, id) ?: return false
        if (!running(ev)) return false
        val card = card(ev)
        val p = progress(c, ev)
        val found = HashMap<Int, List<Post>>()
        try {
            for (i in LiveCore.watch(card, p)) found[i] = search(LiveCore.query(card[i]), ev.getLong("start"))
        } catch (e: Exception) {
            return false
        }
        synchronized(Alerts) {
            val next = LiveCore.advance(card, progress(c, ev), ev.getLong("start"), found, System.currentTimeMillis())
            if (next.done > p.done) Alerts.prefs(c).edit().putString("live", "$id|${next.done}|${next.at}").commit()
            apply(c, ev)
        }
        return true
    }

    private fun search(q: String, since: Long): List<Post> {
        val from = iso("yyyy-MM-dd'T'HH:mm:ss'Z'").format(Date(since))
        val url = "$SEARCH?sort=latest&limit=50&since=${URLEncoder.encode(from, "UTF-8")}&q=${URLEncoder.encode(q, "UTF-8")}"
        val http = URL(url).openConnection() as HttpURLConnection
        try {
            http.connectTimeout = 15_000
            http.readTimeout = 15_000
            http.setRequestProperty("User-Agent", "ReveilCombat (https://github.com/apppronox/reveil-combat)")
            if (http.responseCode != 200) throw java.io.IOException("HTTP ${http.responseCode}")
            val posts = JSONObject(http.inputStream.bufferedReader().use { it.readText() }).getJSONArray("posts")
            val format = iso("yyyy-MM-dd'T'HH:mm:ss")
            return (0 until posts.length()).mapNotNull {
                val o = posts.getJSONObject(it)
                val time = try { format.parse(o.getString("indexedAt").take(19))?.time } catch (e: Exception) { null }
                time?.let { t -> Post(t, o.getJSONObject("record").optString("text")) }
            }
        } finally {
            http.disconnect()
        }
    }

    /** Recale les alertes de la soirée sur ce qui s'est vraiment passé. */
    fun apply(c: Context, ev: JSONObject) {
        val p = progress(c, ev)
        if (p.done == 0) return // rien de sûr : on garde l'heure estimée
        val card = card(ev)
        val times = times(ev)
        val now = System.currentTimeMillis()
        val lead = Alerts.prefs(c).getInt("lead", 10) * 60_000L
        val kept = JSONArray()
        for (alert in Alerts.saved(c)) {
            val i = if (alert.optString("event") == ev.getString("id")) card.indexOfFirst { it.id == alert.getString("id") } else -1
            if (i < 0) { kept.put(alert); continue }
            val at = LiveCore.alertAt(card, p, times, i, lead, now)
            if (at == null) { Alerts.cancel(c, alert); continue }
            val begin = LiveCore.expect(card, p, times, i)!!
            alert.put("at", at)
            alert.put("body", if (i == p.done && at <= now) "Le combat précédent vient de finir." else "Début estimé à ${clock(begin)}.")
            Alerts.schedule(c, alert)
            kept.put(alert)
        }
        Alerts.prefs(c).edit().putString("alerts", kept.toString()).apply()
    }

    fun clock(t: Long): String = SimpleDateFormat("H 'h' mm", Locale.FRANCE).format(Date(t))

    /** Pour les écrans de l'app : soirée en cours, combats finis, heures recalées. */
    fun state(c: Context): String {
        val all = JSONArray(Alerts.prefs(c).getString("events", "[]"))
        val out = JSONObject()
        for (k in 0 until all.length()) {
            val ev = all.getJSONObject(k)
            if (!running(ev)) continue
            val p = progress(c, ev)
            val card = card(ev)
            val expect = JSONObject()
            if (p.done > 0) for (i in card.indices) LiveCore.expect(card, p, times(ev), i)?.let { expect.put(card[i].id, it) }
            out.put(ev.getString("id"), JSONObject().put("done", p.done).put("expect", expect))
        }
        return out.toString()
    }

    /** Programme le démarrage du suivi pour chaque soirée où une alerte est choisie. */
    fun arm(c: Context) {
        val wanted = Alerts.saved(c).map { it.optString("event") }.filter { it.isNotEmpty() }.toSet()
        for (id in wanted) {
            val ev = event(c, id) ?: continue
            if (ev.isNull("start") || ev.getLong("end") < System.currentTimeMillis() || WatchService.active == id) continue
            Alerts.scheduleWatch(c, id, maxOf(ev.getLong("start"), System.currentTimeMillis() + 2000))
        }
    }
}

/** Tourne pendant la soirée, seulement si une alerte y est choisie, et s'arrête dès qu'elle a sonné. */
class WatchService : Service() {
    companion object {
        const val STOP = "stop"
        private const val EVERY = 150_000L
        @Volatile var active: String? = null
    }

    private var worker: Thread? = null
    private var wakeLock: PowerManager.WakeLock? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Android exige la notification avant toute autre décision.
        if (Build.VERSION.SDK_INT >= 34) startForeground(11, notice(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
        else startForeground(11, notice())
        val id = intent?.getStringExtra("event")
        if (intent == null || intent.action == STOP || id == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        if (active == id) return START_REDELIVER_INTENT
        worker?.interrupt()
        active = id
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "reveilcombat:suivi").apply { acquire(10 * 3_600_000L) }
        worker = Thread {
            try {
                while (active == id) {
                    val ev = Live.event(this, id)
                    if (ev == null || !Live.running(ev) || Alerts.saved(this).none { it.optString("event") == id }) break
                    Live.poll(this, id)
                    Thread.sleep(EVERY)
                }
            } catch (e: InterruptedException) {
                return@Thread
            } catch (e: Exception) {
                // Le réveil à l'heure estimée reste programmé quoi qu'il arrive.
            }
            if (active == id) stopSelf()
        }.apply { start() }
        return START_REDELIVER_INTENT
    }

    private fun notice(): Notification {
        Alerts.createChannels(this)
        val stop = PendingIntent.getService(
            this, 5, Intent(this, WatchService::class.java).setAction(STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        @Suppress("DEPRECATION")
        return Alerts.builder(this, Alerts.CHANNEL_WATCH)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("Soirée suivie en direct")
            .setContentText("Ton réveil se règle sur les vrais combats.")
            .setContentIntent(Alerts.openApp(this))
            .setOngoing(true)
            .addAction(Notification.Action.Builder(0, "Arrêter le suivi", stop).build())
            .build()
    }

    override fun onDestroy() {
        active = null
        worker?.interrupt()
        wakeLock?.let { if (it.isHeld) it.release() }
        super.onDestroy()
    }
}
