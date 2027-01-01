package com.apppronox.reveil_combat

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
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
                intent.getStringExtra(Alerts.EXTRA_RED_LOOK),
                intent.getStringExtra(Alerts.EXTRA_BLUE_LOOK)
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

    override fun onDestroy() {
        if (AlarmService.onStopped === close) AlarmService.onStopped = null
        super.onDestroy()
    }
}
