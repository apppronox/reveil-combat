package com.apppronox.reveil_combat

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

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
        fun label(value: String?, size: Float, tint: Int) = TextView(this).apply {
            text = value
            textSize = size
            setTextColor(tint)
            gravity = Gravity.CENTER
        }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.parseColor("#14171C"))
            setPadding(dp(28), dp(48), dp(28), dp(48))
        }
        root.addView(label("C'est bientôt l'heure", 18f, Color.parseColor("#FFB020")))
        root.addView(
            label(intent.getStringExtra(Alerts.EXTRA_TITLE), 34f, Color.WHITE),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(16) }
        )
        root.addView(
            label(intent.getStringExtra(Alerts.EXTRA_BODY), 17f, Color.parseColor("#B8C0CC")),
            LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(12) }
        )
        root.addView(
            Button(this).apply {
                text = "Arrêter le réveil"
                isAllCaps = false
                textSize = 20f
                setTextColor(Color.parseColor("#14171C"))
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#FFB020"))
                    cornerRadius = dp(16).toFloat()
                }
                setOnClickListener {
                    stopService(Intent(this@AlarmActivity, AlarmService::class.java))
                    finish()
                }
            },
            LinearLayout.LayoutParams(MATCH_PARENT, dp(72)).apply { topMargin = dp(56) }
        )
        setContentView(root)
    }

    override fun onDestroy() {
        if (AlarmService.onStopped === close) AlarmService.onStopped = null
        super.onDestroy()
    }
}
