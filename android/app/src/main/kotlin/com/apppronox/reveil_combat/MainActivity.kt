package com.apppronox.reveil_combat

import android.Manifest
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Alerts.createChannels(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "reveil/alerts")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "sync" -> {
                            Alerts.prefs(this).edit()
                                .putBoolean("vibrate", call.argument<Boolean>("vibrate") ?: true)
                                .putBoolean("ramp", call.argument<Boolean>("ramp") ?: true)
                                .apply()
                            Alerts.sync(this, call.argument<String>("alerts") ?: "[]")
                            result.success(null)
                        }
                        "test" -> {
                            Alerts.schedule(this, JSONObject(call.argument<String>("alert") ?: "{}"))
                            result.success(null)
                        }
                        "pickRingtone" -> { pickRingtone(); result.success(null) }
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

    private fun status(): Map<String, Any?> {
        val nm = Alerts.manager(this)
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        return mapOf(
            "notifications" to (Build.VERSION.SDK_INT < 24 || nm.areNotificationsEnabled()),
            "fullScreen" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
            "volume" to (audio.getStreamVolume(AudioManager.STREAM_ALARM) > 0),
            "ringtone" to ringtoneName()
        )
    }

    private fun allowNotifications() {
        val prefs = Alerts.prefs(this)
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

    private fun ringtoneName(): String? = try {
        Alerts.prefs(this).getString("ringtone", null)
            ?.let { RingtoneManager.getRingtone(this, Uri.parse(it))?.getTitle(this) }
    } catch (e: Exception) {
        null
    }

    private fun pickRingtone() {
        val current = Alerts.prefs(this).getString("ringtone", null)?.let(Uri::parse)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
        @Suppress("DEPRECATION")
        startActivityForResult(
            Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, current),
            PICK_RINGTONE
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_RINGTONE) {
            @Suppress("DEPRECATION")
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        @Suppress("DEPRECATION")
        val uri = data?.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        if (resultCode == RESULT_OK && uri != null) {
            Alerts.prefs(this).edit().putString("ringtone", uri.toString()).apply()
        }
    }

    private companion object {
        const val PICK_RINGTONE = 7
    }
}
