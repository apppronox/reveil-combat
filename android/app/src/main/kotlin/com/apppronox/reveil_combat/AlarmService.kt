package com.apppronox.reveil_combat

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator

/** Fait sonner et vibrer jusqu'à l'arrêt par l'utilisateur, 5 minutes au maximum. */
class AlarmService : Service() {
    companion object {
        const val ACTION_STOP = "stop"
        private const val MAX_MS = 5 * 60 * 1000L
        var onStopped: (() -> Unit)? = null
    }

    private var player: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private val handler = Handler(Looper.getMainLooper())

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        val title = intent.getStringExtra(Alerts.EXTRA_TITLE) ?: "Ton combat arrive"
        val body = intent.getStringExtra(Alerts.EXTRA_BODY) ?: ""
        val notification = buildNotification(title, body, intent)
        if (Build.VERSION.SDK_INT >= 34) {
            startForeground(10, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED)
        } else {
            startForeground(10, notification)
        }
        handler.removeCallbacksAndMessages(null)
        ring()
        handler.postDelayed({ stopSelf() }, MAX_MS)
        return START_REDELIVER_INTENT
    }

    private fun buildNotification(title: String, body: String, source: Intent): Notification {
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val screen = PendingIntent.getActivity(
            this, 3,
            Intent(this, AlarmActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtras(source),
            flags
        )
        val stop = PendingIntent.getService(
            this, 4, Intent(this, AlarmService::class.java).setAction(ACTION_STOP), flags
        )
        @Suppress("DEPRECATION")
        return Alerts.builder(this, Alerts.CHANNEL_ALARM)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setContentText(body)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setContentIntent(screen)
            .setFullScreenIntent(screen, true)
            .addAction(Notification.Action.Builder(0, "Arrêter", stop).build())
            .build()
    }

    private fun ring() {
        silence()
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "reveilcombat:alarm")
            .apply { acquire(MAX_MS + 10_000) }

        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        // Certains téléphones n'ont pas de sonnerie d'alarme par défaut : on essaie la suivante.
        val prefs = Alerts.prefs(this)
        val sounds = listOfNotNull(
            prefs.getString("ringtone", null)?.let(Uri::parse),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        )
        val ramp = prefs.getBoolean("ramp", true)
        for (uri in sounds) {
            val candidate = MediaPlayer()
            try {
                candidate.setAudioAttributes(attributes)
                candidate.setDataSource(this, uri)
                candidate.isLooping = true
                candidate.prepare()
                if (ramp) candidate.setVolume(0.08f, 0.08f)
                candidate.start()
                player = candidate
                if (ramp) raise(candidate, 1)
                break
            } catch (e: Exception) {
                candidate.release()
            }
        }

        if (!prefs.getBoolean("vibrate", true)) return
        val pattern = longArrayOf(0, 800, 600)
        @Suppress("DEPRECATION")
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        @Suppress("DEPRECATION")
        if (Build.VERSION.SDK_INT >= 26) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0), attributes)
        } else {
            vibrator.vibrate(pattern, 0, attributes)
        }
    }

    /** De presque rien au plein volume en 30 secondes. */
    private fun raise(target: MediaPlayer, second: Int) {
        handler.postDelayed({
            if (player === target) {
                val v = 0.08f + 0.92f * second / 30f
                target.setVolume(v, v)
                if (second < 30) raise(target, second + 1)
            }
        }, 1000)
    }

    private fun silence() {
        player?.release()
        player = null
        @Suppress("DEPRECATION")
        (getSystemService(Context.VIBRATOR_SERVICE) as Vibrator).cancel()
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        silence()
        onStopped?.invoke()
        super.onDestroy()
    }
}
