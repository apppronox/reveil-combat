package com.apppronox.reveil_combat

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.os.Bundle
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Widget d'écran d'accueil : compte à rebours et affiche de la prochaine soirée. */
class FightWidget : AppWidgetProvider() {
    override fun onUpdate(c: Context, manager: AppWidgetManager, ids: IntArray) = ids.forEach { draw(c, manager, it) }

    override fun onAppWidgetOptionsChanged(c: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        draw(c, manager, id)

    companion object {
        fun refresh(c: Context) {
            val manager = AppWidgetManager.getInstance(c) ?: return
            manager.getAppWidgetIds(ComponentName(c, FightWidget::class.java)).forEach { draw(c, manager, it) }
        }

        private fun next(c: Context): JSONObject? {
            val all = JSONArray(Alerts.prefs(c).getString("events", "[]"))
            return (0 until all.length()).map { all.getJSONObject(it) }
                .firstOrNull { it.getLong("end") > System.currentTimeMillis() }
        }

        private fun midnight(t: Long) = Calendar.getInstance().apply {
            timeInMillis = t
            for (f in listOf(Calendar.HOUR_OF_DAY, Calendar.MINUTE, Calendar.SECOND, Calendar.MILLISECOND)) set(f, 0)
        }.timeInMillis

        private fun wait(ev: JSONObject): String {
            val now = System.currentTimeMillis()
            if (!ev.isNull("start")) {
                val left = ev.getLong("start") - now
                if (left <= 0) return "En cours"
                if (left < 3_600_000L) return "${left / 60_000 + 1} min"
                if (left < 24 * 3_600_000L) return "${left / 3_600_000L} h"
            }
            val days = Math.round((midnight(ev.getLong("day")) - midnight(now)) / 86_400_000.0)
            return if (days <= 0) "Aujourd'hui" else if (days == 1L) "1 jour" else "$days jours"
        }

        private fun draw(c: Context, manager: AppWidgetManager, id: Int) {
            val ev = next(c)
            val o = manager.getAppWidgetOptions(id)
            val dw = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0).let { if (it > 0) it else 320 }
            val dh = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0).let { if (it > 0) it else 150 }
            val k = minOf(c.resources.displayMetrics.density, 2.5f, 1000f / dw, 900f / dh)
            val bitmap = Bitmap.createBitmap((dw * k).toInt().coerceAtLeast(1), (dh * k).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
            val text = paint(c, Canvas(bitmap), bitmap.width.toFloat(), bitmap.height.toFloat(), ev)
            val views = RemoteViews(c.packageName, R.layout.widget)
            views.setImageViewBitmap(R.id.widget_image, bitmap)
            views.setContentDescription(R.id.widget_image, text)
            views.setOnClickPendingIntent(R.id.widget_image, Alerts.openApp(c))
            manager.updateAppWidget(id, views)
        }

        /** Renvoie aussi le texte lu par les lecteurs d'écran. */
        private fun paint(c: Context, canvas: Canvas, w: Float, h: Float, ev: JSONObject?): String {
            val poster = FighterArt.font(c, "Anton")
            val body = FighterArt.font(c, "FiraSans-Regular")
            canvas.drawColor(FighterArt.NIGHT)
            val pad = minOf(w, h) * 0.1f
            if (ev == null) {
                val s = "Ouvre l'app pour charger les combats"
                fit(canvas, s, body, h * 0.14f, FighterArt.BONE, pad, h * 0.55f, w - 2 * pad)
                return s
            }
            val art = FighterArt(c)
            val split = w * 0.52f
            val aw = w - split
            val lean = minOf(aw * 0.14f, h * 0.2f)
            if (!ev.isNull("redLook")) {
                val scale = maxOf(aw / 2 / 300f, h / 560f)
                val mid = split + aw / 2
                val clip = Path()
                clip.moveTo(split + lean, 0f); clip.lineTo(mid + lean / 2, 0f); clip.lineTo(mid - lean / 2, h); clip.lineTo(split, h); clip.close()
                art.corner(canvas, clip, art.figure(ev.getString("redLook")), true, split + aw * 0.27f, h * 0.06f - 24 * scale, scale, null)
                val other = Path()
                other.moveTo(mid + lean / 2, 0f); other.lineTo(w, 0f); other.lineTo(w, h); other.lineTo(mid - lean / 2, h); other.close()
                art.corner(canvas, other, art.figure(ev.getString("blueLook")), false, split + aw * 0.76f, h * 0.06f - 24 * scale, scale, null)
            }
            val room = split - pad * 1.5f
            val wait = wait(ev)
            val names = if (ev.isNull("red")) ev.getString("title") else "${ev.getString("red")} – ${ev.getString("blue")}"
            val date = SimpleDateFormat(if (ev.isNull("start")) "EEEE d MMMM" else "EEE d MMM, H 'h' mm", Locale.FRANCE)
                .format(Date(if (ev.isNull("start")) ev.getLong("day") else ev.getLong("start")))
            fit(canvas, wait, poster, minOf(h * 0.36f, w * 0.17f), FighterArt.BELL, pad, h * 0.47f, room)
            fit(canvas, names, poster, minOf(h * 0.15f, w * 0.075f), FighterArt.BONE, pad, h * 0.69f, room)
            fit(canvas, date, body, minOf(h * 0.11f, w * 0.05f), FighterArt.DIM, pad, h * 0.86f, room)
            return "$wait, $names, $date"
        }

        private fun fit(canvas: Canvas, s: String, face: Typeface?, size: Float, color: Int, x: Float, y: Float, room: Float) {
            val p = Paint(Paint.ANTI_ALIAS_FLAG)
            p.typeface = face
            p.color = color
            p.textSize = size
            val w = p.measureText(s)
            if (w > room) p.textSize = size * room / w
            canvas.drawText(s, x, y, p)
        }
    }
}
