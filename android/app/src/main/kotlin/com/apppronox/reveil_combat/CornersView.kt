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

/** Fond de l'écran de réveil : les deux combattants frappent tant que ça sonne. */
class CornersView(context: Context, redLook: String?, blueLook: String?) : View(context) {
    private val art = FighterArt(context)
    private val red = art.figure(redLook)
    private val blue = art.figure(blueLook)
    private val fade = Paint()
    private val clip = Path()
    private var time = 0f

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
            0f, h * 0.34f, 0f, h * 0.62f, Color.argb(0, 29, 22, 48), FighterArt.NIGHT, Shader.TileMode.CLAMP
        )
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        val lean = w * 0.14f
        val scale = w / 2f / 330f * 1.3f
        canvas.drawColor(FighterArt.NIGHT)
        clip.rewind()
        clip.moveTo(0f, 0f); clip.lineTo(w / 2 + lean, 0f); clip.lineTo(w / 2 - lean, h); clip.lineTo(0f, h); clip.close()
        art.corner(canvas, clip, red, true, w * 0.27f, h * 0.1f, scale, time)
        clip.rewind()
        clip.moveTo(w / 2 + lean, 0f); clip.lineTo(w, 0f); clip.lineTo(w, h); clip.lineTo(w / 2 - lean, h); clip.close()
        art.corner(canvas, clip, blue, false, w * 0.75f, h * 0.1f, scale, time + 0.25f)
        canvas.drawRect(0f, 0f, w, h, fade)
    }
}
