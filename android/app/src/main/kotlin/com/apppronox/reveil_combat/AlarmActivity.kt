package com.apppronox.reveil_combat

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

private val NIGHT = Color.parseColor("#1D1630")
private val BONE = Color.parseColor("#F5F0E8")
private val BELL = Color.parseColor("#FFCB45")

/** Écran affiché par-dessus le verrouillage pendant la sonnerie. */
class AlarmActivity : Activity() {
    private val close: () -> Unit = { finish() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT < 27) {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        AlarmService.onStopped = close
        render()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        render()
    }

    private fun render() {
        val d = resources.displayMetrics.density
        fun dp(v: Int) = (v * d).toInt()
        val poster = font("Anton")
        fun label(value: String?, size: Float, side: Int, face: Typeface?) = TextView(this).apply {
            text = value
            textSize = size
            setTextColor(BONE)
            gravity = side
            typeface = face
        }
        fun row(top: Int) = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(top) }

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.BOTTOM
            setPadding(dp(24), dp(48), dp(24), dp(56))
        }
        val red = intent.getStringExtra(Alerts.EXTRA_RED)
        val blue = intent.getStringExtra(Alerts.EXTRA_BLUE)
        if (red != null && blue != null) {
            column.addView(label(red, 52f, Gravity.START, poster), row(0))
            column.addView(label(blue, 52f, Gravity.END, poster), row(0))
        } else {
            column.addView(label(intent.getStringExtra(Alerts.EXTRA_TITLE), 40f, Gravity.START, poster), row(0))
        }
        column.addView(label(intent.getStringExtra(Alerts.EXTRA_BODY), 18f, Gravity.START, font("FiraSans-Regular")), row(12))
        column.addView(
            Button(this).apply {
                text = "Arrêter le réveil"
                isAllCaps = false
                textSize = 21f
                typeface = font("FiraSans-SemiBold")
                setTextColor(NIGHT)
                background = GradientDrawable().apply {
                    setColor(BELL)
                    cornerRadius = dp(10).toFloat()
                }
                setOnClickListener {
                    stopService(Intent(this@AlarmActivity, AlarmService::class.java))
                    finish()
                }
            },
            LinearLayout.LayoutParams(MATCH_PARENT, dp(76)).apply { topMargin = dp(32) }
        )
        val root = FrameLayout(this)
        root.addView(
            CornersView(
                this,
                photo(intent.getStringExtra(Alerts.EXTRA_RED_PHOTO)),
                photo(intent.getStringExtra(Alerts.EXTRA_BLUE_PHOTO))
            ),
            FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT)
        )
        root.addView(column, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        setContentView(root)
    }

    // Rien ici ne doit pouvoir empêcher l'écran de réveil de s'afficher.
    private fun font(name: String): Typeface? = try {
        val file = assets.list("flutter_assets/assets/fonts")?.first { it.startsWith("$name.") }
        Typeface.createFromAsset(assets, "flutter_assets/assets/fonts/$file")
    } catch (e: Exception) {
        null
    }

    private fun photo(path: String?): Bitmap? = try {
        path?.let { assets.open("flutter_assets/$it").use(BitmapFactory::decodeStream) }
    } catch (e: Exception) {
        null
    }

    override fun onDestroy() {
        if (AlarmService.onStopped === close) AlarmService.onStopped = null
        super.onDestroy()
    }
}

/** Les deux coins, séparés par une coupe en biais. */
private class CornersView(context: Context, private val red: Bitmap?, private val blue: Bitmap?) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        val lean = w * 0.14f
        canvas.drawColor(NIGHT)
        half(canvas, red, Color.parseColor("#D93A44"), 0f, w / 2 + lean, Path().apply {
            lineTo(w / 2 + lean, 0f); lineTo(w / 2 - lean, h); lineTo(0f, h); close()
        })
        half(canvas, blue, Color.parseColor("#2F6BEB"), w / 2 - lean, w, Path().apply {
            moveTo(w / 2 + lean, 0f); lineTo(w, 0f); lineTo(w, h); lineTo(w / 2 - lean, h); close()
        })
        paint.shader = LinearGradient(
            0f, h * 0.3f, 0f, h * 0.72f, Color.argb(0, 29, 22, 48), NIGHT, Shader.TileMode.CLAMP
        )
        canvas.drawRect(0f, 0f, w, h, paint)
        paint.shader = null
    }

    private fun half(canvas: Canvas, photo: Bitmap?, color: Int, left: Float, right: Float, clip: Path) {
        canvas.save()
        canvas.clipPath(clip)
        canvas.drawColor(color)
        if (photo != null) {
            val areaW = right - left
            val areaH = height * 0.66f
            val scale = maxOf(areaW / photo.width, areaH / photo.height)
            val pw = photo.width * scale
            val x = left + (areaW - pw) / 2
            canvas.drawBitmap(photo, null, RectF(x, 0f, x + pw, photo.height * scale), paint)
        }
        canvas.restore()
    }
}
