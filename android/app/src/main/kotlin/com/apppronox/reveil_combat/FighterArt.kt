package com.apppronox.reveil_combat

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.sin

/** Les combattants dessinés, côté Android. Mêmes dessins que lib/art.dart. */
class FighterArt(context: Context) {
    private class Shape(val path: Path, val color: Char)
    class Figure internal constructor(
        internal val body: List<Any>, internal val head: List<Any>,
        internal val left: List<Any>, internal val right: List<Any>, internal val shift: Float
    )

    private val redInk = ink("#3A1230", "#7A1B38", "#F0785F", "#FFC9A3")
    private val blueInk = ink("#151A4A", "#213C96", "#6FA4FF", "#CFE3FF")
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    // Sans dessin lisible, il reste les couleurs : rien ne doit bloquer l'écran de réveil.
    private val art: JSONObject? = try {
        JSONObject(context.assets.open("flutter_assets/assets/fighters.json").bufferedReader().use { it.readText() })
    } catch (e: Exception) {
        null
    }

    fun figure(look: String?): Figure? = try {
        val (build, head) = look!!.split('/')
        val body = art!!.getJSONObject("bodies").getJSONObject(build)
        Figure(
            shapes(body.getJSONArray("torso")) +
                (if (head.startsWith("w-")) shapes(body.getJSONArray("top")) else emptyList()) +
                shapes(body.getJSONArray("neck")),
            shapes(art.getJSONObject("heads").getJSONArray(head)),
            shapes(art.getJSONArray("leftArm")), shapes(art.getJSONArray("rightArm")),
            body.getDouble("shift").toFloat()
        )
    } catch (e: Exception) {
        null
    }

    /** Dessine dans [clip]. [time] de 0 à 1 fait bouger ; null laisse en garde. */
    fun corner(canvas: Canvas, clip: Path, f: Figure?, red: Boolean, cx: Float, top: Float, scale: Float, time: Float?) {
        canvas.save()
        canvas.clipPath(clip)
        canvas.drawColor(if (red) RED else BLUE)
        if (f != null) {
            val ink = if (red) redInk else blueInk
            val t = ((time ?: 0f) * 2 * PI).toFloat()
            canvas.translate(cx, top)
            canvas.scale(if (red) -scale else scale, scale)
            canvas.translate(-200f, 0f)
            layer(canvas, f.body, ink, 0f, sin(t) * 3)
            layer(canvas, f.head, ink, 0f, if (time == null) 0f else sin(t - 0.5f) * 5)
            punch(canvas, f.left, ink, f.shift, 10f, max(0f, sin(t)))
            canvas.translate(400f, 0f)
            canvas.scale(-1f, 1f)
            punch(canvas, f.right, ink, f.shift, 34f, max(0f, -sin(t)))
        }
        canvas.restore()
    }

    /** Le poing part vers l'avant : il monte et grossit. */
    private fun punch(canvas: Canvas, shapes: List<Any>, ink: Map<Char, Int>, dx: Float, dy: Float, force: Float) {
        canvas.save()
        canvas.translate(dx, dy - 26 * force)
        val s = 1 + 0.16f * force
        canvas.scale(s, s, 110f, 420f)
        layer(canvas, shapes, ink, 0f, 0f)
        canvas.restore()
    }

    private fun layer(canvas: Canvas, shapes: List<Any>, ink: Map<Char, Int>, dx: Float, dy: Float) {
        canvas.save()
        canvas.translate(dx, dy)
        for (s in shapes) {
            s as Shape
            paint.color = ink[s.color] ?: NIGHT
            canvas.drawPath(s.path, paint)
        }
        canvas.restore()
    }

    private fun ink(d: String, m: String, l: String, h: String) = mapOf(
        'd' to Color.parseColor(d), 'm' to Color.parseColor(m),
        'l' to Color.parseColor(l), 'h' to Color.parseColor(h)
    )

    private fun shapes(list: JSONArray): List<Any> = (0 until list.length()).map {
        val s = list.getJSONArray(it)
        Shape(path(s.getString(0)), s.getString(1)[0])
    }

    private fun path(d: String): Path {
        val t = d.split(' ')
        val p = Path()
        var i = 0
        fun n() = t[i++].toFloat()
        while (i < t.size) {
            when (t[i++]) {
                "M" -> p.moveTo(n(), n())
                "L" -> p.lineTo(n(), n())
                "Q" -> p.quadTo(n(), n(), n(), n())
                "C" -> p.cubicTo(n(), n(), n(), n(), n(), n())
                else -> p.close()
            }
        }
        return p
    }

    companion object {
        val NIGHT = Color.parseColor("#1D1630")
        val BONE = Color.parseColor("#F5F0E8")
        val BELL = Color.parseColor("#FFCB45")
        val DIM = Color.parseColor("#B9AECF")
        val RED = Color.parseColor("#D93A44")
        val BLUE = Color.parseColor("#2F6BEB")

        fun font(c: Context, name: String): Typeface? = try {
            val file = c.assets.list("flutter_assets/assets/fonts")?.first { it.startsWith("$name.") }
            Typeface.createFromAsset(c.assets, "flutter_assets/assets/fonts/$file")
        } catch (e: Exception) {
            null
        }
    }
}
