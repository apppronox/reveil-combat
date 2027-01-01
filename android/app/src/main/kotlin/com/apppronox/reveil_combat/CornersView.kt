package com.apppronox.reveil_combat

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.view.View
import android.view.animation.LinearInterpolator
import kotlin.math.PI
import kotlin.math.max
import kotlin.math.sin
import org.json.JSONArray
import org.json.JSONObject

/** Les deux combattants dessinés, qui frappent tant que le réveil sonne. Mêmes dessins que lib/art.dart. */
class CornersView(context: Context, private val redLook: String?, private val blueLook: String?) : View(context) {
    private class Shape(val path: Path, val color: Char)
    private class Figure(
        val body: List<Shape>, val head: List<Shape>,
        val left: List<Shape>, val right: List<Shape>, val shift: Float
    )

    private val night = Color.parseColor("#1D1630")
    private val redInk = ink("#3A1230", "#7A1B38", "#F0785F", "#FFC9A3")
    private val blueInk = ink("#151A4A", "#213C96", "#6FA4FF", "#CFE3FF")
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fade = Paint()
    private val clip = Path()
    private var time = 0f

    // Sans dessin lisible, il reste les couleurs : l'écran de réveil s'affiche toujours.
    private val art: JSONObject? = try {
        JSONObject(context.assets.open("flutter_assets/assets/fighters.json").bufferedReader().use { it.readText() })
    } catch (e: Exception) {
        null
    }
    private val red = figure(redLook)
    private val blue = figure(blueLook)

    private val animator = ValueAnimator.ofFloat(0f, 1f).apply {
        duration = 1400
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener {
            time = it.animatedValue as Float
            invalidate()
        }
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        animator.start()
    }

    override fun onDetachedFromWindow() {
        animator.cancel()
        super.onDetachedFromWindow()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        fade.shader = LinearGradient(
            0f, h * 0.34f, 0f, h * 0.62f, Color.argb(0, 29, 22, 48), night, Shader.TileMode.CLAMP
        )
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        val lean = w * 0.14f
        canvas.drawColor(night)
        clip.rewind()
        clip.moveTo(0f, 0f); clip.lineTo(w / 2 + lean, 0f); clip.lineTo(w / 2 - lean, h); clip.lineTo(0f, h); clip.close()
        corner(canvas, red, redInk, Color.parseColor("#D93A44"), w * 0.27f, true, 0f)
        clip.rewind()
        clip.moveTo(w / 2 + lean, 0f); clip.lineTo(w, 0f); clip.lineTo(w, h); clip.lineTo(w / 2 - lean, h); clip.close()
        corner(canvas, blue, blueInk, Color.parseColor("#2F6BEB"), w * 0.75f, false, 0.25f)
        canvas.drawRect(0f, 0f, w, h, fade)
    }

    private fun corner(
        canvas: Canvas, f: Figure?, ink: Map<Char, Int>, back: Int, cx: Float, mirror: Boolean, phase: Float
    ) {
        canvas.save()
        canvas.clipPath(clip)
        canvas.drawColor(back)
        if (f != null) {
            val scale = width / 2f / 330f * 1.3f
            val t = ((time + phase) * 2 * PI).toFloat()
            canvas.translate(cx, height * 0.1f)
            canvas.scale(if (mirror) -scale else scale, scale)
            canvas.translate(-200f, 0f)
            layer(canvas, f.body, ink, 0f, sin(t) * 3)
            layer(canvas, f.head, ink, 0f, sin(t - 0.5f) * 5)
            punch(canvas, f.left, ink, f.shift, 10f, max(0f, sin(t)))
            canvas.translate(400f, 0f)
            canvas.scale(-1f, 1f)
            punch(canvas, f.right, ink, f.shift, 34f, max(0f, -sin(t)))
        }
        canvas.restore()
    }

    /** Le poing part vers l'avant : il monte et grossit. */
    private fun punch(canvas: Canvas, shapes: List<Shape>, ink: Map<Char, Int>, dx: Float, dy: Float, force: Float) {
        canvas.save()
        canvas.translate(dx, dy - 26 * force)
        val s = 1 + 0.16f * force
        canvas.scale(s, s, 110f, 420f)
        layer(canvas, shapes, ink, 0f, 0f)
        canvas.restore()
    }

    private fun layer(canvas: Canvas, shapes: List<Shape>, ink: Map<Char, Int>, dx: Float, dy: Float) {
        canvas.save()
        canvas.translate(dx, dy)
        for (s in shapes) {
            paint.color = ink[s.color] ?: night
            canvas.drawPath(s.path, paint)
        }
        canvas.restore()
    }

    private fun ink(d: String, m: String, l: String, h: String) = mapOf(
        'd' to Color.parseColor(d), 'm' to Color.parseColor(m),
        'l' to Color.parseColor(l), 'h' to Color.parseColor(h)
    )

    private fun figure(look: String?): Figure? = try {
        val (build, head) = look!!.split('/')
        val body = art!!.getJSONObject("bodies").getJSONObject(build)
        val torso = shapes(body.getJSONArray("torso")) +
            (if (head.startsWith("w-")) shapes(body.getJSONArray("top")) else emptyList()) +
            shapes(body.getJSONArray("neck"))
        Figure(
            torso, shapes(art.getJSONObject("heads").getJSONArray(head)),
            shapes(art.getJSONArray("leftArm")), shapes(art.getJSONArray("rightArm")),
            body.getDouble("shift").toFloat()
        )
    } catch (e: Exception) {
        null
    }

    private fun shapes(list: JSONArray): List<Shape> = (0 until list.length()).map {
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
}
