package com.apppronox.reveil_combat

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/** Ce que l'app demande au téléphone, à l'écran comme en arrière-plan. */
class Bridge(private val c: Context) {
    private val ui = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result): Boolean {
        when (call.method) {
            "sync" -> {
                Alerts.prefs(c).edit()
                    .putBoolean("vibrate", call.argument<Boolean>("vibrate") ?: true)
                    .putBoolean("ramp", call.argument<Boolean>("ramp") ?: true)
                    .putInt("lead", call.argument<Int>("lead") ?: 10)
                    .putString("events", call.argument<String>("events") ?: "[]")
                    .commit()
                Alerts.sync(c, call.argument<String>("alerts") ?: "[]")
                FightWidget.refresh(c)
                result.success(null)
            }
            "test" -> {
                Alerts.schedule(c, JSONObject(call.argument<String>("alert") ?: "{}"))
                result.success(null)
            }
            "live" -> result.success(Live.state(c))
            "poll" -> {
                val id = call.argument<String>("event") ?: ""
                Thread {
                    val ok = try { Live.poll(c, id) } catch (e: Exception) { false }
                    ui.post { result.success(ok) }
                }.start()
            }
            "erase" -> {
                Alerts.sync(c, "[]")
                Alerts.prefs(c).edit().clear().commit()
                result.success(null)
            }
            else -> return false
        }
        return true
    }
}

/** Deux fois par jour : relit le calendrier et règle les alertes des favoris, sans ouvrir l'app. */
class RefreshJob : JobService() {
    private var engine: FlutterEngine? = null
    private val ui = Handler(Looper.getMainLooper())

    override fun onStartJob(params: JobParameters): Boolean {
        return try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(applicationContext)
            loader.ensureInitializationComplete(applicationContext, null)
            val e = FlutterEngine(applicationContext)
            engine = e
            val bridge = Bridge(applicationContext)
            MethodChannel(e.dartExecutor.binaryMessenger, "reveil/alerts").setMethodCallHandler { call, result ->
                try {
                    if (call.method == "done") {
                        result.success(null)
                        ui.post { finish(params) }
                    } else if (!bridge.handle(call, result)) result.notImplemented()
                } catch (x: Exception) {
                    result.error("native", x.message, null)
                }
            }
            e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "background"))
            ui.postDelayed({ finish(params) }, 90_000)
            true
        } catch (x: Exception) {
            false
        }
    }

    private fun finish(params: JobParameters) {
        if (engine == null) return
        close()
        jobFinished(params, false)
    }

    private fun close() {
        ui.removeCallbacksAndMessages(null)
        engine?.destroy()
        engine = null
    }

    override fun onStopJob(params: JobParameters): Boolean {
        close()
        return true
    }

    companion object {
        fun plan(c: Context) {
            val jobs = c.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
            if (jobs.allPendingJobs.any { it.id == 1 }) return
            jobs.schedule(
                JobInfo.Builder(1, ComponentName(c, RefreshJob::class.java))
                    .setPeriodic(12 * 3_600_000L)
                    .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                    .setPersisted(true)
                    .build()
            )
        }
    }
}
