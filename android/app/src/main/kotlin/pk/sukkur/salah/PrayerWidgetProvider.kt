package pk.sukkur.salah

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.app.AlarmManagerCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import pk.sukkur.salah.R
import org.json.JSONObject
import java.io.InputStreamReader
import java.util.Calendar

open class PrayerWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_TICK = "pk.sukkur.salah.ACTION_TICK"
        const val ACTION_PHASE_BOUNDARY = "pk.sukkur.salah.ACTION_PHASE_BOUNDARY"
        private const val PHASE_BOUNDARY_REQ_CODE = 88421

        val ALL_WIDGET_PROVIDERS: Array<Class<out PrayerWidgetProvider>> = arrayOf(
            PrayerWidgetMediumProvider::class.java,
            PrayerWidgetLargeProvider::class.java,
            PrayerWidgetSlimProvider::class.java,
            PrayerWidgetCircleProvider::class.java,
            PrayerWidgetVerticalProvider::class.java,
            PrayerWidgetSunArcProvider::class.java,
            PrayerWidgetTasbeehProvider::class.java,
            PrayerWidgetSehriIftarProvider::class.java,
            PrayerWidgetMinimalClockProvider::class.java,
            PrayerWidgetJamaatAllProvider::class.java,
            PrayerWidgetJamaatDockProvider::class.java
        )

        fun refreshAllWidgetsAsync(context: Context, force: Boolean = false) {
            val appContext = context.applicationContext ?: context
            CoroutineScope(Dispatchers.IO).launch {
                refreshAllWidgets(appContext, force = force)
            }
        }

        @Volatile
        private var lastRefreshAllElapsedMs: Long = 0L

        fun refreshAllWidgets(context: Context, force: Boolean = false) {
            val appContext = context.applicationContext ?: context
            val nowElapsed = android.os.SystemClock.elapsedRealtime()
            if (!force && lastRefreshAllElapsedMs > 0L && (nowElapsed - lastRefreshAllElapsedMs) < 1200L) {
                return
            }
            lastRefreshAllElapsedMs = nowElapsed
            try {
                val appWidgetManager = AppWidgetManager.getInstance(appContext)
                var anyActive = false
                for (providerClass in ALL_WIDGET_PROVIDERS) {
                    val comp = ComponentName(appContext, providerClass)
                    val ids = appWidgetManager.getAppWidgetIds(comp)
                    if (ids.isEmpty()) continue
                    anyActive = true
                    try {
                        val instance = providerClass.getDeclaredConstructor().newInstance()
                        instance.updateWidgetsOnly(appContext, appWidgetManager, ids)
                    } catch (t: Throwable) {
                        android.util.Log.e("PrayerWidget", "Error refreshing ${providerClass.simpleName}: $t")
                    }
                }
                if (anyActive) {
                    val helper = PrayerWidgetMediumProvider()
                    val lang = helper.resolveLanguage(appContext)
                    val data = helper.loadPrayerData(appContext, lang)
                    helper.scheduleNextTick(appContext)
                    helper.scheduleNextPhaseBoundary(appContext, data.phaseEndM)
                }
            } catch (t: Throwable) {
                android.util.Log.e("PrayerWidget", "Error in refreshAllWidgets: $t")
            }
        }

        @Volatile
        private var cachedTimingsJsonText: String? = null

        @Volatile
        private var cachedTimingsJsonObj: JSONObject? = null

        @Volatile
        private var cachedDialBitmap: Bitmap? = null

        @Volatile
        private var cachedDialDensity: Float = -1f

        @Volatile
        private var cachedDialNight: Boolean? = null

        fun hasAnyActiveWidgets(context: Context): Boolean {
            val appContext = context.applicationContext ?: context
            val appWidgetManager = AppWidgetManager.getInstance(appContext)
            for (providerClass in ALL_WIDGET_PROVIDERS) {
                val comp = ComponentName(appContext, providerClass)
                val ids = appWidgetManager.getAppWidgetIds(comp)
                if (ids.isNotEmpty()) return true
            }
            return false
        }

        private fun getBundledTimingsJsonObj(context: Context): JSONObject? {
            cachedTimingsJsonObj?.let { return it }
            val text = getBundledTimingsJson(context) ?: return null
            return try {
                val obj = JSONObject(text)
                cachedTimingsJsonObj = obj
                obj
            } catch (_: Exception) {
                null
            }
        }

        private fun getBundledTimingsJson(context: Context): String? {
            cachedTimingsJsonText?.let { return it }
            return try {
                val text = context.assets.open("flutter_assets/assets/data/timings.json").use { stream ->
                    InputStreamReader(stream, Charsets.UTF_8).use { reader ->
                        reader.readText()
                    }
                }
                cachedTimingsJsonText = text
                text
            } catch (_: Exception) {
                null
            }
        }
    }

    protected open fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildMediumWidget(context, data, isNight, language)

    override fun onReceive(context: Context, intent: Intent) {
        try {
            val action = intent.action
            val appContext = context.applicationContext ?: context
            if (action == AppWidgetManager.ACTION_APPWIDGET_UPDATE) {
                val appWidgetIds = intent.getIntArrayExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS)
                if (appWidgetIds != null && appWidgetIds.isNotEmpty()) {
                    val pendingResult = goAsync()
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val appWidgetManager = AppWidgetManager.getInstance(appContext)
                            onUpdate(appContext, appWidgetManager, appWidgetIds)
                        } catch (e: Exception) {
                            android.util.Log.e("PrayerWidget", "Error in async APPWIDGET_UPDATE: $e")
                        } finally {
                            try {
                                pendingResult.finish()
                            } catch (_: Exception) {}
                        }
                    }
                    return
                }
            }

            if (action == ACTION_PHASE_BOUNDARY) {
                val pendingResult = goAsync()
                CoroutineScope(Dispatchers.IO).launch {
                    try {
                        refreshAllWidgets(appContext, force = true)
                    } catch (e: Exception) {
                        android.util.Log.e("PrayerWidget", "Error in async PHASE_BOUNDARY: $e")
                    } finally {
                        try {
                            pendingResult.finish()
                        } catch (_: Exception) {}
                    }
                }
                return
            }

            if (action == Intent.ACTION_DATE_CHANGED ||
                action == Intent.ACTION_TIMEZONE_CHANGED ||
                action == Intent.ACTION_USER_PRESENT ||
                action == Intent.ACTION_TIME_CHANGED ||
                action == "android.intent.action.TIME_SET" ||
                action == ACTION_TICK
            ) {
                val pendingResult = goAsync()
                CoroutineScope(Dispatchers.IO).launch {
                    try {
                        val appWidgetManager = AppWidgetManager.getInstance(appContext)
                        val thisAppWidget = ComponentName(appContext.packageName, javaClass.name)
                        val appWidgetIds = appWidgetManager.getAppWidgetIds(thisAppWidget)
                        if (appWidgetIds.isNotEmpty()) {
                            onUpdate(appContext, appWidgetManager, appWidgetIds)
                        }
                    } catch (e: Exception) {
                        android.util.Log.e("PrayerWidget", "Error in async onReceive ($action): $e")
                    } finally {
                        try {
                            pendingResult.finish()
                        } catch (_: Exception) {}
                    }
                }
                return
            }

            if (action == AppWidgetManager.ACTION_APPWIDGET_OPTIONS_CHANGED) {
                val appWidgetId = intent.getIntExtra(
                    AppWidgetManager.EXTRA_APPWIDGET_ID,
                    AppWidgetManager.INVALID_APPWIDGET_ID
                )
                val newOptions = intent.getBundleExtra(AppWidgetManager.EXTRA_APPWIDGET_OPTIONS)
                if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && newOptions != null) {
                    val pendingResult = goAsync()
                    CoroutineScope(Dispatchers.IO).launch {
                        try {
                            val appWidgetManager = AppWidgetManager.getInstance(appContext)
                            onAppWidgetOptionsChanged(appContext, appWidgetManager, appWidgetId, newOptions)
                        } catch (t: Throwable) {
                            android.util.Log.e("PrayerWidget", "Error in async OPTIONS_CHANGED: $t")
                        } finally {
                            try {
                                pendingResult.finish()
                            } catch (_: Exception) {}
                        }
                    }
                    return
                }
            }

            super.onReceive(context, intent)
        } catch (t: Throwable) {
            android.util.Log.e("PrayerWidget", "FATAL CRASH in onReceive: $t")
        }
    }

    protected open fun applyWidgetOptions(context: Context, views: RemoteViews, options: Bundle) {}

    internal fun updateWidgetsOnly(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ): PrayerData? {
        if (appWidgetIds.isEmpty()) return null
        return try {
            val language = resolveLanguage(context)
            val data = loadPrayerData(context, language)
            val isNight = isNightMode(context)
            for (widgetId in appWidgetIds) {
                val views = buildViews(context, data, isNight, language)
                val options = appWidgetManager.getAppWidgetOptions(widgetId)
                applyWidgetOptions(context, views, options)
                appWidgetManager.updateAppWidget(widgetId, views)
            }
            data
        } catch (t: Throwable) {
            android.util.Log.e("PrayerWidget", "FATAL CRASH in updateWidgetsOnly: $t")
            null
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        if (appWidgetIds.isEmpty()) return
        val data = updateWidgetsOnly(context, appWidgetManager, appWidgetIds)
        scheduleNextTick(context)
        if (data != null) {
            scheduleNextPhaseBoundary(context, data.phaseEndM)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        try {
            val language = resolveLanguage(context)
            val data = loadPrayerData(context, language)
            val isNight = isNightMode(context)
            val views = buildViews(context, data, isNight, language)
            applyWidgetOptions(context, views, newOptions)
            appWidgetManager.updateAppWidget(appWidgetId, views)
        } catch (t: Throwable) {
            android.util.Log.e("PrayerWidget", "Error in onAppWidgetOptionsChanged: $t")
        }
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        val appContext = context.applicationContext ?: context
        CoroutineScope(Dispatchers.IO).launch {
            scheduleNextTick(appContext)
        }
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        val appContext = context.applicationContext ?: context
        CoroutineScope(Dispatchers.IO).launch {
            if (!hasAnyActiveWidgets(appContext)) {
                cancelTick(appContext)
                cancelPhaseBoundary(appContext)
            }
        }
    }

    internal fun scheduleNextPhaseBoundary(context: Context, phaseEndM: Int) {
        if (phaseEndM <= 0) return
        if (!hasAnyActiveWidgets(context)) return
        try {
            val cal = effectiveCalendar(context).apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                add(Calendar.MINUTE, phaseEndM)
            }
            // +2500ms past the prayer-phase boundary so prayer alarms fire first
            // and the new minute/phase is guaranteed when widgets redraw.
            var triggerAtMs = cal.timeInMillis + 2500L
            val nowMs = System.currentTimeMillis()
            if (triggerAtMs <= nowMs) {
                triggerAtMs = nowMs + 60_000L
            }

            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, PrayerWidgetMediumProvider::class.java).apply {
                action = ACTION_PHASE_BOUNDARY
                addFlags(Intent.FLAG_RECEIVER_FOREGROUND)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getBroadcast(context, PHASE_BOUNDARY_REQ_CODE, intent, flags)
            val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                try { alarmManager.canScheduleExactAlarms() } catch (_: Exception) { false }
            } else {
                true
            }
            if (canExact) {
                AlarmManagerCompat.setExactAndAllowWhileIdle(
                    alarmManager,
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMs,
                    pi
                )
            } else {
                AlarmManagerCompat.setAndAllowWhileIdle(
                    alarmManager,
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMs,
                    pi
                )
            }
        } catch (e: Exception) {
            android.util.Log.w("PrayerWidget", "scheduleNextPhaseBoundary failed: $e")
        }
    }

    private fun cancelPhaseBoundary(context: Context) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val intent = Intent(context, PrayerWidgetMediumProvider::class.java).apply {
                action = ACTION_PHASE_BOUNDARY
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pi = PendingIntent.getBroadcast(context, PHASE_BOUNDARY_REQ_CODE, intent, flags)
            alarmManager.cancel(pi)
        } catch (_: Exception) {}
    }

    internal fun scheduleNextTick(context: Context) {
        val providers = ALL_WIDGET_PROVIDERS

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val calendar = Calendar.getInstance()

        // Only schedule minute ticks while the screen is interactive. When the screen is off,
        // widgets are not visible and scheduling 1,440 AlarmManager ticks/day causes OEM battery
        // managers (Xiaomi, Vivo, Oppo, Samsung) to throttle the app's prayer alarms.
        // As soon as the user unlocks the phone, ACTION_USER_PRESENT updates active widgets immediately.
        val pm = context.getSystemService(Context.POWER_SERVICE) as android.os.PowerManager
        val isScreenOn = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT_WATCH) {
            pm.isInteractive
        } else {
            @Suppress("DEPRECATION")
            pm.isScreenOn
        }
        if (!isScreenOn) {
            return
        }

        // Offset +2000ms past the minute boundary so widget redraws NEVER collide with
        // exact prayer notifications firing at HH:MM:00.000 on the main thread.
        val msToNextTick = 60000 - (calendar.get(Calendar.SECOND) * 1000 + calendar.get(Calendar.MILLISECOND))
        val triggerTime = System.currentTimeMillis() + msToNextTick + 2000L

        for (providerClass in providers) {
            val comp = ComponentName(context, providerClass)
            val ids = AppWidgetManager.getInstance(context).getAppWidgetIds(comp)
            if (ids.isEmpty()) continue

            val intent = Intent(context, providerClass).apply {
                action = ACTION_TICK
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val requestCode = providerClass.hashCode()
            val pendingIntent = PendingIntent.getBroadcast(context, requestCode, intent, flags)

            try {
                // Use non-wakeup inexact RTC so widget refreshes never consume exact-alarm quota.
                alarmManager.set(AlarmManager.RTC, triggerTime, pendingIntent)
            } catch (e: Exception) {
            }
        }
    }

    private fun cancelTick(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (providerClass in ALL_WIDGET_PROVIDERS) {
            val intent = Intent(context, providerClass).apply {
                action = ACTION_TICK
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val requestCode = providerClass.hashCode()
            val pendingIntent = PendingIntent.getBroadcast(context, requestCode, intent, flags)
            alarmManager.cancel(pendingIntent)
        }
    }

    private fun hasAnyActiveWidgets(context: Context): Boolean {
        val appWidgetManager = AppWidgetManager.getInstance(context)
        for (providerClass in ALL_WIDGET_PROVIDERS) {
            val comp = ComponentName(context, providerClass)
            val ids = appWidgetManager.getAppWidgetIds(comp)
            if (ids.isNotEmpty()) return true
        }
        return false
    }

    private fun formatRelativeTime(targetMins: Int, nowSecs: Int): String {
        if (targetMins < 0) return ""
        val targetSecs = targetMins * 60
        val diff = nowSecs - targetSecs
        val isElapsed = diff >= 0
        val absDiff = if (isElapsed) diff else -diff
        val h = absDiff / 3600
        val m = (absDiff % 3600) / 60
        val s = absDiff % 60
        val sign = if (isElapsed) "+" else "-"
        return "$sign$h:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}"
    }

    private fun formatCountdown(durSecs: Int, isElapsed: Boolean): String {
        val total = if (durSecs < 0) 0 else durSecs
        val h = total / 3600
        val m = (total % 3600) / 60
        val s = total % 60
        val sign = if (isElapsed) "+" else "-"
        return "$sign$h:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}"
    }

    protected fun isNightMode(context: Context): Boolean {
        val nightMode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return nightMode == Configuration.UI_MODE_NIGHT_YES
    }

    // ── Colors ────────────────────────────────────────────────────────────
    protected fun primaryText(isNight: Boolean)   = if (isNight) Color.WHITE                 else Color.parseColor("#1A1A2E")
    protected fun secondaryText(isNight: Boolean) = if (isNight) Color.parseColor("#CCCCCC") else Color.parseColor("#555577")
    protected fun mutedText(isNight: Boolean)     = if (isNight) Color.parseColor("#AAAAAA") else Color.parseColor("#888899")
    protected fun accentColor(isNight: Boolean)   = if (isNight) Color.parseColor("#FDB813") else Color.parseColor("#1565C0")
    protected fun lineColor(isNight: Boolean)     = if (isNight) 0x33FFFFFF.toInt()          else Color.parseColor("#C0C4D0")

    // ── Timezone & city helpers (mirror TimingsData.nowForTimings()) ──────
    protected fun resolveEffectiveTimeZone(context: Context): java.util.TimeZone {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val mode = prefs.getString("flutter.location_mode", "sukkur")
            val alertTz = prefs.getString("flutter.world_alert_timezone", "city")
            if (mode == "world" && alertTz != "device") {
                val cityTz = prefs.getString("flutter.city_timezone", null)?.trim()
                if (!cityTz.isNullOrEmpty()) {
                    val tz = java.util.TimeZone.getTimeZone(cityTz)
                    if (tz.id != "GMT" ||
                        cityTz.equals("GMT", ignoreCase = true) ||
                        cityTz.equals("UTC", ignoreCase = true) ||
                        cityTz.startsWith("Etc/GMT", ignoreCase = true)
                    ) {
                        return tz
                    }
                }
            }
            java.util.TimeZone.getDefault()
        } catch (_: Exception) {
            java.util.TimeZone.getDefault()
        }
    }

    protected fun effectiveCalendar(context: Context): Calendar =
        Calendar.getInstance(resolveEffectiveTimeZone(context))

    protected fun applyClockTimeZone(views: RemoteViews, tz: java.util.TimeZone, vararg clockIds: Int) {
        for (id in clockIds) {
            try {
                views.setString(id, "setTimeZone", tz.id)
            } catch (_: Throwable) {}
        }
    }

    protected fun resolveCityLabel(context: Context, language: String, isWorld: Boolean): String {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (isWorld) {
            val loc = prefs.getString("flutter.location_string", null)
            if (!loc.isNullOrBlank()) return loc
            val city = prefs.getString("flutter.city_name", null)
            if (!city.isNullOrBlank()) return city
            return "City"
        }
        return when (language) {
            "urdu", "persian" -> "سکھر"
            "sindhi" -> "سکر"
            "arabic" -> "سكر"
            "hindi" -> "सुक्कुर"
            "bengali" -> "সুক্কুর"
            else -> "Sukkur"
        }
    }

    // ── Data loading: read today's times from the bundled asset and compute
    //    the current prayer + countdown ourselves (never stale). ────────────
    protected fun loadPrayerData(context: Context, language: String): PrayerData {
        var isWorldMode = false
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val mode = prefs.getString("flutter.location_mode", "sukkur")
            isWorldMode = (mode == "world")
            val tz = resolveEffectiveTimeZone(context)
            val cal = Calendar.getInstance(tz)
            val month = cal.get(Calendar.MONTH) + 1
            val day = cal.get(Calendar.DAY_OF_MONTH)
            
            var d: JSONObject? = null
            var src24 = false
            val json: JSONObject? = if (isWorldMode) {
                val jsonText = prefs.getString("flutter.world_timings_cache", null)
                if (!jsonText.isNullOrEmpty()) JSONObject(jsonText) else null
            } else {
                getBundledTimingsJsonObj(context)
            }
            if (json != null) {
                val monthsObj = json.optJSONObject("months")
                val monthObj = monthsObj?.optJSONObject(month.toString())
                val days = monthObj?.optJSONArray("days")

                if (days != null) {
                    for (i in 0 until days.length()) {
                        val candidate = days.getJSONObject(i)
                        if (candidate.getInt("day") == day) { d = candidate; break }
                    }
                }
                src24 = json.optBoolean("is_24h", false)
            }

            // Fallback for world mode: if JSON cache is missing or doesn't have today,
            // read individual prayer times saved into HomeWidget data by Flutter.
            if (d == null && isWorldMode) {
                val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
                val wFajar = widgetData.getString("time_Fajar", null)
                if (!wFajar.isNullOrEmpty()) {
                    val wTulu = widgetData.getString("time_Tulu_Aftab", "") ?: ""
                    val wZuhar = widgetData.getString("time_Zuhar", "") ?: ""
                    val wAsr = (widgetData.getString("time_Asr", null)
                        ?: widgetData.getString("time_Asr_Hanafi", null)
                        ?: widgetData.getString("time_asr", null)
                        ?: "")
                    val wMaghrib = widgetData.getString("time_Maghrib", "") ?: ""
                    val wIsha = widgetData.getString("time_Isha", "") ?: ""

                    val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
                    val nowSecs = nowMins * 60 + cal.get(Calendar.SECOND)
                    val is24 = resolveIs24(context)

                    val fajarM = toMins(wFajar, false)
                    val tuluM = toMins(wTulu, false)
                    val zuharM = toMins(wZuhar, true)
                    val asrM = toMins(wAsr, true)
                    val maghribM = toMins(wMaghrib, true)
                    val ishaM = toMins(wIsha, true)

                    val state = computeCalculatedState(
                        fajar = fajarM, tulu = tuluM, zuhar = zuharM,
                        asr = asrM, maghrib = maghribM, isha = ishaM, now = nowMins
                    )

                    val stateName = translatePrayerName(state.displayName, language)
                    val activeMins = when (state.highlightKey) {
                        "Fajar" -> fajarM
                        "Tulu" -> tuluM
                        "Zuhar" -> zuharM
                        "Asr" -> asrM
                        "Maghrib" -> maghribM
                        "Isha" -> ishaM
                        else -> fajarM
                    }
                    val prayerTime = when (state.highlightKey) {
                        "Fajar" -> fmt(wFajar, false, is24)
                        "Tulu" -> fmt(wTulu, false, is24)
                        "Zuhar" -> fmt(wZuhar, true, is24)
                        "Asr" -> fmt(wAsr, true, is24)
                        "Maghrib" -> fmt(wMaghrib, true, is24)
                        "Isha" -> fmt(wIsha, true, is24)
                        else -> "--:--"
                    }
                    val countdownStr = if (activeMins >= 0) {
                        val targetSecs = activeMins * 60
                        val diff = if (state.isElapsed) nowSecs - targetSecs else targetSecs - nowSecs
                        val absDiff = if (diff >= 0) diff else 0
                        formatCountdown(absDiff, state.isElapsed)
                    } else "--:--:--"

                    return PrayerData(
                        stateName = stateName,
                        prayerTime = prayerTime,
                        gregorian = gregorianDate(language, tz),
                        countdown = countdownStr,
                        isElapsed = state.isElapsed,
                        mainKey = state.highlightKey,
                        hijri = hijriDate(context, language, nowMins, maghribM, tz),
                        sunrise = fmt(wTulu, false, is24),
                        subah = "",
                        fajar = fmt(wFajar, false, is24),
                        tulu = fmt(wTulu, false, is24),
                        ishraq = "",
                        zawal = "",
                        zuhar = fmt(wZuhar, true, is24),
                        misl = "",
                        asr = fmt(wAsr, true, is24),
                        maghrib = fmt(wMaghrib, true, is24),
                        isha = fmt(wIsha, true, is24),
                        relativeTimes = mapOf(
                            "Fajar" to formatRelativeTime(fajarM, nowSecs),
                            "Tulu" to formatRelativeTime(tuluM, nowSecs),
                            "Zuhar" to formatRelativeTime(zuharM, nowSecs),
                            "Asr" to formatRelativeTime(asrM, nowSecs),
                            "Maghrib" to formatRelativeTime(maghribM, nowSecs),
                            "Isha" to formatRelativeTime(ishaM, nowSecs)
                        ),
                        activeMins = activeMins,
                        subahM = -1,
                        fajarM = fajarM,
                        tuluM = tuluM,
                        ishraqM = -1,
                        zawalM = -1,
                        zuharM = zuharM,
                        mislM = -1,
                        asrM = asrM,
                        maghribM = maghribM,
                        ishaM = ishaM,
                        phaseStartM = state.phaseStartM,
                        phaseEndM = state.phaseEndM
                    )
                }
            }

            if (d == null && !isWorldMode) {
                try {
                    val fallbackJson = getBundledTimingsJsonObj(context)
                    if (fallbackJson != null) {
                        val monthsObj = fallbackJson.optJSONObject("months")
                        val monthObj = monthsObj?.optJSONObject(month.toString())
                        val days = monthObj?.optJSONArray("days")
                        if (days != null) {
                            for (i in 0 until days.length()) {
                                val candidate = days.getJSONObject(i)
                                if (candidate.getInt("day") == day) { d = candidate; break }
                            }
                        }
                        src24 = false
                    }
                } catch (_: Exception) {}
            }

            if (d == null) return PrayerData.empty(isWorldMode)

            val subahRaw   = d.optString("subah_sadiq", "")
            val tuluRaw    = d.optString("tulu_aftab", "")
            val ishraqRaw  = d.optString("ishraq", "")
            val zawalRaw   = d.optString("zawal_aftab", d.optString("zawal", ""))
            val mislRaw    = d.optString("misl_e_awwal", "")
            val asrRaw     = d.optString("asr_hanafi", d.optString("asr", ""))
            val maghribRaw = d.optString("maghrib", "")
            val ishaRaw    = d.optString("isha", "")

            // "+6" and "+5" are Sukkur conventions; a calculated city already
            // holds its own Fajr and Zuhr, exactly as DayTiming.worldTimings does.
            val fajarRaw   = if (src24) subahRaw else addMinutes(subahRaw, 6)
            val zuharRaw   = if (src24) zawalRaw else addMinutes(zawalRaw, 5)

            // isPm flags mirror the Flutter model: AM for subah/fajar/tulu/ishraq, PM for the rest.
            // That fixed meridiem is the other one: a calculated Isha can fall
            // after midnight, and reading "00:35" as PM would land at lunchtime.
            fun pm(flag: Boolean) = flag && !src24

            val is24 = resolveIs24(context)
            val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
            val nowSecs = nowMins * 60 + cal.get(Calendar.SECOND)

            val subahM = toMins(subahRaw,   false)
            val fajarM = toMins(fajarRaw,   false)
            val tuluM = toMins(tuluRaw,    false)
            val ishraqM = toMins(ishraqRaw,  false)
            val zawalM = toMins(zawalRaw,   pm(true))
            val zuharM = toMins(zuharRaw,   pm(true))
            val mislM = toMins(mislRaw,    pm(true))
            val asrM = toMins(asrRaw,     pm(true))
            val maghribM = toMins(maghribRaw, pm(true))
            val ishaM = toMins(ishaRaw,    pm(true))

            val isWorld = mode == "world"

            val state = if (isWorld) {
                computeCalculatedState(
                    fajar   = fajarM,
                    tulu    = tuluM,
                    zuhar   = zuharM,
                    asr     = asrM,
                    maghrib = maghribM,
                    isha    = ishaM,
                    now     = nowMins
                )
            } else {
                computeState(
                    subah   = subahM,
                    fajar   = fajarM,
                    tulu    = tuluM,
                    ishraq  = ishraqM,
                    zawal   = zawalM,
                    zuhar   = zuharM,
                    misl    = mislM,
                    asr     = asrM,
                    maghrib = maghribM,
                    isha    = ishaM,
                    now     = nowMins
                )
            }

            val prayerTime = when (state.highlightKey) {
                "Subah"   -> fmt(subahRaw,   false, is24)
                "Fajar"   -> fmt(fajarRaw,   false, is24)
                "Tulu"    -> fmt(tuluRaw,    false, is24)
                "Ishraq"  -> fmt(ishraqRaw,  false, is24)
                "Zawal"   -> fmt(zawalRaw,   pm(true), is24)
                "Zuhar"   -> fmt(zuharRaw,   pm(true), is24)
                "Misl"    -> fmt(mislRaw,    pm(true), is24)
                "Asr"     -> fmt(asrRaw,     pm(true), is24)
                "Maghrib" -> fmt(maghribRaw, pm(true), is24)
                "Isha"    -> fmt(ishaRaw,    pm(true), is24)
                else      -> "--:--"
            }

            val stateName = translatePrayerName(state.displayName, language)

            val activeMins = when (state.highlightKey) {
                "Subah"   -> subahM
                "Fajar"   -> fajarM
                "Tulu"    -> tuluM
                "Ishraq"  -> ishraqM
                "Zawal"   -> zawalM
                "Zuhar"   -> zuharM
                "Misl"    -> mislM
                "Asr"     -> asrM
                "Maghrib" -> maghribM
                "Isha"    -> ishaM
                else      -> -1
            }

            val countdownStr = if (activeMins >= 0) {
                val targetSecs = activeMins * 60
                val diff = if (state.isElapsed) nowSecs - targetSecs else targetSecs - nowSecs
                val absDiff = if (diff >= 0) diff else 0
                formatCountdown(absDiff, state.isElapsed)
            } else {
                "--:--:--"
            }

            val relativeTimes = mapOf(
                "Subah"   to formatRelativeTime(subahM, nowSecs),
                "Fajar"   to formatRelativeTime(fajarM, nowSecs),
                "Tulu"    to formatRelativeTime(tuluM, nowSecs),
                "Ishraq"  to formatRelativeTime(ishraqM, nowSecs),
                "Zawal"   to formatRelativeTime(zawalM, nowSecs),
                "Zuhar"   to formatRelativeTime(zuharM, nowSecs),
                "Misl"    to formatRelativeTime(mislM, nowSecs),
                "Asr"     to formatRelativeTime(asrM, nowSecs),
                "Maghrib" to formatRelativeTime(maghribM, nowSecs),
                "Isha"    to formatRelativeTime(ishaM, nowSecs)
            )

            PrayerData(
                stateName    = stateName,
                prayerTime   = prayerTime,
                gregorian    = gregorianDate(language, tz),
                countdown    = countdownStr,
                isElapsed    = state.isElapsed,
                mainKey      = state.highlightKey,
                hijri        = hijriDate(context, language, nowMins, maghribM, tz),
                sunrise      = fmt(tuluRaw, false, is24),
                subah   = fmt(subahRaw,   false, is24),
                fajar   = fmt(fajarRaw,   false, is24),
                tulu    = fmt(tuluRaw,    false, is24),
                ishraq  = fmt(ishraqRaw,  false, is24),
                zawal   = fmt(zawalRaw,   pm(true), is24),
                zuhar   = fmt(zuharRaw,   pm(true), is24),
                misl    = fmt(mislRaw,    pm(true), is24),
                asr     = fmt(asrRaw,     pm(true), is24),
                maghrib = fmt(maghribRaw, pm(true), is24),
                isha    = fmt(ishaRaw,    pm(true), is24),
                relativeTimes = relativeTimes,
                activeMins = activeMins,
                subahM = subahM,
                fajarM = fajarM,
                tuluM = tuluM,
                ishraqM = ishraqM,
                zawalM = zawalM,
                zuharM = zuharM,
                mislM = mislM,
                asrM = asrM,
                maghribM = maghribM,
                ishaM = ishaM,
                phaseStartM = state.phaseStartM,
                phaseEndM = state.phaseEndM
            )
        } catch (e: Exception) {
            PrayerData.empty(isWorldMode)
        }
    }

    private fun addMinutes(timeStr: String, minutes: Int): String {
        if (timeStr.isEmpty()) return ""
        return try {
            val parts = timeStr.split(":")
            val h = parts[0].toInt()
            val m = parts[1].toInt()
            val totalMins = h * 60 + m + minutes
            val newH = totalMins / 60
            val newM = totalMins % 60
            String.format("%02d:%02d", newH, newM)
        } catch (e: Exception) { "" }
    }

    // "HH:MM" (+ isPm) → minutes since midnight, or -1 if missing/invalid.
    protected fun toMins(raw: String, isPm: Boolean): Int {
        if (raw.isEmpty()) return -1
        return try {
            val clean = raw.trim()
            val hasAm = clean.endsWith("AM", ignoreCase = true)
            val hasPm = clean.endsWith("PM", ignoreCase = true)
            val timePart = clean.replace("(?i)AM".toRegex(), "").replace("(?i)PM".toRegex(), "").trim()
            val parts = timePart.split(":")
            var hour = parts[0].toInt()
            val minute = parts[1].toInt()
            if (hasPm && hour < 12) hour += 12
            else if (hasAm && hour == 12) hour = 0
            else if (!hasAm && !hasPm && isPm && hour < 12) hour += 12
            hour * 60 + minute
        } catch (e: Exception) { -1 }
    }

    // Resolve 12/24h: honor the app's in-app TimeFormat setting (0=system, 1=12h,
    // 2=24h) saved by shared_preferences; fall back to the device setting.
    protected fun resolveIs24(context: Context): Boolean {
        val deviceIs24 = android.text.format.DateFormat.is24HourFormat(context)
        return try {
            val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
            if (widgetData.contains("time_format")) {
                val tf = try {
                    widgetData.getLong("time_format", -1L).toInt()
                } catch (e: Exception) {
                    try { widgetData.getInt("time_format", -1) } catch (e2: Exception) { -1 }
                }
                when (tf) {
                    1 -> return false       // h12
                    2 -> return true        // h24
                }
            }
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            if (!prefs.contains("flutter.time_format")) return deviceIs24
            val tf = try {
                prefs.getLong("flutter.time_format", -1L).toInt()
            } catch (e: Exception) {
                try { prefs.getInt("flutter.time_format", -1) } catch (e2: Exception) { -1 }
            }
            when (tf) {
                1 -> false       // h12
                2 -> true        // h24
                else -> deviceIs24  // system (or unknown)
            }
        } catch (e: Exception) { deviceIs24 }
    }

    // Resolve Urdu language setting saved by shared_preferences in Flutter app.
    protected fun resolveLanguage(context: Context): String {
        return try {
            val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
            val lang = widgetData.getString("language_code", null)
            if (lang != null) {
                return lang
            }
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getString("flutter.language_code", if (prefs.getBoolean("flutter.is_urdu", false)) "urdu" else "english") ?: "english"
        } catch (e: Exception) {
            "english"
        }
    }

    // "HH:MM" (+ isPm) → "h:mm AM/PM" (12h) or "HH:mm" (24h), per resolved setting.
    protected fun fmt(raw: String, isPm: Boolean, is24: Boolean): String {
        val m = toMins(raw, isPm)
        if (m < 0) return "--:--"
        val hour24 = m / 60
        val minute = m % 60
        if (is24) {
            return "${hour24.toString().padStart(2, '0')}:${minute.toString().padStart(2, '0')}"
        }
        val period = if (hour24 >= 12) "PM" else "AM"
        val h = if (hour24 % 12 == 0) 12 else hour24 % 12
        return "$h:${minute.toString().padStart(2, '0')} $period"
    }

    private fun splitTimeAndPeriod(timeStr: String): Pair<String, String> {
        if (timeStr.isEmpty()) return Pair("--:--", "")
        val parts = timeStr.trim().split(" ")
        if (parts.size >= 2) {
            return Pair(parts[0], parts[1])
        }
        return Pair(timeStr, "")
    }

    private val hijriMonths = arrayOf(
        "Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani",
        "Jumada al-Awwal", "Jumada al-Thani", "Rajab", "Sha'ban",
        "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah"
    )

    private val hijriMonthsUrdu = arrayOf(
        "محرم", "سفر", "ربیع الاول", "ربیع الثانی",
        "جمادی الاول", "جمادی الثانی", "رجب", "شعبان",
        "رمضان", "شوال", "ذوالقعدہ", "ذوالحجہ"
    )

    private fun toArabicNumerals(n: Int): String {
        val w = charArrayOf('0', '1', '2', '3', '4', '5', '6', '7', '8', '9')
        val a = charArrayOf('۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹')
        var s = n.toString()
        for (i in 0..9) {
            s = s.replace(w[i], a[i])
        }
        return s
    }

    private fun getGregorianMonthName(monthIdx: Int, language: String): String {
        val eng = arrayOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December")
        val urdu = arrayOf("جنوری", "فروری", "مارچ", "اپریل", "مئی", "جون", "جولائی", "اگست", "ستمبر", "اکتوبر", "نومبر", "دسمبر")
        val sindhi = arrayOf("جنوري", "فبروري", "مارچ", "اپريل", "مئي", "جون", "جولاءِ", "آگسٽ", "سيپٽمبر", "آڪٽوبر", "نومبر", "ڊسمبر")
        val arabic = arrayOf("يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر")
        val persian = arrayOf("ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن", "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر")
        val turkish = arrayOf("Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran", "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık")
        val french = arrayOf("Janvier", "Février", "Mars", "Avril", "Mai", "Juin", "Juillet", "Août", "Septembre", "Octobre", "Novembre", "Décembre")
        val hindi = arrayOf("जनवरी", "फ़रवरी", "मार्च", "अप्रैल", "मई", "जून", "जुलाई", "अगस्त", "सितंबर", "अक्टूबर", "नवंबर", "दिसंबर")
        val bengali = arrayOf("জানুয়ারি", "ফেব্রুয়ারি", "মার্চ", "এপ্রিল", "মে", "জুন", "জুলাই", "আগস্ট", "সেপ্টেম্বর", "অক্টোবর", "নভেম্বর", "ডিসেম্বর")
        val indonesian = arrayOf("Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli", "Agustus", "September", "Oktober", "November", "Desember")

        if (monthIdx !in 0..11) return ""
        return when (language) {
            "urdu" -> urdu[monthIdx]
            "sindhi" -> sindhi[monthIdx]
            "arabic" -> arabic[monthIdx]
            "persian" -> persian[monthIdx]
            "turkish" -> turkish[monthIdx]
            "french" -> french[monthIdx]
            "hindi" -> hindi[monthIdx]
            "bengali" -> bengali[monthIdx]
            "indonesian" -> indonesian[monthIdx]
            else -> eng[monthIdx]
        }
    }

    protected fun getHijriMonthName(monthIdx: Int, language: String): String {
        val eng = arrayOf("Muharram", "Safar", "Rabi al-Awwal", "Rabi al-Thani", "Jumada al-Awwal", "Jumada al-Thani", "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah")
        val urdu = arrayOf("محرم", "صفر", "ربیع الاول", "ربیع الثانی", "جمادی الاول", "جمادی الثانی", "رجب", "شعبان", "رمضان", "شوال", "ذوالقعدہ", "ذوالحجہ")
        val sindhi = arrayOf("محرم", "صفر", "ربيع الاول", "ربيع الثاني", "جمادي الاول", "جمادي الثاني", "رجب", "شعبان", "رمضان", "شوال", "ذوالقعده", "ذوالحجه")
        val arabic = arrayOf("محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة", "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة")
        val persian = arrayOf("محرم", "صفر", "ربیع‌الاول", "ربیع‌الثانی", "جمادی‌الاول", "جمادی‌الثانی", "رجب", "شعبان", "رمضان", "شوال", "ذی‌القعده", "ذی‌الحجه")
        val turkish = arrayOf("Muharrem", "Safer", "Rebiülevvel", "Rebiülahir", "Cemaziyelevvel", "Cemaziyelahir", "Recep", "Şaban", "Ramazan", "Şevval", "Zilkade", "Zilhicce")
        val french = arrayOf("Muharram", "Safar", "Rabi' al-Awwal", "Rabi' al-Thani", "Joumada al-Awwal", "Joumada al-Thani", "Rajab", "Cha'bane", "Ramadan", "Chawwal", "Dhou al-Qi'da", "Dhou al-Hijja")
        val hindi = arrayOf("मुहर्रम", "सफ़र", "रबी अल-अव्वल", "रबी अल-थानी", "जुमादा अल-अव्वल", "जुमादा अल-थानी", "रजब", "शाबान", "रमज़ान", "शव्वाल", "ज़ुल-क़ादा", "ज़ुल-हिज्जा")
        val bengali = arrayOf("মুহাররম", "সফর", "রবিউল আউয়াল", "রবিউস সানি", "জমাদিউল আউয়াল", "জমাদিউস সানি", "রজব", "শাবান", "রমজান", "শাওয়াল", "জিলকদ", "জিলহজ")
        val indonesian = arrayOf("Muharram", "Safar", "Rabiul Awal", "Rabiul Akhir", "Jumadil Awal", "Jumadil Akhir", "Rajab", "Sya'ban", "Ramadhan", "Syawal", "Dzulqa'dah", "Dzulhijjah")

        if (monthIdx !in 0..11) return ""
        return when (language) {
            "urdu" -> urdu[monthIdx]
            "sindhi" -> sindhi[monthIdx]
            "arabic" -> arabic[monthIdx]
            "persian" -> persian[monthIdx]
            "turkish" -> turkish[monthIdx]
            "french" -> french[monthIdx]
            "hindi" -> hindi[monthIdx]
            "bengali" -> bengali[monthIdx]
            "indonesian" -> indonesian[monthIdx]
            else -> eng[monthIdx]
        }
    }

    protected fun toLocalizedNumerals(num: Int, language: String): String {
        return toLocalizedNumerals(num.toString(), language)
    }

    protected fun toLocalizedNumerals(s: String, language: String): String {
        if (language == "urdu" || language == "sindhi" || language == "arabic" || language == "persian") {
            val w = arrayOf("0","1","2","3","4","5","6","7","8","9")
            val a = arrayOf("۰","۱","۲","۳","۴","۵","۶","۷","۸","۹")
            var res = s
            for (i in 0..9) { res = res.replace(w[i], a[i]) }
            return res
        } else if (language == "bengali") {
            val w = arrayOf("0","1","2","3","4","5","6","7","8","9")
            val b = arrayOf("০","১","২","৩","৪","৫","৬","৭","৮","৯")
            var res = s
            for (i in 0..9) { res = res.replace(w[i], b[i]) }
            return res
        } else if (language == "hindi") {
            val w = arrayOf("0","1","2","3","4","5","6","7","8","9")
            val h = arrayOf("०","१","२","३","४","५","६","७","८","९")
            var res = s
            for (i in 0..9) { res = res.replace(w[i], h[i]) }
            return res
        }
        return s
    }

    private val hijriMonthsSindhi = arrayOf(
        "محرم", "سفر", "ربيع الاول", "ربيع الثاني",
        "جمادي الاول", "جمادي الثاني", "رجب", "شعبان",
        "رمضان", "شوال", "ذوالقعده", "ذوالحجه"
    )

    private fun gregorianDate(language: String, tz: java.util.TimeZone = java.util.TimeZone.getDefault()): String {
        return try {
            val locale = when (language) {
                "urdu" -> java.util.Locale("ur")
                "arabic" -> java.util.Locale("ar")
                "sindhi" -> java.util.Locale("sd")
                "hindi" -> java.util.Locale("hi")
                "bengali" -> java.util.Locale("bn")
                "persian" -> java.util.Locale("fa")
                "turkish" -> java.util.Locale("tr")
                "french" -> java.util.Locale("fr")
                "indonesian" -> java.util.Locale("id")
                else -> java.util.Locale.ENGLISH
            }
            val df = java.text.SimpleDateFormat("d MMMM yyyy", locale)
            df.timeZone = tz
            val dateStr = df.format(java.util.Date())
            toLocalizedNumerals(dateStr, language)
        } catch (e: Exception) {
            ""
        }
    }

    private fun hijriDate(
        context: Context,
        language: String,
        nowMins: Int,
        maghribM: Int,
        tz: java.util.TimeZone = java.util.TimeZone.getDefault()
    ): String {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val baseAdjustment = prefs.getLong("flutter.hijri_adjustment", 0L).toInt()
                val maghribRollover = if (maghribM >= 0 && nowMins >= maghribM) 1 else 0
                val adjustment = baseAdjustment + maghribRollover
                
                val icuTz = android.icu.util.TimeZone.getTimeZone(tz.id)
                val ic = android.icu.util.IslamicCalendar(icuTz)
                ic.add(Calendar.DAY_OF_MONTH, adjustment)
                val day = ic.get(Calendar.DAY_OF_MONTH)
                val mIdx = ic.get(Calendar.MONTH)
                val year = ic.get(Calendar.YEAR)
                val name = getHijriMonthName(mIdx, language)
                "${toLocalizedNumerals(day, language)} $name ${toLocalizedNumerals(year, language)}"
            } else ""
        } catch (e: Exception) { "" }
    }

    // ── Prayer-state machine ported from lib/utils/prayer_state.dart ────────
    private data class State(
        val displayName: String,
        val isElapsed: Boolean,
        val durationMins: Int,
        val highlightKey: String,
        val phaseStartM: Int = -1,
        val phaseEndM: Int = -1
    )

    private fun computeCalculatedState(
        fajar: Int, tulu: Int, zuhar: Int, asr: Int, maghrib: Int, isha: Int, now: Int
    ): State {
        val calculatedLead = 40
        val nextMidnight = 24 * 60
        val adjustedIsha = if (isha >= 0 && fajar >= 0 && isha < fajar) isha + nextMidnight else isha
        val prayers = listOf(
            Pair("Fajar", fajar),
            Pair("Tulu Aftab", tulu),
            Pair("Zuhar", zuhar),
            Pair("Asr", asr),
            Pair("Maghrib", maghrib),
            Pair("Isha", adjustedIsha)
        ).filter { it.second >= 0 }.sortedBy { it.second }

        if (prayers.isEmpty()) return State("Fajar", false, 0, "Fajar")

        for (next in prayers) {
            if (now >= next.second) continue

            val past = prayers.filter { it.second <= now }
            val untilNext = next.second - now

            val last = if (past.isNotEmpty()) past.last() else null
            
            // Special rule for Sunrise -> Zuhar (Continue Sunrise plus time until 09:30 AM)
            if (last != null && last.first == "Tulu Aftab" && next.first == "Zuhar") {
                val nineThirtyAm = 9 * 60 + 30
                if (now < nineThirtyAm) {
                    val key = "Tulu"
                    return State(last.first, true, now - last.second, key, last.second, nineThirtyAm)
                } else {
                    val key = "Zuhar"
                    val startM = maxOf(last.second, nineThirtyAm)
                    return State(next.first, false, untilNext, key, startM, next.second)
                }
            }

            if (past.isEmpty() || untilNext <= calculatedLead) {
                val key = when (next.first) {
                    "Fajar" -> "Fajar"
                    "Tulu Aftab" -> "Tulu"
                    "Zuhar" -> "Zuhar"
                    "Asr" -> "Asr"
                    "Maghrib" -> "Maghrib"
                    "Isha" -> "Isha"
                    else -> "Fajar"
                }
                val startM = if (past.isEmpty()) 0 else maxOf(past.last().second, next.second - calculatedLead)
                return State(next.first, false, untilNext, key, startM, next.second)
            }
            
            
            val lastPrayer = past.last()
            val key = when (lastPrayer.first) {
                "Fajar" -> "Fajar"
                "Tulu Aftab" -> "Tulu"
                "Zuhar" -> "Zuhar"
                "Asr" -> "Asr"
                "Maghrib" -> "Maghrib"
                "Isha" -> "Isha"
                else -> "Fajar"
            }
            val endM = maxOf(lastPrayer.second + 1, next.second - calculatedLead)
            return State(lastPrayer.first, true, now - lastPrayer.second, key, lastPrayer.second, endM)
        }

        // Past Isha
        val last = prayers.last()
        val key = when (last.first) {
            "Fajar" -> "Fajar"
            "Tulu Aftab" -> "Tulu"
            "Zuhar" -> "Zuhar"
            "Asr" -> "Asr"
            "Maghrib" -> "Maghrib"
            "Isha" -> "Isha"
            else -> "Fajar"
        }
        return State(last.first, true, now - last.second, key, last.second, nextMidnight)
    }

    private fun computeState(
        subah: Int, fajar: Int, tulu: Int, ishraq: Int, zawal: Int, zuhar: Int,
        misl: Int, asr: Int, maghrib: Int, isha: Int, now: Int
    ): State {
        val nineThirtyAm = 9 * 60 + 30
        val nextMidnight = 24 * 60

        fun remaining(name: String, target: Int, key: String, startM: Int) =
            State(name, false, target - now, key, startM, target)
        fun elapsed(name: String, start: Int, key: String, endM: Int) =
            State(name, true, now - start, key, start, endM)

        // 00:00 → Subah Sadiq
        if (subah >= 0 && now < subah) return remaining("Intiha e Sehar", subah, "Subah", 0)
        
        // Subah Sadiq → Subah Sadiq + 3 min: elapsed from Subah Sadiq
        val subahPlus3 = if (subah >= 0) subah + 3 else -1
        if (subah >= 0 && now >= subah && now < subahPlus3) return elapsed("Intiha e Sehar", subah, "Subah", subahPlus3)
        
        // Subah Sadiq + 3 min → Fajar
        if (fajar >= 0 && subahPlus3 >= 0 && now >= subahPlus3 && now < fajar) return remaining("Fajar", fajar, "Fajar", subahPlus3)
        
        // Fajar → Tulu−40
        if (fajar >= 0 && tulu >= 0 && now >= fajar && now < tulu - 40) return elapsed("Fajar", fajar, "Fajar", tulu - 40)
        
        // (no Fajar) Subah Sadiq + 3 min → Tulu−40
        if (fajar < 0 && subahPlus3 >= 0 && tulu >= 0 && now >= subahPlus3 && now < tulu - 40) return elapsed("Intiha e Sehar", subah, "Subah", tulu - 40)

        // Tulu−40 → Tulu
        if (tulu >= 0 && now >= tulu - 40 && now < tulu) return remaining("Tulu Aftab", tulu, "Tulu", tulu - 40)
        // Tulu → Tulu+7
        if (tulu >= 0 && now >= tulu && now < tulu + 7) return elapsed("Tulu Aftab", tulu, "Tulu", tulu + 7)
        // Tulu+7 → Ishraq
        if (ishraq >= 0 && tulu >= 0 && now >= tulu + 7 && now < ishraq) return remaining("Ishraq", ishraq, "Ishraq", tulu + 7)
        // Ishraq → 09:30
        if (ishraq >= 0 && now >= ishraq && now < nineThirtyAm) return elapsed("Ishraq", ishraq, "Ishraq", nineThirtyAm)
        // 09:30 → Zawal
        if (zawal >= 0 && now >= nineThirtyAm && now < zawal) return remaining("Zawal", zawal, "Zawal", nineThirtyAm)
        
        // Zawal → Zawal + 3 min: elapsed from Zawal
        val zawalPlus3 = if (zawal >= 0) zawal + 3 else -1
        if (zawal >= 0 && now >= zawal && now < zawalPlus3) return elapsed("Zawal", zawal, "Zawal", zawalPlus3)
        
        // Zawal + 3 min → Zuhar
        if (zuhar >= 0 && zawalPlus3 >= 0 && now >= zawalPlus3 && now < zuhar) return remaining("Zuhar", zuhar, "Zuhar", zawalPlus3)
        
        // Zuhar → Misl−30
        if (zuhar >= 0 && misl >= 0 && now >= zuhar && now < misl - 30) return elapsed("Zuhar", zuhar, "Zuhar", misl - 30)
        
        // (no Zuhar) Zawal + 3 min → Misl−30
        if (zuhar < 0 && zawalPlus3 >= 0 && misl >= 0 && now >= zawalPlus3 && now < misl - 30) return elapsed("Zawal", zawal, "Zawal", misl - 30)

        // Misl−30 → Misl
        if (misl >= 0 && now >= misl - 30 && now < misl) return remaining("Misl Awwal", misl, "Misl", misl - 30)
        // Misl → Asr−30
        if (misl >= 0 && asr >= 0 && now >= misl && now < asr - 30) return elapsed("Misl Awwal", misl, "Misl", asr - 30)
        // Asr−30 → Asr
        if (asr >= 0 && now >= asr - 30 && now < asr) return remaining("Asr", asr, "Asr", asr - 30)
        // Asr → Maghrib−40
        if (asr >= 0 && maghrib >= 0 && now >= asr && now < maghrib - 40) return elapsed("Asr", asr, "Asr", maghrib - 40)
        // Maghrib−40 → Maghrib
        if (maghrib >= 0 && now >= maghrib - 40 && now < maghrib) return remaining("Maghrib", maghrib, "Maghrib", maghrib - 40)
        // Maghrib → Isha−40
        if (maghrib >= 0 && isha >= 0 && now >= maghrib && now < isha - 40) return elapsed("Maghrib", maghrib, "Maghrib", isha - 40)
        // Isha−40 → Isha
        if (isha >= 0 && now >= isha - 40 && now < isha) return remaining("Isha", isha, "Isha", isha - 40)
        // Isha → 00:00
        if (isha >= 0 && now >= isha && now < nextMidnight) return elapsed("Isha", isha, "Isha", nextMidnight)

        return State("Intiha e Sehar", false, 0, "Subah")
    }

    protected fun translatePrayerName(name: String, language: String): String {
        if (language == "sindhi") {
            return when (name) {
                "Intiha e Sehar" -> "انتهاءِ سحر"
                "Fajar"       -> "فجر"
                "Tulu Aftab"  -> "سج اڀرڻ"
                "Ishraq"      -> "اشراق"
                "Zawal"       -> "زوالِ آفتاب"
                "Zuhar"       -> "ظھر"
                "Misl Awwal"  -> "مثل اول"
                "Asr"         -> "عصر"
                "Maghrib"     -> "مغرب"
                "Isha"        -> "عشاء"
                else          -> name
            }
        }
        if (language == "arabic") {
            return when (name) {
                "Intiha e Sehar" -> "نهاية السحر"
                "Fajar"       -> "الفجر"
                "Tulu Aftab"  -> "الشروق"
                "Ishraq"      -> "الإشراق"
                "Zawal"       -> "الزوال"
                "Zuhar"       -> "الظهر"
                "Misl Awwal"  -> "المثل الأول"
                "Asr"         -> "العصر"
                "Maghrib"     -> "المغرب"
                "Isha"        -> "العشاء"
                else          -> name
            }
        }
        if (language == "bengali") {
            return when (name) {
                "Intiha e Sehar" -> "ইন্তিহায়ে সেহর"
                "Fajar"       -> "ফজর"
                "Tulu Aftab"  -> "সূর্যোদয়"
                "Ishraq"      -> "ইশরাক"
                "Zawal"       -> "যাওয়াল"
                "Zuhar"       -> "যোহর"
                "Misl Awwal"  -> "মিসલ আওয়াল"
                "Asr"         -> "আসর"
                "Maghrib"     -> "মাগরিব"
                "Isha"        -> "এশা"
                else          -> name
            }
        }
        if (language == "hindi") {
            return when (name) {
                "Intiha e Sehar" -> "इंतिहा ए सहर"
                "Fajar"       -> "फ़ज्र"
                "Tulu Aftab"  -> "सूर्योदय"
                "Ishraq"      -> "इशराक़"
                "Zawal"       -> "ज़वाल"
                "Zuhar"       -> "ज़ुहर"
                "Misl Awwal"  -> "मिसल अव्वल"
                "Asr"         -> "अस्र"
                "Maghrib"     -> "मग़रिब"
                "Isha"        -> "ईशा"
                else          -> name
            }
        }
        if (language == "turkish") {
            return when (name) {
                "Intiha e Sehar" -> "İmsak Bitişi"
                "Fajar"       -> "Sabah"
                "Tulu Aftab"  -> "Güneş"
                "Ishraq"      -> "İşrak"
                "Zawal"       -> "Zeval"
                "Zuhar"       -> "Öğle"
                "Misl Awwal"  -> "Asr-ı Evvel"
                "Asr"         -> "İkindi"
                "Maghrib"     -> "Akşam"
                "Isha"        -> "Yatsı"
                else          -> name
            }
        }
        if (language == "indonesian") {
            return when (name) {
                "Intiha e Sehar" -> "Akhir Sahur"
                "Fajar"       -> "Subuh"
                "Tulu Aftab"  -> "Terbit"
                "Ishraq"      -> "Isyraq"
                "Zawal"       -> "Zawal"
                "Zuhar"       -> "Dzuhur"
                "Misl Awwal"  -> "Misl Awal"
                "Asr"         -> "Ashar"
                "Maghrib"     -> "Maghrib"
                "Isha"        -> "Isya"
                else          -> name
            }
        }
        if (language == "persian") {
            return when (name) {
                "Intiha e Sehar" -> "پایان سحر"
                "Fajar"       -> "فجر"
                "Tulu Aftab"  -> "طلوع آفتاب"
                "Ishraq"      -> "اشراق"
                "Zawal"       -> "زوال"
                "Zuhar"       -> "ظهر"
                "Misl Awwal"  -> "مثل اول"
                "Asr"         -> "عصر"
                "Maghrib"     -> "مغرب"
                "Isha"        -> "عشاء"
                else          -> name
            }
        }
        if (language == "french") {
            return when (name) {
                "Intiha e Sehar" -> "Fin du Suhoor"
                "Fajar"       -> "Fajr"
                "Tulu Aftab"  -> "Lever"
                "Ishraq"      -> "Ishraq"
                "Zawal"       -> "Zawal"
                "Zuhar"       -> "Dhuhr"
                "Misl Awwal"  -> "Misl Awwal"
                "Asr"         -> "Asr"
                "Maghrib"     -> "Maghrib"
                "Isha"        -> "Isha"
                else          -> name
            }
        }
        if (language != "urdu") return name
        return when (name) {
            "Intiha e Sehar" -> "انتہائے سحر"
            "Fajar"       -> "فجر"
            "Tulu Aftab"  -> "طلوع آفتاب"
            "Ishraq"      -> "اشراق"
            "Zawal"       -> "زوال"
            "Zuhar"       -> "ظہر"
            "Misl Awwal"  -> "مثل اول"
            "Asr"         -> "عصر"
            "Maghrib"     -> "مغرب"
            "Isha"        -> "عشاء"
            else          -> name
        }
    }

    private fun getPrayerLabelText(key: String, language: String, multiLine: Boolean): String {
        if (language == "sindhi") {
            return when (key) {
                "Subah"   -> if (multiLine) "انتهاءِ\nسحر" else "انتهاءِ سحر"
                "Fajar"   -> "فجر"
                "Tulu"    -> if (multiLine) "سج\nاڀرڻ" else "سج اڀرڻ"
                "Ishraq"  -> "اشراق"
                "Zawal"   -> "زوالِ آفتاب"
                "Zuhar"       -> "ظھر"
                "Misl"    -> if (multiLine) "مثل\nاول" else "مثل اول"
                "Asr"     -> "عصر"
                "Maghrib" -> "مغرب"
                "Isha"    -> "عشاء"
                else      -> key
            }
        }
        if (language == "urdu") {
            return when (key) {
                "Subah"   -> if (multiLine) "انتہائے\nسحر" else "انتہائے سحر"
                "Fajar"   -> "فجر"
                "Tulu"    -> if (multiLine) "طلوع\nآفتاب" else "طلوع آفتاب"
                "Ishraq"  -> "اشراق"
                "Zawal"   -> "زوال"
                "Zuhar"   -> "ظہر"
                "Misl"    -> if (multiLine) "مثل\nاول" else "مثل اول"
                "Asr"     -> "عصر"
                "Maghrib" -> "مغرب"
                "Isha"    -> "عشاء"
                else      -> key
            }
        }
        if (language == "arabic") {
            return when (key) {
                "Subah"   -> if (multiLine) "نهاية\nالسحر" else "نهاية السحر"
                "Fajar"   -> "الفجر"
                "Tulu"    -> if (multiLine) "الشروق" else "الشروق"
                "Ishraq"  -> "الإشراق"
                "Zawal"   -> "الزوال"
                "Zuhar"   -> "الظهر"
                "Misl"    -> if (multiLine) "المثل\nالأول" else "المثل الأول"
                "Asr"     -> "العصر"
                "Maghrib" -> "المغرب"
                "Isha"    -> "العشاء"
                else      -> key
            }
        }
        if (language == "bengali") {
            return when (key) {
                "Subah"   -> "ইন্তিহায়ে সেহর"
                "Fajar"   -> "ফজর"
                "Tulu"    -> "সূর্যোদয়"
                "Ishraq"  -> "ইশরাক"
                "Zawal"   -> "যাওয়াল"
                "Zuhar"   -> "যোহর"
                "Misl"    -> "মিসલ আওয়াল"
                "Asr"     -> "আসর"
                "Maghrib" -> "মাগরিব"
                "Isha"    -> "এশা"
                else      -> key
            }
        }
        if (language == "hindi") {
            return when (key) {
                "Subah"   -> "इंतिहा ए सहर"
                "Fajar"   -> "फ़ज्र"
                "Tulu"    -> "सूर्योदय"
                "Ishraq"  -> "इशराक़"
                "Zawal"   -> "ज़वाल"
                "Zuhar"   -> "ज़ुहर"
                "Misl"    -> "मिसल अव्वल"
                "Asr"     -> "अस्र"
                "Maghrib" -> "मग़रिब"
                "Isha"    -> "ईशा"
                else      -> key
            }
        }
        if (language == "turkish") {
            return when (key) {
                "Subah"   -> "İmsak Bitişi"
                "Fajar"   -> "Sabah"
                "Tulu"    -> "Güneş"
                "Ishraq"  -> "İşrak"
                "Zawal"   -> "Zeval"
                "Zuhar"   -> "Öğle"
                "Misl"    -> "Asr-ı Evvel"
                "Asr"     -> "İkindi"
                "Maghrib" -> "Akşam"
                "Isha"    -> "Yatsı"
                else      -> key
            }
        }
        if (language == "indonesian") {
            return when (key) {
                "Subah"   -> "Akhir Sahur"
                "Fajar"   -> "Subuh"
                "Tulu"    -> "Terbit"
                "Ishraq"  -> "Isyraq"
                "Zawal"   -> "Zawal"
                "Zuhar"   -> "Dzuhur"
                "Misl"    -> "Misl Awal"
                "Asr"     -> "Ashar"
                "Maghrib" -> "Maghrib"
                "Isha"    -> "Isya"
                else      -> key
            }
        }
        if (language == "persian") {
            return when (key) {
                "Subah"   -> "پایان سحر"
                "Fajar"   -> "فجر"
                "Tulu"    -> "طلوع"
                "Ishraq"  -> "اشراق"
                "Zawal"   -> "زوال"
                "Zuhar"   -> "ظهر"
                "Misl"    -> "مثل اول"
                "Asr"     -> "عصر"
                "Maghrib" -> "مغرب"
                "Isha"    -> "عشاء"
                else      -> key
            }
        }
        if (language == "french") {
            return when (key) {
                "Subah"   -> "Fin du Suhoor"
                "Fajar"   -> "Fajr"
                "Tulu"    -> "Lever"
                "Ishraq"  -> "Ishraq"
                "Zawal"   -> "Zawal"
                "Zuhar"   -> "Dhuhr"
                "Misl"    -> "Misl Awwal"
                "Asr"     -> "Asr"
                "Maghrib" -> "Maghrib"
                "Isha"    -> "Isha"
                else      -> key
            }
        }
        return when (key) {
            "Subah"   -> if (multiLine) "Intiha\ne Sehar" else "Intiha e Sehar"
            "Fajar"   -> "Fajar"
            "Tulu"    -> if (multiLine) "Tulu\nAftab" else "Tulu Aftab"
            "Ishraq"  -> "Ishraq"
            "Zawal"   -> "Zawal"
            "Zuhar"   -> "Zuhar"
            "Misl"    -> if (multiLine) "Misl\nAwwal" else "Misl Awwal"
            "Asr"     -> "Asr"
            "Maghrib" -> "Maghrib"
            "Isha"    -> "Isha"
            else      -> key
        }
    }

    private fun formatNextPrayerLabel(language: String, isElapsed: Boolean, prayerName: String): String {
        if (language == "sindhi") {
            val label = if (isElapsed) "کان" else "تائين"
            return "$prayerName $label"
        }
        if (language == "urdu") {
            val label = if (isElapsed) "سے" else "تک"
            return "$prayerName $label"
        }
        if (language == "arabic") {
            val label = if (isElapsed) "منذ" else "حتى"
            return "$label $prayerName"
        }
        if (language == "persian") {
            val label = if (isElapsed) "از" else "تا"
            return "$prayerName $label"
        }
        if (language == "bengali") {
            val label = if (isElapsed) "থেকে" else "পর্যন্ত"
            return "$prayerName $label"
        }
        if (language == "hindi") {
            val label = if (isElapsed) "से" else "तक"
            return "$prayerName $label"
        }
        if (language == "turkish") {
            val label = if (isElapsed) "geçti" else "kaldı"
            return "$prayerName'a $label"
        }
        if (language == "indonesian") {
            val label = if (isElapsed) "sejak" else "menuju"
            return "$label $prayerName"
        }
        if (language == "french") {
            val label = if (isElapsed) "depuis" else "avant"
            return "$label $prayerName"
        }
        val label = if (isElapsed) "since" else "until"
        return "$label $prayerName"
    }

    // Languages written right to left. Persian belongs here for the same
    // reason Urdu and Arabic do - it is written in Arabic script.
    protected fun isRtlLanguage(language: String): Boolean =
        language == "urdu" || language == "sindhi" ||
        language == "arabic" || language == "persian"

    private fun getDayName(dayOfWeek: Int, language: String): String {
        if (language == "sindhi") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "سومر"
                Calendar.TUESDAY   -> "اڱارو"
                Calendar.WEDNESDAY -> "اربع"
                Calendar.THURSDAY  -> "خميس"
                Calendar.FRIDAY    -> "جمعو"
                Calendar.SATURDAY  -> "ڇنڇر"
                Calendar.SUNDAY    -> "آچر"
                else               -> ""
            }
        }
        if (language == "urdu") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "پیر"
                Calendar.TUESDAY   -> "منگل"
                Calendar.WEDNESDAY -> "بدھ"
                Calendar.THURSDAY  -> "جمعرات"
                Calendar.FRIDAY    -> "جمعہ"
                Calendar.SATURDAY  -> "ہفتہ"
                Calendar.SUNDAY    -> "اتوار"
                else               -> ""
            }
        }
        if (language == "arabic") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "الإثنين"
                Calendar.TUESDAY   -> "الثلاثاء"
                Calendar.WEDNESDAY -> "الأربعاء"
                Calendar.THURSDAY  -> "الخميس"
                Calendar.FRIDAY    -> "الجمعة"
                Calendar.SATURDAY  -> "السبت"
                Calendar.SUNDAY    -> "الأحد"
                else               -> ""
            }
        }
        if (language == "persian") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "دوشنبه"
                Calendar.TUESDAY   -> "سه‌شنبه"
                Calendar.WEDNESDAY -> "چهارشنبه"
                Calendar.THURSDAY  -> "پنج‌شنبه"
                Calendar.FRIDAY    -> "جمعه"
                Calendar.SATURDAY  -> "شنبه"
                Calendar.SUNDAY    -> "یکشنبه"
                else               -> ""
            }
        }
        if (language == "bengali") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "সোমবার"
                Calendar.TUESDAY   -> "মঙ্গলবার"
                Calendar.WEDNESDAY -> "বুধবার"
                Calendar.THURSDAY  -> "বৃহস্পতিবার"
                Calendar.FRIDAY    -> "শুক্রবার"
                Calendar.SATURDAY  -> "শনিবার"
                Calendar.SUNDAY    -> "রবিবার"
                else               -> ""
            }
        }
        if (language == "hindi") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "सोमवार"
                Calendar.TUESDAY   -> "मंगलवार"
                Calendar.WEDNESDAY -> "बुधवार"
                Calendar.THURSDAY  -> "गुरुवार"
                Calendar.FRIDAY    -> "शुक्रवार"
                Calendar.SATURDAY  -> "शनिवार"
                Calendar.SUNDAY    -> "रविवार"
                else               -> ""
            }
        }
        if (language == "turkish") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "Pazartesi"
                Calendar.TUESDAY   -> "Salı"
                Calendar.WEDNESDAY -> "Çarşamba"
                Calendar.THURSDAY  -> "Perşembe"
                Calendar.FRIDAY    -> "Cuma"
                Calendar.SATURDAY  -> "Cumartesi"
                Calendar.SUNDAY    -> "Pazar"
                else               -> ""
            }
        }
        if (language == "indonesian") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "Senin"
                Calendar.TUESDAY   -> "Selasa"
                Calendar.WEDNESDAY -> "Rabu"
                Calendar.THURSDAY  -> "Kamis"
                Calendar.FRIDAY    -> "Jumat"
                Calendar.SATURDAY  -> "Sabtu"
                Calendar.SUNDAY    -> "Minggu"
                else               -> ""
            }
        }
        if (language == "french") {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "Lundi"
                Calendar.TUESDAY   -> "Mardi"
                Calendar.WEDNESDAY -> "Mercredi"
                Calendar.THURSDAY  -> "Jeudi"
                Calendar.FRIDAY    -> "Vendredi"
                Calendar.SATURDAY  -> "Samedi"
                Calendar.SUNDAY    -> "Dimanche"
                else               -> ""
            }
        } else {
            return when (dayOfWeek) {
                Calendar.MONDAY    -> "Monday"
                Calendar.TUESDAY   -> "Tuesday"
                Calendar.WEDNESDAY -> "Wednesday"
                Calendar.THURSDAY  -> "Thursday"
                Calendar.FRIDAY    -> "Friday"
                Calendar.SATURDAY  -> "Saturday"
                Calendar.SUNDAY    -> "Sunday"
                else               -> ""
            }
        }
    }

    private fun setLayoutDirection(views: RemoteViews, rootId: Int, language: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR1) {
            val dir = if (isRtlLanguage(language)) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
            views.setInt(rootId, "setLayoutDirection", dir)
        }
    }

    protected fun bindChronometer(
        context: Context,
        views: RemoteViews,
        viewId: Int,
        targetMins: Int,
        isElapsed: Boolean,
        language: String
    ) {
        if (targetMins < 0) {
            views.setViewVisibility(viewId, View.GONE)
            return
        }
        views.setViewVisibility(viewId, View.VISIBLE)

        val nowMs = System.currentTimeMillis()
        val targetCal = effectiveCalendar(context).apply {
            set(Calendar.HOUR_OF_DAY, targetMins / 60)
            set(Calendar.MINUTE, targetMins % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        val targetMs = targetCal.timeInMillis
        var delayMs = targetMs - nowMs
        if (!isElapsed && delayMs < 0L) delayMs = 0L
        if (isElapsed && delayMs > 0L) delayMs = 0L
        val baseTime = android.os.SystemClock.elapsedRealtime() + delayMs

        val format = if (isElapsed) "\u200E+%s" else "\u200E-%s"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            views.setChronometerCountDown(viewId, !isElapsed)
        }
        views.setChronometer(viewId, baseTime, format, true)
    }

    protected fun rtlSep(language: String): String =
        if (isRtlLanguage(language)) "، " else " • "

    protected fun rtlDashSep(language: String): String =
        if (isRtlLanguage(language)) " — " else " • "

    // Wraps a time/duration token in Unicode Left-to-Right Isolate so AM/PM
    // always stays after the minutes even inside RTL Urdu/Arabic sentences.
    protected fun ltrTime(t: String): String = "\u2066$t\u2069"

    // ── Medium widget (modern 2x5 / 2x3 grid + live clock + running +/- inside active tile) ──
    protected fun buildMediumWidget(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_medium_v2_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_medium_v2_rtl
            else -> R.layout.prayer_widget_medium_v2
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val tz = resolveEffectiveTimeZone(context)
        val cal = Calendar.getInstance(tz)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val loc = resolveCityLabel(context, language, isWorld)
        applyClockTimeZone(views, tz, R.id.m2_clock, R.id.m2_ampm)

        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillCol = if (data.isElapsed) amber else emerald

        val rawDayM = if (isRtlLanguage(language)) cal.get(Calendar.DAY_OF_MONTH).toString() else cal.get(Calendar.DAY_OF_MONTH).toString().padStart(2, '0')
        val dayNumStr = toLocalizedNumerals(rawDayM, language)
        val fullDayName = getDayName(cal.get(Calendar.DAY_OF_WEEK), language)
        val isNonLatin = language == "urdu" || language == "arabic" || language == "sindhi" ||
            language == "persian" || language == "hindi" || language == "bengali"
        val dayShort = if (isNonLatin) fullDayName else fullDayName.take(3).uppercase()
        views.setTextViewText(R.id.m2_day_num, dayNumStr)
        views.setTextViewText(R.id.m2_day_short, dayShort)
        views.setTextViewText(R.id.m2_city_date, "$loc${rtlSep(language)}${data.gregorian}")
        views.setTextColor(R.id.m2_city_date, primaryText(isNight))
        views.setTextViewText(R.id.m2_hijri, data.hijri)
        views.setTextColor(R.id.m2_hijri, mutedText(isNight))
        views.setTextColor(R.id.m2_clock, primaryText(isNight))
        views.setTextColor(R.id.m2_ampm, mutedText(isNight))

        views.setInt(R.id.m2_pill, "setBackgroundResource", pillBg)
        views.setTextViewText(R.id.m2_pill_name, translatePrayerName(data.stateName, language))
        views.setTextColor(R.id.m2_pill_name, pillCol)
        views.setTextColor(R.id.m2_pill_cd, pillCol)
        bindChronometer(context, views, R.id.m2_pill_cd, data.activeMins, data.isElapsed, language)

        val cellIds = intArrayOf(R.id.m2_cell_0, R.id.m2_cell_1, R.id.m2_cell_2, R.id.m2_cell_3, R.id.m2_cell_4, R.id.m2_cell_5, R.id.m2_cell_6, R.id.m2_cell_7, R.id.m2_cell_8, R.id.m2_cell_9)
        val nameIds = intArrayOf(R.id.m2_name_0, R.id.m2_name_1, R.id.m2_name_2, R.id.m2_name_3, R.id.m2_name_4, R.id.m2_name_5, R.id.m2_name_6, R.id.m2_name_7, R.id.m2_name_8, R.id.m2_name_9)
        val timeIds = intArrayOf(R.id.m2_time_0, R.id.m2_time_1, R.id.m2_time_2, R.id.m2_time_3, R.id.m2_time_4, R.id.m2_time_5, R.id.m2_time_6, R.id.m2_time_7, R.id.m2_time_8, R.id.m2_time_9)
        val cdIds   = intArrayOf(R.id.m2_cd_0, R.id.m2_cd_1, R.id.m2_cd_2, R.id.m2_cd_3, R.id.m2_cd_4, R.id.m2_cd_5, R.id.m2_cd_6, R.id.m2_cd_7, R.id.m2_cd_8, R.id.m2_cd_9)

        val allEntries = if (isWorld) {
            listOf(
                Pair("Fajar", data.fajar), Pair("Tulu", data.tulu), Pair("Zuhar", data.zuhar),
                Pair("Asr", data.asr), Pair("Maghrib", data.maghrib), Pair("Isha", data.isha)
            )
        } else {
            listOf(
                Pair("Subah", data.subah), Pair("Fajar", data.fajar), Pair("Tulu", data.tulu),
                Pair("Ishraq", data.ishraq), Pair("Zawal", data.zawal), Pair("Zuhar", data.zuhar),
                Pair("Misl", data.misl), Pair("Asr", data.asr), Pair("Maghrib", data.maghrib),
                Pair("Isha", data.isha)
            )
        }
        val targetIndices = if (isWorld) intArrayOf(0, 1, 2, 5, 6, 7) else intArrayOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9)
        for (i in 0..9) views.setViewVisibility(cellIds[i], View.GONE)

        allEntries.forEachIndexed { idx, (key, rawTime) ->
            val ci = targetIndices[idx]
            views.setViewVisibility(cellIds[ci], View.VISIBLE)
            views.setTextViewText(nameIds[ci], getPrayerLabelText(key, language, false))
            views.setTextViewText(timeIds[ci], rawTime)

            val active = key.equals(data.mainKey, ignoreCase = true)
            if (active) {
                views.setInt(cellIds[ci], "setBackgroundResource", R.drawable.widget_cell_active)
                views.setTextColor(nameIds[ci], pillCol)
                views.setTextColor(timeIds[ci], primaryText(isNight))
                views.setViewVisibility(cdIds[ci], View.VISIBLE)
                views.setTextColor(cdIds[ci], pillCol)
                bindChronometer(context, views, cdIds[ci], data.activeMins, data.isElapsed, language)
            } else {
                views.setInt(cellIds[ci], "setBackgroundResource", R.drawable.widget_cell_bg)
                views.setTextColor(nameIds[ci], mutedText(isNight))
                views.setTextColor(timeIds[ci], primaryText(isNight))
                views.setViewVisibility(cdIds[ci], View.GONE)
            }
        }

        setupLaunchIntent(context, views, R.id.widget_root_medium_v2)
        return views
    }

    // ── Large widget (modern 2-col x 5-row cards + live clock + relative +/- times) ──
    protected fun buildLargeWidget(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_large_v2_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_large_v2_rtl
            else -> R.layout.prayer_widget_large_v2
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val tz = resolveEffectiveTimeZone(context)
        val cal = Calendar.getInstance(tz)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val loc = resolveCityLabel(context, language, isWorld)
        applyClockTimeZone(views, tz, R.id.l2_clock, R.id.l2_ampm)

        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillCol = if (data.isElapsed) amber else emerald

        val rawDayL = if (isRtlLanguage(language)) cal.get(Calendar.DAY_OF_MONTH).toString() else cal.get(Calendar.DAY_OF_MONTH).toString().padStart(2, '0')
        views.setTextViewText(R.id.l2_day_num, toLocalizedNumerals(rawDayL, language))
        val fullMonthName = getGregorianMonthName(cal.get(Calendar.MONTH), language)
        val isNonLatinL = language == "urdu" || language == "arabic" || language == "sindhi" ||
            language == "persian" || language == "hindi" || language == "bengali"
        val monthShortL = if (isNonLatinL) fullMonthName else fullMonthName.take(3).uppercase()
        views.setTextViewText(R.id.l2_month_short, monthShortL)
        views.setTextViewText(R.id.l2_day_city, "${getDayName(cal.get(Calendar.DAY_OF_WEEK), language)}${rtlSep(language)}$loc")
        views.setTextColor(R.id.l2_day_city, primaryText(isNight))
        views.setTextViewText(R.id.l2_hijri, data.hijri)
        views.setTextColor(R.id.l2_hijri, mutedText(isNight))
        views.setTextColor(R.id.l2_clock, primaryText(isNight))
        views.setTextColor(R.id.l2_ampm, mutedText(isNight))

        views.setInt(R.id.l2_pill, "setBackgroundResource", pillBg)
        views.setTextViewText(R.id.l2_pill_name, translatePrayerName(data.stateName, language))
        views.setTextColor(R.id.l2_pill_name, pillCol)
        views.setTextColor(R.id.l2_pill_cd, pillCol)
        bindChronometer(context, views, R.id.l2_pill_cd, data.activeMins, data.isElapsed, language)

        val cellIds = intArrayOf(R.id.l2_cell_0, R.id.l2_cell_1, R.id.l2_cell_2, R.id.l2_cell_3, R.id.l2_cell_4, R.id.l2_cell_5, R.id.l2_cell_6, R.id.l2_cell_7, R.id.l2_cell_8, R.id.l2_cell_9)
        val nameIds = intArrayOf(R.id.l2_name_0, R.id.l2_name_1, R.id.l2_name_2, R.id.l2_name_3, R.id.l2_name_4, R.id.l2_name_5, R.id.l2_name_6, R.id.l2_name_7, R.id.l2_name_8, R.id.l2_name_9)
        val timeIds = intArrayOf(R.id.l2_time_0, R.id.l2_time_1, R.id.l2_time_2, R.id.l2_time_3, R.id.l2_time_4, R.id.l2_time_5, R.id.l2_time_6, R.id.l2_time_7, R.id.l2_time_8, R.id.l2_time_9)
        val relIds  = intArrayOf(R.id.l2_rel_0, R.id.l2_rel_1, R.id.l2_rel_2, R.id.l2_rel_3, R.id.l2_rel_4, R.id.l2_rel_5, R.id.l2_rel_6, R.id.l2_rel_7, R.id.l2_rel_8, R.id.l2_rel_9)

        val allEntries = if (isWorld) {
            listOf(
                Pair("Fajar", data.fajar), Pair("Tulu", data.tulu), Pair("Zuhar", data.zuhar),
                Pair("Asr", data.asr), Pair("Maghrib", data.maghrib), Pair("Isha", data.isha)
            )
        } else {
            listOf(
                Pair("Subah", data.subah), Pair("Fajar", data.fajar), Pair("Tulu", data.tulu),
                Pair("Ishraq", data.ishraq), Pair("Zawal", data.zawal), Pair("Zuhar", data.zuhar),
                Pair("Misl", data.misl), Pair("Asr", data.asr), Pair("Maghrib", data.maghrib),
                Pair("Isha", data.isha)
            )
        }
        val targetIndices = if (isWorld) intArrayOf(0, 1, 2, 5, 6, 7) else intArrayOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9)
        for (i in 0..9) views.setViewVisibility(cellIds[i], View.GONE)

        allEntries.forEachIndexed { idx, (key, rawTime) ->
            val ci = targetIndices[idx]
            views.setViewVisibility(cellIds[ci], View.VISIBLE)
            views.setTextViewText(nameIds[ci], getPrayerLabelText(key, language, false))
            views.setTextViewText(timeIds[ci], rawTime)
            val relFull = data.relativeTimes[key] ?: ""
            val relShort = relFull.split(":").let { if (it.size >= 2) "${it[0]}:${it[1]}" else relFull }
            views.setTextViewText(relIds[ci], relShort)

            val active = key.equals(data.mainKey, ignoreCase = true)
            if (active) {
                views.setInt(cellIds[ci], "setBackgroundResource", R.drawable.widget_cell_active)
                views.setTextColor(nameIds[ci], pillCol)
                views.setTextColor(timeIds[ci], primaryText(isNight))
                views.setTextColor(relIds[ci], pillCol)
            } else {
                views.setInt(cellIds[ci], "setBackgroundResource", R.drawable.widget_cell_bg)
                views.setTextColor(nameIds[ci], secondaryText(isNight))
                views.setTextColor(timeIds[ci], primaryText(isNight))
                views.setTextColor(relIds[ci], mutedText(isNight))
            }
        }

        setupLaunchIntent(context, views, R.id.widget_root_large_v2)
        return views
    }

    // ── Slim widget (2x1 modern emerald bar + running +/- pill) ──────────────
    protected fun buildSlimWidget(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_slim_v2_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_slim_v2_rtl
            else -> R.layout.prayer_widget_slim_v2
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val loc = resolveCityLabel(context, language, isWorld)
        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillCol = if (data.isElapsed) amber else emerald

        views.setTextViewText(R.id.s2_city, loc)
        views.setTextColor(R.id.s2_city, mutedText(isNight))
        views.setTextViewText(R.id.s2_prayer_name, translatePrayerName(data.stateName, language))
        views.setTextColor(R.id.s2_prayer_name, primaryText(isNight))
        views.setTextViewText(R.id.s2_prayer_time, data.prayerTime)
        views.setTextColor(R.id.s2_prayer_time, pillCol)

        views.setInt(R.id.s2_pill, "setBackgroundResource", pillBg)
        views.setTextColor(R.id.s2_countdown, pillCol)
        bindChronometer(context, views, R.id.s2_countdown, data.activeMins, data.isElapsed, language)

        setupLaunchIntent(context, views, R.id.widget_root_slim_v2)
        return views
    }

    // Highlight the active prayer dot/label/time across the 8-prayer timeline.
    private fun applyTimeline(
        context: Context,
        views: RemoteViews, data: PrayerData, isNight: Boolean, language: String,
        dotIds: IntArray, lblIds: IntArray, timeIds: IntArray,
        cdIds: IntArray? = null,
        apIds: IntArray? = null
    ) {
        val keys = arrayOf("Subah", "Fajar", "Tulu", "Ishraq", "Zawal", "Zuhar", "Misl", "Asr", "Maghrib", "Isha")
        for (i in keys.indices) {
            val active = keys[i] == data.mainKey
            views.setImageViewResource(dotIds[i], if (active) R.drawable.dot_active else R.drawable.dot_inactive)
            views.setTextColor(lblIds[i],  if (active) accentColor(isNight) else secondaryText(isNight))
            views.setTextColor(timeIds[i], if (active) accentColor(isNight) else primaryText(isNight))
            views.setTextViewText(lblIds[i], getPrayerLabelText(keys[i], language, false))
            if (apIds != null && i < apIds.size) {
                views.setTextColor(apIds[i], if (active) accentColor(isNight) else primaryText(isNight))
            }

            if (cdIds != null && i < cdIds.size) {
                if (active) {
                    val targetMins = when (keys[i]) {
                        "Subah"   -> data.subahM
                        "Fajar"   -> data.fajarM
                        "Tulu"    -> data.tuluM
                        "Ishraq"  -> data.ishraqM
                        "Zawal"   -> data.zawalM
                        "Zuhar"   -> data.zuharM
                        "Misl"    -> data.mislM
                        "Asr"     -> data.asrM
                        "Maghrib" -> data.maghribM
                        "Isha"    -> data.ishaM
                        else      -> -1
                    }
                    bindChronometer(context, views, cdIds[i], targetMins, data.isElapsed, language)
                    views.setTextColor(cdIds[i], accentColor(isNight))
                } else {
                    views.setViewVisibility(cdIds[i], View.GONE)
                }
            }
        }
    }

    data class PrayerData(
        val stateName:  String,
        val prayerTime: String,
        val countdown:  String,
        val isElapsed:  Boolean,
        val mainKey:    String,
        val gregorian:  String,
        val hijri:      String,
        val sunrise:    String,
        val subah:   String,
        val fajar:   String,
        val tulu:    String,
        val ishraq:  String,
        val zawal:   String,
        val zuhar:   String,
        val misl:    String,
        val asr:     String,
        val maghrib: String,
        val isha:    String,
        val relativeTimes: Map<String, String>,
        val activeMins: Int,
        val subahM: Int,
        val fajarM: Int,
        val tuluM: Int,
        val ishraqM: Int,
        val zawalM: Int,
        val zuharM: Int,
        val mislM: Int,
        val asrM: Int,
        val maghribM: Int,
        val ishaM: Int,
        val phaseStartM: Int = -1,
        val phaseEndM: Int = -1
    ) {
        companion object {
            fun empty(isWorld: Boolean = false) = PrayerData(
                if (isWorld) "Fajar" else "Intiha e Sehar",
                "--:--", "--:--", false,
                if (isWorld) "Fajar" else "Subah",
                "", "", "--:--",
                "--:--", "--:--", "--:--", "--:--", "--:--", "--:--", "--:--", "--:--", "--:--", "--:--",
                emptyMap(), -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1
            )
        }
    }

    protected fun buildCircleWidget(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews {
        val layoutRes = if (language == "urdu") R.layout.prayer_widget_circle_v2_urdu else R.layout.prayer_widget_circle_v2
        val views = RemoteViews(context.packageName, layoutRes)

        val tz = resolveEffectiveTimeZone(context)
        val cal = Calendar.getInstance(tz)
        val dayName = getDayName(cal.get(Calendar.DAY_OF_WEEK), language)
        val gregWithDay = "$dayName${rtlSep(language)}${data.gregorian}"

        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillCol = if (data.isElapsed) amber else emerald

        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val loc = resolveCityLabel(context, language, isWorld)
        applyClockTimeZone(views, tz, R.id.widget_circle_clock_digital, R.id.widget_circle_clock_ampm)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            applyClockTimeZone(views, tz, R.id.widget_circle_clock_analog)
        }
        views.setTextViewText(R.id.widget_circle_location, loc)
        views.setTextViewText(R.id.widget_circle_gregorian, gregWithDay)
        views.setTextColor(R.id.widget_circle_gregorian, primaryText(isNight))
        views.setTextViewText(R.id.widget_circle_hijri, data.hijri)
        views.setTextColor(R.id.widget_circle_hijri, mutedText(isNight))
        views.setTextColor(R.id.widget_circle_clock_digital, primaryText(isNight))
        views.setTextColor(R.id.widget_circle_clock_ampm, pillCol)

        val style = prefs.getString("flutter.circle_widget_style", "digital")
        if (style == "analog") {
            views.setViewVisibility(R.id.widget_circle_analog_box, View.VISIBLE)
            views.setViewVisibility(R.id.widget_circle_clock_analog, View.VISIBLE)
            views.setViewVisibility(R.id.widget_circle_digital_box, View.GONE)
            views.setViewVisibility(R.id.widget_circle_clock_digital, View.GONE)
            try {
                val dialBitmap = getClockDialBitmap(context, isNight)
                views.setImageViewBitmap(R.id.widget_circle_clock_dial_dynamic, dialBitmap)
                views.setViewVisibility(R.id.widget_circle_clock_dial_dynamic, View.VISIBLE)
            } catch (_: Throwable) {}
        } else {
            views.setViewVisibility(R.id.widget_circle_analog_box, View.GONE)
            views.setViewVisibility(R.id.widget_circle_clock_analog, View.GONE)
            views.setViewVisibility(R.id.widget_circle_digital_box, View.VISIBLE)
            views.setViewVisibility(R.id.widget_circle_clock_digital, View.VISIBLE)
            views.setViewVisibility(R.id.widget_circle_clock_dial_dynamic, View.GONE)
        }

        val pName = translatePrayerName(data.stateName, language)
        views.setTextViewText(R.id.widget_circle_prayer_info, "$pName${rtlDashSep(language)}${ltrTime(data.prayerTime)}")
        views.setTextColor(R.id.widget_circle_prayer_info, primaryText(isNight))

        views.setInt(R.id.widget_circle_pill, "setBackgroundResource", pillBg)
        views.setTextColor(R.id.widget_circle_countdown, pillCol)
        bindChronometer(context, views, R.id.widget_circle_countdown, data.activeMins, data.isElapsed, language)

        // Render luxury circular disc + bidirectional running progress edge
        // Plus (+) elapsed: moves clockwise in amber/gold
        // Minus (-) remaining: moves counter-clockwise in emerald green
        try {
            val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
            val progress = computeCircleEdgeProgress(data, nowMins)
            val edgeBmp = renderCircleProgressEdgeBitmap(isNight, data.isElapsed, progress)
            views.setImageViewBitmap(R.id.widget_circle_edge_canvas, edgeBmp)
        } catch (_: Throwable) {}

        setupLaunchIntent(context, views, R.id.widget_circle_disc)
        return views
    }

    private fun computeCircleEdgeProgress(data: PrayerData, nowMins: Int): Float {
        if (data.phaseStartM >= 0 && data.phaseEndM > data.phaseStartM) {
            val total = (data.phaseEndM - data.phaseStartM).toFloat()
            return if (data.isElapsed) {
                ((nowMins - data.phaseStartM).toFloat() / total).coerceIn(0.03f, 1f)
            } else {
                ((data.phaseEndM - nowMins).toFloat() / total).coerceIn(0.03f, 1f)
            }
        }
        if (data.activeMins < 0) return 0.35f
        val diff = if (data.isElapsed) {
            val d = nowMins - data.activeMins
            if (d >= 0) d else d + 1440
        } else {
            val d = data.activeMins - nowMins
            if (d >= 0) d else d + 1440
        }
        return (diff.toFloat() / 180f).coerceIn(0.05f, 1f)
    }

    private fun renderCircleProgressEdgeBitmap(
        isNight: Boolean,
        isElapsed: Boolean,
        progress: Float
    ): Bitmap {
        // 360x360 ARGB_8888 (~518 KB) — crisp HD and safely below Android's 1 MB Binder limit even with the analog clock dial (~193 KB)
        val size = 360
        val scale = size / 460f
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val cx = size / 2f
        val cy = size / 2f
        val pad = 14f * scale
        val discR = cx - pad
        val rect = android.graphics.RectF(pad, pad, size - pad, size - pad)

        // 1) Glass disc fill (Option A Pearl Mint in light mode, Option D Frosted Glass in dark mode)
        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            shader = android.graphics.LinearGradient(
                0f, 0f, size.toFloat(), size.toFloat(),
                if (isNight) Color.parseColor("#9E0B1822") else Color.parseColor("#FAFFFFFF"),
                if (isNight) Color.parseColor("#B007121A") else Color.parseColor("#FAE8F7F1"),
                android.graphics.Shader.TileMode.CLAMP
            )
        }
        canvas.drawCircle(cx, cy, discR, bgPaint)

        // Subtle outer border for clean separation against any wallpaper
        val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x45FFFFFF else 0x220F172A
            style = Paint.Style.STROKE
            strokeWidth = 2.5f * scale
        }
        canvas.drawCircle(cx, cy, discR, borderPaint)

        // 2) Subtle frosted base track ring + delicate inner hairline & 12 watch-face ticks
        val trackR = discR - 8f * scale
        val trackRect = android.graphics.RectF(cx - trackR, cy - trackR, cx + trackR, cy + trackR)
        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x24FFFFFF else 0x180F172A
            style = Paint.Style.STROKE
            strokeWidth = 8.5f * scale
        }
        canvas.drawOval(trackRect, trackPaint)

        val innerRingR = trackR - 14f * scale
        val innerRingPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x2BFFFFFF else 0x2E10B981
            style = Paint.Style.STROKE
            strokeWidth = 1.6f * scale
        }
        canvas.drawCircle(cx, cy, innerRingR, innerRingPaint)

        val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x38E2E8F0 else 0x290F172A
            style = Paint.Style.STROKE
            strokeWidth = 2.2f * scale
            strokeCap = Paint.Cap.ROUND
        }
        val tickOuter = innerRingR - 2f * scale
        val tickInner = innerRingR - 9f * scale
        for (i in 0 until 12) {
            val rad = Math.toRadians((i * 30.0) - 90.0)
            val cosA = Math.cos(rad).toFloat()
            val sinA = Math.sin(rad).toFloat()
            canvas.drawLine(
                cx + tickInner * cosA, cy + tickInner * sinA,
                cx + tickOuter * cosA, cy + tickOuter * sinA,
                tickPaint
            )
        }

        // 3) Bidirectional running progress arc:
        //    isElapsed (+): sweeps CLOCKWISE (+sweep) in amber/gold
        //    remaining (-): sweeps COUNTER-CLOCKWISE (-sweep) in emerald green
        val sweepAbs = (progress.coerceIn(0.05f, 1f) * 340f)
        val sweepAngle = if (isElapsed) sweepAbs else -sweepAbs
        val edgeColor = if (isElapsed) Color.parseColor("#F59E0B") else Color.parseColor("#10B981")
        val glowColor = if (isElapsed) 0x4DF59E0B else 0x4D10B981

        val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = glowColor
            style = Paint.Style.STROKE
            strokeWidth = 15f * scale
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(trackRect, -90f, sweepAngle, false, glowPaint)

        val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = edgeColor
            style = Paint.Style.STROKE
            strokeWidth = 8.5f * scale
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawArc(trackRect, -90f, sweepAngle, false, arcPaint)

        // 4) Crisp ringed dot at the leading tip of the running edge
        val tipRad = Math.toRadians((-90f + sweepAngle).toDouble())
        val tipX = (cx + trackR * Math.cos(tipRad)).toFloat()
        val tipY = (cy + trackR * Math.sin(tipRad)).toFloat()
        val tipBorder = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.FILL
        }
        val tipCore = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = edgeColor
            style = Paint.Style.FILL
        }
        canvas.drawCircle(tipX, tipY, 10.5f * scale, tipBorder)
        canvas.drawCircle(tipX, tipY, 7.2f * scale, tipCore)

        return bmp
    }

    private fun getClockDialBitmap(context: Context, isNight: Boolean): Bitmap {
        val density = context.resources.displayMetrics.density.coerceIn(1f, 2.0f)
        val existing = cachedDialBitmap
        if (existing != null && !existing.isRecycled && cachedDialDensity == density && cachedDialNight == isNight) {
            return existing
        }
        val size = (110 * density).toInt()
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)

        val cx = size / 2f
        val cy = size / 2f
        val radius = size / 2f - 4f

        // Color-matched emerald-slate glass watch dial (adapts cleanly to Dark & Light mode)
        paint.color = if (isNight) 0x4810B981 else 0x220F766E
        paint.style = Paint.Style.FILL
        canvas.drawCircle(cx, cy, radius, paint)

        paint.color = if (isNight) 0xA534D399.toInt() else 0xAA0F766E.toInt()
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2.4f * density
        canvas.drawCircle(cx, cy, radius, paint)

        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) Color.parseColor("#F8FAFC") else Color.parseColor("#0F172A")
            textSize = 11.5f * density
            textAlign = Paint.Align.CENTER
            typeface = Typeface.DEFAULT_BOLD
        }
        val fontMetrics = textPaint.fontMetrics
        val textOffset = (fontMetrics.descent + fontMetrics.ascent) / 2f

        for (i in 1..12) {
            val angle = Math.PI / 6 * (i - 3)
            val isMajor = (i % 3 == 0)
            val tickPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = if (isNight) {
                    if (isMajor) 0xEBA7F3D0.toInt() else 0x87E2E8F0.toInt()
                } else {
                    if (isMajor) 0xCC0F766E.toInt() else 0x661E293B
                }
                style = Paint.Style.STROKE
                strokeWidth = (if (isMajor) 2.2f else 1.2f) * density
            }
            val tickOuter = radius - 2f * density
            val tickInner = radius - (if (isMajor) 9f else 6f) * density
            canvas.drawLine(
                (cx + tickOuter * Math.cos(angle)).toFloat(),
                (cy + tickOuter * Math.sin(angle)).toFloat(),
                (cx + tickInner * Math.cos(angle)).toFloat(),
                (cy + tickInner * Math.sin(angle)).toFloat(),
                tickPaint
            )
            if (isMajor) {
                val textRadius = radius - 17f * density
                canvas.drawText(
                    i.toString(),
                    (cx + textRadius * Math.cos(angle)).toFloat(),
                    (cy + textRadius * Math.sin(angle)).toFloat() - textOffset,
                    textPaint
                )
            }
        }

        cachedDialBitmap = bitmap
        cachedDialDensity = density
        cachedDialNight = isNight
        return bitmap
    }

    protected fun buildVerticalWidget(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_vertical_v2_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_vertical_v2_rtl
            else -> R.layout.prayer_widget_vertical_v2
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val tz = resolveEffectiveTimeZone(context)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val loc = resolveCityLabel(context, language, isWorld)
        applyClockTimeZone(views, tz, R.id.v2_clock, R.id.v2_ampm)

        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillCol = if (data.isElapsed) amber else emerald

        views.setTextColor(R.id.v2_clock, primaryText(isNight))
        views.setTextColor(R.id.v2_ampm, mutedText(isNight))
        views.setTextViewText(R.id.v2_city_date, "$loc${rtlSep(language)}${data.gregorian}")
        views.setTextViewText(R.id.v2_hijri, data.hijri)
        views.setTextColor(R.id.v2_hijri, mutedText(isNight))

        val rowIds  = intArrayOf(R.id.v2_row_0, R.id.v2_row_1, R.id.v2_row_2, R.id.v2_row_3, R.id.v2_row_4, R.id.v2_row_5, R.id.v2_row_6, R.id.v2_row_7, R.id.v2_row_8, R.id.v2_row_9)
        val nameIds = intArrayOf(R.id.v2_name_0, R.id.v2_name_1, R.id.v2_name_2, R.id.v2_name_3, R.id.v2_name_4, R.id.v2_name_5, R.id.v2_name_6, R.id.v2_name_7, R.id.v2_name_8, R.id.v2_name_9)
        val timeIds = intArrayOf(R.id.v2_time_0, R.id.v2_time_1, R.id.v2_time_2, R.id.v2_time_3, R.id.v2_time_4, R.id.v2_time_5, R.id.v2_time_6, R.id.v2_time_7, R.id.v2_time_8, R.id.v2_time_9)

        val entries = listOf(
            Pair("Subah", data.subah), Pair("Fajar", data.fajar), Pair("Tulu", data.tulu),
            Pair("Ishraq", data.ishraq), Pair("Zawal", data.zawal), Pair("Zuhar", data.zuhar),
            Pair("Misl", data.misl), Pair("Asr", data.asr), Pair("Maghrib", data.maghrib),
            Pair("Isha", data.isha)
        )
        entries.forEachIndexed { idx, (key, rawTime) ->
            val show = !isWorld || key in listOf("Fajar", "Tulu", "Zuhar", "Asr", "Maghrib", "Isha")
            if (!show || rawTime == "--:--" || rawTime.isEmpty()) {
                views.setViewVisibility(rowIds[idx], View.GONE)
            } else {
                views.setViewVisibility(rowIds[idx], View.VISIBLE)
                views.setTextViewText(nameIds[idx], getPrayerLabelText(key, language, false))
                views.setTextViewText(timeIds[idx], rawTime)
                val active = key.equals(data.mainKey, ignoreCase = true)
                if (active) {
                    views.setInt(rowIds[idx], "setBackgroundResource", R.drawable.widget_cell_active)
                    views.setTextColor(nameIds[idx], pillCol)
                    views.setTextColor(timeIds[idx], pillCol)
                } else {
                    views.setInt(rowIds[idx], "setBackgroundResource", android.R.color.transparent)
                    views.setTextColor(nameIds[idx], mutedText(isNight))
                    views.setTextColor(timeIds[idx], primaryText(isNight))
                }
            }
        }

        views.setInt(R.id.v2_pill, "setBackgroundResource", pillBg)
        views.setTextViewText(R.id.v2_pill_name, translatePrayerName(data.stateName, language))
        views.setTextColor(R.id.v2_pill_name, pillCol)
        views.setTextColor(R.id.v2_pill_cd, pillCol)
        bindChronometer(context, views, R.id.v2_pill_cd, data.activeMins, data.isElapsed, language)

        setupLaunchIntent(context, views, R.id.widget_root_vertical_v2)
        return views
    }


    protected fun setupLaunchIntent(context: Context, views: RemoteViews, rootId: Int) {
        val intent = Intent(context, Class.forName("pk.sukkur.salah.MainActivity"))
        intent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(context, 0, intent, flags)
        views.setOnClickPendingIntent(rootId, pendingIntent)
    }

    protected fun getEnglishNameForKey(key: String): String {
        return when (key) {
            "subah" -> "Intiha e Sehar"
            "fajar" -> "Fajar"
            "tulu" -> "Tulu Aftab"
            "ishraq" -> "Ishraq"
            "zawal" -> "Zawal"
            "zuhar" -> "Zuhar"
            "misl" -> "Misl Awwal"
            "asr" -> "Asr"
            "maghrib" -> "Maghrib"
            "isha" -> "Isha"
            else -> "Fajar"
        }
    }
}

class PrayerWidgetMediumProvider : PrayerWidgetProvider() {
    override fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildMediumWidget(context, data, isNight, language)
}

class PrayerWidgetLargeProvider : PrayerWidgetProvider() {
    override fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildLargeWidget(context, data, isNight, language)
}

class PrayerWidgetSlimProvider : PrayerWidgetProvider() {
    override fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildSlimWidget(context, data, isNight, language)
}

class PrayerWidgetCircleProvider : PrayerWidgetProvider() {
    override fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildCircleWidget(context, data, isNight, language)

    override fun applyWidgetOptions(context: Context, views: RemoteViews, options: Bundle) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        val isLandscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val widthDp = if (isLandscape) {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 0)
        } else {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        }
        val heightDp = if (isLandscape) {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        } else {
            options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        }
        if (widthDp > 0 && heightDp > 0) {
            val diameterDp = minOf(widthDp, heightDp).coerceIn(136, 320).toFloat()
            views.setViewLayoutWidth(R.id.widget_circle_disc, diameterDp, TypedValue.COMPLEX_UNIT_DIP)
            views.setViewLayoutHeight(R.id.widget_circle_disc, diameterDp, TypedValue.COMPLEX_UNIT_DIP)
        }
    }
}

class PrayerWidgetVerticalProvider : PrayerWidgetProvider() {
    override fun buildViews(context: Context, data: PrayerData, isNight: Boolean, language: String): RemoteViews =
        buildVerticalWidget(context, data, isNight, language)
}




