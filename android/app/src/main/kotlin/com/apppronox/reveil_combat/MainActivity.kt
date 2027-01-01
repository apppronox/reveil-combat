package com.apppronox.reveil_combat

import android.Manifest
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Alerts.createChannels(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reveil/alerts")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "schedule" -> {
                            val keys = listOf(
                                Alerts.EXTRA_TITLE, Alerts.EXTRA_BODY, Alerts.EXTRA_MODE,
                                Alerts.EXTRA_RED, Alerts.EXTRA_BLUE,
                                Alerts.EXTRA_RED_PHOTO, Alerts.EXTRA_BLUE_PHOTO
                            )
                            val extras = mutableMapOf<String, String>()
                            for (key in keys) call.argument<String>(key)?.let { extras[key] = it }
                            Alerts.schedule(this, extras, call.argument<Int>("delaySeconds") ?: 10)
                            result.success(null)
                        }
                        "cancel" -> { Alerts.cancel(this); result.success(null) }
                        "status" -> result.success(status())
                        "allowNotifications" -> { allowNotifications(); result.success(null) }
                        "allowFullScreen" -> { allowFullScreen(); result.success(null) }
                        "openSound" -> { startActivity(Intent(Settings.ACTION_SOUND_SETTINGS)); result.success(null) }
                        "openUrl" -> {
                            val uri = Uri.parse(call.argument<String>("url") ?: "")
                            if (uri.scheme == "https") startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native", e.message, null)
                }
            }
    }

    private fun status(): Map<String, Boolean> {
        val nm = Alerts.manager(this)
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return mapOf(
            "notifications" to (Build.VERSION.SDK_INT < 24 || nm.areNotificationsEnabled()),
            "fullScreen" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
            "volume" to (audio.getStreamVolume(AudioManager.STREAM_ALARM) > 0)
        )
    }

    private fun allowNotifications() {
        val prefs = getSharedPreferences("native", Context.MODE_PRIVATE)
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (Build.VERSION.SDK_INT >= 33 &&
            (!prefs.getBoolean("asked", false) || shouldShowRequestPermissionRationale(permission))
        ) {
            prefs.edit().putBoolean("asked", true).apply()
            requestPermissions(arrayOf(permission), 1)
        } else if (Build.VERSION.SDK_INT >= 26) {
            startActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            )
        } else {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
        }
    }

    private fun allowFullScreen() {
        if (Build.VERSION.SDK_INT >= 34) {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName"))
            )
        }
    }
}
