package pk.sukkur.salah

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.util.Log
import kotlinx.coroutines.asCoroutineDispatcher
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.Executors

class AutoSilentReceiver : BroadcastReceiver() {
    companion object {
        private const val PREFS_NAME = "auto_silent_prefs"
        private const val KEY_SAVED_ALARMS = "saved_auto_silent_alarms"
        private const val KEY_ACTIVE_WINDOWS = "active_silent_windows"

        val syncDispatcher = Executors.newSingleThreadExecutor().asCoroutineDispatcher()

        fun cancelAllScheduledAlarms(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val bases = listOf(1000, 3000, 3500, 4000, 4500, 5000, 7000)
            for (base in bases) {
                for (dayOffset in 0 until 14) {
                    for (id in listOf(base + dayOffset, base + 100 + dayOffset)) {
                        val intent = Intent(context, AutoSilentReceiver::class.java).apply {
                            action = "pk.sukkur.salah.ACTION_AUTO_SILENT"
                        }
                        val pi = PendingIntent.getBroadcast(
                            context, id, intent,
                            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                        )
                        if (pi != null) {
                            alarmManager.cancel(pi)
                            pi.cancel()
                        }
                    }
                }
            }
            // Also cancel overnight slot 99 for custom silent
            for (id in listOf(7099, 7199)) {
                val intent = Intent(context, AutoSilentReceiver::class.java).apply {
                    action = "pk.sukkur.salah.ACTION_AUTO_SILENT"
                }
                val pi = PendingIntent.getBroadcast(
                    context, id, intent,
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                )
                if (pi != null) {
                    alarmManager.cancel(pi)
                    pi.cancel()
                }
            }
        }

        fun syncFromFlutterPrefs(context: Context) {
            try {
                val fp = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val raw = fp.getString("flutter.auto_silent_alarms_json", null)
                cancelAllScheduledAlarms(context)
                if (raw.isNullOrEmpty() || raw == "[]") {
                    clearSavedAlarms(context)
                    return
                }
                val arr = JSONArray(raw)
                val list = mutableListOf<Map<String, Any>>()
                val now = System.currentTimeMillis()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optInt("id", -1)
                    val trigger = obj.optLong("triggerTimeMillis", -1L)
                    val type = obj.optString("type", "")
                    val mode = obj.optString("mode", "vibrate")
                    if (id >= 0 && trigger > now && type.isNotEmpty()) {
                        list.add(mapOf("id" to id, "triggerTimeMillis" to trigger, "type" to type, "mode" to mode))
                        scheduleAlarm(context, id, trigger, type, mode)
                    }
                }
                saveScheduledAlarms(context, list)
            } catch (e: Exception) {
                Log.e("AutoSilentReceiver", "syncFromFlutterPrefs failed: $e")
            }
        }

        fun scheduleAlarm(
            context: Context,
            alarmId: Int,
            triggerTimeMillis: Long,
            type: String,
            mode: String,
        ) {
            val intent = Intent(context, AutoSilentReceiver::class.java).apply {
                action = "pk.sukkur.salah.ACTION_AUTO_SILENT"
                putExtra("type", type)
                putExtra("mode", mode)
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                alarmId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    if (alarmManager.canScheduleExactAlarms()) {
                        alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerTimeMillis, pendingIntent)
                    } else {
                        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerTimeMillis, pendingIntent)
                    }
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerTimeMillis, pendingIntent)
                } else {
                    alarmManager.setExact(AlarmManager.RTC_WAKEUP, triggerTimeMillis, pendingIntent)
                }
            } catch (se: SecurityException) {
                try {
                    alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerTimeMillis, pendingIntent)
                } catch (e: Exception) {
                    Log.e("AutoSilentReceiver", "Failed to schedule auto-silent alarm: $e")
                }
            } catch (e: Exception) {
                Log.e("AutoSilentReceiver", "Unexpected error scheduling alarm: $e")
            }
        }

        fun saveScheduledAlarms(context: Context, alarms: List<Map<String, Any>>) {
            try {
                val arr = JSONArray()
                for (alarm in alarms) {
                    val id = (alarm["id"] as? Number)?.toInt() ?: continue
                    val trigger = (alarm["triggerTimeMillis"] as? Number)?.toLong() ?: continue
                    val type = alarm["type"] as? String ?: continue
                    val mode = alarm["mode"] as? String ?: "vibrate"
                    arr.put(JSONObject().apply {
                        put("id", id)
                        put("triggerTimeMillis", trigger)
                        put("type", type)
                        put("mode", mode)
                    })
                }
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .putString(KEY_SAVED_ALARMS, arr.toString())
                    .apply()
            } catch (e: Exception) {
                Log.e("AutoSilentReceiver", "Failed to persist auto-silent alarms: $e")
            }
        }

        fun clearSavedAlarms(context: Context) {
            try {
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .edit()
                    .remove(KEY_SAVED_ALARMS)
                    .apply()
            } catch (_: Exception) {
            }
        }

        fun rescheduleSavedAlarms(context: Context) {
            try {
                val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                    .getString(KEY_SAVED_ALARMS, null) ?: return
                val arr = JSONArray(raw)
                val now = System.currentTimeMillis()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optInt("id", -1)
                    val trigger = obj.optLong("triggerTimeMillis", -1L)
                    val type = obj.optString("type", "")
                    val mode = obj.optString("mode", "vibrate")
                    if (id >= 0 && trigger > now && type.isNotEmpty()) {
                        scheduleAlarm(context, id, trigger, type, mode)
                    }
                }
            } catch (e: Exception) {
                Log.e("AutoSilentReceiver", "Failed to reschedule auto-silent alarms: $e")
            }
        }
    }
    override fun onReceive(context: Context, intent: Intent) {
        try {
            val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val action = intent.action ?: return
            val type = intent.getStringExtra("type") // "start" or "restore"
            val silentMode = intent.getStringExtra("mode") ?: "vibrate" // "vibrate" or "silent"

            Log.d("AutoSilentReceiver", "onReceive action=$action type=$type mode=$silentMode")

            val storageCtx = if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.N &&
                !PrayerAlarmGuardian.isUserUnlocked(context)
            ) {
                context.applicationContext.createDeviceProtectedStorageContext()
            } else {
                context
            }
            val prefs = storageCtx.getSharedPreferences("auto_silent_prefs", Context.MODE_PRIVATE)

            if (type == "start") {
                val activeCount = prefs.getInt(KEY_ACTIVE_WINDOWS, 0).coerceAtLeast(0)
                val currentMode = audioManager.ringerMode
                val lastApplied = prefs.getInt("applied_ringer_mode", -1)
                if (activeCount == 0 && currentMode != lastApplied) {
                    prefs.edit().putInt("previous_ringer_mode", currentMode).apply()
                }

                val targetMode = if (silentMode == "silent")
                    AudioManager.RINGER_MODE_SILENT else AudioManager.RINGER_MODE_VIBRATE
                try {
                    audioManager.ringerMode = targetMode
                    prefs.edit()
                        .putInt("applied_ringer_mode", targetMode)
                        .putInt(KEY_ACTIVE_WINDOWS, activeCount + 1)
                        .apply()
                    Log.d("AutoSilentReceiver", "Successfully set ringer mode to $silentMode (active=${activeCount + 1})")
                } catch (e: SecurityException) {
                    Log.e("AutoSilentReceiver", "SecurityException setting ringer mode: DND access settings required for silent mode.")
                    try {
                        audioManager.ringerMode = AudioManager.RINGER_MODE_VIBRATE
                        prefs.edit()
                            .putInt("applied_ringer_mode", AudioManager.RINGER_MODE_VIBRATE)
                            .putInt(KEY_ACTIVE_WINDOWS, activeCount + 1)
                            .apply()
                    } catch (ex: Exception) {
                        Log.e("AutoSilentReceiver", "Failed to fallback to vibrate mode: $ex")
                    }
                } catch (e: Exception) {
                    Log.e("AutoSilentReceiver", "Unexpected exception setting ringer mode: $e")
                }
            } else if (type == "restore") {
                val remaining = (prefs.getInt(KEY_ACTIVE_WINDOWS, 1) - 1).coerceAtLeast(0)
                if (remaining > 0) {
                    prefs.edit().putInt(KEY_ACTIVE_WINDOWS, remaining).apply()
                    Log.d("AutoSilentReceiver", "Another silent window still active (remaining=$remaining); keeping silent")
                    return
                }
                val appliedMode = prefs.getInt("applied_ringer_mode", -1)
                val currentMode = audioManager.ringerMode
                if (appliedMode == -1 || currentMode == appliedMode) {
                    val prevMode = prefs.getInt("previous_ringer_mode", AudioManager.RINGER_MODE_NORMAL)
                    try {
                        audioManager.ringerMode = prevMode
                        Log.d("AutoSilentReceiver", "Successfully restored ringer mode to $prevMode")
                    } catch (e: Exception) {
                        Log.e("AutoSilentReceiver", "Failed to restore ringer mode: $e")
                    }
                } else {
                    Log.d("AutoSilentReceiver", "User changed ringer during window; leaving as-is")
                }
                prefs.edit()
                    .remove("applied_ringer_mode")
                    .putInt(KEY_ACTIVE_WINDOWS, 0)
                    .apply()
            }
        } catch (e: Exception) {
            Log.e("AutoSilentReceiver", "FATAL CRASH inside AutoSilentReceiver: $e")
        }
    }
}
