package pk.sukkur.salah

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import kotlinx.coroutines.launch
import java.util.Calendar
import kotlin.math.PI
import kotlin.math.sin

// ── Shared 10-language localization helper for all extra widgets ─────────────
private object ExtraWidgetL10n {

    fun cityLabel(context: Context, language: String, isWorld: Boolean): String {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        if (isWorld) {
            val loc = prefs.getString("flutter.location_string", null)
            if (!loc.isNullOrBlank()) return loc
            return prefs.getString("flutter.city_name", "City") ?: "City"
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

    fun shortTimingName(key: String, language: String): String {
        return when (key) {
            "subah" -> when (language) {
                "urdu", "sindhi", "persian" -> "سحر"
                "arabic" -> "السحر"
                "turkish" -> "İmsak"
                "french" -> "Sahur"
                "hindi" -> "सहरी"
                "bengali" -> "সেহরি"
                "indonesian" -> "Imsak"
                else -> "Sehar"
            }
            "fajar" -> when (language) {
                "urdu", "sindhi", "persian" -> "فجر"
                "arabic" -> "الفجر"
                "turkish" -> "İmsak"
                "french" -> "Fajr"
                "hindi" -> "फ़ज्र"
                "bengali" -> "ফজর"
                "indonesian" -> "Subuh"
                else -> "Fajar"
            }
            "tulu" -> when (language) {
                "urdu", "sindhi", "persian" -> "طلوع"
                "arabic" -> "الشروق"
                "turkish" -> "Güneş"
                "french" -> "Lever"
                "hindi" -> "सूर्योदय"
                "bengali" -> "সূর্যোদয়"
                "indonesian" -> "Terbit"
                else -> "Tulu"
            }
            "ishraq" -> when (language) {
                "urdu", "sindhi", "persian" -> "اشراق"
                "arabic" -> "الإشراق"
                "turkish" -> "İşrak"
                "french" -> "Ishraq"
                "hindi" -> "इशराक़"
                "bengali" -> "ইশরাক"
                "indonesian" -> "Isyraq"
                else -> "Ishraq"
            }
            "zawal" -> when (language) {
                "urdu", "sindhi", "persian" -> "زوال"
                "arabic" -> "الزوال"
                "turkish" -> "Zeval"
                "french" -> "Zawal"
                "hindi" -> "ज़वाल"
                "bengali" -> "যাওয়াল"
                "indonesian" -> "Zawal"
                else -> "Zawal"
            }
            "zuhar" -> when (language) {
                "urdu" -> "ظہر"
                "sindhi", "persian" -> "ظهر"
                "arabic" -> "الظهر"
                "turkish" -> "Öğle"
                "french" -> "Dhuhr"
                "hindi" -> "ज़ुहर"
                "bengali" -> "যোহর"
                "indonesian" -> "Dzuhur"
                else -> "Zuhar"
            }
            "misl" -> when (language) {
                "urdu", "sindhi", "persian" -> "مثل اول"
                "arabic" -> "مثل أول"
                "turkish" -> "İkindi 1"
                "french" -> "Misl 1"
                "hindi" -> "मिस्ल 1"
                "bengali" -> "মিসল ১"
                "indonesian" -> "Misl 1"
                else -> "Misl 1"
            }
            "asr" -> when (language) {
                "urdu" -> "عصر حنفی"
                "sindhi" -> "عصر حنفي"
                "arabic" -> "العصر"
                "persian" -> "عصر"
                "turkish" -> "İkindi"
                "french" -> "Asr"
                "hindi" -> "अस्र"
                "bengali" -> "আসর"
                "indonesian" -> "Ashar"
                else -> "Asr (H)"
            }
            "asr_world" -> when (language) {
                "urdu", "sindhi", "persian" -> "عصر"
                "arabic" -> "العصر"
                "turkish" -> "İkindi"
                "french" -> "Asr"
                "hindi" -> "अस्र"
                "bengali" -> "আসর"
                "indonesian" -> "Ashar"
                else -> "Asr"
            }
            "maghrib" -> when (language) {
                "urdu", "sindhi", "persian" -> "مغرب"
                "arabic" -> "المغرب"
                "turkish" -> "Akşam"
                "french" -> "Maghrib"
                "hindi" -> "मग़रिब"
                "bengali" -> "মাগরিব"
                "indonesian" -> "Maghrib"
                else -> "Maghrib"
            }
            else -> when (language) {
                "urdu", "sindhi", "persian" -> "عشاء"
                "arabic" -> "العشاء"
                "turkish" -> "Yatsı"
                "french" -> "Isha"
                "hindi" -> "इशा"
                "bengali" -> "এশা"
                "indonesian" -> "Isya"
                else -> "Isha"
            }
        }
    }

    fun tasbeehHint(language: String): String = when (language) {
        "urdu" -> "تسبیح کے لیے ٹیپ کریں"
        "sindhi" -> "تسبيح لاءِ ٽيپ ڪريو"
        "arabic" -> "اضغط للتسبيح (+1)"
        "persian" -> "برای شمارش ضربه بزنید"
        "turkish" -> "Saymak için dokunun (+1)"
        "french" -> "Appuyez pour compter (+1)"
        "hindi" -> "गिनने के लिए टैप करें (+1)"
        "bengali" -> "গণনা করতে ট্যাপ করুন (+1)"
        "indonesian" -> "Ketuk untuk menghitung (+1)"
        else -> "Tap to count (+1)"
    }

    fun fastingTitle(language: String, city: String): String = when (language) {
        "urdu" -> "🌙 سحر و افطار، $city"
        "sindhi" -> "🌙 سحر ۽ افطار، $city"
        "arabic" -> "🌙 السحور والإفطار، $city"
        "persian" -> "🌙 سحر و افطار، $city"
        "turkish" -> "🌙 Sahur & İftar • $city"
        "french" -> "🌙 Sahur & Iftar • $city"
        "hindi" -> "🌙 सहरी व इफ़्तार • $city"
        "bengali" -> "🌙 সেহরি ও ইফতার • $city"
        "indonesian" -> "🌙 Sahur & Berbuka • $city"
        else -> "🌙 Sehri & Iftar • $city"
    }

    fun sehriLabel(language: String): String = when (language) {
        "urdu" -> "✨ انتہائے سحر"
        "sindhi" -> "✨ سحر جو آخر"
        "arabic" -> "✨ الإمساك"
        "persian" -> "✨ پایان سحر"
        "turkish" -> "✨ Sahur Bitişi"
        "french" -> "✨ Fin du Sahur"
        "hindi" -> "✨ सहरी समाप्त"
        "bengali" -> "✨ সেহরি শেষ"
        "indonesian" -> "✨ Batas Sahur"
        else -> "✨ Sehri Ends"
    }

    fun iftarLabel(language: String): String = when (language) {
        "urdu" -> "🌅 افطار (مغرب)"
        "sindhi" -> "🌅 افطار (مغرب)"
        "arabic" -> "🌅 الإفطار (المغرب)"
        "persian" -> "🌅 افطار (مغرب)"
        "turkish" -> "🌅 İftar (Akşam)"
        "french" -> "🌅 Iftar (Maghrib)"
        "hindi" -> "🌅 इफ़्तार (मग़रिब)"
        "bengali" -> "🌅 ইফতার (মাগরিব)"
        "indonesian" -> "🌅 Berbuka (Maghrib)"
        else -> "🌅 Iftar (Maghrib)"
    }

    fun jummahWord(language: String): String = when (language) {
        "urdu", "persian", "sindhi" -> "جمعہ"
        "arabic" -> "الجمعة"
        "turkish" -> "Cuma"
        "french" -> "Jumu'ah"
        "hindi" -> "जुमा"
        "bengali" -> "জুম্মা"
        "indonesian" -> "Jumat"
        else -> "Jummah"
    }

    fun jamaatWord(language: String): String = when (language) {
        "urdu", "persian", "sindhi" -> "جماعت"
        "arabic" -> "الجماعة"
        "turkish" -> "Cemaat"
        "french" -> "Jama'at"
        "hindi" -> "जमात"
        "bengali" -> "জামাত"
        "indonesian" -> "Jamaah"
        else -> "Jama'at"
    }

    fun dockLabel(key: String, language: String): String = when (key) {
        "qibla" -> when (language) {
            "urdu", "persian" -> "قبلہ"
            "sindhi" -> "قبلو"
            "arabic" -> "القبلة"
            "turkish" -> "Kıble"
            "french" -> "Qibla"
            "hindi" -> "क़िबला"
            "bengali" -> "কিবলা"
            "indonesian" -> "Kiblat"
            else -> "Qibla"
        }
        "quran" -> when (language) {
            "urdu", "persian", "sindhi" -> "قرآن"
            "arabic" -> "القرآن"
            "turkish" -> "Kur'an"
            "french" -> "Coran"
            "hindi" -> "क़ुरआन"
            "bengali" -> "কুরআন"
            "indonesian" -> "Quran"
            else -> "Quran"
        }
        "tasbeeh" -> when (language) {
            "urdu", "persian" -> "تسبیح"
            "sindhi" -> "تسبيح"
            "arabic" -> "التسبيح"
            "turkish" -> "Tesbih"
            "french" -> "Tasbih"
            "hindi" -> "तस्बीह"
            "bengali" -> "তাসবিহ"
            "indonesian" -> "Tasbih"
            else -> "Tasbeeh"
        }
        else -> when (language) {
            "urdu", "persian", "sindhi" -> "مناجات"
            "arabic" -> "مناجاة"
            "turkish" -> "Münacat"
            "french" -> "Munajat"
            "hindi" -> "मुनाजात"
            "bengali" -> "মুনাজাত"
            "indonesian" -> "Munajat"
            else -> "Munajat"
        }
    }

    fun formatMinusDur(mins: Int): String {
        val safe = if (mins < 0) 0 else mins
        val h = safe / 60
        val m = safe % 60
        return if (h > 0) "−${h.toString().padStart(2, '0')}h ${m.toString().padStart(2, '0')}m"
        else "−${m.toString().padStart(2, '0')}m"
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 1. HIGH-RES SUN-ARC PRAYER TIMELINE WIDGET (4x3)
//    - Crisp 840x210 HD arc with soft gradient area glow & radiant sun orb
//    - Gregorian + Hijri dates, live TextClock, +/- live Chronometer
//    - Sukkur mode: all 10 Jantri timings | World mode: 6 calculated timings
// ═════════════════════════════════════════════════════════════════════════════
class PrayerWidgetSunArcProvider : PrayerWidgetProvider() {

    private data class ArcSlot(
        val key: String,
        val labelKey: String,
        val timeStr: String,
        val mins: Int,
        val color: Int
    )

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_sun_arc_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_sun_arc_rtl
            else -> R.layout.prayer_widget_sun_arc
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val tz = resolveEffectiveTimeZone(context)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val isRtl = isRtlLanguage(language)

        val textPrimary = primaryText(isNight)
        val textMuted = mutedText(isNight)
        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#F59E0B")
        val city = resolveCityLabel(context, language, isWorld)

        views.setTextViewText(R.id.sun_arc_city_date, "$city${rtlSep(language)}${data.gregorian}")
        views.setTextColor(R.id.sun_arc_city_date, textPrimary)
        views.setTextViewText(R.id.sun_arc_hijri, data.hijri)
        views.setTextColor(R.id.sun_arc_hijri, textMuted)
        views.setTextColor(R.id.sun_arc_clock_time, textPrimary)
        views.setTextColor(R.id.sun_arc_clock_ampm, textMuted)
        applyClockTimeZone(views, tz, R.id.sun_arc_clock_time, R.id.sun_arc_clock_ampm)

        val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
        val pillColor = if (data.isElapsed) amber else emerald
        views.setInt(R.id.sun_arc_countdown_pill, "setBackgroundResource", pillBg)
        views.setTextViewText(R.id.sun_arc_prayer_label, translatePrayerName(data.stateName, language))
        views.setTextColor(R.id.sun_arc_prayer_label, pillColor)
        views.setTextColor(R.id.sun_arc_countdown, pillColor)
        bindChronometer(context, views, R.id.sun_arc_countdown, data.activeMins, data.isElapsed, language)

        val slots = if (isWorld) {
            listOf(
                ArcSlot("fajar",   "fajar",     data.fajar,   data.fajarM,   Color.parseColor("#38BDF8")),
                ArcSlot("tulu",    "tulu",      data.tulu,    data.tuluM,    Color.parseColor("#FB923C")),
                ArcSlot("zuhar",   "zuhar",     data.zuhar,   data.zuharM,   Color.parseColor("#F59E0B")),
                ArcSlot("asr",     "asr_world", data.asr,     data.asrM,     emerald),
                ArcSlot("maghrib", "maghrib",   data.maghrib, data.maghribM, Color.parseColor("#F97316")),
                ArcSlot("isha",    "isha",      data.isha,    data.ishaM,    Color.parseColor("#818CF8"))
            )
        } else {
            listOf(
                ArcSlot("subah",   "subah",   data.subah,   data.subahM,   Color.parseColor("#6366F1")),
                ArcSlot("fajar",   "fajar",   data.fajar,   data.fajarM,   Color.parseColor("#38BDF8")),
                ArcSlot("tulu",    "tulu",    data.tulu,    data.tuluM,    Color.parseColor("#FB923C")),
                ArcSlot("ishraq",  "ishraq",  data.ishraq,  data.ishraqM,  Color.parseColor("#FBBF24")),
                ArcSlot("zawal",   "zawal",   data.zawal,   data.zawalM,   Color.parseColor("#F59E0B")),
                ArcSlot("zuhar",   "zuhar",   data.zuhar,   data.zuharM,   Color.parseColor("#F59E0B")),
                ArcSlot("misl",    "misl",    data.misl,    data.mislM,    Color.parseColor("#FBBF24")),
                ArcSlot("asr",     "asr",     data.asr,     data.asrM,     emerald),
                ArcSlot("maghrib", "maghrib", data.maghrib, data.maghribM, Color.parseColor("#F97316")),
                ArcSlot("isha",    "isha",    data.isha,    data.ishaM,    Color.parseColor("#818CF8"))
            )
        }

        val activeKey = data.mainKey.lowercase()
        val cal = Calendar.getInstance(tz)
        val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

        try {
            val isDaytime = if (data.tuluM >= 0 && data.maghribM >= 0) {
                nowMins in data.tuluM until data.maghribM
            } else {
                nowMins in 360 until 1080
            }
            val bmp = renderSunArcBitmap(slots, activeKey, nowMins, isNight, isDaytime, data.isElapsed, isRtl)
            views.setImageViewBitmap(R.id.sun_arc_canvas, bmp)
        } catch (_: Throwable) {}

        val cellIds = intArrayOf(
            R.id.arc_cell_0, R.id.arc_cell_1, R.id.arc_cell_2, R.id.arc_cell_3, R.id.arc_cell_4,
            R.id.arc_cell_5, R.id.arc_cell_6, R.id.arc_cell_7, R.id.arc_cell_8, R.id.arc_cell_9
        )
        val nameIds = intArrayOf(
            R.id.arc_name_0, R.id.arc_name_1, R.id.arc_name_2, R.id.arc_name_3, R.id.arc_name_4,
            R.id.arc_name_5, R.id.arc_name_6, R.id.arc_name_7, R.id.arc_name_8, R.id.arc_name_9
        )
        val timeIds = intArrayOf(
            R.id.arc_time_0, R.id.arc_time_1, R.id.arc_time_2, R.id.arc_time_3, R.id.arc_time_4,
            R.id.arc_time_5, R.id.arc_time_6, R.id.arc_time_7, R.id.arc_time_8, R.id.arc_time_9
        )

        val targetIndices = if (isWorld) intArrayOf(0, 1, 2, 5, 6, 7) else intArrayOf(0, 1, 2, 3, 4, 5, 6, 7, 8, 9)
        for (i in 0..9) {
            views.setViewVisibility(cellIds[i], View.GONE)
        }
        slots.forEachIndexed { idx, slot ->
            if (idx < targetIndices.size) {
                val cellIdx = targetIndices[idx]
                views.setViewVisibility(cellIds[cellIdx], View.VISIBLE)
                views.setTextViewText(nameIds[cellIdx], ExtraWidgetL10n.shortTimingName(slot.labelKey, language))
                val cellTime = if (isWorld) slot.timeStr else stripPeriod(slot.timeStr)
                views.setTextViewText(timeIds[cellIdx], cellTime)

                val isActive = slot.key == activeKey
                if (isActive) {
                    views.setInt(cellIds[cellIdx], "setBackgroundResource", R.drawable.widget_cell_active)
                    views.setTextColor(nameIds[cellIdx], pillColor)
                    views.setTextColor(timeIds[cellIdx], pillColor)
                } else {
                    views.setInt(cellIds[cellIdx], "setBackgroundResource", R.drawable.widget_cell_bg)
                    val passed = slot.mins >= 0 && slot.mins < nowMins
                    views.setTextColor(nameIds[cellIdx], if (passed) textMuted else secondaryText(isNight))
                    views.setTextColor(timeIds[cellIdx], if (passed) textMuted else textPrimary)
                }
            }
        }

        setupLaunchIntent(context, views, R.id.widget_root_sun_arc)
        return views
    }

    private fun stripPeriod(timeStr: String): String {
        return timeStr.replace(" AM", "", ignoreCase = true)
            .replace(" PM", "", ignoreCase = true)
            .trim()
    }

    private fun renderSunArcBitmap(
        slots: List<ArcSlot>,
        activeKey: String,
        nowMins: Int,
        isNight: Boolean,
        isDaytime: Boolean,
        isElapsed: Boolean,
        isRtl: Boolean
    ): Bitmap {
        // Crisp HD resolution: 720 x 154 px (~443 KB ARGB_8888, sharp on all densities and safely below Binder limit)
        // Rendered with fitCenter in XML so curves, sun, and crescent moon are never stretched.
        val w = 720
        val h = 154
        val logicalW = 840f
        val logicalH = 180f
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        canvas.scale(w / logicalW, h / logicalH)

        val padX = 44f
        val spanX = logicalW - 2f * padX
        val baseY = logicalH - 20f
        val peakH = logicalH - 50f

        fun pt(t: Float): Pair<Float, Float> {
            val clamped = t.coerceIn(0f, 1f)
            val x = if (isRtl) logicalW - (padX + clamped * spanX) else padX + clamped * spanX
            val y = baseY - (sin(clamped * PI).toFloat() * peakH)
            return Pair(x, y)
        }

        val firstM = slots.firstOrNull { it.mins >= 0 }?.mins ?: 300
        val lastM = slots.lastOrNull { it.mins >= 0 }?.mins ?: 1200
        val totalSpan = (lastM - firstM).coerceAtLeast(60)

        // Place each prayer dot proportionally by its real time, with a small minimum
        // separation so tight pairs (e.g. Subah +6m Fajar) never overlap on the arc.
        val count = slots.size
        val dotT = FloatArray(count) { idx ->
            val m = slots[idx].mins
            if (m >= 0) ((m - firstM).toFloat() / totalSpan.toFloat()).coerceIn(0f, 1f)
            else if (count > 1) idx.toFloat() / (count - 1).toFloat() else 0.5f
        }
        val minGap = 0.024f
        for (i in 1 until count) {
            if (dotT[i] < dotT[i - 1] + minGap) {
                dotT[i] = (dotT[i - 1] + minGap).coerceAtMost(1f)
            }
        }
        if (count > 1 && dotT[count - 1] > 1f) dotT[count - 1] = 1f
        for (i in count - 2 downTo 0) {
            if (dotT[i] > dotT[i + 1] - minGap) {
                dotT[i] = (dotT[i + 1] - minGap).coerceAtLeast(0f)
            }
        }

        // Piecewise-linearly map nowMins through the exact dot positions so the
        // sun/moon orb sits directly on each prayer dot when that prayer arrives.
        val validIndices = slots.indices.filter { slots[it].mins >= 0 }
        val progressT = when {
            validIndices.size < 2 -> ((nowMins - firstM).toFloat() / totalSpan.toFloat()).coerceIn(0f, 1f)
            nowMins <= slots[validIndices.first()].mins -> dotT[validIndices.first()]
            nowMins >= slots[validIndices.last()].mins -> dotT[validIndices.last()]
            else -> {
                var mapped = ((nowMins - firstM).toFloat() / totalSpan.toFloat()).coerceIn(0f, 1f)
                for (k in 0 until validIndices.size - 1) {
                    val i0 = validIndices[k]
                    val i1 = validIndices[k + 1]
                    val m0 = slots[i0].mins
                    val m1 = slots[i1].mins
                    if (nowMins in m0..m1) {
                        val frac = if (m1 > m0) (nowMins - m0).toFloat() / (m1 - m0).toFloat() else 0f
                        mapped = dotT[i0] + frac * (dotT[i1] - dotT[i0])
                        break
                    }
                }
                mapped.coerceIn(0f, 1f)
            }
        }

        val trackPath = Path()
        val elapsedPath = Path()
        val areaPath = Path()
        val steps = 96
        val startX = pt(0f).first
        var lastEx = startX
        for (i in 0..steps) {
            val t = i.toFloat() / steps
            val (x, y) = pt(t)
            if (i == 0) trackPath.moveTo(x, y) else trackPath.lineTo(x, y)
            if (t <= progressT) {
                if (i == 0) {
                    elapsedPath.moveTo(x, y)
                    areaPath.moveTo(x, y)
                } else {
                    elapsedPath.lineTo(x, y)
                    areaPath.lineTo(x, y)
                }
                lastEx = x
            }
        }
        val (endX, endY) = pt(progressT)
        if (progressT > 0f) {
            elapsedPath.lineTo(endX, endY)
            areaPath.lineTo(endX, endY)
            lastEx = endX
        }
        areaPath.lineTo(lastEx, baseY)
        areaPath.lineTo(startX, baseY)
        areaPath.close()

        // 0) Subtle twinkling stars in upper sky during nighttime (Maghrib -> Sunrise)
        if (!isDaytime) {
            val starPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = if (isNight) 0xBBFFFFFF.toInt() else 0x884F46E5.toInt()
                style = Paint.Style.FILL
            }
            val stars = arrayOf(
                floatArrayOf(110f, 34f, 3.0f),
                floatArrayOf(190f, 22f, 2.2f),
                floatArrayOf(285f, 30f, 2.8f),
                floatArrayOf(555f, 26f, 2.6f),
                floatArrayOf(650f, 38f, 3.2f),
                floatArrayOf(730f, 24f, 2.2f)
            )
            for (st in stars) {
                canvas.drawCircle(st[0], st[1], st[2], starPaint)
            }
        }

        // 1) Soft gradient area glow underneath elapsed curve (Warm Day vs Indigo Night)
        val areaColors = if (isDaytime) {
            intArrayOf(
                if (isNight) 0x4DF59E0B else 0x38F59E0B,
                if (isNight) 0x1E10B981 else 0x1610B981,
                0x0010B981
            )
        } else {
            intArrayOf(
                if (isNight) 0x506366F1 else 0x3A6366F1,
                if (isNight) 0x2238BDF8 else 0x1838BDF8,
                0x0038BDF8
            )
        }
        val areaPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
            shader = LinearGradient(
                0f, baseY - peakH, 0f, baseY,
                areaColors,
                floatArrayOf(0f, 0.65f, 1f),
                Shader.TileMode.CLAMP
            )
        }
        canvas.drawPath(areaPath, areaPaint)

        // 2) Crisp dashed horizon line aligned with actual Sunrise (Tulu) & Sunset (Maghrib)
        val tuluIdx = slots.indexOfFirst { it.key == "tulu" && it.mins >= 0 }
        val maghribIdx = slots.indexOfFirst { it.key == "maghrib" && it.mins >= 0 }
        val horizonY = when {
            tuluIdx >= 0 && maghribIdx >= 0 -> (pt(dotT[tuluIdx]).second + pt(dotT[maghribIdx]).second) / 2f
            tuluIdx >= 0 -> pt(dotT[tuluIdx]).second
            maghribIdx >= 0 -> pt(dotT[maghribIdx]).second
            else -> baseY - (sin(0.18 * PI).toFloat() * peakH)
        }
        val horizonPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x38FFFFFF else 0x2E1A1A2E
            style = Paint.Style.STROKE
            strokeWidth = 2.2f
            pathEffect = DashPathEffect(floatArrayOf(10f, 9f), 0f)
        }
        canvas.drawLine(padX * 0.5f, horizonY, logicalW - padX * 0.5f, horizonY, horizonPaint)

        // 3) Full arc track
        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x2EFFFFFF else 0x241565C0
            style = Paint.Style.STROKE
            strokeWidth = 8.5f
            strokeCap = Paint.Cap.ROUND
        }
        canvas.drawPath(trackPath, trackPaint)

        // 4) Elapsed HD multi-stop gradient curve
        val arcColors = if (isDaytime) {
            intArrayOf(
                Color.parseColor("#38BDF8"),
                Color.parseColor("#FB923C"),
                Color.parseColor("#F59E0B"),
                Color.parseColor("#10B981"),
                Color.parseColor("#F97316")
            )
        } else {
            intArrayOf(
                Color.parseColor("#6366F1"),
                Color.parseColor("#38BDF8"),
                Color.parseColor("#818CF8"),
                Color.parseColor("#A78BFA")
            )
        }
        val gradStartX = if (isRtl) logicalW - padX else padX
        val gradEndX = if (isRtl) padX else logicalW - padX
        val elapsedPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 10f
            strokeCap = Paint.Cap.ROUND
            shader = LinearGradient(gradStartX, 0f, gradEndX, 0f, arcColors, null, Shader.TileMode.CLAMP)
        }
        canvas.drawPath(elapsedPath, elapsedPaint)

        // 5) Prayer dots along the arc + soft halo on active prayer
        val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        val haloPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isElapsed) 0x48F59E0B else 0x4810B981
            style = Paint.Style.FILL
        }
        val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = 3f
        }
        slots.forEachIndexed { idx, slot ->
            val (x, y) = pt(dotT[idx])
            val isActive = slot.key == activeKey
            if (isActive) {
                canvas.drawCircle(x, y, 18f, haloPaint)
            }
            dotPaint.color = slot.color
            dotPaint.alpha = if (isActive || (slot.mins in 0..nowMins)) 255 else 145
            val r = if (isActive) 9.8f else 6.8f
            canvas.drawCircle(x, y, r, dotPaint)
            if (isActive) {
                canvas.drawCircle(x, y, r, ringPaint)
            }
        }

        // 6) Dynamic Day Sun OR Night Crescent Moon at live progressT
        val (sx, sy) = pt(progressT)
        if (isDaytime) {
            val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = RadialGradient(
                    sx, sy, 34f,
                    intArrayOf(0xF0FDE047.toInt(), 0x70F59E0B, 0x00F59E0B),
                    floatArrayOf(0f, 0.45f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawCircle(sx, sy, 34f, glowPaint)

            val orbFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#FEF08A")
                style = Paint.Style.FILL
            }
            val orbStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#F59E0B")
                style = Paint.Style.STROKE
                strokeWidth = 3.2f
            }
            canvas.drawCircle(sx, sy, 12f, orbFill)
            canvas.drawCircle(sx, sy, 12f, orbStroke)
        } else {
            // Silver-blue moon aura + crisp vector crescent moon
            val moonGlow = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = RadialGradient(
                    sx, sy, 34f,
                    intArrayOf(0xD8BAE6FD.toInt(), 0x55818CF8, 0x00818CF8),
                    floatArrayOf(0f, 0.5f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawCircle(sx, sy, 34f, moonGlow)

            val moonOuter = Path().apply { addCircle(sx, sy, 13.5f, Path.Direction.CW) }
            val cutOffsetX = if (isRtl) -6.2f else 6.2f
            val moonCut = Path().apply { addCircle(sx + cutOffsetX, sy - 3.5f, 11.5f, Path.Direction.CW) }
            moonOuter.op(moonCut, Path.Op.DIFFERENCE)
            val moonPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#E0F2FE")
                style = Paint.Style.FILL
            }
            canvas.drawPath(moonOuter, moonPaint)
        }

        return bmp
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 2. INTERACTIVE 100-COUNT TASBEEH COUNTER WIDGET (2x2)
//    - Target = 100 (/ 100) for all Zikrs, instant tap-to-count (+1)
// ═════════════════════════════════════════════════════════════════════════════
class PrayerWidgetTasbeehProvider : PrayerWidgetProvider() {

    companion object {
        const val ACTION_INCREMENT = "pk.sukkur.salah.ACTION_TASBEEH_INCREMENT"
        const val ACTION_RESET = "pk.sukkur.salah.ACTION_TASBEEH_RESET"
        const val ACTION_CYCLE = "pk.sukkur.salah.ACTION_TASBEEH_CYCLE"
        private const val PREF_FILE = "sukkur_widget_tasbeeh"
        private const val KEY_COUNT = "count"
        private const val KEY_ZIKR_IDX = "zikr_idx"
        private const val TASBEEH_TARGET = 100
    }

    private data class ZikrItem(val names: Map<String, String>, val fallback: String) {
        fun label(language: String): String = names[language] ?: fallback
    }

    private val zikrs = listOf(
        ZikrItem(mapOf(
            "urdu" to "سبحان اللہ", "sindhi" to "سبحان الله", "arabic" to "سبحان الله", "persian" to "سبحان الله",
            "turkish" to "Sübhanallah", "french" to "SoubhanAllah", "hindi" to "सुब्हानल्लाह",
            "bengali" to "সুবহানাল্লাহ", "indonesian" to "Subhanallah"
        ), "SubhanAllah"),
        ZikrItem(mapOf(
            "urdu" to "الحمد للہ", "sindhi" to "الحمد لله", "arabic" to "الحمد لله", "persian" to "الحمد لله",
            "turkish" to "Elhamdülillah", "french" to "Alhamdulillah", "hindi" to "अल्हम्दुलिल्लाह",
            "bengali" to "আলহামদুলিল্লাহ", "indonesian" to "Alhamdulillah"
        ), "Alhamdulillah"),
        ZikrItem(mapOf(
            "urdu" to "اللہ اکبر", "sindhi" to "الله اڪبر", "arabic" to "الله أكبر", "persian" to "الله اکبر",
            "turkish" to "Allahu Ekber", "french" to "Allahu Akbar", "hindi" to "अल्लाहु अकबर",
            "bengali" to "আল্লাহু আকবার", "indonesian" to "Allahu Akbar"
        ), "Allahu Akbar"),
        ZikrItem(mapOf(
            "urdu" to "استغفر اللہ", "sindhi" to "استغفر الله", "arabic" to "أستغفر الله", "persian" to "استغفر الله",
            "turkish" to "Estağfirullah", "french" to "Astaghfirullah", "hindi" to "अस्तग़फिरुल्लाह",
            "bengali" to "আস্তাগফিরুল্লাহ", "indonesian" to "Astaghfirullah"
        ), "Astaghfirullah")
    )

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action
        if (action == ACTION_INCREMENT || action == ACTION_RESET || action == ACTION_CYCLE) {
            val appContext = context.applicationContext ?: context
            val pendingResult = goAsync()
            kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                try {
                    val prefs = appContext.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
                    var idx = prefs.getInt(KEY_ZIKR_IDX, 0).coerceIn(0, zikrs.lastIndex)
                    var count = prefs.getInt(KEY_COUNT, 0)

                    when (action) {
                        ACTION_INCREMENT -> count = if (count >= TASBEEH_TARGET) 1 else count + 1
                        ACTION_RESET -> count = 0
                        ACTION_CYCLE -> {
                            idx = (idx + 1) % zikrs.size
                            count = 0
                        }
                    }
                    prefs.edit().putInt(KEY_ZIKR_IDX, idx).putInt(KEY_COUNT, count).apply()

                    val appWidgetManager = AppWidgetManager.getInstance(appContext)
                    val comp = ComponentName(appContext, PrayerWidgetTasbeehProvider::class.java)
                    val ids = appWidgetManager.getAppWidgetIds(comp)
                    if (ids.isNotEmpty()) {
                        updateTasbeehDirect(appContext, appWidgetManager, ids)
                    }
                } catch (_: Exception) {
                } finally {
                    try { pendingResult.finish() } catch (_: Exception) {}
                }
            }
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        if (appWidgetIds.isEmpty()) return
        try {
            updateTasbeehDirect(context, appWidgetManager, appWidgetIds)
        } catch (_: Exception) {}
    }

    private fun updateTasbeehDirect(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val language = resolveLanguage(context)
        val isNight = isNightMode(context)
        val views = buildViews(context, PrayerData.empty(false), isNight, language)
        for (widgetId in appWidgetIds) {
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_tasbeeh_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_tasbeeh_rtl
            else -> R.layout.prayer_widget_tasbeeh
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val prefs = context.getSharedPreferences(PREF_FILE, Context.MODE_PRIVATE)
        val idx = prefs.getInt(KEY_ZIKR_IDX, 0).coerceIn(0, zikrs.lastIndex)
        val count = prefs.getInt(KEY_COUNT, 0).coerceIn(0, TASBEEH_TARGET)
        val zikr = zikrs[idx]

        views.setTextViewText(R.id.tasbeeh_zikr_btn, zikr.label(language))
        views.setTextViewText(R.id.tasbeeh_count, count.toString())
        views.setTextColor(R.id.tasbeeh_count, primaryText(isNight))
        views.setTextViewText(R.id.tasbeeh_target, "/ $TASBEEH_TARGET")
        views.setTextColor(R.id.tasbeeh_target, mutedText(isNight))
        views.setTextViewText(R.id.tasbeeh_hint, ExtraWidgetL10n.tasbeehHint(language))
        views.setTextColor(R.id.tasbeeh_hint, mutedText(isNight))
        views.setTextColor(R.id.tasbeeh_reset_btn, mutedText(isNight))

        try {
            views.setImageViewBitmap(R.id.tasbeeh_ring_img, renderRingBitmap(context, count, TASBEEH_TARGET, isNight))
        } catch (_: Exception) {}

        views.setOnClickPendingIntent(R.id.tasbeeh_tap_area, broadcastIntent(context, ACTION_INCREMENT, 7001))
        views.setOnClickPendingIntent(R.id.tasbeeh_reset_btn, broadcastIntent(context, ACTION_RESET, 7002))
        views.setOnClickPendingIntent(R.id.tasbeeh_zikr_btn, broadcastIntent(context, ACTION_CYCLE, 7003))
        return views
    }

    private fun broadcastIntent(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(context, PrayerWidgetTasbeehProvider::class.java).apply {
            this.action = action
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(context, reqCode, intent, flags)
    }

    private fun renderRingBitmap(context: Context, count: Int, target: Int, isNight: Boolean): Bitmap {
        // High-res up to 320x320 (~409 KB) for crisp edges on XXHDPI/XXXHDPI devices while staying safely below Binder limit
        val density = context.resources.displayMetrics.density.coerceIn(1.5f, 3.0f)
        val size = (108 * density).toInt().coerceIn(192, 320)
        val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val scale = size / 96f
        val stroke = 7.5f * scale
        val pad = stroke / 2f + 2f * scale
        val rect = RectF(pad, pad, size - pad, size - pad)

        val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (isNight) 0x26FFFFFF else 0x1E1565C0
            style = Paint.Style.STROKE
            strokeWidth = stroke
        }
        canvas.drawOval(rect, bgPaint)

        val sweep = (count.toFloat() / target.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f) * 360f
        if (sweep > 0f) {
            val fgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.parseColor("#10B981")
                style = Paint.Style.STROKE
                strokeWidth = stroke
                strokeCap = Paint.Cap.ROUND
            }
            canvas.drawArc(rect, -90f, sweep, false, fgPaint)
        }
        return bmp
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 3. SEHRI & IFTAR FASTING CARD WIDGET (4x2)
//    - Both Gregorian & Hijri dates
//    - Twin live minus countdowns below BOTH Sehri & Iftar
//    - Sukkur mode: Intiha e Sehar | World mode: 3 minutes before Fajr
// ═════════════════════════════════════════════════════════════════════════════
class PrayerWidgetSehriIftarProvider : PrayerWidgetProvider() {

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_sehri_iftar_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_sehri_iftar_rtl
            else -> R.layout.prayer_widget_sehri_iftar
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val is24 = resolveIs24(context)
        val city = ExtraWidgetL10n.cityLabel(context, language, isWorld)

        // Sehri end time: Intiha e Sehar in Sukkur mode; Fajar - 3 min in World mode
        val sehriM: Int = if (isWorld) {
            if (data.fajarM >= 0) (data.fajarM - 3 + 1440) % 1440 else -1
        } else {
            if (data.subahM >= 0) data.subahM else data.fajarM
        }
        val sehriDisplay: String = if (isWorld && sehriM >= 0) {
            formatMins(sehriM, is24)
        } else if (data.subah.isNotEmpty() && data.subah != "--:--") {
            data.subah
        } else {
            data.fajar
        }

        val maghribM = data.maghribM
        val cal = effectiveCalendar(context)
        val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

        // Continuous minus countdown for Sehri (counts down to Sehri end, resumes for next day after end)
        val sehriRemMins = if (sehriM >= 0) {
            val diff = sehriM - nowMins
            if (diff > 0) diff else (1440 + diff)
        } else -1

        // Continuous minus countdown for Iftar (counts down to Maghrib, resumes for next day after Maghrib)
        val iftarRemMins = if (maghribM >= 0) {
            val diff = maghribM - nowMins
            if (diff > 0) diff else (1440 + diff)
        } else -1

        views.setTextViewText(R.id.sehri_title, ExtraWidgetL10n.fastingTitle(language, city))
        views.setTextColor(R.id.sehri_title, primaryText(isNight))
        views.setTextViewText(R.id.sehri_dates, "${data.gregorian}${rtlDashSep(language)}${data.hijri}")
        views.setTextColor(R.id.sehri_dates, mutedText(isNight))

        views.setTextViewText(R.id.sehri_label, ExtraWidgetL10n.sehriLabel(language))
        views.setTextViewText(R.id.sehri_time, sehriDisplay)
        views.setTextColor(R.id.sehri_time, primaryText(isNight))
        views.setTextViewText(
            R.id.sehri_minus_time,
            if (sehriRemMins >= 0) ExtraWidgetL10n.formatMinusDur(sehriRemMins) else "--:--"
        )

        views.setTextViewText(R.id.iftar_label, ExtraWidgetL10n.iftarLabel(language))
        views.setTextViewText(R.id.iftar_time, data.maghrib)
        views.setTextColor(R.id.iftar_time, primaryText(isNight))
        views.setTextViewText(
            R.id.iftar_minus_time,
            if (iftarRemMins >= 0) ExtraWidgetL10n.formatMinusDur(iftarRemMins) else "--:--"
        )

        setupLaunchIntent(context, views, R.id.widget_root_sehri_iftar)
        return views
    }

    private fun formatMins(totalMins: Int, is24: Boolean): String {
        val m = ((totalMins % 1440) + 1440) % 1440
        val h24 = m / 60
        val min = m % 60
        if (is24) {
            return "${h24.toString().padStart(2, '0')}:${min.toString().padStart(2, '0')}"
        }
        val period = if (h24 >= 12) "PM" else "AM"
        val h12 = if (h24 % 12 == 0) 12 else h24 % 12
        return "$h12:${min.toString().padStart(2, '0')} $period"
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 4. TRANSPARENT MINIMAL CLOCK + SALAH WIDGET (4x2)
// ═════════════════════════════════════════════════════════════════════════════
class PrayerWidgetMinimalClockProvider : PrayerWidgetProvider() {

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_minimal_clock_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_minimal_clock_rtl
            else -> R.layout.prayer_widget_minimal_clock
        }
        val views = RemoteViews(context.packageName, layoutRes)
        applyClockTimeZone(views, resolveEffectiveTimeZone(context), R.id.minimal_clock_time, R.id.minimal_clock_ampm)
        views.setTextViewText(R.id.minimal_dates, "${data.gregorian}${rtlDashSep(language)}${data.hijri}")
        val pName = translatePrayerName(data.stateName, language)
        views.setTextViewText(R.id.minimal_prayer_info, "$pName ${ltrTime(data.prayerTime)}")

        val cdColor = if (data.isElapsed) Color.parseColor("#FCD34D") else Color.parseColor("#6EE7B7")
        views.setTextColor(R.id.minimal_countdown, cdColor)
        bindChronometer(context, views, R.id.minimal_countdown, data.activeMins, data.isElapsed, language)

        setupLaunchIntent(context, views, R.id.widget_root_minimal_clock)
        return views
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 5. NEW: MASJID JAMA'AT ALL 6 PRAYERS WIDGET (4x3)
//    - Fajr, Zuhar, Asr, Maghrib, Isha, Jummah + both dates + minus countdown
//    - Uses selected city's masjid (Sukkur / Karachi); falls back to city prayer
//      timings in World cities without a masjid directory
// ═════════════════════════════════════════════════════════════════════════════
object JamaatWidgetCycler {
    const val ACTION_CYCLE_MASJID = "pk.sukkur.salah.ACTION_CYCLE_MASJID"

    fun cycleCount(context: Context): Int {
        return try {
            val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
            val raw = widgetData.getString("jamaat_cycle_list", null) ?: return 0
            org.json.JSONArray(raw).length()
        } catch (_: Throwable) {
            0
        }
    }

    fun cycleBroadcastIntent(context: Context, receiverClass: Class<*>, reqCode: Int): PendingIntent {
        val intent = Intent(context, receiverClass).apply {
            action = ACTION_CYCLE_MASJID
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(context, reqCode, intent, flags)
    }

    fun handleCycle(context: Context) {
        try {
            val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
            val raw = widgetData.getString("jamaat_cycle_list", null) ?: return
            val arr = org.json.JSONArray(raw)
            if (arr.length() < 2) return

            val currentId = widgetData.getString("jamaat_masjid_id", "") ?: ""
            var curIdx = -1
            for (i in 0 until arr.length()) {
                if (arr.optJSONObject(i)?.optString("id", "") == currentId) {
                    curIdx = i
                    break
                }
            }
            val nextObj = arr.optJSONObject((curIdx + 1) % arr.length()) ?: return
            val nextId = nextObj.optString("id", "")
            val nextName = nextObj.optString("name", "")
            if (nextId.isEmpty()) return

            widgetData.edit()
                .putBoolean("jamaat_has_masjid", true)
                .putString("jamaat_masjid_id", nextId)
                .putString("jamaat_masjid_name", nextName)
                .putString("jamaat_fajr", nextObj.optString("fajr", "06:15 AM"))
                .putString("jamaat_zuhar", nextObj.optString("zuhar", "01:15 PM"))
                .putString("jamaat_asar", nextObj.optString("asar", "04:30 PM"))
                .putString("jamaat_maghrib", nextObj.optString("maghrib", "Sunset"))
                .putString("jamaat_isha", nextObj.optString("isha", "07:15 PM"))
                .putString("jamaat_jummah", nextObj.optString("jummah", "01:15 PM"))
                .apply()

            // Keep FlutterSharedPreferences in sync with the widget selection
            val activeCity = widgetData.getString("jamaat_active_city", "") ?: ""
            if (activeCity.isNotEmpty()) {
                val flutterPrefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                flutterPrefs.edit()
                    .putString("flutter.widget_selected_masjid_${activeCity.lowercase()}", nextId)
                    .apply()
            }

            // Immediately redraw both Masjid Jama'at widgets
            val appWidgetManager = android.appwidget.AppWidgetManager.getInstance(context)
            val allIds = appWidgetManager.getAppWidgetIds(
                android.content.ComponentName(context, PrayerWidgetJamaatAllProvider::class.java)
            )
            if (allIds.isNotEmpty()) {
                PrayerWidgetJamaatAllProvider().onUpdate(context, appWidgetManager, allIds)
            }
            val dockIds = appWidgetManager.getAppWidgetIds(
                android.content.ComponentName(context, PrayerWidgetJamaatDockProvider::class.java)
            )
            if (dockIds.isNotEmpty()) {
                PrayerWidgetJamaatDockProvider().onUpdate(context, appWidgetManager, dockIds)
            }
        } catch (t: Throwable) {
            android.util.Log.e("JamaatWidgetCycler", "Failed to cycle masjid: $t")
        }
    }
}

class PrayerWidgetJamaatAllProvider : PrayerWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == JamaatWidgetCycler.ACTION_CYCLE_MASJID) {
            val appContext = context.applicationContext ?: context
            val pendingResult = goAsync()
            kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                try {
                    JamaatWidgetCycler.handleCycle(appContext)
                } finally {
                    try { pendingResult.finish() } catch (_: Exception) {}
                }
            }
            return
        }
        super.onReceive(context, intent)
    }

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_jamaat_all_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_jamaat_all_rtl
            else -> R.layout.prayer_widget_jamaat_all
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
        val hasMasjid = widgetData.getBoolean("jamaat_has_masjid", !isWorld)
        val is24 = resolveIs24(context)
        val emerald = Color.parseColor("#10B981")
        val amber = Color.parseColor("#D97706")
        val textPrimary = primaryText(isNight)
        val textMuted = mutedText(isNight)

        val cal = effectiveCalendar(context)
        val isFriday = cal.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
        val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)

        val fajrStr: String
        val zuharStr: String
        val asrStr: String
        val maghribStr: String
        val ishaStr: String
        val jummahStr: String
        val fajrM: Int
        val zuharM: Int
        val asrM: Int
        val maghribM: Int
        val ishaM: Int
        val jummahM: Int

        if (hasMasjid) {
            val masjidName = widgetData.getString("jamaat_masjid_name", null) ?: "Masjid Babul Islam"
            views.setTextViewText(R.id.jamaat_all_masjid, "🕌 $masjidName ▾")
            val rFajr = widgetData.getString("jamaat_fajr", null) ?: "06:15 AM"
            val rZuhar = widgetData.getString("jamaat_zuhar", null) ?: "01:15 PM"
            val rAsr = widgetData.getString("jamaat_asar", null) ?: "04:30 PM"
            val rMaghrib = widgetData.getString("jamaat_maghrib", null) ?: "Sunset"
            val rIsha = widgetData.getString("jamaat_isha", null) ?: "07:15 PM"
            val rJummah = widgetData.getString("jamaat_jummah", null) ?: "01:15 PM"

            val maghribIsSunset = rMaghrib.equals("Sunset", ignoreCase = true) || rMaghrib.isBlank()
            fajrStr = fmt(rFajr, false, is24)
            zuharStr = fmt(rZuhar, true, is24)
            asrStr = fmt(rAsr, true, is24)
            maghribStr = if (maghribIsSunset) data.maghrib else fmt(rMaghrib, true, is24)
            ishaStr = fmt(rIsha, true, is24)
            jummahStr = fmt(rJummah, true, is24)

            fajrM = toMins(rFajr, false)
            zuharM = toMins(rZuhar, true)
            asrM = toMins(rAsr, true)
            maghribM = if (maghribIsSunset) data.maghribM else toMins(rMaghrib, true)
            ishaM = toMins(rIsha, true)
            jummahM = toMins(rJummah, true)
        } else {
            val city = ExtraWidgetL10n.cityLabel(context, language, isWorld = true)
            views.setTextViewText(R.id.jamaat_all_masjid, "📍 $city")
            fajrStr = data.fajar
            zuharStr = data.zuhar
            asrStr = data.asr
            maghribStr = data.maghrib
            ishaStr = data.isha
            jummahStr = data.zuhar

            fajrM = data.fajarM
            zuharM = data.zuharM
            asrM = data.asrM
            maghribM = data.maghribM
            ishaM = data.ishaM
            jummahM = data.zuharM
        }

        views.setTextViewText(R.id.jamaat_all_dates, "${data.gregorian}${rtlDashSep(language)}${data.hijri}")
        views.setTextColor(R.id.jamaat_all_dates, textMuted)

        // Determine upcoming prayer among today's 5 (Jummah replaces Zuhar on Friday)
        val schedule = listOf(
            Pair("fajr", fajrM),
            Pair(if (isFriday) "jummah" else "zuhar", if (isFriday) jummahM else zuharM),
            Pair("asr", asrM),
            Pair("maghrib", maghribM),
            Pair("isha", ishaM)
        ).filter { it.second >= 0 }.sortedBy { it.second }

        val next = schedule.firstOrNull { it.second > nowMins } ?: schedule.firstOrNull()
        val nextKey = next?.first ?: "fajr"
        val diffMins = if (next != null) {
            val d = next.second - nowMins
            if (d > 0) d else (1440 + d)
        } else 0
        val nextLabel = if (nextKey == "jummah") ExtraWidgetL10n.jummahWord(language)
        else ExtraWidgetL10n.shortTimingName(if (nextKey == "asr") "asr_world" else if (nextKey == "fajr") "fajar" else nextKey, language)
        views.setTextViewText(R.id.jamaat_all_countdown, "$nextLabel ${ltrTime(ExtraWidgetL10n.formatMinusDur(diffMins))}")

        // Set 6 labels & times
        views.setTextViewText(R.id.j6_name_fajr, ExtraWidgetL10n.shortTimingName("fajar", language))
        views.setTextViewText(R.id.j6_time_fajr, fajrStr)
        views.setTextViewText(R.id.j6_name_zuhar, ExtraWidgetL10n.shortTimingName("zuhar", language))
        views.setTextViewText(R.id.j6_time_zuhar, zuharStr)
        views.setTextViewText(R.id.j6_name_asr, ExtraWidgetL10n.shortTimingName("asr_world", language))
        views.setTextViewText(R.id.j6_time_asr, asrStr)
        views.setTextViewText(R.id.j6_name_maghrib, ExtraWidgetL10n.shortTimingName("maghrib", language))
        views.setTextViewText(R.id.j6_time_maghrib, maghribStr)
        views.setTextViewText(R.id.j6_name_isha, ExtraWidgetL10n.shortTimingName("isha", language))
        views.setTextViewText(R.id.j6_time_isha, ishaStr)
        views.setTextViewText(R.id.j6_name_jummah, ExtraWidgetL10n.jummahWord(language))
        views.setTextViewText(R.id.j6_time_jummah, jummahStr)

        // Style all 6 cells (upcoming highlighted in emerald; Jummah styled warm amber when not active)
        val cells = listOf(
            Triple("fajr", R.id.j6_cell_fajr, Pair(R.id.j6_name_fajr, R.id.j6_time_fajr)),
            Triple("zuhar", R.id.j6_cell_zuhar, Pair(R.id.j6_name_zuhar, R.id.j6_time_zuhar)),
            Triple("asr", R.id.j6_cell_asr, Pair(R.id.j6_name_asr, R.id.j6_time_asr)),
            Triple("maghrib", R.id.j6_cell_maghrib, Pair(R.id.j6_name_maghrib, R.id.j6_time_maghrib)),
            Triple("isha", R.id.j6_cell_isha, Pair(R.id.j6_name_isha, R.id.j6_time_isha)),
            Triple("jummah", R.id.j6_cell_jummah, Pair(R.id.j6_name_jummah, R.id.j6_time_jummah))
        )
        for ((key, cellId, ids) in cells) {
            val (nameId, timeId) = ids
            when {
                key == nextKey -> {
                    views.setInt(cellId, "setBackgroundResource", R.drawable.widget_cell_active)
                    views.setTextColor(nameId, emerald)
                    views.setTextColor(timeId, emerald)
                }
                key == "jummah" -> {
                    views.setInt(cellId, "setBackgroundResource", R.drawable.widget_iftar_card)
                    views.setTextColor(nameId, amber)
                    views.setTextColor(timeId, textPrimary)
                }
                else -> {
                    views.setInt(cellId, "setBackgroundResource", R.drawable.widget_cell_bg)
                    views.setTextColor(nameId, textMuted)
                    views.setTextColor(timeId, textPrimary)
                }
            }
        }

        val targetAction = if (hasMasjid) "jamaat" else "today"
        views.setOnClickPendingIntent(R.id.widget_root_jamaat_all, shortcutIntent(context, targetAction, 8101))
        if (hasMasjid) {
            views.setOnClickPendingIntent(R.id.jamaat_all_header, shortcutIntent(context, "jamaat_picker", 8102))
            views.setOnClickPendingIntent(R.id.jamaat_all_masjid, shortcutIntent(context, "jamaat_picker", 8102))
            if (JamaatWidgetCycler.cycleCount(context) >= 2) {
                views.setViewVisibility(R.id.jamaat_all_cycle_btn, View.VISIBLE)
                views.setOnClickPendingIntent(
                    R.id.jamaat_all_cycle_btn,
                    JamaatWidgetCycler.cycleBroadcastIntent(context, PrayerWidgetJamaatAllProvider::class.java, 8103)
                )
            } else {
                views.setViewVisibility(R.id.jamaat_all_cycle_btn, View.GONE)
            }
        } else {
            views.setViewVisibility(R.id.jamaat_all_cycle_btn, View.GONE)
        }
        return views
    }

    private fun shortcutIntent(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("sukkursalah://shortcut?action=$action")).apply {
            setClassName(context.packageName, "pk.sukkur.salah.MainActivity")
            putExtra("shortcut_action", action)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, reqCode, intent, flags)
    }
}

// ═════════════════════════════════════════════════════════════════════════════
// 6. MASJID JAMA'AT + COMPACT QUICK TOOLS DOCK WIDGET (4x2)
//    - Both Gregorian & Hijri dates
//    - Uses selected city's masjid (Sukkur / Karachi); city prayer in World mode
//    - Compact vertical 44dp Quick Tools dock (Qibla, Quran, Tasbeeh, Munajat)
// ═════════════════════════════════════════════════════════════════════════════
class PrayerWidgetJamaatDockProvider : PrayerWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == JamaatWidgetCycler.ACTION_CYCLE_MASJID) {
            val appContext = context.applicationContext ?: context
            val pendingResult = goAsync()
            kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
                try {
                    JamaatWidgetCycler.handleCycle(appContext)
                } finally {
                    try { pendingResult.finish() } catch (_: Exception) {}
                }
            }
            return
        }
        super.onReceive(context, intent)
    }

    override fun buildViews(
        context: Context,
        data: PrayerData,
        isNight: Boolean,
        language: String
    ): RemoteViews {
        val layoutRes = when {
            language == "urdu" -> R.layout.prayer_widget_jamaat_dock_urdu
            isRtlLanguage(language) -> R.layout.prayer_widget_jamaat_dock_rtl
            else -> R.layout.prayer_widget_jamaat_dock
        }
        val views = RemoteViews(context.packageName, layoutRes)
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val isWorld = prefs.getString("flutter.location_mode", "sukkur") == "world"
        val widgetData = es.antonborri.home_widget.HomeWidgetPlugin.getData(context)
        val hasMasjid = widgetData.getBoolean("jamaat_has_masjid", !isWorld)

        views.setTextViewText(R.id.jamaat_dock_dates, "${data.gregorian}${rtlDashSep(language)}${data.hijri}")
        views.setTextColor(R.id.jamaat_dock_dates, mutedText(isNight))

        if (!hasMasjid) {
            val city = resolveCityLabel(context, language, isWorld = true)
            val pName = translatePrayerName(data.stateName, language)
            val emerald = Color.parseColor("#10B981")
            val amber = Color.parseColor("#F59E0B")
            val pillBg = if (data.isElapsed) R.drawable.widget_pill_amber else R.drawable.widget_pill_emerald
            val pillCol = if (data.isElapsed) amber else emerald
            views.setTextViewText(R.id.jamaat_masjid_name, "📍 $city")
            views.setTextViewText(R.id.jamaat_next_line, "$pName${rtlDashSep(language)}${ltrTime(data.prayerTime)}")
            views.setTextColor(R.id.jamaat_next_line, primaryText(isNight))
            val shortCd = data.countdown.let {
                val parts = it.split(":")
                if (parts.size >= 2) "${parts[0]}:${parts[1]}" else it
            }
            views.setInt(R.id.jamaat_countdown_pill, "setBackgroundResource", pillBg)
            views.setTextColor(R.id.jamaat_countdown_pill, pillCol)
            views.setTextViewText(R.id.jamaat_countdown_pill, shortCd)
            views.setViewVisibility(R.id.jamaat_dock_cycle_btn, View.GONE)
            views.setOnClickPendingIntent(R.id.jamaat_header_row, shortcutIntent(context, "today", 8001))
        } else {
            val masjidName = widgetData.getString("jamaat_masjid_name", null) ?: "Masjid Babul Islam"
            val jFajr = widgetData.getString("jamaat_fajr", null) ?: "06:15 AM"
            val jZuhar = widgetData.getString("jamaat_zuhar", null) ?: "01:15 PM"
            val jAsar = widgetData.getString("jamaat_asar", null) ?: "04:30 PM"
            val jMaghrib = widgetData.getString("jamaat_maghrib", null) ?: data.maghrib
            val jIsha = widgetData.getString("jamaat_isha", null) ?: "07:15 PM"
            val jJummah = widgetData.getString("jamaat_jummah", null) ?: "01:15 PM"

            val cal = effectiveCalendar(context)
            val isFriday = cal.get(Calendar.DAY_OF_WEEK) == Calendar.FRIDAY
            val nowMins = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
            val is24 = resolveIs24(context)

            val maghribResolved = if (jMaghrib.equals("Sunset", ignoreCase = true) || jMaghrib.isBlank()) {
                data.maghrib
            } else jMaghrib

            val schedule = listOf(
                Triple("Fajar",   jFajr,           toMins(jFajr, false)),
                Triple(if (isFriday) "Jummah" else "Zuhar", if (isFriday) jJummah else jZuhar, toMins(if (isFriday) jJummah else jZuhar, true)),
                Triple("Asr",     jAsar,           toMins(jAsar, true)),
                Triple("Maghrib", maghribResolved, if (jMaghrib.equals("Sunset", ignoreCase = true)) data.maghribM else toMins(maghribResolved, true)),
                Triple("Isha",    jIsha,           toMins(jIsha, true))
            ).filter { it.third >= 0 }.sortedBy { it.third }

            val next = schedule.firstOrNull { it.third > nowMins } ?: schedule.firstOrNull()
            val nextName = if (next != null) {
                if (next.first == "Jummah") ExtraWidgetL10n.jummahWord(language)
                else translatePrayerName(next.first, language)
            } else translatePrayerName(data.stateName, language)

            val nextTimeStr = if (next != null) fmt(next.second, next.first != "Fajar", is24) else data.prayerTime
            val jamaatWord = ExtraWidgetL10n.jamaatWord(language)

            val diffMins = if (next != null) {
                val d = next.third - nowMins
                if (d > 0) d else (1440 + d)
            } else 0
            val h = diffMins / 60
            val m = diffMins % 60
            val cdText = "−${h.toString().padStart(2, '0')}:${m.toString().padStart(2, '0')}"

            views.setTextViewText(R.id.jamaat_masjid_name, "🕌 $masjidName ▾")
            views.setTextViewText(R.id.jamaat_next_line, "$nextName $jamaatWord${rtlDashSep(language)}${ltrTime(nextTimeStr)}")
            views.setTextColor(R.id.jamaat_next_line, primaryText(isNight))
            views.setTextViewText(R.id.jamaat_countdown_pill, cdText)
            views.setOnClickPendingIntent(R.id.jamaat_header_row, shortcutIntent(context, "jamaat_picker", 8006))
            views.setOnClickPendingIntent(R.id.jamaat_masjid_name, shortcutIntent(context, "jamaat_picker", 8006))
            if (JamaatWidgetCycler.cycleCount(context) >= 2) {
                views.setViewVisibility(R.id.jamaat_dock_cycle_btn, View.VISIBLE)
                views.setOnClickPendingIntent(
                    R.id.jamaat_dock_cycle_btn,
                    JamaatWidgetCycler.cycleBroadcastIntent(context, PrayerWidgetJamaatDockProvider::class.java, 8007)
                )
            } else {
                views.setViewVisibility(R.id.jamaat_dock_cycle_btn, View.GONE)
            }
        }

        views.setTextViewText(R.id.dock_lbl_qibla, ExtraWidgetL10n.dockLabel("qibla", language))
        views.setTextViewText(R.id.dock_lbl_quran, ExtraWidgetL10n.dockLabel("quran", language))
        views.setTextViewText(R.id.dock_lbl_tasbeeh, ExtraWidgetL10n.dockLabel("tasbeeh", language))
        views.setTextViewText(R.id.dock_lbl_munajat, ExtraWidgetL10n.dockLabel("munajat", language))

        val lblColor = primaryText(isNight)
        views.setTextColor(R.id.dock_lbl_qibla, lblColor)
        views.setTextColor(R.id.dock_lbl_quran, lblColor)
        views.setTextColor(R.id.dock_lbl_tasbeeh, lblColor)
        views.setTextColor(R.id.dock_lbl_munajat, lblColor)

        views.setOnClickPendingIntent(R.id.dock_btn_qibla, shortcutIntent(context, "qibla", 8002))
        views.setOnClickPendingIntent(R.id.dock_btn_quran, shortcutIntent(context, "quran", 8003))
        views.setOnClickPendingIntent(R.id.dock_btn_tasbeeh, shortcutIntent(context, "tasbeeh", 8004))
        views.setOnClickPendingIntent(R.id.dock_btn_munajat, shortcutIntent(context, "munajat", 8005))
        return views
    }

    private fun shortcutIntent(context: Context, action: String, reqCode: Int): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse("sukkursalah://shortcut?action=$action")).apply {
            setClassName(context.packageName, "pk.sukkur.salah.MainActivity")
            putExtra("shortcut_action", action)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, reqCode, intent, flags)
    }
}
