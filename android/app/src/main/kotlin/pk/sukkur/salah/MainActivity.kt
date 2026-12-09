package pk.sukkur.salah

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import androidx.activity.enableEdgeToEdge
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "pk.sukkur.salah/native_helper"
    private var methodChannel: MethodChannel? = null
    private var pendingShortcutAction: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val deferredGuardianRunnable = Runnable {
        val appContext = applicationContext
        CoroutineScope(Dispatchers.IO).launch {
            PrayerAlarmGuardian.purgeStaleAndPromoteUpcoming(
                appContext,
                forceReschedule = false,
                purgeOverdueAfterMs = PrayerAlarmGuardian.APP_OPEN_OVERDUE_MS
            )
            dismissDeliveredPrayerNotifications(appContext)
        }
    }

    private fun scheduleDeferredGuardianCheck() {
        mainHandler.removeCallbacks(deferredGuardianRunnable)
        // Defer alarm-guardian disk/IPC work past initial warm/cold frame draw
        // so Cortex-A75 and 3-4 GB RAM devices render the first frame immediately.
        mainHandler.postDelayed(deferredGuardianRunnable, 1200L)
    }

    private fun extractShortcutAction(intent: Intent?): String? {
        if (intent == null) return null
        return try {
            val extra = intent.getStringExtra("shortcut_action")
            if (!extra.isNullOrEmpty()) return extra
            val data = intent.data
            if (data != null && data.scheme == "sukkursalah" && data.host == "shortcut") {
                return data.getQueryParameter("action")
            }
            null
        } catch (t: Throwable) {
            android.util.Log.w("MainActivity", "Ignored malformed intent extras: $t")
            null
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Ensure FlutterLoader (and flutterApplicationInfo) is initialized before
        // super.onCreate() so FragmentManager restoring a FlutterFragment after
        // process death never hits a null flutterAssetsDir in findAppBundlePath().
        val loader = FlutterInjector.instance().flutterLoader()
        if (!loader.initialized()) {
            loader.startInitialization(applicationContext)
        }
        // Mark app open immediately before super.onCreate so any concurrent
        // PrayerAlarmReceiver broadcast suppresses overdue (>60s) alarms.
        // Heavy guardian disk/IPC sweep is debounced past the first frame draw.
        PrayerAlarmGuardian.markAppOpened()
        pendingShortcutAction = extractShortcutAction(intent)
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        scheduleDeferredGuardianCheck()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val action = extractShortcutAction(intent)
        if (action != null) {
            pendingShortcutAction = action
            methodChannel?.invokeMethod("onShortcutTriggered", action)
        }
    }

    override fun onResume() {
        super.onResume()
        PrayerAlarmGuardian.markAppOpened()
        scheduleDeferredGuardianCheck()
    }

    override fun onStop() {
        mainHandler.removeCallbacks(deferredGuardianRunnable)
        super.onStop()
        CoroutineScope(Dispatchers.IO).launch {
            // Pass ignoreBatchInProgress = true so if the user closes/locks the phone
            // after 2 seconds while Dart is mid-batch, any written ScheduledNotificationReceiver
            // alarms are immediately promoted to PrayerAlarmReceiver + setAlarmClock() before
            // the OEM freezes the backgrounded app process.
            PrayerAlarmGuardian.purgeStaleAndPromoteUpcoming(
                applicationContext,
                forceReschedule = false,
                purgeOverdueAfterMs = PrayerAlarmGuardian.MAX_STALE_LATENESS_MS,
                ignoreBatchInProgress = true
            )
        }
    }

    private fun getAutoStartIntents(): List<Intent> {
        return listOf(
            // Infinix / Tecno / Itel (Transsion XOS & HiOS Phone Master)
            Intent().setComponent(ComponentName("com.transsion.phonemanager", "com.itel.autobootmanager.activity.AutoBootMgrActivity")),
            Intent().setComponent(ComponentName("com.transsion.phonemanager", "com.transsion.phonemanager.settings.AutoStartActivity")),
            Intent().setComponent(ComponentName("com.transsion.phonemanager", "com.transsion.phonemanager.MainActivity")),
            Intent().setComponent(ComponentName("com.transsion.itel.launcher", "com.itel.autobootmanager.activity.AutoBootMgrActivity")),
            // Vivo / iQOO (FuntouchOS / OriginOS)
            Intent().setComponent(ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity")),
            Intent().setComponent(ComponentName("com.iqoo.secure", "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager")),
            Intent().setComponent(ComponentName("com.vivo.permissionmanager", "com.vivo.permissionmanager.activity.BgStartUpManagerActivity")),
            // Xiaomi / Redmi / POCO (MIUI / HyperOS)
            Intent().setComponent(ComponentName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")),
            // Oppo / Realme / OnePlus (ColorOS / RealmeUI / OxygenOS)
            Intent().setComponent(ComponentName("com.oplus.safecenter", "com.oplus.safecenter.permission.startup.StartupAppListActivity")),
            Intent().setComponent(ComponentName("com.coloros.safecenter", "com.coloros.safecenter.permission.startup.StartupAppListActivity")),
            Intent().setComponent(ComponentName("com.coloros.safecenter", "com.coloros.safecenter.startupapp.StartupAppListActivity")),
            Intent().setComponent(ComponentName("com.oppo.safe", "com.oppo.safe.permission.startup.StartupAppListActivity")),
            // Huawei / Honor (EMUI / MagicOS)
            Intent().setComponent(ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.optimize.process.ProtectActivity")),
            Intent().setComponent(ComponentName("com.huawei.systemmanager", "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity")),
            // Asus
            Intent().setComponent(ComponentName("com.asus.mobilemanager", "com.asus.mobilemanager.entry.FunctionActivity"))
                .setData(Uri.parse("mobilemanager://function/entry/AutoStart"))
        )
    }

    private fun isAggressiveOemBrand(): Boolean {
        val brand = "${Build.MANUFACTURER} ${Build.BRAND}".lowercase()
        return brand.contains("infinix") ||
            brand.contains("tecno") ||
            brand.contains("itel") ||
            brand.contains("transsion") ||
            brand.contains("xiaomi") ||
            brand.contains("redmi") ||
            brand.contains("poco") ||
            brand.contains("vivo") ||
            brand.contains("iqoo") ||
            brand.contains("oppo") ||
            brand.contains("realme") ||
            brand.contains("oneplus") ||
            brand.contains("huawei") ||
            brand.contains("honor") ||
            brand.contains("asus")
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "scheduleAutoSilent" -> {
                    val alarms = call.argument<List<Map<String, Any>>>("alarms")
                    if (alarms != null) {
                        // Run heavy AlarmManager IPC off the main thread to avoid ANR.
                        CoroutineScope(Dispatchers.IO).launch {
                            cancelAllAutoSilentAlarms(this@MainActivity)
                            for (alarm in alarms) {
                                val id = (alarm["id"] as? Number)?.toInt() ?: continue
                                val triggerTimeMillis = (alarm["triggerTimeMillis"] as? Number)?.toLong() ?: continue
                                val type = alarm["type"] as? String ?: continue
                                val mode = alarm["mode"] as? String ?: "vibrate"
                                scheduleAutoSilentAlarm(this@MainActivity, id, triggerTimeMillis, type, mode)
                            }
                            withContext(Dispatchers.Main) {
                                result.success(true)
                            }
                        }
                    } else {
                        result.error("INVALID_ARGUMENTS", "Alarms list is null", null)
                    }
                }
                "cancelAllAutoSilent" -> {
                    CoroutineScope(Dispatchers.IO).launch {
                        cancelAllAutoSilentAlarms(this@MainActivity)
                        withContext(Dispatchers.Main) {
                            result.success(true)
                        }
                    }
                }
                "checkDndPermission" -> {
                    val notificationManager = getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        result.success(notificationManager.isNotificationPolicyAccessGranted)
                    } else {
                        result.success(true)
                    }
                }
                "openDndSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val intent = Intent(android.provider.Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.message, null)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "isBatteryOptimizationIgnored" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    } else {
                        // Below Android 6 there is no Doze — always considered ignored.
                        result.success(true)
                    }
                }
                "requestIgnoreBatteryOptimization" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        try {
                            val intent = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            // Some OEM ROMs (MIUI, OriginOS, XOS) do not support this direct intent.
                            // Fall back to the general battery optimization settings screen.
                            try {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                result.success(true)
                            } catch (e2: Exception) {
                                try {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                            Uri.parse("package:$packageName")
                                        )
                                    )
                                    result.success(true)
                                } catch (e3: Exception) {
                                    result.error("BATTERY_SETTINGS_ERROR", e3.message, null)
                                }
                            }
                        }
                    } else {
                        result.success(true)
                    }
                }
                "hasAutoStart" -> {
                    try {
                        var exists = isAggressiveOemBrand()
                        if (!exists) {
                            for (intent in getAutoStartIntents()) {
                                if (packageManager.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY) != null) {
                                    exists = true
                                    break
                                }
                            }
                        }
                        result.success(exists)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "requestAutoStart" -> {
                    try {
                        var opened = false
                        for (intent in getAutoStartIntents()) {
                            if (packageManager.resolveActivity(intent, PackageManager.MATCH_DEFAULT_ONLY) != null) {
                                try {
                                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    startActivity(intent)
                                    opened = true
                                    break
                                } catch (_: Exception) {
                                    // Activity might require system permission on some ROM builds; try next fallback.
                                }
                            }
                        }
                        if (!opened) {
                            // Fallback 1: Launch OEM Phone Manager / Security Center main screen (e.g. Infinix Phone Master)
                            val managerPackages = listOf(
                                "com.transsion.phonemanager",
                                "com.miui.securitycenter",
                                "com.iqoo.secure",
                                "com.oplus.safecenter",
                                "com.coloros.safecenter",
                                "com.huawei.systemmanager"
                            )
                            for (pkg in managerPackages) {
                                val launchIntent = packageManager.getLaunchIntentForPackage(pkg)
                                if (launchIntent != null) {
                                    try {
                                        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                        startActivity(launchIntent)
                                        opened = true
                                        break
                                    } catch (_: Exception) {}
                                }
                            }
                        }
                        if (!opened) {
                            // Fallback 2: Open App Info where Battery / Background limits live on Android 12–16
                            val appDetails = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(appDetails)
                            opened = true
                        }
                        result.success(opened)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "startKeepAlive" -> {
                    val timelineJson = call.argument<String>("timeline") ?: "[]"
                    val channelName = call.argument<String>("channelName") ?: "نماز لائیو کاؤنٹ ڈاؤن"
                    val staleTitle = call.argument<String>("staleTitle") ?: "Sukkur Salah"
                    val staleBody = call.argument<String>("staleBody") ?: ""
                    val ok = PrayerKeepAliveService.start(
                        this@MainActivity,
                        timelineJson = timelineJson,
                        channelName = channelName,
                        staleTitle = staleTitle,
                        staleBody = staleBody,
                    )
                    result.success(ok)
                }
                "stopKeepAlive" -> {
                    PrayerKeepAliveService.stop(this@MainActivity)
                    result.success(true)
                }
                "syncPrayerAlarms" -> {
                    val force = call.argument<Boolean>("force") ?: true
                    CoroutineScope(Dispatchers.IO).launch {
                        PrayerAlarmGuardian.purgeStaleAndPromoteUpcoming(
                            applicationContext,
                            forceReschedule = force
                        )
                        withContext(Dispatchers.Main) {
                            result.success(true)
                        }
                    }
                }
                "dismissDeliveredPrayerNotifications" -> {
                    val appContext = applicationContext
                    CoroutineScope(Dispatchers.IO).launch {
                        dismissDeliveredPrayerNotifications(appContext)
                    }
                    result.success(true)
                }
                "getInitialShortcut" -> {
                    val action = pendingShortcutAction
                    pendingShortcutAction = null
                    result.success(action)
                }
                "updateDynamicShortcuts" -> {
                    val shortcutsList = call.argument<List<Map<String, String>>>("shortcuts") ?: emptyList()
                    val appContext = applicationContext
                    CoroutineScope(Dispatchers.IO).launch {
                        updateDynamicShortcuts(appContext, shortcutsList)
                    }
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    private fun scheduleAutoSilentAlarm(context: Context, alarmId: Int, triggerTimeMillis: Long, type: String, mode: String) {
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
                android.util.Log.e("MainActivity", "Failed to schedule auto-silent alarm: $e")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Unexpected error scheduling alarm: $e")
        }
    }

    private fun cancelAutoSilentAlarm(context: Context, alarmId: Int) {
        try {
            val intent = Intent(context, AutoSilentReceiver::class.java).apply {
                action = "pk.sukkur.salah.ACTION_AUTO_SILENT"
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                alarmId,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pendingIntent != null) {
                val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
                alarmManager.cancel(pendingIntent)
                pendingIntent.cancel()
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Failed to cancel auto-silent alarm: $e")
        }
    }

    private fun cancelAllAutoSilentAlarms(context: Context) {
        val bases = listOf(500, 1000, 1500, 2000, 2500, 3000, 3500, 4000, 4500, 5000)
        for (base in bases) {
            for (day in 0..6) {
                cancelAutoSilentAlarm(context, base + day)
                cancelAutoSilentAlarm(context, base + 100 + day)
            }
        }
    }

    private fun updateDynamicShortcuts(context: Context, shortcutsList: List<Map<String, String>>) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N_MR1) return
        try {
            val shortcutManager = context.getSystemService(android.content.pm.ShortcutManager::class.java) ?: return
            val newShortcuts = mutableListOf<android.content.pm.ShortcutInfo>()
            for (item in shortcutsList) {
                val id = item["id"] ?: continue
                val shortLabel = item["shortLabel"] ?: id
                val longLabel = item["longLabel"] ?: shortLabel
                val iconRes = when (id) {
                    "qibla" -> R.drawable.ic_shortcut_qibla
                    "quran" -> R.drawable.ic_shortcut_quran
                    "tasbeeh" -> R.drawable.ic_shortcut_tasbeeh
                    "today" -> R.drawable.ic_shortcut_today
                    else -> R.drawable.ic_notification
                }

                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setComponent(ComponentName(context, MainActivity::class.java))
                    data = Uri.parse("sukkursalah://shortcut?action=$id")
                    putExtra("shortcut_action", id)
                }

                val shortcut = android.content.pm.ShortcutInfo.Builder(context, id)
                    .setShortLabel(shortLabel)
                    .setLongLabel(longLabel)
                    .setIcon(Icon.createWithResource(context, iconRes))
                    .setIntent(intent)
                    .build()
                newShortcuts.add(shortcut)
            }
            if (newShortcuts.isNotEmpty()) {
                shortcutManager.dynamicShortcuts = newShortcuts
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to update dynamic shortcuts: $e")
        }
    }

    companion object {
        private const val TAG = "MainActivity"

        /**
         * Dismisses already-delivered prayer/reminder notifications from the status bar / lock screen
         * when the user opens or resumes the app.
         *
         * Crucially:
         * 1. Only calls NotificationManager.cancel() — NEVER touches AlarmManager, so future alarms remain armed.
         * 2. Skips ongoing notifications (such as the persistent Live Countdown notification).
         */
        fun dismissDeliveredPrayerNotifications(context: Context) {
            try {
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    val activeNotifications = nm.activeNotifications ?: return
                    for (sbn in activeNotifications) {
                        if (sbn.isOngoing) continue
                        val flags = sbn.notification.flags
                        if ((flags and Notification.FLAG_ONGOING_EVENT) != 0 ||
                            (flags and Notification.FLAG_FOREGROUND_SERVICE) != 0) {
                            continue
                        }
                        if (sbn.id == PrayerKeepAliveService.NOTIF_ID || sbn.id == 99999) continue
                        if (sbn.tag != null) {
                            nm.cancel(sbn.tag, sbn.id)
                        } else {
                            nm.cancel(sbn.id)
                        }
                    }
                } else {
                    val candidateIds = mutableListOf<Int>()
                    val baseIds = listOf(100, 150, 200, 300, 400, 450, 500, 600, 700, 800)
                    for (base in baseIds) {
                        for (slot in 0..13) {
                            candidateIds.add(base + slot)
                        }
                    }
                    for (i in 0..10) {
                        candidateIds.add(70000 + i)
                    }
                    for (id in 9000..9999) {
                        candidateIds.add(id)
                    }
                    for (id in candidateIds) {
                        nm.cancel(id)
                    }
                }
            } catch (e: Exception) {
                Log.e(TAG, "Failed to dismiss delivered prayer notifications: $e")
            }
        }
    }
}
