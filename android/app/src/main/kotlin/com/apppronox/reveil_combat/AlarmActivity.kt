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
import org.json.JSONObject

private val NIGHT = Color.parseColor("#1D1630")
private val BONE = Color.parseColor("#F5F0E8")
private val BELL = Color.parseColor("#FFCB45")
private val MAT = Color.parseColor("#3A2D5C")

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
        fun button(label: String, back: Int, ink: Int, height: Int, size: Float, top: Int, action: () -> Unit) =
            column.addView(
                Button(this).apply {
                    text = label
                    isAllCaps = false
                    textSize = size
                    typeface = font("FiraSans-SemiBold")
                    setTextColor(ink)
                    background = GradientDrawable().apply {
                        setColor(back)
                        cornerRadius = dp(10).toFloat()
                    }
                    setOnClickListener {
                        action()
                        stopService(Intent(this@AlarmActivity, AlarmService::class.java))
                        finish()
                    }
                },
                LinearLayout.LayoutParams(MATCH_PARENT, dp(height)).apply { topMargin = dp(top) }
            )
        intent.getStringExtra(Alerts.EXTRA_AFTER)?.let {
            column.addView(label(it, 16f, Gravity.START, font("FiraSans-Regular")), row(6))
        }
        button("Arrêter le réveil", BELL, NIGHT, 76, 21f, 28) {}
        // Rendormir jusqu'au combat suivant, sans rouvrir l'app.
        val next = try { intent.getStringExtra(Alerts.EXTRA_NEXT)?.let { JSONObject(it) } } catch (e: Exception) { null }
        if (next != null) {
            button("Me réveiller aussi pour ${next.optString("red")} – ${next.optString("blue")}", MAT, BONE, 60, 16f, 12) {
                Alerts.add(applicationContext, next)
            }
        }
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

    private fun font(name: String): Typeface? = FighterArt.font(this, name)

    override fun onDestroy() {
        if (AlarmService.onStopped === close) AlarmService.onStopped = null
        super.onDestroy()
    }
}
