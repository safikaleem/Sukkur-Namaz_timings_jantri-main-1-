import 'package:flutter/material.dart';
import 'package:adhan/adhan.dart';
import 'package:intl/intl.dart';
import '../data/timings_data.dart';
import '../models/namaz_timing.dart';
import '../services/jamaat_times_service.dart';
import '../services/city_search.dart';
import '../providers/settings_provider.dart';
import '../utils/world_location.dart';
import '../data/hijri_events_data.dart';
import '../data/quran_data.dart';
import '../data/ahmiyat_ramzan_data.dart';
import '../utils/hijri_converter.dart';
import '../l10n/world_translations.dart';
import '../l10n/world_translations_extra.dart';

/// Enum representing the kind of response returned by the offline assistant.
enum AssistantResultType {
  sukkurJantri,
  masjidDetail,
  masjidList,
  worldCity,
  appNavigation,
  appFeatureGuide,
  quranSurah,
  quranParah,
  hijriEvent,
  countdown,
  help,
}

/// A structured result returned by the offline assistant.
class AssistantResult {
  final AssistantResultType type;
  final String title;
  final String subtitle;
  final String conversationalReply;
  final String? badgeText;
  final String? highlightedPrayer;
  final String? highlightedTime;
  final Map<String, String>? timingsMap;
  final List<JamaatMasjidInfo>? masjids;
  final JamaatMasjidInfo? singleMasjid;
  final JamaatTiming? singleMasjidTiming;
  final DayTiming? dayTiming;
  final String? actionLabel;
  final int? targetTabIndex;
  final String? routeName;
  final String? note;
  final String? lastUpdated;
  final IconData icon;
  final int? quranSurahNumber;
  final int? quranParahNumber;
  final int? bookPageNumber;
  final String? bookTitle;

  const AssistantResult({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.conversationalReply,
    this.badgeText,
    this.highlightedPrayer,
    this.highlightedTime,
    this.timingsMap,
    this.masjids,
    this.singleMasjid,
    this.singleMasjidTiming,
    this.dayTiming,
    this.actionLabel,
    this.targetTabIndex,
    this.routeName,
    this.note,
    this.lastUpdated,
    this.icon = Icons.auto_awesome,
    this.quranSurahNumber,
    this.quranParahNumber,
    this.bookPageNumber,
    this.bookTitle,
  });
}

/// Offline Assistant Service that understands natural queries across 10 languages:
/// Urdu, Sindhi, English, Arabic, Persian, Bengali, Hindi, Turkish, French, Indonesian,
/// and Roman Urdu / Roman Sindhi.
class OfflineAssistantService {
  OfflineAssistantService._();
  static final OfflineAssistantService instance = OfflineAssistantService._();

  // ── PRAYER KEYWORDS (10 LANGUAGES + ROMAN URDU/SINDHI) ───────────────────
  static const Map<String, List<String>> _prayerKeywords = {
    'sehri': [
      'intiha e sehar', 'intiha-e-sehar', 'intihae sehar', 'intiha sehar',
      'subah sadiq', 'subahsadiq', 'subhsadiq', 'subah saadiq',
      'sehri', 'sehar', 'sehari', 'suhoor', 'imsak', 'sahur',
      'انتہائے سحر', 'انتہاء سحر', 'صبح صادق', 'سحر', 'سحری', 'الإمساك', 'امساک',
      'সেহরি', 'सेहरी',
    ],
    'fajr': [
      'fajr', 'fajar', 'fajir', 'fazer', 'aube',
      'فجر', 'الفجر', 'ফজর', 'फ़ज्र', 'sabah', 'subuh',
    ],
    'sunrise': [
      'sunrise', 'tulu', 'tulu aftab', 'tulu-e-aftab', 'tulu e aftab', 'suraj',
      'طلوع', 'طلوع آفتاب', 'الشروق', 'طلوع خورشید',
      'সূর্যোদয়', 'सूर्योदय', 'güneş', 'terbit', 'lever'
    ],
    'ishraq': [
      'ishraq', 'ishrak', 'اشراق', 'الإشراق', 'ইশরাক', 'इशराक', 'israk'
    ],
    'zawal': [
      'zawal', 'zawal aftab', 'chasht', 'dhuhr awwal',
      'زوال', 'زوال آفتاب', 'چاشت', 'الزوال', 'زوائد', 'যাওয়াল', 'ज़वाल'
    ],
    'zuhr': [
      'zuhr', 'zuhar', 'zohar', 'dhuhr', 'duhr', 'noon', 'dopahar',
      'ظہر', 'منجهند', 'الظهر', 'ظهر',
      'যোহর', 'ज़ुहर', 'öğle', 'dzuhur', 'midi'
    ],
    'asr': [
      'asr', 'asar', 'aser', 'asr hanafi', 'misl e awwal', 'misl awwal',
      'عصر', 'ٽپھري', 'عصر حنفی', 'مثل اول', 'العصر',
      'আসর', 'अस्र', 'ikindi', 'ashar', 'après-midi'
    ],
    'maghrib': [
      'maghrib', 'maghreb', 'sunset', 'iftar', 'aftari', 'iftari', 'magrib',
      'مغرب', 'نماشام', 'افطار', 'افطاری', 'غروب آفتاب', 'المغرب', 'الإفطار',
      'মাগরিব', 'ইফতার', 'मगरिब', 'इफ्तार', 'akşam', 'iftar', 'coucher'
    ],
    'isha': [
      'isha', 'eshan', 'ishaa', 'esha', 'eesha',
      'عشاء', 'عشا', 'سمهڻي', 'العشاء',
      'এশা', 'इशा', 'yatsı', 'isya', 'nuit'
    ],
    'jummah': [
      'jummah', 'juma', 'jumaah', 'friday', 'juma namaz',
      'جمعہ', 'جمعو', 'الجمعة', 'جمعه',
      'জুমুআ', 'जुما', 'cuma', 'jumat', 'vendredi'
    ],
    'tahajjud': [
      'tahajjud', 'tahajud', 'night prayer',
      'تہجد', 'تهجد', 'التهجد', 'তাহাজ্জুদ', 'तहज्जुद', 'teheccüd'
    ],
  };

  // Fast Pakistani & world cities coordinates cache
  static const Map<String, List<dynamic>> _quickCities = {
    'karachi': [24.8607, 67.0011, 'Karachi', 'Pakistan'],
    'کراچی': [24.8607, 67.0011, 'Karachi', 'Pakistan'],
    'lahore': [31.5204, 74.3587, 'Lahore', 'Pakistan'],
    'لاہور': [31.5204, 74.3587, 'Lahore', 'Pakistan'],
    'islamabad': [33.6844, 73.0479, 'Islamabad', 'Pakistan'],
    'اسلام آباد': [33.6844, 73.0479, 'Islamabad', 'Pakistan'],
    'rawalpindi': [33.5651, 73.0169, 'Rawalpindi', 'Pakistan'],
    'راولپنڈی': [33.5651, 73.0169, 'Rawalpindi', 'Pakistan'],
    'peshawar': [34.0151, 71.5249, 'Peshawar', 'Pakistan'],
    'پشاور': [34.0151, 71.5249, 'Peshawar', 'Pakistan'],
    'quetta': [30.1798, 66.9750, 'Quetta', 'Pakistan'],
    'کوئٹہ': [30.1798, 66.9750, 'Quetta', 'Pakistan'],
    'multan': [30.1575, 71.5249, 'Multan', 'Pakistan'],
    'ملتان': [30.1575, 71.5249, 'Multan', 'Pakistan'],
    'hyderabad': [25.3960, 68.3578, 'Hyderabad', 'Pakistan'],
    'حیدرآباد': [25.3960, 68.3578, 'Hyderabad', 'Pakistan'],
    'larkana': [27.5589, 68.2020, 'Larkana', 'Pakistan'],
    'لاڑکانہ': [27.5589, 68.2020, 'Larkana', 'Pakistan'],
    'rohri': [27.6744, 68.8953, 'Rohri', 'Pakistan'],
    'روہڑی': [27.6744, 68.8953, 'Rohri', 'Pakistan'],
    'khairpur': [27.5295, 68.7592, 'Khairpur', 'Pakistan'],
    'خیرپور': [27.5295, 68.7592, 'Khairpur', 'Pakistan'],
    'shikarpur': [27.9570, 68.6380, 'Shikarpur', 'Pakistan'],
    'شکارپور': [27.9570, 68.6380, 'Shikarpur', 'Pakistan'],
    'jacobabad': [28.2835, 68.4388, 'Jacobabad', 'Pakistan'],
    'جیکب آباد': [28.2835, 68.4388, 'Jacobabad', 'Pakistan'],
    'makkah': [21.3891, 39.8579, 'Makkah', 'Saudi Arabia'],
    'مکہ': [21.3891, 39.8579, 'Makkah', 'Saudi Arabia'],
    'madinah': [24.5247, 39.5692, 'Madinah', 'Saudi Arabia'],
    'مدینہ': [24.5247, 39.5692, 'Madinah', 'Saudi Arabia'],
    'dubai': [25.2048, 55.2708, 'Dubai', 'United Arab Emirates'],
    'دبئی': [25.2048, 55.2708, 'Dubai', 'United Arab Emirates'],
    'london': [51.5074, -0.1278, 'London', 'United Kingdom'],
    'لندن': [51.5074, -0.1278, 'London', 'United Kingdom'],
    'istanbul': [41.0082, 28.9784, 'Istanbul', 'Turkey'],
    'dhaka': [23.8103, 90.4125, 'Dhaka', 'Bangladesh'],
    'delhi': [28.6139, 77.2090, 'Delhi', 'India'],
  };

  /// Normalizes text for clean search, safely preserving colons between digits.
  static String normalizeQuery(String input) {
    var s = input.trim().toLowerCase();
    // Normalize dots between numbers to colons (e.g. 4.15 -> 4:15)
    s = s.replaceAllMapped(RegExp(r'(\d{1,2})\.(\d{2})'), (m) => '${m[1]}:${m[2]}');
    // Remove punctuation except colons
    s = s.replaceAll(RegExp(r'[?؟!,_\-/\\"]'), ' ');
    // Keep colons only if between digits
    s = s.replaceAllMapped(RegExp(r'(?<=\D):|:(?=\D)'), (m) => ' ');
    s = s.replaceAll('ي', 'ی');
    s = s.replaceAll('ى', 'ی');
    s = s.replaceAll('ك', 'ک');
    s = s.replaceAll('ة', 'ہ');
    s = s.replaceAll('ۃ', 'ہ');
    s = s.replaceAll('ھ', 'ہ');
    s = s.replaceAll('آ', 'ا');
    s = s.replaceAll('أ', 'ا');
    s = s.replaceAll('إ', 'ا');
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '');
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Process user query offline with zero lag and full feature coverage.
  Future<AssistantResult> processQuery({
    required String rawQuery,
    required SettingsProvider settings,
    DateTime? customDate,
  }) async {
    final query = normalizeQuery(rawQuery);
    _currentQuery = rawQuery;
    if (query.isEmpty) {
      return _buildGeneralHelp(settings);
    }

    final date = customDate ?? DateTime.now();

    // ── GREETINGS (Salam / Hello in 10 languages) ──────────────────────────────
    final greetingResult = _checkGreetings(query, settings);
    if (greetingResult != null) return greetingResult;

    // ── WRONG / INCORRECT TIMING REPORT (-> contact developer) ─────────────────
    final wrongTimingResult = _checkWrongTimingReport(query, settings);
    if (wrongTimingResult != null) return wrongTimingResult;

    // ── 0. NEXT / UPCOMING JAMA'AT FINDER (e.g. "next jamat", "abhi konsi jamat", "catch prayer") ─
    final nextJamaatResult = _checkNextUpcomingJamaat(rawQuery, query, settings, date);
    if (nextJamaatResult != null) return nextJamaatResult;

    // ── 1. TIME-BASED MOSQUE FILTER (e.g. "zuhar at 1 pm in which", "asr jamat time at 4:15", "isha at 7:15") ─
    final timeFilterResult = _checkTimeFilterMosques(rawQuery, query, settings);
    if (timeFilterResult != null) return timeFilterResult;

    // ── 2. DYNAMIC FULL-TEXT AREA / STREET SEARCH (e.g. "new goth", "100 feet road", "new pind") ──
    final areaResult = _checkDynamicAreaMosques(query, settings);
    if (areaResult != null) return areaResult;

    // ── 3. QURAN, SURAHS & PARAHS (114 Surahs, 30 Parahs, 15-Line & 16-Line Mushaf) ──
    final quranResult = _checkQuran(query, settings);
    if (quranResult != null) return quranResult;

    // ── 4. APP FEATURE & OPTIONS GUIDE (Auto-silent, widget, share, azan, clock, tasbeeh, pin, hidayat...) ──
    final featureResult = _checkAppFeatures(query, settings, date);
    if (featureResult != null) return featureResult;

    // ── 5. SPECIFIC MOSQUE SEARCH (Name or partial name) ────────────────────────
    final mosqueResult = _checkMosque(query, settings);
    if (mosqueResult != null) return mosqueResult;

    // ── 6. HIJRI DATE & ISLAMIC EVENTS ──────────────────────────────────────────
    final hijriResult = _checkHijriAndEvents(query, settings);
    if (hijriResult != null) return hijriResult;

    // ── 7. COUNTDOWN / NEXT PRAYER / IFTAR REMAINING ────────────────────────────
    final countdownResult = _checkCountdown(query, settings, date);
    if (countdownResult != null) return countdownResult;

    // ── 8. WORLD CITIES (Instant lookup) ────────────────────────────────────────
    final worldCityResult = await _checkWorldCity(query, settings, date);
    if (worldCityResult != null) return worldCityResult;

    // ── 9. SUKKUR PRAYER TIMINGS DIRECTLY FROM SUKKUR JANTRI ───────────────────
    final sukkurResult = _checkSukkurJantri(query, settings, date);
    if (sukkurResult != null) return sukkurResult;

    // Fallback friendly AI response
    return _buildGeneralHelp(settings, userQuery: rawQuery);
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 0. NEXT / UPCOMING JAMA'AT FINDER (e.g. "next jamat", "abhi konsi jamat", "catch prayer")
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkNextUpcomingJamaat(String rawQuery, String q, SettingsProvider settings, DateTime now) {
    final lowerRaw = rawQuery.toLowerCase();
    final isNextJamatQuery = q.contains('next jamat') ||
        q.contains('next jamaat') ||
        q.contains('upcoming jamat') ||
        q.contains('upcoming jamaat') ||
        q.contains('catch jamat') ||
        q.contains('catch prayer') ||
        q.contains('abhi jamat') ||
        q.contains('abhi ki jamat') ||
        q.contains('abhi konsi') ||
        q.contains('jamat kahan milegi') ||
        q.contains('missed jamat') ||
        q.contains('jamat nikal gayi') ||
        q.contains('jamat reh gayi') ||
        q.contains('اگلی جماعت') ||
        q.contains('ابھی جماعت') ||
        q.contains('کونسی مسجد میں جماعت') ||
        q.contains('جماعت رہ گئی') ||
        q.contains('اگلی نماز') ||
        q.contains('هاڻي ڪهڙي جماعت') ||
        lowerRaw.contains('next jamat') ||
        lowerRaw.contains('next jamaat');

    if (!isNextJamatQuery) return null;

    final detectedPrayer = _detectPrayerFromQuery(q) ?? _detectPrayerFromQuery(lowerRaw);
    final nowMins = now.hour * 60 + now.minute;
    final sukkurTiming = TimingsData.instance.sukkurTimingFor(now);

    String targetPrayer;
    if (detectedPrayer != null) {
      targetPrayer = detectedPrayer;
    } else {
      // Auto-determine target prayer from time of day in Sukkur
      final isFriday = now.weekday == DateTime.friday;
      if (nowMins < 6 * 60 + 30) {
        targetPrayer = 'fajr';
      } else if (nowMins < 14 * 60 + 15) {
        targetPrayer = isFriday ? 'jummah' : 'zuhr';
      } else if (nowMins < 17 * 60 + 15) {
        targetPrayer = 'asr';
      } else if (nowMins < 19 * 60) {
        targetPrayer = 'maghrib';
      } else {
        targetPrayer = 'isha';
      }
    }

    final isKarachiQuery = q.contains('karachi') || q.contains('کراچی') || q.contains('ڪراچي') || q.contains('كراتشي');
    final isSukkurQuery = q.contains('sukkur') || q.contains('سکھر') || q.contains('سکر') || q.contains('سكر');
    final targetCity = isKarachiQuery
        ? 'karachi'
        : (isSukkurQuery ? 'sukkur' : JamaatTimesService.instance.selectedCity);
    final cityLabelEn = targetCity == 'karachi' ? 'Karachi' : 'Sukkur';
    final cityLabelUr = targetCity == 'karachi' ? 'کراچی' : 'سکھر';
    final cityLabelSd = targetCity == 'karachi' ? 'ڪراچي' : 'سکر';
    final cityLabelAr = targetCity == 'karachi' ? 'كراتشي' : 'سكر';

    final allMasjids = JamaatTimesService.instance.getMasjidList(city: targetCity);
    final List<Map<String, dynamic>> upcoming = [];

    for (final m in allMasjids) {
      final t = JamaatTimesService.instance.getTimingForId(m.id) ?? m.defaultTimings;
      final val = _getMasjidTimingValue(t, targetPrayer);
      final mMin = _parseMasjidTimeToMinutes(val, targetPrayer, sukkurTiming);
      if (mMin == null) continue;

      final diff = mMin - nowMins;
      // Allow from 5 minutes ago (takbeer-e-tahreema / prayer just started) up to 120 mins ahead
      if (diff >= -5 && diff <= 120) {
        upcoming.add({
          'masjid': m,
          'timing': t,
          'timeStr': val,
          'diff': diff,
        });
      }
    }

    // Sort by diff ascending (closest upcoming first)
    upcoming.sort((a, b) => (a['diff'] as int).compareTo(b['diff'] as int));

    final prayerLabel = targetPrayer.toUpperCase();
    final currentTimeStr = DateFormat('hh:mm a').format(now);

    if (upcoming.isNotEmpty) {
      final buffer = StringBuffer();
      final count = upcoming.length;
      buffer.writeln(_t(settings, 
        'Current time: $currentTimeStr. Here are $count upcoming $prayerLabel Jama\'ats you can catch in $cityLabelEn:',
        'اس وقت $currentTimeStr ہے۔ $cityLabelUr کی درج ذیل $count مساجد میں $prayerLabel کی جماعت ابھی ادا کی جائے گی:',
        'هن وقت $currentTimeStr آهي. $cityLabelSd جي هيٺين مساجد ۾ $prayerLabel جي جماعت ملي سگهي ٿي:',
        'الوقت الحالي: $currentTimeStr. إليك $count مساجد تقام فيها صلاة $prayerLabel قريباً في $cityLabelAr:',
      ));

      final qLang = detectQueryLanguage(_currentQuery, settings: settings);
      for (int i = 0; i < upcoming.take(6).length; i++) {
        final item = upcoming[i];
        final m = item['masjid'] as JamaatMasjidInfo;
        final name = m.localizedNames[qLang] ?? m.localizedNames[settings.language] ?? m.nameKey;
        final timeStr = item['timeStr'] as String;
        final diff = item['diff'] as int;

        String diffText;
        if (diff < 0) {
          diffText = _t(settings, 'just started', 'ابھی شروع ہوئی', 'هاڻي شروع ٿي', 'بدأت للتو');
        } else if (diff == 0) {
          diffText = _t(settings, 'starting now', 'ابھی شروع ہو رہی ہے', 'هاڻي شروع ٿي رهي آهي', 'تبدأ الآن');
        } else {
          diffText = _t(settings, 'in $diff mins', '$diff منٹ بعد', '$diff منٽن ۾', 'بعد $diff دقيقة');
        }

        buffer.writeln('• $name: $timeStr ($diffText)');
      }

      final matchingMasjids = upcoming.map((e) => e['masjid'] as JamaatMasjidInfo).toList();

      return AssistantResult(
        type: AssistantResultType.masjidList,
        title: 'Next $prayerLabel Jama\'at ($count Found)',
        subtitle: 'Sorted by next upcoming time in $cityLabelEn',
        conversationalReply: buffer.toString().trim(),
        masjids: matchingMasjids,
        highlightedPrayer: targetPrayer,
        badgeText: 'Live Next Jama\'at',
        icon: Icons.timer_rounded,
      );
    } else {
      return AssistantResult(
        type: AssistantResultType.masjidList,
        title: 'Next $prayerLabel Jama\'at in $cityLabelEn',
        subtitle: 'Current time: $currentTimeStr',
        conversationalReply: _t(settings, 
          'It is currently $currentTimeStr. Most Jama\'ats for $prayerLabel have concluded or are not within the next 2 hours. Tap below to browse all Sukkur mosques and schedules.',
          'اس وقت $currentTimeStr ہے۔ $prayerLabel کی جماعتیں مکمل ہو چکی ہیں یا اگلے 2 گھنٹوں میں نہیں۔ تمام مساجد دیکھنے کے لیے نیچے ٹیپ کریں۔',
          'هن وقت $currentTimeStr آهي. $prayerLabel جون جماعتون مڪمل ٿي چڪيون آهن.',
          'الوقت الحالي $currentTimeStr. معظم جماعات صلاة $prayerLabel قد انتهت. اضغط أدناه لاستعراض المساجد.',
        ),
        masjids: const [],
        actionLabel: _t(settings, 'View All Sukkur Masajid', 'تمام مساجد دیکھیں', 'سموريون مسجدون ڏسو', 'استعراض مساجد سكر'),
        targetTabIndex: 8,
        icon: Icons.timer_rounded,
      );
    }
  }

  int? _parseMasjidTimeToMinutes(String timeStr, String prayer, DayTiming? sukkurTiming) {
    if (timeStr.isEmpty || timeStr == '-') return null;
    final lower = timeStr.trim().toLowerCase();
    if (lower == 'sunset') {
      if (sukkurTiming != null) {
        final maghribDigits = sukkurTiming.maghrib.replaceAll(RegExp(r'[^\d:]'), '');
        final parts = maghribDigits.split(':');
        if (parts.isNotEmpty) {
          int h = int.tryParse(parts[0]) ?? 5;
          final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 30) : 30;
          if (h < 12) h += 12;
          return h * 60 + m;
        }
      }
      return 17 * 60 + 35; // Default ~5:35 PM
    }

    final isPm = lower.contains('pm');
    final isAm = lower.contains('am');
    final digits = lower.replaceAll(RegExp(r'[^\d:]'), '');
    final parts = digits.split(':');
    if (parts.isEmpty) return null;
    int hour = int.tryParse(parts[0]) ?? 0;
    final min = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;

    if (isPm) {
      if (hour < 12) hour += 12;
    } else if (isAm) {
      if (hour == 12) hour = 0;
    } else {
      if (prayer == 'zuhr' || prayer == 'asr' || prayer == 'maghrib' || prayer == 'isha' || prayer == 'jummah') {
        if (hour >= 1 && hour <= 11) hour += 12;
      }
    }
    return hour * 60 + min;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 1. TIME-BASED MOSQUE FILTER (English & Roman Urdu/Sindhi across all 6 timings)
  //    City rule: Mentioned city first -> otherwise user's currently selected city.
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkTimeFilterMosques(String rawQuery, String q, SettingsProvider settings) {
    int? hour;
    int? minute;
    final lowerRaw = rawQuery.toLowerCase();

    // 1. Colon or dot format: "1:15", "07:15 pm", "4.15", "1:00"
    final colonMatch = RegExp(r'\b(\d{1,2})[:.](\d{2})\s*(am|pm)?\b', caseSensitive: false).firstMatch(rawQuery) ??
        RegExp(r'\b(\d{1,2})[:.](\d{2})\s*(am|pm)?\b', caseSensitive: false).firstMatch(q);

    if (colonMatch != null) {
      hour = int.tryParse(colonMatch.group(1)!);
      minute = int.tryParse(colonMatch.group(2)!);
    } else {
      // 2. Roman Urdu time phrases: "sawa 1" (1:15), "sade 1" (1:30), "pone 2" (1:45), "dhai" (2:30), "dedh" (1:30)
      final sawaMatch = RegExp(r'\bsawa\s+(\d{1,2})\b', caseSensitive: false).firstMatch(lowerRaw);
      final sadeMatch = RegExp(r'\b(?:sade|saarhe|sarhe|saade)\s+(\d{1,2})\b', caseSensitive: false).firstMatch(lowerRaw);
      final poneMatch = RegExp(r'\b(?:pone|paune|poune)\s+(\d{1,2})\b', caseSensitive: false).firstMatch(lowerRaw);

      if (sawaMatch != null) {
        hour = int.tryParse(sawaMatch.group(1)!);
        minute = 15;
      } else if (sadeMatch != null) {
        hour = int.tryParse(sadeMatch.group(1)!);
        minute = 30;
      } else if (poneMatch != null) {
        final h = int.tryParse(poneMatch.group(1)!);
        if (h != null && h >= 1 && h <= 12) {
          hour = h == 1 ? 12 : h - 1;
          minute = 45;
        }
      } else if (RegExp(r'\bdhai\b', caseSensitive: false).hasMatch(lowerRaw)) {
        hour = 2;
        minute = 30;
      } else if (RegExp(r'\bdedh\b', caseSensitive: false).hasMatch(lowerRaw)) {
        hour = 1;
        minute = 30;
      } else {
        // 3. Standalone hour with am/pm or baje/wagi: "1 pm", "1pm", "2 pm", "1 baje"
        final ampmMatch = RegExp(r'\b(\d{1,2})\s*(am|pm|baje|wagi|وڳي|بجے)\b', caseSensitive: false).firstMatch(rawQuery);
        if (ampmMatch != null) {
          hour = int.tryParse(ampmMatch.group(1)!);
          minute = 0;
        } else {
          // 4. Preceded by "at / pe / par / me / mein": "at 1 15", "pe 4 15", "at 1"
          final atMatch = RegExp(r'\b(?:at|pe|par|me|mein|مين|۾)\s*(\d{1,2})(?:\s*[:.]?\s*(\d{2}))?\b', caseSensitive: false).firstMatch(rawQuery);
          if (atMatch != null) {
            hour = int.tryParse(atMatch.group(1)!);
            minute = atMatch.group(2) != null ? int.tryParse(atMatch.group(2)!) : 0;
          } else {
            // 5. Space-separated "1 15 pe" / "4 15 kis masjid"
            final spacedMatch = RegExp(r'\b(\d{1,2})\s+(00|05|10|15|20|25|30|35|40|45|50|55)\b').firstMatch(rawQuery);
            if (spacedMatch != null &&
                (q.contains('masjid') || q.contains('masajid') || q.contains('jamat') || q.contains('jamaat') || _detectPrayerFromQuery(q) != null)) {
              hour = int.tryParse(spacedMatch.group(1)!);
              minute = int.tryParse(spacedMatch.group(2)!);
            }
          }
        }
      }
    }

    if (hour == null || hour < 1 || hour > 12) return null;
    minute ??= 0;
    if (minute < 0 || minute > 59) return null;

    final prayerTarget = _detectPrayerFromQuery(q);

    // City selection rule:
    // 1. Explicitly mentioned city in query -> use that city
    // 2. Otherwise -> use currently selected city in app
    final isKarachiQuery = q.contains('karachi') || q.contains('کراچی') || q.contains('ڪراچي') || q.contains('كراتشي');
    final isSukkurQuery = q.contains('sukkur') || q.contains('سکھر') || q.contains('سکر') || q.contains('سكر');
    final selectedAppCity = (settings.locationMode == LocationMode.world &&
            (settings.cityName?.toLowerCase().contains('karachi') ?? false))
        ? 'karachi'
        : JamaatTimesService.instance.selectedCity;
    final targetCity = isKarachiQuery
        ? 'karachi'
        : (isSukkurQuery ? 'sukkur' : selectedAppCity);
    final cityLabelEn = targetCity == 'karachi' ? 'Karachi' : 'Sukkur';
    final cityLabelUr = targetCity == 'karachi' ? 'کراچی' : 'سکھر';
    final cityLabelSd = targetCity == 'karachi' ? 'ڪراچي' : 'سکر';
    final cityLabelAr = targetCity == 'karachi' ? 'كراتشي' : 'سكر';

    final allMasjids = JamaatTimesService.instance.getMasjidList(city: targetCity);
    final matching = <JamaatMasjidInfo>[];

    for (final m in allMasjids) {
      final t = JamaatTimesService.instance.getTimingForId(m.id) ?? m.defaultTimings;
      bool hit = false;

      if (prayerTarget != null) {
        final val = _getMasjidTimingValue(t, prayerTarget);
        if (_matchesMasjidTime(val, hour, minute)) {
          hit = true;
        }
      } else {
        // Check across all 6 prayers
        final allTimes = [t.fajr, t.zuhar, t.asar, t.maghrib, t.isha, t.jummah];
        for (final timeStr in allTimes) {
          if (_matchesMasjidTime(timeStr, hour, minute)) {
            hit = true;
            break;
          }
        }
      }

      if (hit) matching.add(m);
    }

    final prayerLabel = prayerTarget != null ? prayerTarget.toUpperCase() : 'Jama\'at';
    final formattedDisplay = '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

    if (matching.isNotEmpty) {
      final reply = _t(settings, 
        'Here are the ${matching.length} mosques in $cityLabelEn offering $prayerLabel Jama\'at at $formattedDisplay:',
        '$cityLabelUr کی درج ذیل ${matching.length} مساجد میں $prayerLabel کی جماعت $formattedDisplay پر ادا کی جاتی ہے:',
        '$cityLabelSd جون هيٺيون ${matching.length} مسجدون $formattedDisplay تي جماعت ڪنديون آهن:',
        'إليك ${matching.length} مساجد في $cityLabelAr تقام فيها صلاة $prayerLabel الساعة $formattedDisplay:',
      );

      return AssistantResult(
        type: AssistantResultType.masjidList,
        title: '$prayerLabel at $formattedDisplay in $cityLabelEn (${matching.length})',
        subtitle: '${matching.length} verified mosques found in $cityLabelEn',
        conversationalReply: reply,
        masjids: matching,
        highlightedPrayer: prayerTarget,
        highlightedTime: formattedDisplay,
        badgeText: '${matching.length} Mosques',
        icon: Icons.access_time_filled_rounded,
      );
    }

    // No exact minute match in targetCity -> find nearest Jama'at mosques in targetCity (within ±30 mins)
    final target12Mins = (hour % 12) * 60 + minute;
    final List<Map<String, dynamic>> nearList = [];
    for (final m in allMasjids) {
      final t = JamaatTimesService.instance.getTimingForId(m.id) ?? m.defaultTimings;
      final candidates = prayerTarget != null
          ? [_getMasjidTimingValue(t, prayerTarget)]
          : [t.fajr, t.zuhar, t.asar, t.maghrib, t.isha, t.jummah];
      int bestDiff = 999;
      for (final timeStr in candidates) {
        if (timeStr.isEmpty || timeStr == '-' || timeStr.toLowerCase() == 'sunset') continue;
        final clean = timeStr.replaceAll(RegExp(r'[^\d:]'), '');
        final parts = clean.split(':');
        final mH = int.tryParse(parts[0]);
        final mM = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
        if (mH == null) continue;
        final diff = (((mH % 12) * 60 + mM) - target12Mins).abs();
        if (diff < bestDiff) bestDiff = diff;
      }
      if (bestDiff <= 30) {
        nearList.add({'masjid': m, 'diff': bestDiff});
      }
    }
    nearList.sort((a, b) => (a['diff'] as int).compareTo(b['diff'] as int));

    final nearestMasjids = nearList.isNotEmpty
        ? nearList.take(10).map((e) => e['masjid'] as JamaatMasjidInfo).toList()
        : allMasjids.take(5).toList();

    final noExactReply = nearList.isNotEmpty
        ? _t(settings, 
            'No mosques in $cityLabelEn have $prayerLabel Jama\'at at exactly $formattedDisplay. Here are the closest $prayerLabel Jama\'at mosques in $cityLabelEn:',
            '$cityLabelUr میں ٹھیک $formattedDisplay پر $prayerLabel کی جماعت کسی مسجد میں نہیں ہے۔ قریب ترین اوقات والی مساجد درج ذیل ہیں:',
            '$cityLabelSd ۾ ٺيڪ $formattedDisplay تي $prayerLabel جي جماعت ناهي. ويجهي وقت واريون مسجدون هيٺ ڏنل آهن:',
            'لا توجد مساجد في $cityLabelAr تقام فيها صلاة $prayerLabel تمام الساعة $formattedDisplay. إليك أقرب المواقيت:',
          )
        : _t(settings, 
            'No mosques in $cityLabelEn have $prayerLabel Jama\'at at $formattedDisplay. Here are the registered mosques in $cityLabelEn:',
            '$cityLabelUr میں $formattedDisplay پر $prayerLabel کی جماعت نہیں ہے۔ $cityLabelUr کی رجسٹرڈ مساجد درج ذیل ہیں:',
            '$cityLabelSd ۾ $formattedDisplay تي جماعت ناهي. رجسٽرڊ مسجدون هيٺ ڏنل آهن:',
            'لا توجد مساجد في $cityLabelAr الساعة $formattedDisplay. إليك المساجد المسجلة في $cityLabelAr:',
          );

    return AssistantResult(
      type: AssistantResultType.masjidList,
      title: 'Closest $prayerLabel in $cityLabelEn',
      subtitle: 'No exact match at $formattedDisplay • Showing nearest in $cityLabelEn',
      conversationalReply: noExactReply,
      masjids: nearestMasjids,
      highlightedPrayer: prayerTarget,
      highlightedTime: formattedDisplay,
      badgeText: '${nearestMasjids.length} Nearest',
      icon: Icons.access_time_rounded,
    );
  }

  bool _matchesMasjidTime(String masjidTimeStr, int targetHour, int targetMin) {
    if (masjidTimeStr.isEmpty || masjidTimeStr == '-' || masjidTimeStr.toLowerCase() == 'sunset') return false;
    final clean = masjidTimeStr.replaceAll(RegExp(r'[^\d:]'), '');
    final parts = clean.split(':');
    if (parts.isEmpty) return false;
    final mHour = int.tryParse(parts[0]);
    final mMin = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    if (mHour == null) return false;

    final mHour12 = mHour > 12 ? mHour - 12 : (mHour == 0 ? 12 : mHour);
    final targetHour12 = targetHour > 12 ? targetHour - 12 : (targetHour == 0 ? 12 : targetHour);

    if (mHour12 != targetHour12) return false;

    if (targetMin > 0) {
      return mMin == targetMin;
    }
    return mMin == 0;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 2. DYNAMIC FULL-TEXT AREA / STREET SEARCH (Searches ALL mosque addresses)
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkDynamicAreaMosques(String q, SettingsProvider settings) {
    final candidateAreas = [
      {'key': '100 feet', 'aliases': ['100 feet', '100 ft', '100ft', '100 foot', '100 fut', 'سو فٹ', '100 فوٽ', 'route de 100 pieds']},
      {'key': 'new goth', 'aliases': ['new goth', 'nawan goth', 'nau goth', 'naon goth', 'نواں گوٹھ', 'نئون ڳوٺ', 'نوان ڳوٺ']},
      {'key': 'new pind', 'aliases': ['new pind', 'نیو پنڈ', 'نيو پنڊ']},
      {'key': 'anaj bazar', 'aliases': ['anaj bazar', 'anaj bazaar', 'اناج بازار', 'اناج باجار']},
      {'key': 'shahi bazar', 'aliases': ['shahi bazar', 'shahi bazaar', 'شاہی بازار', 'شاهي بازار']},
      {'key': 'military road', 'aliases': ['military road', 'military', 'ملٹری روڈ', 'ملٽري روڊ']},
      {'key': 'miani road', 'aliases': ['miani road', 'miani', 'میانی روڈ', 'مياني روڊ']},
      {'key': 'bunder road', 'aliases': ['bunder road', 'bunder', 'bandar road', 'بندر روڈ', 'بندر روڊ']},
      {'key': 'wallace road', 'aliases': ['wallace road', 'wallace', 'والس روڈ', 'واليس روڊ']},
      {'key': 'station road', 'aliases': ['station road', 'station', 'اسٹیشن روڈ', 'اسٽيشن روڊ']},
      {'key': 'neem ki chari', 'aliases': ['neem ki chari', 'neem chari', 'نیم کی چاڑھی', 'نيم جي چاڙهي']},
      {'key': 'minara road', 'aliases': ['minara road', 'minara', 'منارہ روڈ', 'مناره روڊ']},
      {'key': 'old sukkur', 'aliases': ['old sukkur', 'پرانا سکھر', 'پراڻو سکر']},
      {'key': 'barrage colony', 'aliases': ['barrage colony', 'barrage', 'بیراج کالونی', 'بئراج ڪالوني']},
      {'key': 'revenue colony', 'aliases': ['revenue colony', 'revenue', 'ریونیو کالونی']},
      {'key': 'professor society', 'aliases': ['professor society', 'پروفیسر سوسائٹی']},
      {'key': 'bandhani muhalla', 'aliases': ['bandhani muhalla', 'bandhani', 'بندھانی محلہ']},
      {'key': 'adam shah colony', 'aliases': ['adam shah colony', 'adam shah', 'آدم شاہ']},
      {'key': 'dehli muslim', 'aliases': ['dehli muslim society', 'dehli muslim', 'دہلی مسلم']},
      {'key': 'special education', 'aliases': ['special education', 'اسپیشل ایجوکیشن']},
      {'key': 'regent colony', 'aliases': ['regent colony', 'regent', 'ریجنٹ کالونی']},
      {'key': 'shalimar', 'aliases': ['shalimar', 'شالیمار']},
      {'key': 'workshop', 'aliases': ['workshop', 'ورکشاپ']},
      {'key': 'queen', 'aliases': ['queens road', 'queen', 'کوئنز روڈ']},
      {'key': 'lab-e-mehran', 'aliases': ['lab-e-mehran', 'mehran', 'لب مہران']},
      {'key': 'nishtar road', 'aliases': ['nishtar road', 'nishtar', 'نشتر روڈ']},
      {'key': 'garden east', 'aliases': ['garden east', 'garden', 'manikjee', 'گارڈن ایسٹ', 'گارڈن', 'گارڊن']},
      {'key': 'pakola', 'aliases': ['pakola', 'پاکولا', 'پاڪولا']},
      {'key': 'clifton', 'aliases': ['clifton', 'کلفٹن']},
      {'key': 'dha', 'aliases': ['dha', 'defence', 'ڈی ایچ اے', 'ڈیفنس']},
      {'key': 'gulshan', 'aliases': ['gulshan', 'گلشن']},
      {'key': 'nazimabad', 'aliases': ['nazimabad', 'ناظم آباد']},
      {'key': 'saddar', 'aliases': ['saddar', 'صدر']},
      {'key': 'tariq road', 'aliases': ['tariq road', 'طارق روڈ']},
      {'key': 'pechs', 'aliases': ['pechs', 'پی ای سی ایچ ایس']},
      {'key': 'bahadurabad', 'aliases': ['bahadurabad', 'بہادر آباد']},
    ];

    // If user explicitly asks for Karachi masajid list (e.g. "karachi masjid", "karachi ki masajid")
    final isKarachiListIntent = (q.contains('karachi') || q.contains('کراچی') || q.contains('ڪراچي') || q.contains('كراتشي')) &&
        (q.contains('masjid') || q.contains('masajid') || q.contains('masjiden') || q.contains('مسجد') || q.contains('مساجد') || q.contains('jamat') || q.contains('jamaat')) &&
        q.split(' ').where((t) => t.length >= 3 && !['karachi', 'کراچی', 'ڪراچي', 'كراتشي', 'masjid', 'masajid', 'masjiden', 'مسجد', 'مساجد', 'jamat', 'jamaat', 'time', 'timing', 'timings', 'list', 'all', 'show', 'tell', 'batao', 'mein', 'ki', 'ke', 'ka'].contains(t)).isEmpty;

    if (isKarachiListIntent) {
      final karachiList = JamaatTimesService.instance.getMasjidList(city: 'karachi');
      if (karachiList.isNotEmpty) {
        return AssistantResult(
          type: AssistantResultType.masjidList,
          title: 'Karachi Mosques (${karachiList.length})',
          subtitle: '${karachiList.length} verified mosques in Karachi',
          conversationalReply: _t(settings, 
            'Here are the ${karachiList.length} verified mosques in Karachi with their Jama\'at timings:',
            'کراچی کی ${karachiList.length} مساجد اور ان کے اوقاتِ جماعت درج ذیل ہیں:',
            'ڪراچي جون ${karachiList.length} مسجدون ۽ جماعت جا وقت هيٺ ڏنل آهن:',
            'إليك ${karachiList.length} مساجد في كراتشي مع مواقيت الجماعة:',
          ),
          masjids: karachiList,
          badgeText: '${karachiList.length} Mosques',
          icon: Icons.mosque_rounded,
        );
      }
    }

    for (final area in candidateAreas) {
      final aliases = area['aliases'] as List<String>;
      bool matches = false;
      String matchedAlias = '';

      for (final alias in aliases) {
        if (q.contains(alias.toLowerCase())) {
          matches = true;
          matchedAlias = alias;
          break;
        }
      }

      if (matches) {
        final allMasjids = JamaatTimesService.instance.getMasjidList(city: 'all');
        final matching = <JamaatMasjidInfo>[];

        for (final m in allMasjids) {
          final addrEn = m.addressKey.toLowerCase();
          final addrUr = (m.localizedAddresses['urdu'] ?? '').toLowerCase();
          final addrSd = (m.localizedAddresses['sindhi'] ?? '').toLowerCase();
          final nameEn = m.nameKey.toLowerCase();

          bool inThisArea = false;
          for (final a in aliases) {
            final aLower = a.toLowerCase();
            if (addrEn.contains(aLower) || addrUr.contains(aLower) || addrSd.contains(aLower) || nameEn.contains(aLower)) {
              inThisArea = true;
              break;
            }
          }
          if (inThisArea) matching.add(m);
        }

        if (matching.isNotEmpty) {
          final areaTitle = matchedAlias.toUpperCase();
          final reply = _t(settings, 
            'Found ${matching.length} verified mosques in $matchedAlias with their Jama\'at timings:',
            '$matchedAlias میں واقع ${matching.length} مساجد اور ان کے اوقاتِ جماعت درج ذیل ہیں:',
            '$matchedAlias ۾ موجود ${matching.length} مسجدون ۽ نماز جا وقت هيٺ ڏنل آهن:',
            'تم العثور على ${matching.length} مساجد في منطقة $matchedAlias مع مواقيت الجماعة:',
          );

          return AssistantResult(
            type: AssistantResultType.masjidList,
            title: 'Mosques in $areaTitle (${matching.length})',
            subtitle: '${matching.length} verified mosques found in $matchedAlias',
            conversationalReply: reply,
            masjids: matching,
            badgeText: '${matching.length} Mosques',
            icon: Icons.location_on_rounded,
          );
        } else {
          return AssistantResult(
            type: AssistantResultType.masjidList,
            title: 'Mosques in ${matchedAlias.toUpperCase()}',
            subtitle: 'No registered mosques found yet',
            conversationalReply: _t(settings, 
              'Currently, no mosques in "$matchedAlias" are registered in our directory. You can view all Sukkur mosques or register a new one!',
              'فی الوقت "$matchedAlias" کی کوئی مسجد رجسٹرڈ نہیں ہے۔ آپ تمام مساجد دیکھ سکتے ہیں یا نئی مسجد شامل کر سکتے ہیں۔',
              'هن وقت "$matchedAlias" جي ڪا به مسجد درج ناهي. اوهان سموريون مسجدون ڏسي سگهو ٿا.',
              'حالياً لا توجد مساجد مسجلة في "$matchedAlias". يمكنك استعراض المساجد أو تسجيل مسجد جديد.',
            ),
            masjids: const [],
            badgeText: '0 Mosques',
            actionLabel: _t(settings, 'Open Masajid Directory', 'مساجد کی فہرست کھولیں', 'مساجد جي فهرست کوليو', 'عرض المساجد'),
            targetTabIndex: 2,
            icon: Icons.location_on_rounded,
          );
        }
      }
    }

    // Dynamic full-text search across all addresses if user asked about area or neighborhood
    final isAreaIntent = q.contains('area') ||
        q.contains('road') ||
        q.contains('street') ||
        q.contains('colony') ||
        q.contains('bazar') ||
        q.contains('goth') ||
        q.contains('society') ||
        q.contains('muhalla') ||
        q.contains('ilaqa') ||
        q.contains('علاقہ') ||
        q.contains('محلہ') ||
        q.contains('سوسائٹی') ||
        q.contains('کالونی') ||
        q.contains('روڈ') ||
        q.contains('بازار') ||
        q.contains('گوٹھ');

    if (isAreaIntent) {
      final allMasjids = JamaatTimesService.instance.getMasjidList(city: 'all');
      final cleanTokens = q
          .split(' ')
          .where((t) => t.length >= 3 && !['masjid', 'masajid', 'jamat', 'jamaat', 'time', 'timing', 'area', 'name', 'sukkur', 'karachi', 'wali', 'wala', 'mein', 'par', 'ki', 'ke', 'ka', 'show', 'tell'].contains(t))
          .toList();

      if (cleanTokens.isNotEmpty) {
        final matches = allMasjids.where((m) {
          final addr = m.addressKey.toLowerCase();
          final name = m.nameKey.toLowerCase();
          return cleanTokens.any((t) => addr.contains(t) || name.contains(t));
        }).toList();

        if (matches.isNotEmpty) {
          return AssistantResult(
            type: AssistantResultType.masjidList,
            title: '${matches.length} Mosques Found',
            subtitle: 'Matching your area search',
            conversationalReply: _t(settings, 
              'Here are the ${matches.length} mosques matching your search in Sukkur:',
              'سکھر میں آپ کی تلاش کے مطابق ${matches.length} مساجد درج ذیل ہیں:',
              'سکر ۾ اوهان جي تلاش مطابق ${matches.length} مسجدون هيٺ ڏنل آهن:',
              'إليك ${matches.length} مساجد مطابقة لبحثك في سكر:',
            ),
            masjids: matches,
            badgeText: '${matches.length} Mosques',
            icon: Icons.location_on_rounded,
          );
        }
      }
    }

    return null;
  }

  // Phonetic Roman-script normalization for fuzzy mosque name matching
  // (e.g., "ghaforia" / "ghafooria" / "gaforia" -> "gaforia", "madina" / "madeena" -> "madina")
  String _phoneticNormalize(String input) {
    return input
        .toLowerCase()
        .replaceAll('gh', 'g')
        .replaceAll('ph', 'f')
        .replaceAll('kh', 'k')
        .replaceAll('ee', 'i')
        .replaceAll('oo', 'o')
        .replaceAll('aa', 'a')
        .replaceAll('uu', 'u')
        .replaceAll(RegExp(r'([a-z])\1+'), r'$1');
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 3. SPECIFIC MOSQUE SEARCH (Name or partial name across Sukkur & Karachi)
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkMosque(String q, SettingsProvider settings) {
    final allMasjids = JamaatTimesService.instance.getMasjidList(city: 'all');
    final prayerTarget = _detectPrayerFromQuery(q);

    JamaatMasjidInfo? bestMatch;
    int bestScore = 0;

    const stopWords = {
      'kab', 'hai', 'hain', 'ka', 'ki', 'ke', 'ko', 'me', 'mein', 'par', 'se',
      'kahan', 'kidhar', 'batao', 'bataiye', 'time', 'timing', 'timings', 'namaz',
      'jamaat', 'jamat', 'jammat', 'masjid', 'masjidon', 'masjiden', 'waqt', 'when',
      'what', 'is', 'the', 'of', 'in', 'at', 'aur', 'and', 'aaj', 'today', 'ahe',
      'sukkur', 'karachi', 'jama', 'jamia', 'jame',
    };

    final tokens = q.split(' ');
    for (final m in allMasjids) {
      final idEn = m.id.toLowerCase();
      final nameEn = m.nameKey.toLowerCase();
      final addrEn = m.addressKey.toLowerCase();
      final namePhonetic = _phoneticNormalize(nameEn);
      final idPhonetic = _phoneticNormalize(idEn);
      final addrPhonetic = _phoneticNormalize(addrEn);
      final nameUr = normalizeQuery(m.localizedNames['urdu'] ?? '');
      final nameSd = normalizeQuery(m.localizedNames['sindhi'] ?? '');
      final addrUr = normalizeQuery(m.localizedAddresses['urdu'] ?? '');

      int score = 0;
      for (final t in tokens) {
        if (t.length < 3 || stopWords.contains(t)) continue;
        final tPhonetic = _phoneticNormalize(t);
        if (nameEn.contains(t) ||
            idEn.contains(t) ||
            nameUr.contains(t) ||
            nameSd.contains(t) ||
            (tPhonetic.length >= 3 && (namePhonetic.contains(tPhonetic) || idPhonetic.contains(tPhonetic)))) {
          score += 4;
        }
        if (addrEn.contains(t) ||
            addrUr.contains(t) ||
            (tPhonetic.length >= 3 && addrPhonetic.contains(tPhonetic))) {
          score += 2;
        }
      }

      if (score > bestScore) {
        bestScore = score;
        bestMatch = m;
      }
    }

    if (bestMatch != null && bestScore >= 4) {
      final qLang = detectQueryLanguage(_currentQuery, settings: settings);
      final t = JamaatTimesService.instance.getTimingForId(bestMatch.id) ?? bestMatch.defaultTimings;
      final localizedName = bestMatch.localizedNames[qLang] ?? bestMatch.localizedNames[settings.language] ?? bestMatch.nameKey;
      final localizedAddress = bestMatch.localizedAddresses[qLang] ?? bestMatch.localizedAddresses[settings.language] ?? bestMatch.addressKey;

      String? specificTime;
      if (prayerTarget != null) {
        specificTime = _getMasjidTimingValue(t, prayerTarget);
      }

      final reply = specificTime != null && specificTime.isNotEmpty
          ? _l10n(
              settings,
              en: 'At $localizedName ($localizedAddress), ${prayerTarget!.toUpperCase()} Jama\'at is at $specificTime.',
              ur: '$localizedName ($localizedAddress) میں ${prayerTarget.toUpperCase()} کی جماعت کا وقت $specificTime ہے۔',
              sd: '$localizedName ($localizedAddress) ۾ ${prayerTarget.toUpperCase()} جي جماعت جو وقت $specificTime آهي.',
              ar: 'في $localizedName ($localizedAddress)، تقام صلاة الجماعة لـ ${prayerTarget.toUpperCase()} في تمام $specificTime.',
              bn: '$localizedName ($localizedAddress) এ ${prayerTarget.toUpperCase()} এর জামাত $specificTime এ হয়।',
              id: 'Di $localizedName ($localizedAddress), salat berjamaah ${prayerTarget.toUpperCase()} adalah pukul $specificTime.',
              tr: '$localizedName ($localizedAddress) camisinde ${prayerTarget.toUpperCase()} cemaat vakti $specificTime.',
              fr: 'À $localizedName ($localizedAddress), la prière en congrégation de ${prayerTarget.toUpperCase()} est à $specificTime.',
              hi: '$localizedName ($localizedAddress) में ${prayerTarget.toUpperCase()} की जमाअत का समय $specificTime है।',
              fa: 'در $localizedName ($localizedAddress)، نماز جماعت ${prayerTarget.toUpperCase()} در ساعت $specificTime برگزار می‌شود.',
              roman: '$localizedName ($localizedAddress) me ${prayerTarget.toUpperCase()} ki jama\'at $specificTime par hoti hai.',
            )
          : _l10n(
              settings,
              en: 'Here are all Jama\'at prayer timings for $localizedName ($localizedAddress):',
              ur: '$localizedName ($localizedAddress) کے تمام اوقاتِ جماعت درج ذیل ہیں:',
              sd: '$localizedName ($localizedAddress) جا سمورا جماعت جا وقت هيٺ ڏنل آهن:',
              ar: 'إليك جميع مواقيت صلاة الجماعة في $localizedName ($localizedAddress):',
              bn: '$localizedName ($localizedAddress) এর সকল জামাতের সময়সূচি:',
              id: 'Berikut semua jadwal salat berjamaah untuk $localizedName ($localizedAddress):',
              tr: '$localizedName ($localizedAddress) için tüm cemaat namaz vakitleri:',
              fr: 'Voici tous les horaires de prière en congrégation pour $localizedName ($localizedAddress) :',
              hi: '$localizedName ($localizedAddress) के सभी जमाअत کے وقت:',
              fa: 'تمام اوقات نماز جماعت برای $localizedName ($localizedAddress):',
              roman: '$localizedName ($localizedAddress) ke tamaam auqat-e-jama\'at darj zail hain:',
            );

      return AssistantResult(
        type: AssistantResultType.masjidDetail,
        title: localizedName,
        subtitle: localizedAddress,
        conversationalReply: reply,
        singleMasjid: bestMatch,
        singleMasjidTiming: t,
        highlightedPrayer: prayerTarget,
        highlightedTime: specificTime,
        timingsMap: {
          'Fajr': t.fajr,
          'Zuhr': t.zuhar,
          'Asr': t.asar,
          'Maghrib': t.maghrib,
          'Isha': t.isha,
          'Jummah': t.jummah,
        },
        badgeText: bestMatch.city == 'karachi' ? 'Karachi Mosque' : 'Sukkur Mosque',
        note: prayerTarget != null ? t.getNoteFor(prayerTarget, qLang) : '',
        lastUpdated: t.fajrUpdated.isNotEmpty ? t.fajrUpdated : 'Recently verified',
        icon: Icons.mosque_rounded,
      );
    }

    return null;
  }

  String? _currentQuery;

  // ───────────────────────────────────────────────────────────────────────────
  // 10-LANGUAGE LOCALIZATION & QUERY LANGUAGE DETECTOR
  // Helper to detect if a Latin-script query is Roman Urdu / Roman Sindhi
  bool _isRomanQuery(String? q) {
    if (q == null || q.isEmpty) return false;
    // Non-Latin script queries are handled by their own script checks
    if (RegExp(r'[\u0600-\u06FF\u0980-\u09FF\u0900-\u097F]').hasMatch(q)) {
      return false;
    }

    final lower = q.toLowerCase();
    // Distinctive Roman Urdu / Roman Sindhi / Roman Hindi markers
    final romanMarkers = [
      'kaise', 'kese', 'karein', 'kare', 'karo', 'karna', 'kahan', 'kaha',
      'kidhar', 'kab', 'kya', 'kyun', 'kis', 'konsi', 'kaunsi', 'hai', 'hain',
      'hoga', 'hogi', 'apni', 'apna', 'apne', 'mera', 'meri', 'mere', 'humara',
      'batao', 'bataiye', 'bataye', 'galat', 'ghalat', 'theek', 'thik', 'sahi',
      'durust', 'badlo', 'badalna', 'tabdeel', 'ahe', 'ahin', 'chha', 'cho',
      'kein', 'kian', 'chahiye', 'chahye', 'commette', 'auqat', 'waqt', 'kitna',
      'baje', 'wali', 'kare'
    ];

    for (final marker in romanMarkers) {
      if (RegExp('\\b${RegExp.escape(marker)}\\b').hasMatch(lower)) {
        return true;
      }
    }
    return false;
  }

  /// Automatically detects the language of a query across all 10 supported languages:
  /// 'english', 'urdu', 'sindhi', 'arabic', 'bengali', 'hindi',
  /// 'persian', 'turkish', 'indonesian', 'french', or 'roman'.
  String detectQueryLanguage(String? q, {SettingsProvider? settings}) {
    if (q == null || q.trim().isEmpty) {
      return settings?.language ?? 'english';
    }

    final trimmed = q.trim();

    // 1. Bengali script
    if (RegExp(r'[\u0980-\u09FF]').hasMatch(trimmed)) {
      return 'bengali';
    }

    // 2. Devanagari (Hindi) script
    if (RegExp(r'[\u0900-\u097F]').hasMatch(trimmed)) {
      return 'hindi';
    }

    // 3. Arabic / Persian / Urdu / Sindhi script
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(trimmed)) {
      bool hasAnyWord(List<String> words) {
        for (final w in words) {
          if (trimmed.contains(w)) return true;
        }
        return false;
      }

      // 3a. Sindhi distinct letters or distinctive markers
      if (trimmed.contains(RegExp(r'[ڪڳڱڻٺڌڏڦڇڄڃٻٿڀ]')) ||
          hasAnyWord(['ڪهڙي', 'آهي', 'آهن', 'ٿي', 'ٿيو', 'ڪريو', 'ڪٿي', 'ڪيئن', 'ڪٿان', 'ڳولڻ', 'ڳولجي'])) {
        return 'sindhi';
      }

      // 3b. Urdu distinct letters or distinctive words
      if (trimmed.contains(RegExp(r'[ٹڈڑںے]')) ||
          hasAnyWord(['کب', 'کہاں', 'کونسی', 'کونسا', 'کیا', 'کیوں', 'کیسے', 'ہے', 'ہیں', 'ہوگا', 'ہوگی', 'والا', 'والی', 'لیے', 'نہیں', 'کریں', 'کروں', 'بتائیں', 'بتائیے'])) {
        return 'urdu';
      }

      // 3c. Persian distinctive words or letters
      if (trimmed.contains('ژ') ||
          hasAnyWord(['کجاست', 'می‌شود', 'برای', 'شرعی', 'چیست', 'چگونه', 'نمازهای', 'برنامه', 'دانلود کنم', 'نصب کنم', 'از کجا', 'اوقات شرعی', 'ساعت نماز', 'لطفاً'])) {
        return 'persian';
      }

      // 3d. Arabic distinct letters or distinctive vocabulary
      if (trimmed.contains(RegExp(r'[ةإأ]')) ||
          hasAnyWord(['متى', 'أين', 'كيف', 'صلاة', 'مواقيت', 'المسجد', 'تطبيق', 'تنزيل', 'تحميل', 'تثبيت', 'رمضان', 'الجمعة', 'الفجر', 'الظهر', 'العصر', 'المغرب', 'العشاء', 'القبلة', 'تسبيح', 'يمكنني'])) {
        return 'arabic';
      }

      // 3e. Common Urdu words
      if (hasAnyWord(['کب', 'کہاں', 'کونسی', 'کونسا', 'کیا', 'کیوں', 'کیسے', 'ہے', 'ہیں', 'ہوگا', 'ہوگی'])) {
        return 'urdu';
      }

      // Fallback for Arabic script: if settings is arabic/persian/sindhi, respect it, else default to urdu
      if (settings?.language == 'arabic') return 'arabic';
      if (settings?.language == 'persian') return 'persian';
      if (settings?.language == 'sindhi') return 'sindhi';
      return 'urdu';
    }

    // 4. Roman Urdu / Roman Sindhi (Latin script)
    if (_isRomanQuery(trimmed)) {
      return 'roman';
    }

    final lower = trimmed.toLowerCase();

    // 5. English query words
    if (RegExp(r'\b(when|where|what|how|which|why|who|is|are|can|will|should|time|timing|timings|prayer|prayers|mosque|mosques|nearest|upcoming|next|direction|qibla|settings|version|compass|share|offline|silent|about|tell|show|find|list|add|update|help|info|information)\b').hasMatch(lower)) {
      return 'english';
    }

    // 6. French distinct characters or common query words
    if (RegExp(r'[éàèùâêîôûëïüçÉÀÈÙÂÊÎÔÛËÏÜÇœæ]').hasMatch(trimmed) ||
        RegExp(r'\b(quand|comment|où|pourquoi|qui|quelle|quel|quelles|quels|est|sont|priere|prière|mosquee|mosquée|heure|heures|dans|sur|avec|pour|une|mon|ma|mes|le|la|les|du|des|au|aux|ce|cette|ces|horaire|horaires|ramadan|jeune|jeûne|trouver|changer|direction|boussole)\b').hasMatch(lower)) {
      return 'french';
    }

    // 7. Turkish distinct characters or common query words
    if (RegExp(r'[çğışöüÇĞİŞÖÜ]').hasMatch(trimmed) ||
        RegExp(r'\b(namaz|vakit|vakti|vakitleri|cami|camiler|nerede|nereden|ne zaman|zaman|nasil|nasıl|hangi|kac|kaç|kacta|kaçta|ezan|saat|saati|imsak|iftar|sahur|gunluk|günlük|aylik|aylık|kible|kıble|tesbih|ayarlar|bulunur|indir|indirilir|yukle|yükle|yüklenir)\b').hasMatch(lower)) {
      return 'turkish';
    }

    // 8. Indonesian distinctive query words
    if (RegExp(r'\b(kapan|dimana|di mana|bagaimana|apakah|jadwal|sholat|salat|solat|terdekat|arah|kiblat|berapa|puasa|buka|aplikasi|arah kiblat|waktu sholat|cara mencari|berjamaah|tampilkan|pengaturan|unduh|mengunduh)\b').hasMatch(lower)) {
      return 'indonesian';
    }

    // 9. If Latin script and user setting is one of the Latin-script languages, use it:
    if (settings != null) {
      return settings.language;
    }

    return 'english';
  }

  // ───────────────────────────────────────────────────────────────────────────
  String _l10n(
    SettingsProvider settings, {
    required String en,
    required String ur,
    required String sd,
    String? ar,
    String? bn,
    String? id,
    String? tr,
    String? fr,
    String? hi,
    String? fa,
    String? roman,
  }) {
    final targetLang = detectQueryLanguage(_currentQuery, settings: settings);

    if (targetLang == 'roman' && roman != null && roman.isNotEmpty) return roman;
    if (targetLang == 'urdu') return ur;
    if (targetLang == 'sindhi') return sd;
    if (targetLang == 'arabic') {
      if (ar != null && ar.isNotEmpty) return ar;
      return additionalTranslations['arabic']?[en] ?? worldTranslations['arabic']?[en] ?? ur;
    }
    if (targetLang == 'persian') {
      if (fa != null && fa.isNotEmpty) return fa;
      return additionalTranslations['persian']?[en] ?? worldTranslations['persian']?[en] ?? (ar ?? ur);
    }
    if (targetLang == 'hindi') {
      if (hi != null && hi.isNotEmpty) return hi;
      return additionalTranslations['hindi']?[en] ?? worldTranslations['hindi']?[en] ?? en;
    }
    if (targetLang == 'bengali') {
      if (bn != null && bn.isNotEmpty) return bn;
      return additionalTranslations['bengali']?[en] ?? worldTranslations['bengali']?[en] ?? en;
    }
    if (targetLang == 'french') {
      if (fr != null && fr.isNotEmpty) return fr;
      return additionalTranslations['french']?[en] ?? worldTranslations['french']?[en] ?? en;
    }
    if (targetLang == 'turkish') {
      if (tr != null && tr.isNotEmpty) return tr;
      return additionalTranslations['turkish']?[en] ?? worldTranslations['turkish']?[en] ?? en;
    }
    if (targetLang == 'indonesian') {
      if (id != null && id.isNotEmpty) return id;
      return additionalTranslations['indonesian']?[en] ?? worldTranslations['indonesian']?[en] ?? en;
    }
    return en;
  }

  /// Translates text into the detected language of the current query across all 10 languages
  String _t(
    SettingsProvider settings,
    String en,
    String ur,
    String sd, [
    String? ar,
  ]) {
    final lang = detectQueryLanguage(_currentQuery, settings: settings);
    if (lang == 'urdu') return ur;
    if (lang == 'sindhi') return sd;
    if (lang == 'arabic') {
      if (ar != null && ar.isNotEmpty) return ar;
      return additionalTranslations['arabic']?[en] ?? worldTranslations['arabic']?[en] ?? ur;
    }
    if (lang == 'persian') return additionalTranslations['persian']?[en] ?? worldTranslations['persian']?[en] ?? (ar ?? ur);
    if (lang == 'hindi') return additionalTranslations['hindi']?[en] ?? worldTranslations['hindi']?[en] ?? en;
    if (lang == 'bengali') return additionalTranslations['bengali']?[en] ?? worldTranslations['bengali']?[en] ?? en;
    if (lang == 'turkish') return additionalTranslations['turkish']?[en] ?? worldTranslations['turkish']?[en] ?? en;
    if (lang == 'indonesian') return additionalTranslations['indonesian']?[en] ?? worldTranslations['indonesian']?[en] ?? en;
    if (lang == 'french') return additionalTranslations['french']?[en] ?? worldTranslations['french']?[en] ?? en;
    return en;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 4. COMPREHENSIVE APP FEATURES & OPTIONS GUIDE
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkAppFeatures(String q, SettingsProvider settings, DateTime date) {
    // Helper to test if query contains any of the tokens or stems.
    // Short ASCII keywords (<= 4 chars, e.g. 'ay', 'pil', 'pas', 'pin', 'eid') use
    // word-boundary matching so they never falsely match inside other words (like 'ay' in 'prayer').
    bool hasAny(List<String> keywords) {
      for (final k in keywords) {
        if (k.length <= 4 && RegExp(r'^[a-z0-9]+$').hasMatch(k)) {
          if (RegExp('\\b${RegExp.escape(k)}\\b').hasMatch(q)) return true;
        } else {
          if (q.contains(k) || q.contains(normalizeQuery(k))) return true;
        }
      }
      return false;
    }

    // 1. Masjid Admin & Imam PIN Login / Timing Updates
    if (hasAny(['pin', 'pinn', 'imam', 'login', 'admin', 'passcode', 'password', 'masjid code', 'jamat update', 'timing update', 'update timing', 'change timing', 'change jamat', 'change jamat time', 'how to change jamat', 'how to change jamat time', 'how to change prayer time', 'edit jamat', 'edit jamat time', 'change masjid time', 'update masjid time', 'edit masjid timing', 'moazzin', 'committee', 'commette', 'jamat time kaise change kare', 'jamat time kaise badle', 'jamat kaise change kare', 'jamat badlo', 'masjid pin', 'pin kaise milega', 'pin kahan se mile', 'kese change kare', 'kese badle', 'commette login', 'masjid commette login', 'masjid committee login', 'پن', 'لاگ ان', 'ایڈمن', 'امام', 'جماعت اپڈیٹ', 'پاس کوڈ', 'پاسورڈ', 'پن کوڈ', 'پاسورڊ', 'پین', 'امام پن', 'پین کوڈ', 'جماعت تبدیل', 'وقت تبدیل', 'جماعت کا وقت کیسے تبدیل', 'جماعت چینج', 'ٹائم چینج', 'مسجد کمیٹی', 'کمیٹی لاگ ان', 'کمیٹی', 'تغيير وقت الجماعة', 'تعديل مواقيت', 'رمز المسجد', 'دخول اللجنة', 'لجنة المسجد', 'জামাতের সময় পরিবর্তন', 'মসজিদ পিন', 'কমিটি লগইন', 'जमात का समय कैसे बदलें', 'मस्जिद पिन', 'कमेटी लॉगिन', 'cemaat vakti nasıl değiştirilir', 'cami pin', 'komite girişi', 'cara mengubah waktu jamaah', 'pin masjid', 'changer heure priere', 'code pin mosquee', 'تغییر زمان جماعت', 'پین مسجد'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Masjid Committee Login & Change Timings',
          ur: 'مسجد کمیٹی لاگ ان و اوقات کی تبدیلی',
          sd: 'مسجد ڪميٽي لاگ ان ۽ وقت جي تبديلي',
          ar: 'دخول لجنة المسجد وتعديل مواقيت الجماعة',
          bn: 'মসজিদ কমিটি লগইন ও সময় পরিবর্তন',
          id: 'Login Komite Masjid & Ubah Waktu',
          tr: 'Cami Komitesi Girişi ve Vakit Değiştirme',
          fr: 'Connexion Comité Mosquée & Changement d\'Heures',
          hi: 'मस्जिद कमेटी लॉगिन और समय परिवर्तन',
          fa: 'ورود کمیته مسجد و تغییر اوقات جماعت',
          roman: 'Masjid Committee Login & Change Timings',
        ),
        subtitle: _l10n(settings,
          en: 'WhatsApp: 00923317127861 • mmsafiullah@yahoo.com',
          ur: 'واٹس ایپ: 00923317127861 • ای میل: mmsafiullah@yahoo.com',
          sd: 'واٽس ايپ: 00923317127861 • اي ميل: mmsafiullah@yahoo.com',
          ar: 'واتساب: 00923317127861 • بريد: mmsafiullah@yahoo.com',
          bn: 'হোয়াটসঅ্যাপ: 00923317127861 • ইমেইল: mmsafiullah@yahoo.com',
          id: 'WhatsApp: 00923317127861 • Email: mmsafiullah@yahoo.com',
          tr: 'WhatsApp: 00923317127861 • E-posta: mmsafiullah@yahoo.com',
          fr: 'WhatsApp : 00923317127861 • E-mail : mmsafiullah@yahoo.com',
          hi: 'व्हाट्सएप: 00923317127861 • ईमेल: mmsafiullah@yahoo.com',
          fa: 'واتساپ: 00923317127861 • ایمیل: mmsafiullah@yahoo.com',
          roman: 'WhatsApp: 00923317127861 • mmsafiullah@yahoo.com',
        ),
        conversationalReply: _l10n(settings,
          en: 'To change or update your mosque\'s Jama\'at timings:\n\n'
              '1. Ask the PIN of your masjid from the developer:\n'
              '   • Phone / WhatsApp: 00923317127861\n'
              '   • Email: mmsafiullah@yahoo.com\n\n'
              '2. When you open your masjid in the Jama\'at tab, scroll down in the masjid card to "Masjid Committee Login".\n\n'
              '3. Enter your PIN here, and you can easily change and update your masjid\'s Jama\'at timings.',
          ur: 'اپنی مسجد کے اوقاتِ جماعت تبدیل یا اپڈیٹ کرنے کا طریقہ:\n\n'
              '1. سب سے پہلے ڈویلپر سے اپنی مسجد کا پن (PIN) کوڈ حاصل کریں:\n'
              '   • فون / واٹس ایپ: 00923317127861\n'
              '   • ای میل: mmsafiullah@yahoo.com\n\n'
              '2. جماعت ٹیب میں جب آپ اپنی مسجد کا کارڈ کھولیں گے تو نیچے "مسجد کمیٹی لاگ ان" (Masjid Committee Login) پر جائیں۔\n\n'
              '3. یہاں پن (PIN) کوڈ درج کریں، اور آپ اپنی مسجد کے اوقاتِ جماعت خود تبدیل کر سکتے ہیں۔',
          sd: 'پنهنجي مسجد جا باجماعت وقت تبديل ڪرڻ جو طريقو:\n\n'
              '1. سڀ کان اڳ ڊولپر کان پنهنجي مسجد جو پن (PIN) ڪوڊ حاصل ڪريو:\n'
              '   • فون / واٽس ايپ: 00923317127861\n'
              '   • اي ميل: mmsafiullah@yahoo.com\n\n'
              '2. جماعت ٽيب ۾ جڏهن اوهان پنهنجي مسجد کوليندا ته مسجد ڪارڊ ۾ هيٺ "مسجد ڪميٽي لاگ ان" (Masjid Committee Login) ۾ وڃو.\n\n'
              '3. هتي پن داخل ڪريو، ۽ اوهان پنهنجي مسجد جا جماعتي وقت آسانيءَ سان تبديل ڪري سگهو ٿا.',
          ar: 'لتغيير وتحديث مواقيت صلاة الجماعة لمسجدك:\n\n'
              '1. اطلب الرمز السري (PIN) الخاص بمسجدك من المطوّر:\n'
              '   • هاتف / واتساب: 00923317127861\n'
              '   • البريد: mmsafiullah@yahoo.com\n\n'
              '2. عند فتح بطاقة المسجد في تبويب الجماعة، انزل لأسفل البطاقة إلى "دخول لجنة المسجد" (Masjid Committee Login).\n\n'
              '3. أدخل الرمز السري هنا، ويمكنك تعديل مواقيت الجماعة لمسجدك بكل سهولة.',
          bn: 'আপনার মসজিদের জামাতের সময় পরিবর্তন বা আপডেট করার নিয়ম:\n\n'
              '১. ডেভেলপারের কাছ থেকে আপনার মসজিদের পিন (PIN) কোড চেয়ে নিন:\n'
              '   • ফোন / হোয়াটসঅ্যাপ: 00923317127861\n'
              '   • ইমেইল: mmsafiullah@yahoo.com\n\n'
              '২. জামাত ট্যাবে আপনার মসজিদ কার্ডটি খুললে নিচে "Masjid Committee Login"-এ যান।\n\n'
              '৩. এখানে পিন প্রবেশ করান, এবং আপনি আপনার মসজিদের জামাতের সময় পরিবর্তন করতে পারবেন।',
          id: 'Cara mengubah jadwal sholat jamaah masjid Anda:\n\n'
              '1. Minta kode PIN masjid Anda dari pengembang:\n'
              '   • Telepon / WhatsApp: 00923317127861\n'
              '   • Email: mmsafiullah@yahoo.com\n\n'
              '2. Saat Anda membuka kartu masjid di tab Jamaah, gulir ke bawah ke "Masjid Committee Login".\n\n'
              '3. Masukkan PIN di sini, dan Anda dapat langsung mengubah jadwal sholat jamaah masjid Anda.',
          tr: 'Caminizin cemaat vakitlerini değiştirmek veya güncellemek için:\n\n'
              '1. Geliştiriciden caminizin PIN kodunu isteyin:\n'
              '   • Telefon / WhatsApp: 00923317127861\n'
              '   • E-posta: mmsafiullah@yahoo.com\n\n'
              '2. Cemaat sekmesinde camiyi açtığınızda alttaki "Masjid Committee Login" bölümüne gidin.\n\n'
              '3. PIN kodunu buraya girin ve caminizin cemaat vakitlerini kolayca değiştirin.',
          fr: 'Pour modifier ou mettre à jour les horaires de Jama\'at de votre mosquée :\n\n'
              '1. Demandez le code PIN de votre mosquée au développeur :\n'
              '   • Téléphone / WhatsApp : 00923317127861\n'
              '   • E-mail : mmsafiullah@yahoo.com\n\n'
              '2. Ouvrez la fiche de votre mosquée dans l\'onglet Jama\'at et descendez jusqu\'à "Masjid Committee Login".\n\n'
              '3. Entrez votre PIN ici, et vous pourrez modifier les horaires de prière de votre mosquée.',
          hi: 'अपनी मस्जिद की जमात का समय बदलने या अपडेट करने का तरीका:\n\n'
              '1. डेवलपर से अपनी मस्जिद का पिन (PIN) प्राप्त करें:\n'
              '   • फ़ोन / व्हाट्सएप: 00923317127861\n'
              '   • ईमेल: mmsafiullah@yahoo.com\n\n'
              '2. जमात टैब में मस्जिद कार्ड खोलने पर नीचे "Masjid Committee Login" पर जाएं।\n\n'
              '3. यहाँ पिन दर्ज करें, और आप अपनी मस्जिद की जमात का समय बदल सकते हैं।',
          fa: 'نحوه تغییر اوقات نماز جماعت مسجد:\n\n'
              '1. پین‌کد (PIN) مسجد خود را از توسعه‌دهنده دریافت فرمایید:\n'
              '   • تلفن / واتساپ: 00923317127861\n'
              '   • ایمیل: mmsafiullah@yahoo.com\n\n'
              '2. در برگه جماعت، کارت مسجد خود را باز کرده و در پایین به بخش "Masjid Committee Login" بروید.\n\n'
              '3. پین‌کد را اینجا وارد کنید و اوقات جماعت مسجد را تغییر دهید.',
          roman: 'Apni masjid ke auqat-e-jamat tabdeel ya update karne ka tareeqa:\n\n'
              '1. Sab se pehle developer se apni masjid ka PIN hasil karein:\n'
              '   • Phone / WhatsApp: 00923317127861\n'
              '   • Email: mmsafiullah@yahoo.com\n\n'
              '2. Jamaat tab mein jab aap apni masjid ka card kholein to neeche "Masjid Committee Login" par jayein.\n\n'
              '3. Yahan PIN code darj karein, aur aap apni masjid ke jamat timings asani se tabdeel kar sakte hain.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Masajid Directory',
          ur: 'مساجد کی فہرست کھولیں',
          sd: 'مساجد جي فهرست کوليو',
          ar: 'عرض المساجد',
          bn: 'মসজিদ তালিকা খুলুন',
          id: 'Buka Daftar Masjid',
          tr: 'Cami Listesini Aç',
          fr: 'Ouvrir les Mosquées',
          hi: 'मस्जिद सूची खोलें',
          fa: 'مشاهده لیست مساجد',
          roman: 'Masajid Directory Kholein',
        ),
        targetTabIndex: 8,
        icon: Icons.admin_panel_settings_rounded,
      );
    }

    // 2. Auto-Silent Mode in Mosque
    if (hasAny(['silent', 'slnt', 'auto silent', 'autosilent', 'silence', 'mute', 'vibrate', 'dnd', 'khamosh', 'sound off', 'awaz band', 'awaz bnd', 'سائلنٹ', 'صامت', 'خاموش', 'آٹو سائلنٹ', 'نماز میں سائلنٹ', 'مسجد سائلنٹ', 'سائلنٽ', 'آواز بند', 'خاموشی', 'حالت سکوت', 'سکوت', 'sessiz', 'mode silencieux', 'silent mode', 'mute mode'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Auto-Silent Mode in Mosque',
          ur: 'مسجد میں خودکار سائلنٹ موڈ',
          sd: 'مسجد ۾ خودڪار سائلنٽ موڊ',
          ar: 'الوضع الصامت التلقائي في المسجد',
          bn: 'মসজিদে স্বয়ংক্রিয় সাইলেন্ট মোড',
          id: 'Mode Hening Otomatis di Masjid',
          tr: 'Camide Otomatik Sessiz Mod',
          fr: 'Mode Silencieux Automatique',
          hi: 'मस्जिद में ऑटो साइलेंट मोड',
          fa: 'حالت بی‌صدا خودکار در مسجد',
        ),
        subtitle: _l10n(settings,
          en: 'Mutes phone during prayer, unmutes automatically.',
          ur: 'نماز کے دوران فون خودکار خاموش، بعد میں بحال۔',
          sd: 'نماز دوران فون پاڻمرادو سائلنٽ.',
          ar: 'كتم صوت الهاتف تلقائياً أثناء الصلاة وإعادته بعدها.',
          bn: 'নামাজের সময় ফোন সাইলেন্ট এবং পরে স্বাভাবিক হবে।',
          id: 'Senyapkan telepon saat sholat, kembalikan otomatis.',
          tr: 'Namaz sırasında telefonu susturur, sonrasında açar.',
          fr: 'Met en sourdine pendant la prière et rétablit le son après.',
          hi: 'नमाज़ के समय फ़ोन अपने आप साइलेंट और बाद में रीस्टोर होगा।',
          fa: 'بی‌صدا کردن گوشی هنگام نماز و فعال‌سازی مجدد صدا پس از آن.',
        ),
        conversationalReply: _l10n(settings,
          en: 'Auto-Silent Mode automatically puts your phone on Silent or Vibrate during prayer in the mosque so calls never disturb Salah, and restores your ringtone volume automatically afterward.\n\n'
              'How to set Auto-Silent:\n'
              '1. Tap "Open Auto-Silent Settings" below (or open Side Menu ☰ → Settings → Auto-Silent).\n'
              '2. Turn ON the Auto-Silent switch.\n'
              '3. Grant Do Not Disturb (DND) permission when Android asks.\n'
              '4. Choose Silent or Vibrate, pick which prayers to silence, and set the duration (e.g. 15–45 mins).',
          ur: 'آٹو سائلنٹ موڈ نماز کے دوران فون کو خودکار طور پر خاموش یا وائبریٹ کر دیتا ہے تاکہ مسجد میں فون نہ بجے، اور نماز ختم ہوتے ہی رنگ ٹون خودکار بحال ہو جاتی ہے۔\n\n'
              'سیٹ کرنے کا طریقہ:\n'
              '1. نیچے "سائلنٹ ترتیبات کھولیں" پر دبائیں (یا سائیڈ مینو ☰ ← Settings ← Auto-Silent کھولیں)۔\n'
              '2. Auto-Silent سوئچ آن کریں۔\n'
              '3. اینڈرائیڈ کی جانب سے Do Not Disturb (DND) کی اجازت (Allow) دیں۔\n'
              '4. سائلنٹ یا وائبریٹ موڈ، نمازیں اور دورانیہ (مثلاً 15 سے 45 منٹ) منتخب کر لیں۔',
          sd: 'خودڪار سائلنٽ موڊ نماز دوران فون کي پاڻمرادو سائلنٽ ڪندو آهي.\nسيٽ ڪرڻ جو طريقو:\n1. هيٺ ڏنل بٽڻ دٻايو (يا مينيو ☰ → Settings → Auto-Silent).\n2. سوئچ آن ڪريو ۽ DND جي اجازت ڏيو.\n3. نمازون ۽ وقت (15–45 منٽ) چونڊيو.',
          ar: 'الوضع الصامت التلقائي يكتم الهاتف أثناء الصلاة ويعيد الصوت تلقائياً.\nطريقة الضبط:\n1. اضغط أدناه (أو القائمة ☰ ← الإعدادات ← الوضع الصامت).\n2. فعّل الخيار وامنح إذن عدم الإزعاج (DND).\n3. اختر الصلوات والمدة (15-45 دقيقة).',
          bn: 'স্বয়ংক্রিয় সাইলেন্ট মোড নামাজের সময় ফোন সাইলেন্ট রাখে এবং পরে স্বাভাবিক করে।\nসেট করার নিয়ম: নিচে চাপুন → সুইচ চালু করুন → DND অনুমতি দিন → নামাজ ও সময় (১৫-৪৫ মিনিট) বেছে নিন।',
          id: 'Mode Hening Otomatis membuat ponsel hening selama sholat lalu mengembalikan volume.\nCara mengatur: Ketuk tombol di bawah → Aktifkan sakelar → Izinkan DND → Pilih sholat & durasi (15-45 menit).',
          tr: 'Otomatik Sessiz Mod namazda telefonu susturur ve sonra açar.\nNasıl ayarlanır: Aşağıya dokunun → Anahtarı açın → Rahatsız Etme (DND) izni verin → Vakitleri ve süreyi seçin.',
          fr: 'Le mode silencieux automatique coupe le son pendant la prière et le rétablit ensuite.\nComment activer : Appuyez ci-dessous → Activez l\'interrupteur → Autorisez NPD (DND) → Choisissez les prières et la durée.',
          hi: 'ऑटो साइलेंट मोड नमाज़ के दौरान फ़ोन को साइलेंट कर देता है और बाद में रिंगटोन चालू कर देता है।\nसेट करने का तरीका: नीचे टैप करें → स्विच ऑन करें → DND अनुमति दें → नमाज़ें और समय (15-45 मिनट) चुनें।',
          fa: 'حالت بی‌صدا خودکار گوشی را حین نماز سایلنت می‌کند.\nروش تنظیم: دکمه زیر را لمس کنید ← کلید را روشن کنید ← دسترسی DND را بدهید ← نمازها و مدت (۱۵ تا ۴۵ دقیقه) را انتخاب کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Auto-Silent Settings',
          ur: 'سائلنٹ ترتیبات کھولیں',
          sd: 'سائلنٽ سيٽنگس کوليو',
          ar: 'فتح إعدادات الصامت',
          bn: 'সাইলেন্ট সেটিংস খুলুন',
          id: 'Buka Pengaturan Hening',
          tr: 'Sessiz Mod Ayarlarını Aç',
          fr: 'Ouvrir Mode Silencieux',
          hi: 'साइलेंट सेटिंग्स खोलें',
          fa: 'تنظیمات حالت بی‌صدا',
        ),
        routeName: 'auto_silent',
        icon: Icons.do_not_disturb_on_rounded,
      );
    }

    // 3. Hijri Date & Moon Sighting Adjustment (Chand ki Tareekh / How to set or fix Hijri date)
    final isHijriAdjustIntent = (q.contains('hijri') || q.contains('ہجری') || q.contains('هجري') || q.contains('islamic date')) &&
        (q.contains('set') || q.contains('adjust') || q.contains('change') || q.contains('incorrect') || q.contains('wrong') || q.contains('fix') || q.contains('correct') || q.contains('galat') || q.contains('offset') || q.contains('درست') || q.contains('تبدیل') || q.contains('غلط') || q.contains('تعديل'));
    if (isHijriAdjustIntent || hasAny(['chand', 'chnd', 'moon', 'hilal', 'ruet', 'hijri adjust', 'date adjust', 'tareekh aage', 'tareekh peeche', 'tareekh pechhe', 'tareekh badal', 'date aage', 'date peeche', 'tareekh adjust', 'tareekh galat', 'date galat', 'چاند', 'رویت ہلال', 'ہجری ایڈجسٹ', 'تاریخ میں ردوبدل', 'قمری تاریخ', 'چنڊ', 'رويت', 'هلال', 'تعديل التاريخ', 'ay', 'lune', 'bulan'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Moon Sighting & Hijri Date Adjustment',
          ur: 'چاند کی تاریخ و ہجری ایڈجسٹمنٹ',
          sd: 'چنڊ جي تاريخ ۽ هجري ايڊجسٽمينٽ',
          ar: 'تعديل التاريخ الهجري ورؤية الهلال',
          bn: 'চাঁদ দেখা ও হিজরি তারিখ সমন্বয়',
          id: 'Penyesuaian Tanggal Hijriah & Hilal',
          tr: 'Hilal & Hicri Tarih Ayarlaması',
          fr: 'Ajustement Date Hégirienne & Lune',
          hi: 'चाँद देखने के अनुसार हिजरी तारीख समायोजन',
          fa: 'تنظیم تاریخ هجری بر اساس رویت هلال',
        ),
        subtitle: _l10n(settings,
          en: 'Adjust Hijri date by -2 to +2 days to match local moon sighting.',
          ur: 'مقامی چاند کی رویت کے مطابق ہجری تاریخ -2 سے +2 دن ایڈجسٹ کریں۔',
          sd: 'مقامي چنڊ مطابق تاريخ درست ڪريو.',
          ar: 'تعديل التاريخ الهجري من -2 إلى +2 يوم ليتطابق مع الرؤية المحلية.',
          bn: 'স্থানীয় চাঁদ দেখার ভিত্তিতে হিজরি তারিখ -২ থেকে +২ দিন পরিবর্তন করুন।',
          id: 'Sesuaikan tanggal Hijriah -2 hingga +2 hari sesuai rukyat hilal lokal.',
          tr: 'Yerel hilal görünümüne göre Hicri tarihi -2 ile +2 gün arasında ayarlayın.',
          fr: 'Ajustez la date hégirienne de -2 à +2 jours selon la visibilité locale.',
          hi: 'चाँद दिखने के आधार पर हिजरी तारीख -2 से +2 दिन आगे-पीछे करें।',
          fa: 'تنظیم تاریخ قمری از -۲ تا +۲ روز متناسب با رویت ماه محلی.',
        ),
        conversationalReply: _l10n(settings,
          en: 'If the Hijri date looks 1 or 2 days ahead/behind due to local moon sighting (Ruet-e-Hilal), you can easily fix it:\n\n'
              'How to set / adjust Hijri date:\n'
              '1. Tap "Adjust Hijri Date" below (or open Side Menu ☰ → Settings → Date & Time / Hijri Date Adjustment).\n'
              '2. Move the Hijri adjustment slider between -2, -1, 0, +1, or +2 days.\n'
              '3. Save — Today\'s card, Home Screen widgets, and the Islamic Calendar will immediately update to the exact local Hijri date.',
          ur: 'اگر مقامی چاند کی رویت (رویتِ ہلال) کے فرق کی وجہ سے ہجری تاریخ 1 یا 2 دن آگے یا پیچھے ہو تو آپ اسے باآسانی درست کر سکتے ہیں:\n\n'
              'ہجری تاریخ درست کرنے کا طریقہ:\n'
              '1. نیچے "ہجری تاریخ درست کریں" پر دبائیں (یا سائیڈ مینو ☰ ← Settings ← Date & Time / Hijri Date Adjustment کھولیں)۔\n'
              '2. سلائیڈر سے -2، -1، 0، +1 یا +2 دن منتخب کریں۔\n'
              '3. محفوظ کرتے ہی ہوم اسکرین، ویجٹس اور کیلنڈر پر درست مقامی ہجری تاریخ ظاہر ہو جائے گی۔',
          sd: 'چنڊ جي رويت مطابق هجري تاريخ درست ڪرڻ لاءِ هيٺ ڏنل بٽڻ دٻايو (يا مينيو ☰ → Settings → Date & Time) ۽ -2 کان +2 ڏينهن سيٽ ڪريو.',
          ar: 'لتصحيح التاريخ الهجري حسب رؤية الهلال المحلية:\n1. اضغط "تعديل التاريخ الهجري" أدناه (أو القائمة ☰ ← الإعدادات ← التاريخ والوقت).\n2. اضبط الفارق من -2 إلى +2 يوم ليتم التحديث فوراً في التطبيق والودجات.',
          bn: 'হিজরি তারিখ সঠিক করতে নিচে চাপুন (অথবা মেনু ☰ → Settings → Date & Time) এবং স্লাইডার দিয়ে -২ থেকে +২ দিন সমন্বয় করুন।',
          id: 'Jika tanggal Hijriah kurang tepat, ketuk tombol di bawah (atau Menu ☰ → Pengaturan → Tanggal & Waktu) lalu geser penyesuaian dari -2 hingga +2 hari.',
          tr: 'Hicri tarih yerel hilale göre farklıysa aşağıya dokunun (veya Menü ☰ → Ayarlar → Tarih ve Saat) ve -2 ile +2 gün arasında ayarlayın.',
          fr: 'Pour corriger la date hégirienne : appuyez ci-dessous (ou Menu ☰ → Réglages → Date & Heure) et ajustez le décalage de -2 à +2 jours.',
          hi: 'हिजरी तारीख सही करने के लिए नीचे टैप करें (या मेनू ☰ → सेटिंग्स → तारीख व समय) और स्लाइडर से -2 से +2 दिन सेट करें।',
          fa: 'برای تنظیم تاریخ هجری، دکمه زیر را بزنید (یا منو ☰ ← تنظیمات ← تاریخ و ساعت) و اختلاف را بین -۲ تا +۲ روز تنظیم کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Adjust Hijri Date',
          ur: 'ہجری تاریخ درست کریں',
          sd: 'هجري تاريخ درست ڪريو',
          ar: 'تعديل التاريخ الهجري',
          bn: 'হিজরি তারিখ ঠিক করুন',
          id: 'Sesuaikan Tanggal Hijriah',
          tr: 'Hicri Tarihi Ayarla',
          fr: 'Ajuster Date Hégirienne',
          hi: 'हिजरी तारीख सेट करें',
          fa: 'تنظیم تاریخ هجری',
        ),
        routeName: 'date_time',
        icon: Icons.brightness_medium_rounded,
      );
    }

    // 4. Notification Health / Battery Optimization / Late Alerts
    if (hasAny(['health', 'battery', 'late', 'not ringing', 'missed', 'delay', 'permission', 'background', 'auto start', 'autostart', 'الارم نہیں بجتا', 'دیر سے', 'اطلاع نہیں', 'نوٹیفکیشن مس', 'بج نہیں رہا', 'الارمس', 'بيٽري', 'صحة الإشعارات', 'pil', 'batterie', 'baterai'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Notification Health & Battery Diagnostics',
          ur: 'نوٹیفکیشن و بیٹری تشخیص',
          sd: 'اطلاع ۽ بيٽري جي چڪاس',
          ar: 'تشخيص صحة الإشعارات والبطارية',
          bn: 'নোটিফিকেশন ও ব্যাটারি ডায়াগনস্টিকস',
          id: 'Diagnostik Notifikasi & Baterai',
          tr: 'Bildirim ve Pil Teşhisi',
          fr: 'Diagnostics Notifications & Batterie',
          hi: 'सूचना और बैटरी डायग्नोस्टिक्स',
          fa: 'عیب‌یابی اعلان‌ها و باتری',
        ),
        subtitle: _l10n(settings,
          en: 'Fix missed, delayed, or silent prayer reminders on your device.',
          ur: 'فون پر تاخیر سے بجنے والے یا مس ہونے والے الارم ٹھیک کریں۔',
          sd: 'الارمس جي درستگي لاءِ چڪاس ڪريو.',
          ar: 'حل مشكلة تأخر أو اختفاء تنبيهات الصلاة على هاتفك.',
          bn: 'দেরিতে বা না বাজা নামাজের অ্যালার্ম সমাধান করুন।',
          id: 'Perbaiki pengingat sholat yang terlambat atau tidak berbunyi.',
          tr: 'Geciken veya çalmayan ezan alarmlarını düzeltin.',
          fr: 'Réparez les rappels de prière manqués ou retardés.',
          hi: 'नमाज़ के छूटने या देर से बजने वाले अलार्म ठीक करें।',
          fa: 'رفع مشکل تاخیر یا عدم پخش آلارم‌های نماز.',
        ),
        conversationalReply: _l10n(settings,
          en: 'On modern Android phones (Samsung, Xiaomi, Oppo, Vivo, Huawei), aggressive battery savers can delay or kill prayer alarms.\n\n'
              'Our Diagnostic Tool guides you to:\n'
              '1. Disable Battery Optimization for Sukkur Salah.\n'
              '2. Allow Exact Alarms and DND bypass.\n'
              '3. Enable Auto-Start in background so Azan rings exactly on time.',
          ur: 'اینڈرائیڈ فونز (خصوصاً سام سنگ، شیاؤمی، اوپو، ویوو، ہواوے) میں بیٹری سیور اکثر نماز کے الارم کو پس منظر میں بند کر دیتے ہیں۔\n\n'
              'ہماری ڈائیگنوسٹک اسکرین آپ کو 3 آسان اقدامات بتاتی ہے:\n'
              '1. ایپ کے لیے بیٹری آپٹیمائزیشن کو "Unrestricted" پر رکھیں۔\n'
              '2. "Exact Alarms" کی اجازت دیں۔\n'
              '3. آٹو سٹارٹ فعال کریں تاکہ اذان بغیر کسی تاخیر کے ٹھیک وقت پر بجے۔',
          sd: 'الارمس جي درست وقت تي وڄڻ کي يقيني بڻائڻ لاءِ بيٽري سيٽنگس درست ڪريو.',
          ar: 'تقوم أنظمة توفير البطارية في أندرويد بإيقاف تنبيهات الأذان. اضغط أدناه لفتح أداة الفحص وضبط أذونات التشغيل التلقائي.',
          bn: 'ব্যাটারি সেভার অনেক সময় আজানের অ্যালার্ম বন্ধ করে দেয়। নির্ভুল অ্যালার্মের জন্য ডায়াগনস্টিক টুল ব্যবহার করুন।',
          id: 'Penghemat baterai sering kali mematikan alarm azan. Buka diagnostik kami untuk mengaktifkan izin latar belakang.',
          tr: 'Pil tasarrufu özellikleri ezan alarmlarını geciktirebilir. Teşhis aracımızla ayarları hemen düzeltin.',
          fr: 'Les économiseurs de batterie peuvent bloquer les rappels. Utilisez notre outil de diagnostic pour autoriser l\'application en arrière-plan.',
          hi: 'फ़ोन का बैटरी सेवर अज़ान का अलार्म रोक सकता है। इसे सही करने के लिए डायग्नोस्टिक टूल खोलें।',
          fa: 'قابلیت بهینه‌سازی باتری ممکن است آلارم اذان را قطع کند. با ابزار عیب‌یابی ما این مشکل را حل کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Check Notification Health',
          ur: 'تشخیص چیک کریں',
          sd: 'چڪاس ڪريو',
          ar: 'فحص صحة التنبيهات',
          bn: 'নোটিফিকেশন স্বাস্থ্য পরীক্ষা করুন',
          id: 'Periksa Kesehatan Notifikasi',
          tr: 'Bildirim Sağlığını Kontrol Et',
          fr: 'Vérifier Notifications',
          hi: 'डायग्नोस्टिक्स जांचें',
          fa: 'بررسی وضعیت اعلان‌ها',
        ),
        routeName: 'notif_health',
        icon: Icons.health_and_safety_rounded,
      );
    }

    // 5. Islamic Hijri Calendar & Key Events
    final isAhmiyatRamzanBook = hasAny(['ahmiyat', 'ehmiyat', 'اہمیت', 'اهميت']);
    if (!isAhmiyatRamzanBook && hasAny(['hijri calendar', 'hijri calender', 'islamic calendar', 'islamic calender', 'calendar', 'calender', 'events', 'ramadan date', 'eid', 'eid date', 'shab e barat', 'ashura', 'muharram', 'rabi ul awal', 'islamic date', 'اسلامی کیلنڈر', 'ہجری کیلنڈر', 'عید', 'رمضان', 'عاشورہ', 'شب برات', 'اسلامي ڪئلينڊر', 'التقويم الهجري', 'takvim', 'calendrier', 'kalender'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Islamic Hijri Calendar & Events',
          ur: 'اسلامی ہجری کیلنڈر و ایونٹس',
          sd: 'اسلامي هجري ڪئلينڊر ۽ ايونٽس',
          ar: 'التقويم الهجري والمناسبات الإسلامية',
          bn: 'ইসলামিক হিজরি ক্যালেন্ডার ও দিবস',
          id: 'Kalender Hijriah & Hari Besar Islam',
          tr: 'Hicri Takvim ve Dini Günler',
          fr: 'Calendrier Hégirien & Événements',
          hi: 'इस्लामी हिजरी कैलेंडर और महत्वपूर्ण दिन',
          fa: 'تقویم هجری قمری و مناسبت‌های اسلامی',
        ),
        subtitle: _l10n(settings,
          en: 'View 12 Islamic months and major Muslim milestones & events.',
          ur: '12 اسلامی مہینے اور اہم دینی ایام و تاریخیں دیکھیں۔',
          sd: 'اسلامي مهينا ۽ اهم ڏينهن ڏسو.',
          ar: 'استعراض الشهور الهجرية والمناسبات الإسلامية المباركة.',
          bn: '১২টি ইসলামিক মাস এবং গুরুত্বপূর্ণ ইসলামিক দিবস দেখুন।',
          id: 'Lihat 12 bulan Hijriah dan hari-hari besar Islam.',
          tr: '12 Hicri ayı ve önemli dini günleri görüntüleyin.',
          fr: 'Consultez les 12 mois islamiques et les dates importantes.',
          hi: '12 इस्लामी महीने और महत्वपूर्ण त्यौहार देखें।',
          fa: 'مشاهده ۱۲ ماه قمری و مناسبت‌های مذهبی سال.',
        ),
        conversationalReply: _l10n(settings,
          en: 'View the complete Islamic Hijri calendar with all 12 lunar months (Muharram to Dhul-Hijjah) and blessed milestones such as Ramadan start, Laylat al-Qadr, Eid-ul-Fitr, Day of Arafah, Eid-ul-Adha, Ashura, and Shab-e-Barat. Tap below to open.',
          ur: 'تمام 12 اسلامی قمری مہینوں (محرم تا ذوالحجہ) اور اہم بابرکت ایام (آغازِ رمضان، شبِ قدر، عید الفطر، یومِ عرفہ، عید الاضحیٰ، عاشورہ، شبِ برات) کا مکمل ہجری کیلنڈر دیکھنے کے لیے نیچے دبائیں۔',
          sd: 'اسلامي ڪئلينڊر ۽ مقدس ڏينهن ڏسڻ لاءِ هيٺ دٻايو.',
          ar: 'استعرض التقويم الهجري الكامل مع أهم المناسبات مثل رمضان وعيد الفطر ويوم عرفة وعيد الأضحى وعاشوراء وشعبان.',
          bn: '১২টি হিজরি মাস এবং রমজান, শবে কদর, ঈদুল ফিতর, ঈদুল আজহা, আশুরা ইত্যাদি পবিত্র দিনগুলোর বিস্তারিত ক্যালেন্ডার দেখুন।',
          id: 'Lihat kalender Hijriah lengkap dengan 12 bulan dan hari-hari besar seperti awal Ramadhan, Lailatul Qadar, Idul Fitri, dan Idul Adha.',
          tr: 'Ramazan, Kadir Gecesi, Ramazan ve Kurban Bayramı, Aşure günü dahil tam 12 aylık Hicri takvimi inceleyin.',
          fr: 'Explorez le calendrier hégirien complet avec le début du Ramadan, Laylat al-Qadr, l\'Aïd al-Fitr et l\'Aïd al-Adha.',
          hi: 'रमज़ान, शब-ए-क़द्र, ईद-उल-फ़ित्र, ईद-उल-अज़हा और आशूरा की सही तारीखों वाला पूरा हिजरी कैलेंडर देखें।',
          fa: 'تقویم کامل هجری قمری همراه با مناسبت‌های مبارک مانند رمضان، شب قدر، عید فطر، روز عرفه و عید قربان.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Islamic Calendar',
          ur: 'ہجری کیلنڈر کھولیں',
          sd: 'هجري ڪئلينڊر کوليو',
          ar: 'عرض التقويم الهجري',
          bn: 'হিজরি ক্যালেন্ডার দেখুন',
          id: 'Buka Kalender Hijriah',
          tr: 'Hicri Takvimi Aç',
          fr: 'Voir le Calendrier',
          hi: 'हिजरी कैलेंडर खोलें',
          fa: 'مشاهده تقویم هجری',
        ),
        routeName: 'hijri_calendar',
        icon: Icons.calendar_month_rounded,
      );
    }

    // 6. Clock Styles & Themes (Analog, Digital, Mosque Wall Clock)
    if (hasAny(['clock style', 'clock face', 'analog', 'digital', 'wall clock', 'cyber', 'emerald', 'midnight', 'گھڑی کا اسٹائل', 'اینالاگ', 'ڈیجیٹل', 'وال کلاک', 'کلاک اسٹائل', 'گھڑی کی شکل'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Clock Styles & Mosque Wall Displays', 'گھڑی کے اسٹائلز و مسجد وال کلاک', 'ڪلاڪ اسٽائلز ۽ وال ڪلاڪ موڊز', 'أنماط الساعة الرقمية والتناظرية'),
        subtitle: _t(settings, 'Choose Analog, Digital, Minimalist, Emerald, or Cyber styles.', 'اینالاگ، ڈیجیٹل، کلاسک یا سائبر اسٹائل میں سے انتخاب کریں۔', 'پنهنجي پسند جو ڪلاڪ اسٽائل چونڊيو.', 'تخصيص نمط الساعة.'),
        conversationalReply: _t(settings, 
          'You can personalize your live prayer clock with multiple stunning designs: 1. Classic Analog Dial 2. Emerald Mosque Theme 3. Digital Clock 4. Minimalist Dark Dial 5. Cyber Glow. You can also turn any phone or tablet into a Mosque Wall Clock. Tap below to customize.',
          'آپ اپنی نماز گھڑی کو کئی خوبصورت انداز میں سجا سکتے ہیں: 1. کلاسک اینالاگ ڈائل 2. ایمرلڈ مسجد تھیم 3. ماڈرن ڈیجیٹل کلاک 4. منیمل ڈارک 5. سائبر گلو۔ آپ اپنے موبائل کو مسجد وال کلاک بھی بنا سکتے ہیں۔ سیٹ کرنے کے لیے نیچے دبائیں۔',
          'گھڙي جو اسٽائل تبديل ڪرڻ لاءِ هيٺ دٻايو.',
          'خصص مظهر ساعة الصلاة بأنماط متعددة مثل التناظري والرقمي وساعة الحائط المسجدية.',
        ),
        actionLabel: _t(settings, 'Customize Clock Styles', 'کلاک اسٹائلز منتخب کریں', 'ڪلاڪ اسٽائل سيٽ ڪريو', 'تخصيص أنماط الساعة'),
        routeName: 'clock_styles',
        icon: Icons.watch_later_rounded,
      );
    }

    // 7. Dark Mode, Light Mode & Color Palettes
    if (hasAny(['dark mode', 'drk md', 'night mode', 'light mode', 'theme color', 'theme', 'black mode', 'white mode', 'display customization', 'customization', 'ڈارک موڈ', 'نائٹ موڈ', 'لائٹ موڈ', 'تھیم', 'رنگین تھیم'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Dark & Light Theme Customization', 'ڈارک و لائٹ موڈ اور کلر تھیمز', 'ڊارڪ ۽ لائٽ موڊ ۽ رنگين ٿيمس', 'الوضع الداكن والفاتح وتخصيص الألوان'),
        subtitle: _t(settings, 'Switch between Dark, Light, or System Auto, and pick accent colors.', 'ڈارک موڈ، لائٹ موڈ یا سسٹم آٹو موڈ اور رنگین تھیمز منتخب کریں۔', 'ڊارڪ يا لائٽ موڊ چونڊيو.', 'التبديل بين الوضع الداكن والفاتح.'),
        conversationalReply: _t(settings, 
          'Sukkur Salah provides full eye-friendly Dark Mode (perfect for nighttime recitation & Tahajjud), crisp Light Mode, and Auto mode that syncs with your phone. You can also pick from Emerald Green, Royal Blue, Amber Gold, and Ruby palettes. Tap below to customize.',
          'سکھر صلاۃ میں آنکھوں کے لیے آرام دہ فل ڈارک موڈ (تہجد و رات کی تلاوت کے لیے بہترین)، لائٹ موڈ اور فون کے ساتھ آٹو موڈ موجود ہے۔ آپ سبز، نیلا، سنہری اور یاقوتی کلر تھیمز بھی منتخب کر سکتے ہیں۔ سیٹ کرنے کے لیے نیچے دبائیں۔',
          'ڊارڪ موڊ ۽ رنگين ٿيمس مٽائڻ لاءِ هيٺ ڏنل بٽڻ دٻايو.',
          'يدعم التطبيق الوضع الداكن المريح للعين والوضع الفاتح مع باقات ألوان متعددة.',
        ),
        actionLabel: _t(settings, 'Open Theme & Colors', 'تھیمز کھولیں', 'ٿيمس کوليو', 'تخصيص الثيم'),
        routeName: 'clock_styles',
        icon: Icons.palette_rounded,
      );
    }

    // 8. Date & Time Settings / Timezone Offset
    if (hasAny(['date time', 'timezone', 'time setting', 'phone time', 'city time', 'گھنٹے', 'ٹائم زون', 'وقت کی سیٹنگ', 'ٹائم سیٹنگ'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Date, Time & Timezone Settings', 'تاریخ، وقت اور ٹائم زون سیٹنگز', 'تاريخ، وقت ۽ ٽائم زون سيٽنگس', 'إعدادات التاريخ والوقت والمنطقة الزمنية'),
        subtitle: _t(settings, 'Configure 12/24 hour format, time offsets, and notification timezone.', '12/24 گھنٹے فارمیٹ، وقت کا فرق اور نوٹیفکیشن ٹائم زون سیٹ کریں۔', 'وقت ۽ تاريخ جي سيٽنگس درست ڪريو.', 'ضبط تنسيق الوقت وفروق التوقيت.'),
        conversationalReply: _t(settings, 
          'In Date & Time Settings, you can configure: 1. 12-hour (AM/PM) or 24-hour clock formats 2. Notification Timezone (City time vs Phone time for travelers) 3. Manual time adjustments. Tap below to open.',
          'تاریخ و وقت کی ترتیبات میں آپ: 1. 12 گھنٹے (AM/PM) یا 24 گھنٹے فارمیٹ 2. مسافروں کے لیے نوٹیفکیشن ٹائم زون 3. اور گھڑی کی باریک ایڈجسٹمنٹ سیٹ کر سکتے ہیں۔ کھولنے کے لیے نیچے دبائیں۔',
          'تاريخ ۽ وقت جون سيٽنگس تبديل ڪرڻ لاءِ هيٺ دٻايو.',
          'يمكنك ضبط المنطقة الزمنية للتنبيهات وتنسيق 12/24 ساعة من إعدادات الوقت والتاريخ.',
        ),
        actionLabel: _t(settings, 'Open Date & Time Settings', 'تاریخ و وقت ترتیبات', 'تاريخ ۽ وقت سيٽنگس', 'إعدادات التاريخ والوقت'),
        routeName: 'date_time',
        icon: Icons.schedule_rounded,
      );
    }

    // 9. Reset to Default & Factory Reset
    if (hasAny(['reset', 'rst', 'default', 'factory reset', 'restore', 'clear data', 'pehle jaisa', 'ریسٹ', 'ڈیفالٹ', 'پہلے جیسا', 'بحال', 'ڈیٹا ری سیٹ'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Reset App to Default Settings', 'ایپ کو فیکٹری ڈیفالٹ پر بحال کریں', 'ايپ کي اصل حالت ۾ بحال ڪريو', 'إعادة ضبط الإعدادات الافتراضية'),
        subtitle: _t(settings, 'Restore factory settings, theme preferences, and location.', 'تمام ترتیبات، تھیم اور لوکیشن کو اصل فیکٹری حالت پر لائیں۔', 'سيٽنگس کي اصلي حالت ۾ آڻيو.', 'استعادة الإعدادات الافتراضية للتطبيق.'),
        conversationalReply: _t(settings, 
          'You can restore all settings to their original factory defaults at any time. This resets: 1. Sukkur Jantri mode 2. Default notification sounds 3. Classic theme and colors 4. Moon adjustment back to 0. Tap below to view Settings.',
          'آپ کسی بھی وقت تمام ترتیبات کو ان کی اصل حالت پر واپس بحال کر سکتے ہیں۔ اس سے سکھر جنتری موڈ، بنیادی اذان الرٹس اور اصل تھیم بحال ہو جائے گا۔ ترتیبات دیکھنے کے لیے نیچے دبائیں۔',
          'سموريون سيٽنگس اصلي حالت ۾ بحال ڪرڻ لاءِ سيٽنگس کوليو.',
          'يمكنك استعادة جميع الإعدادات الافتراضية الأصلية من خلال شاشة الإعدادات.',
        ),
        actionLabel: _t(settings, 'Open Settings', 'سیٹنگز کھولیں', 'سيٽنگس کوليو', 'فتح الإعدادات'),
        routeName: 'settings',
        icon: Icons.restart_alt_rounded,
      );
    }

    // 10. Home Screen Widget & Lock Screen Countdown
    if (hasAny(['widget', 'wgt', 'widgt', 'home screen', 'lock screen', 'countdown', 'live countdown', 'display widget', 'وجٹ', 'ویجٹ', 'ہوم اسکرین', 'لاک اسکرین', 'کاؤنٹ ڈاؤن', 'وجيٽ'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Home Screen Prayer Widgets & Lockscreen', 'ہوم اسکرین نماز ویجٹس و لاک اسکرین', 'هوم اسڪرين نماز وجيٽس ۽ لاڪ اسڪرين', 'ودجات الشاشة الرئيسية وشاشة القفل'),
        subtitle: _t(settings, 'Add beautiful live prayer widgets on your phone home screen.', 'موبائل اسکرین پر خوبصورت لائیو نماز کارڈ شامل کریں۔', 'موبائل تي نماز جو خوبصورت وجيٽ لڳايو.', 'إضافة ودجات الصلاة للشاشة الرئيسية.'),
        conversationalReply: _t(settings, 
          'You can add live prayer countdown widgets to your Android Home Screen in two easy ways!\n\n'
          'Quick Method (Inside App):\n'
          '• Open Side Menu (☰) → tap the "+" button next to "Prayer Widgets".\n\n'
          'Manual Method (Home Screen):\n'
          '1. Long-press any empty space on your phone\'s Home Screen.\n'
          '2. Tap "Widgets" → scroll to "Sukkur Salah".\n'
          '3. Drag your preferred widget size (1x1, 2x2, or 4x2) onto your screen. Updates live offline!',
          'آپ اپنے موبائل کی ہوم اسکرین پر لائیو نماز ویجٹ دو آسان طریقوں سے لگا سکتے ہیں!\n\n'
          'آسان طریقہ (ایپ کے اندر سے):\n'
          '• سائیڈ مینو (☰) کھولیں ← "Prayer Widgets" کے سامنے "+" بٹن دبائیں۔\n\n'
          'ہوم اسکرین طریقہ:\n'
          '1. موبائل کی ہوم اسکرین پر خالی جگہ پر 2 سیکنڈ انگلی دبا کر رکھیں۔\n'
          '2. "Widgets" میں "Sukkur Salah" تلاش کریں اور پسندیدہ سائز (1x1، 2x2 یا 4x2) اسکرین پر رکھ دیں۔',
          'هوم اسڪرين تي لمبو وقت هٿ رکي وجيٽس مان سکر صلاۃ چونڊيو.',
          'أضف ودجات الصلاة المباشرة بالضغط المطول على شاشتك الرئيسية واختيار ودجات سكر صلاة.',
        ),
        badgeText: 'Home Widget',
        actionLabel: _t(settings, 'Open Settings', 'سیٹنگز کھولیں', 'سيٽنگس کوليو', 'فتح الإعدادات'),
        routeName: 'settings',
        icon: Icons.widgets_rounded,
      );
    }

    // 11. Card Sharing (HD Images for WhatsApp / Social Media)
    if (hasAny(['share', 'card', 'hd card', 'image', 'tasveer', 'whatsapp status', 'social media', 'کارڈ', 'شیئر', 'شيئر', 'مشاركة', 'تصویر', 'اسٹیٹس'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'Branded Prayer & Jama\'at Cards', 'خوبصورت نماز و جماعت شیئرنگ کارڈز', 'نماز ۽ جماعت شيئرنگ ڪارڊس', 'بطاقات مشاركة المواقيت والجماعة'),
        subtitle: _t(settings, 'Share daily timings on WhatsApp, Facebook, or save HD image.', 'واٹس ایپ اور سوشل میڈیا پر ایچ ڈی کارڈ شیئر کریں۔', 'واٽس ايپ تي خوبصورت ڪارڊ شيئر ڪريو.', 'مشاركة البطاقات الإسلامية عبر واتساب.'),
        conversationalReply: _t(settings, 
          'You can generate and share high-resolution branded Islamic prayer cards for Sukkur timings or local mosque Jama\'at schedules! Just tap the Share icon located at the top of the Today screen or Monthly screen.',
          'آپ سکھر کے روزانہ اوقات یا مساجد کے اوقاتِ جماعت کا خوبصورت ڈیزائن شدہ ایچ ڈی کارڈ واٹس ایپ پر شیئر کر سکتے ہیں! ٹوڈے اسکرین یا ماہانہ اسکرین پر موجود "Share" بٹن پر ٹیپ کریں۔',
          'اڄ جي اسڪرين مان شيئر جو بٽڻ دٻائي خوبصورت ڪارڊ ڊائون لوڊ يا شيئر ڪريو.',
          'يمكنك مشاركة بطاقات المواقيت الإسلامية عالية الدقة بالضغط على أيقونة المشاركة في شاشة اليوم أو الجدول الشهري.',
        ),
        badgeText: 'Share Feature',
        actionLabel: _t(settings, 'Go to Today (Share Card)', 'ٹوڈے اسکرین پر جائیں', 'اڄ جي اسڪرين کوليو', 'فتح شاشة اليوم'),
        targetTabIndex: 1,
        icon: Icons.share_rounded,
      );
    }

    // 11b. Azan Sound / Audio Selection (Opens AzanPreviewSheet directly!)
    final isAzanSoundQuery = (q.contains('azan') || q.contains('adhan') || q.contains('اذان') || q.contains('أذان') || q.contains('ezan') || q.contains('adzan')) &&
        !q.contains('reminder') &&
        !q.contains('reminders') &&
        !q.contains('alert') &&
        !q.contains('alerts');
    if (isAzanSoundQuery || hasAny(['azan sound', 'adhan sound', 'azan audio', 'azan voice', 'change azan', 'set azan', 'azan ringtone', 'hayya alas salah', 'اذان کی آواز', 'اذان بدلیں', 'اذان سیٹ'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Azan Sound & Voice Settings',
          ur: 'اذان کی آواز منتخب کریں',
          sd: 'اذان جو آواز چونڊيو',
          ar: 'اختيار صوت الأذان',
          bn: 'আজানের সুর নির্বাচন',
          id: 'Pengaturan Suara Azan',
          tr: 'Ezan Sesi Ayarları',
          fr: 'Paramètres du Son d\'Adhan',
          hi: 'अज़ान की आवाज़ सेटिंग्स',
          fa: 'انتخاب صدای اذان',
        ),
        subtitle: _l10n(settings,
          en: 'Preview and select Makkah, Madinah, or Hayya Alas Salah Azan.',
          ur: 'مکہ، مدینہ یا حی علی الصلاۃ کی اذان سنیں اور منتخب کریں۔',
          sd: 'مڪي، مديني يا حي علي الصلاۃ جي اذان چونڊيو.',
          ar: 'معاينة واختيار أذان مكة والمدينة أو حي على الصلاة.',
        ),
        conversationalReply: _l10n(settings,
          en: 'How to set or change Azan Sound:\n'
              '1. Tap "Choose Azan Sound" below to open the Azan Picker directly (or open Side Menu ☰ → Settings → Azan Sound).\n'
              '2. Tap the Play icon next to any Azan (Makkah, Madinah, Hayya Alas Salah, etc.) to listen and preview.\n'
              '3. Tap your favorite Azan to select and save it — all future prayer alerts will play your chosen Azan.',
          ur: 'اذان کی آواز سیٹ یا تبدیل کرنے کا طریقہ:\n'
              '1. نیچے "اذان منتخب کریں" پر دبائیں (یا سائیڈ مینو ☰ ← Settings ← Azan Sound کھولیں)۔\n'
              '2. کسی بھی اذان (مکہ، مدینہ، حی علی الصلاۃ وغیرہ) کے سامنے Play بٹن دبا کر آواز سنیں۔\n'
              '3. اپنی پسندیدہ اذان پر ٹیپ کر کے محفوظ کر لیں — آئندہ تمام نماز الرٹس میں یہی اذان بجے گی۔',
          sd: 'اذان جو آواز سيٽ ڪرڻ لاءِ هيٺ ڏنل بٽڻ دٻايو (يا مينيو ☰ → Settings → Azan Sound) ۽ پنهنجي پسند جي اذان چونڊيو.',
          ar: 'لتغيير صوت الأذان:\n1. اضغط "اختيار صوت الأذان" أدناه (أو القائمة ☰ ← الإعدادات ← صوت الأذان).\n2. استمع للأصوات المتاحة واختر الأذان المفضل لديك لحفظه فوراً.',
          bn: 'আজানের সুর সেট করতে নিচে চাপুন (অথবা মেনু ☰ → Settings → Azan Sound), প্লে করে শুনুন এবং পছন্দের আজান নির্বাচন করুন।',
          id: 'Cara mengatur suara Azan: ketuk tombol di bawah (atau Menu ☰ → Pengaturan → Suara Azan), putar pratinjau, lalu pilih Azan favorit Anda.',
          tr: 'Ezan sesini değiştirmek için aşağıya dokunun (veya Menü ☰ → Ayarlar → Ezan Sesi), dinleyin ve beğendiğiniz ezanı seçin.',
          fr: 'Pour régler le son de l\'Adhan : appuyez ci-dessous (ou Menu ☰ → Réglages → Son Adhan), écoutez et sélectionnez votre Adhan préféré.',
          hi: 'अज़ान की आवाज़ सेट करने के लिए नीचे टैप करें (या मेनू ☰ → सेटिंग्स → अज़ान साउंड), सुनें और अपनी पसंदीदा अज़ान चुनें।',
          fa: 'برای تنظیم صدای اذان، دکمه زیر را لمس کنید (یا منو ☰ ← تنظیمات ← صدای اذان)، گوش دهید و اذان دلخواه را انتخاب کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Choose Azan Sound',
          ur: 'اذان کی آواز منتخب کریں',
          sd: 'اذان چونڊيو',
          ar: 'اختيار صوت الأذان',
          bn: 'আজানের সুর বাছুন',
          id: 'Pilih Suara Azan',
          tr: 'Ezan Sesi Seç',
          fr: 'Choisir l\'Adhan',
          hi: 'अज़ान चुनें',
          fa: 'انتخاب اذان',
        ),
        routeName: 'azan_sound',
        icon: Icons.volume_up_rounded,
      );
    }

    // 12. Azan Sounds & Prayer / Jama'at Reminders (Both Reminder Types)
    if (hasAny(['azan', 'adhan', 'reminder', 'reminders', 'rmndr', 'notification', 'notif', 'sound', 'alarm', 'alrm', 'alert', 'alerts', 'beep', 'awaz', 'اذان', 'الارم', 'اطلاع', 'اطلاعات', 'آواز', 'بیپ', 'تنبيه', 'یاددہانی', 'تذكير', 'hatırlatıcı', 'rappel', 'pengingat'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Prayer Timing & Jama\'at Reminders',
          ur: 'نماز اور جماعت کے اوقات کی یاددہانی (الارم)',
          sd: 'نماز ۽ جماعت جي وقتن جا الرٽس',
          ar: 'تنبيهات أوقات الصلاة وأوقات الجماعة',
          bn: 'নামাজ ও জামাতের সময় রিমাইন্ডার',
          id: 'Pengingat Waktu Sholat & Jamaah',
          tr: 'Namaz Vakti ve Cemaat Hatırlatıcıları',
          fr: 'Rappels d\'Horaires & de Congrégation',
          hi: 'नमाज़ और जमात के समय के रिमाइंडर',
          fa: 'یادآور اوقات نماز و جماعت',
        ),
        subtitle: _l10n(settings,
          en: 'Two reminders: 1) Prayer Timing Reminder (Azan/Alert) & 2) Mosque Jama\'at Reminder.',
          ur: 'دو قسم کے الارم: 1) اوقاتِ نماز کا الارم اور 2) مسجد کی جماعت کا الارم۔',
          sd: 'ٻه الرٽس: 1) نماز جي وقت جو الرٽ 2) مسجد جي جماعت جو الرٽ.',
          ar: 'نوعان من التنبيهات: تنبيه وقت الصلاة وتنبيه وقت الجماعة بالمسجد.',
          bn: 'দুটি রিমাইন্ডার: ১) নামাজের ওয়াক্ত রিমাইন্ডার ও ২) জামাতের রিমাইন্ডার।',
          id: 'Dua jenis pengingat: 1) Waktu Sholat (Azan) & 2) Waktu Jamaah Masjid.',
          tr: 'İki hatırlatıcı: 1) Namaz Vakti (Ezan) & 2) Cami Cemaat Hatırlatıcısı.',
          fr: 'Deux rappels : 1) Heure de Prière (Adhan) & 2) Heure de Jama\'at.',
          hi: 'दो रिमाइंडर: 1) नमाज़ के समय का अलार्म व 2) मस्जिद की जमात का अलार्म।',
          fa: 'دو نوع یادآور: ۱) یادآور وقت نماز و ۲) یادآور وقت جماعت مسجد.',
        ),
        conversationalReply: _l10n(settings,
          en: 'Prayer Alerts are automatic notifications (Azan audio, gentle beep, or silent alert) that remind you on time for every prayer.\n\n'
              'Sukkur Salah has TWO separate reminder systems:\n\n'
              '1. Prayer Timing Reminder (Start of Prayer / Azan):\n'
              '• Open the Reminders tab (4th tab) via the button below.\n'
              '• Toggle alerts ON/OFF for each prayer (Intiha-e-Sehar, Fajar, Zuhar, Asr, Maghrib, Isha).\n'
              '• Choose authentic Azan sounds (Makkah, Madinah, Hayya Alas Salah) or a gentle beep, plus pre-prayer reminders.\n\n'
              '2. Jama\'at Time Reminder (Mosque Congregation):\n'
              '• Open the Jama\'at / Masajid tab (9th tab) or Jama\'at Reminders section inside Reminders.\n'
              '• Select your mosque and set how many minutes before Jama\'at (e.g. 5, 10, 15 mins) you want to be alerted so you never miss congregation.',
          ur: 'پریئر الرٹس (نماز کی اطلاعات) خودکار الارم ہیں جو ہر نماز کے وقت یا جماعت سے قبل اذان، بیپ یا نوٹیفکیشن کے ذریعے آپ کو آگاہ کرتے ہیں۔\n\n'
              'سکھر صلاۃ ایپ میں دو الگ قسم کے ریمائنڈر (الارم) موجود ہیں:\n\n'
              '1. نماز کے وقت کا ریمائنڈر (Prayer Timing Reminder):\n'
              '• نیچے بٹن دبا کر ریمائنڈرز ٹیب (چوتھا ٹیب) کھولیں۔\n'
              '• ہر نماز (انتہائے سحر، فجر، ظہر، عصر، مغرب، عشاء) کے لیے اذان یا بیپ الرٹ آن/آف کریں اور مکہ/مدینہ کی اذان منتخب کریں۔\n\n'
              '2. جماعت کے وقت کا ریمائنڈر (Jama\'at Time Reminder):\n'
              '• مساجد/جماعت ٹیب (9 واں ٹیب) یا ریمائنڈرز اسکرین میں جماعت ریمائنڈر سیکشن کھولیں۔\n'
              '• اپنی مسجد منتخب کریں اور جماعت سے 5، 10 یا 15 منٹ پہلے کا الرٹ سیٹ کریں تاکہ جماعت کبھی فوت نہ ہو۔',
          sd: 'سکر صلاۃ ۾ ٻه قسم جا الرٽس آهن:\n1. نماز جي وقت جو الرٽ (ريمائنڊرس ٽئب مان اذان يا بيپ سيٽ ڪريو).\n2. جماعت جي وقت جو الرٽ (مسجد چونڊي جماعت کان 5، 10 يا 15 منٽ اڳ الرٽ لڳايو).',
          ar: 'يتوفر في التطبيق نوعان من التنبيهات:\n1. تنبيه وقت الصلاة (الأذان): من تبويب التنبيهات اختر الأذان أو التنبيه لكل صلاة.\n2. تنبيه وقت الجماعة بالمسجد: اختر مسجدك واضبط التنبيه قبل الجماعة بـ 5 أو 10 أو 15 دقيقة.',
          bn: 'অ্যাপে দুটি রিমাইন্ডার আছে:\n১) নামাজের ওয়াক্ত রিমাইন্ডার (রিমাইন্ডারস ট্যাব থেকে আজান/অ্যালার্ম সেট করুন)।\n২) জামাতের রিমাইন্ডার (মসজিদ নির্বাচন করে জামাতের ৫, ১০ বা ১৫ মিনিট আগে অ্যালার্ম দিন)।',
          id: 'Ada DUA sistem pengingat:\n1) Pengingat Waktu Sholat (tab Pengingat: pilih suara Azan/alarm).\n2) Pengingat Waktu Jamaah Masjid (pilih masjid & atur pengingat 5-15 menit sebelum jamaah).',
          tr: 'Uygulamada İKİ ayrı hatırlatıcı vardır:\n1) Namaz Vakti Hatırlatıcısı (Ezan veya bip sesi).\n2) Cami Cemaat Hatırlatıcısı (Caminizi seçip cemaatten 5-15 dk önce uyarı ayarlayın).',
          fr: 'Deux systèmes de rappels sont disponibles :\n1) Rappel d\'Heure de Prière (Adhan ou bip).\n2) Rappel de Jama\'at (alerte 5 à 15 min avant la prière à votre mosquée).',
          hi: 'ऐप में दो अलग रिमाइंडर हैं:\n1) नमाज़ के समय का रिमाइंडर (रिमाइंडर टैब से अज़ान या बीप सेट करें)।\n2) जमात के समय का रिमाइंडर (अपनी मस्जिद चुनें और जमात से 5-15 मिनट पहले का अलार्म लगाएं)।',
          fa: 'دو نوع یادآور در برنامه وجود دارد:\n۱) یادآور وقت نماز (اذان یا هشدار در تب یادآورها).\n۲) یادآور وقت جماعت مسجد (انتخاب مسجد و تنظیم هشدار ۵ تا ۱۵ دقیقه قبل از جماعت).',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Reminders',
          ur: 'اطلاعات (ریمائنڈرز) کھولیں',
          sd: 'اطلاعون کوليو',
          ar: 'فتح التنبيهات',
          bn: 'রিমাইন্ডার খুলুন',
          id: 'Buka Pengingat',
          tr: 'Hatırlatıcıları Aç',
          fr: 'Ouvrir Rappels',
          hi: 'रिमाइंडर खोलें',
          fa: 'باز کردن یادآورها',
        ),
        targetTabIndex: 3,
        icon: Icons.notifications_active_rounded,
      );
    }

    // 13. Qibla Compass
    if (hasAny(['qibla', 'qbla', 'kibla', 'قبلہ', 'قبلو', 'القبلة', 'compass', 'kmps', 'kaaba', 'kaba', 'direction', 'سمت'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _t(settings, 'Qibla Compass', 'قبلہ رخ کمپاس', 'قبلو ڏسڻ وارو ڪمپاس', 'بوصلة القبلة'),
        subtitle: _t(settings, 'Accurate Kaaba direction with live sensor compass.', 'لائیو سنسر سے قبلہ رخ معلوم کریں۔', 'سنسر ذريعي قبلو ڏسو.', 'تحديد القبلة بالبوصلة المباشرة.'),
        conversationalReply: _t(settings, 
          'The real-time Qibla Compass is on the 8th tab in the bottom bar. It uses your device geomagnetic sensor to show the exact Kaaba direction anywhere in the world. Tap below to open.',
          'قبلہ رخ کمپاس نیچے بار میں 8 ویں نمبر پر ہے۔ یہ دنیا بھر میں کعبہ کی درست سمت اور فاصلہ دکھاتا ہے۔ کھولنے کے لیے نیچے دبائیں۔',
          'قبلي جو رخ معلوم ڪرڻ لاءِ هيٺين بٽڻ تي ٽيپ ڪريو.',
          'بوصلة القبلة الدقيقة متاحة في شريط التنقل السفلي. اضغط أدناه لفتحها.',
        ),
        actionLabel: _t(settings, 'Open Qibla', 'قبلہ کھولیں', 'قبلو کوليو', 'فتح القبلة'),
        targetTabIndex: 7,
        icon: Icons.explore_rounded,
      );
    }

    // 14. Digital Tasbeeh Counter (Question-specific for 33, 100, 500, 1000, None, Nature, Simple)
    if (hasAny(['tasbeeh', 'tasbih', 'tasbh', 'تسبیح', 'التسبيح', 'counter', 'cntr', 'dhikr', 'zikr', 'azkar', 'wird', 'ذکر', 'tesbih', 'zikir'])) {
      final isNatureOrSimple = hasAny(['nature', 'simple', 'نیچر', 'سادہ', 'طبیعت', 'طبيعة', 'بسيط', 'doğa', 'basit', 'alam', 'sederhana', 'प्रकृति', 'सरल', 'প্রকৃতি', 'সহজ']);
      final is33 = RegExp(r'\b33\b').hasMatch(q) || q.contains('۳۳');
      final is1000 = RegExp(r'\b1000\b').hasMatch(q) || q.contains('۱۰۰۰');
      final is500 = RegExp(r'\b500\b').hasMatch(q) || q.contains('۵۰۰');
      final is100 = !is1000 && (RegExp(r'\b100\b').hasMatch(q) || q.contains('۱۰۰'));
      final isNone = q.contains('none') || q.contains('unlimited') || q.contains('free');

      if (isNatureOrSimple) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Modes: Simple & Nature',
            ur: 'تسبیح موڈز: سادہ اور قدرتی (نیچر)',
            sd: 'تسبیح جا طريقا: سادو ۽ قدرتي',
            ar: 'أوضاع التسبيح: البسيط والطبيعة',
            bn: 'তাসবীহ মোড: সহজ ও প্রকৃতি',
            id: 'Mode Tasbih: Sederhana & Alam',
            tr: 'Tesbih Modları: Basit ve Doğa',
            fr: 'Modes Tasbeeh : Simple et Nature',
            hi: 'तस्बीह मोड: सरल और प्रकृति',
            fa: 'حالت‌های تسبیح: ساده و طبیعت',
          ),
          subtitle: _l10n(settings,
            en: 'Switch between classic dial and progressive nature journey.',
            ur: 'کلاسک ڈیجیٹل ڈائل اور خوبصورت قدرتی مناظر کے درمیان تبدیلی۔',
            sd: 'ڪلاسيڪل ڊائل ۽ خوبصورت قدرتي نظارن ۾ تبديلي.',
            ar: 'التبديل بين القرص الكلاسيكي ورحلة الطبيعة المتحركة.',
            bn: 'ক্লাসিক ডায়াল এবং প্রাকৃতিক রূপান্তরের মধ্যে পরিবর্তন করুন।',
            id: 'Beralih antara dial klasik dan perjalanan visual alam.',
            tr: 'Klasik kadran ve aşamalı doğa teması arasında geçiş yapın.',
            fr: 'Basculez entre le cadran classique et le paysage naturel progressif.',
            hi: 'क्लासिक डायल और प्रकृति दृश्य के बीच बदलें।',
            fa: 'تغییر بین صفحه شمارنده کلاسیک و منظره متحرک طبیعت.',
          ),
          conversationalReply: _l10n(settings,
            en: 'In the Tasbeeh screen, you can switch between two display styles using the "Simple | Nature" toggle above the bottom bar:\n\n'
                '1. Simple Mode:\n'
                'The classic clean circular digital counter with 7-segment numbers.\n\n'
                '2. Nature Mode:\n'
                'A visual landscape that transforms step-by-step as you recite dhikr:\n'
                '• 0-25% (Rain): Desert ground where each tap drops water into the pond with ripples.\n'
                '• 25-50% (Rivers): Streams flow and hills turn lush green.\n'
                '• 50-75% (Gardens): Trees sprout full canopies, flowers bloom, and butterflies appear.\n'
                '• 75-100% (Blessings): Blooming nature with peaceful sunbeams.\n\n'
                'Supported on 33, 100, 500, 1000 targets, and on "None" with a repeating 500-step cycle.',
            ur: 'تسبیح اسکرین میں آپ نیچے "Simple | Nature" بٹن کے ذریعے دو انداز منتخب کر سکتے ہیں:\n\n'
                '1. سادہ موڈ (Simple):\n'
                'کلاسک ڈیجیٹل سرکلر ڈائل جس میں 7-سیگمنٹ ہندسوں پر تسبیح کے دانے شمار ہوتے ہیں۔\n\n'
                '2. قدرتی موڈ (Nature):\n'
                'جیسے جیسے آپ تسبیح پڑھتے ہیں، منظر خوبصورت انداز میں بدلتا ہے:\n'
                '• 0-25% (Rain): صحرائی زمین جس میں ہر ٹیپ پر تالاب میں پانی کا قطرہ اور لہریں بنتی ہیں۔\n'
                '• 25-50% (Rivers): ندیاں بہتی ہیں اور پہاڑیاں سرسبز ہو جاتی ہیں۔\n'
                '• 50-75% (Gardens): درخت سرسبز ہو جاتے ہیں، پھول کھلتے ہیں اور تتلیاں اڑتی ہیں۔\n'
                '• 75-100% (Blessings): مکمل بہار اور سورج کی نرم کرنیں۔\n\n'
                'یہ موڈ 33، 100، 500، 1000 پر، اور "None" (لا محدود) پر 500 کے تسلسل کے ساتھ کام کرتا ہے۔',
            sd: 'تسبیح ۾ اوهان "سادو | قدرتي" بٽڻ سان ٻه انداز چونڊي سگهو ٿا:\n'
                '1. سادو موڊ (Simple): ڪلاسيڪل سرڪلر ڊيجيٽل ڪائونٽر.\n'
                '2. قدرتي موڊ (Nature): ذڪر سان گڏ زمين، برسات، درياءَ ۽ باغ جا خوبصورت منظر مٽجن ٿا.',
            ar: 'في شاشة التسبيح، يمكنك التبديل بين وضعي "بسيط | طبيعة":\n'
                '1. الوضع البسيط: القرص الرقمي الدائري الكلاسيكي.\n'
                '2. وضع الطبيعة: مشهد طبيعي يتحول تدريجياً مع التسبيح (المطر، الأنهار، الحدائق، البركات) مع قطرات ماء عند كل لمسة.\n'
                'يعمل مع 33، 100، 500، 1000، وبلا حدود بدورة 500 تسبيحة.',
            bn: 'তাসবীহ স্ক্রিনে "Simple | Nature" দিয়ে দুটি মোড বেছে নিতে পারেন:\n'
                '১. সাধারণ মোড: ক্লাসিক বৃত্তাকার ডিজিটাল কাউন্টার।\n'
                '২. প্রকৃতি মোড: জিকিরের সাথে সাথে মরুভূমি বৃষ্টি, নদী, বাগান ও ফুলে রূপান্তরিত হয়। ৩৩, ১০০, ৫০০, ১০০০ এবং সীমাহীন ক্ষেত্রে কার্যকর।',
            id: 'Di layar Tasbih, Anda dapat beralih antara "Sederhana | Alam":\n'
                '1. Mode Sederhana: Tampilan lingkaran digital klasik.\n'
                '2. Mode Alam: Pemandangan alam yang berubah bertahap dari hujan, sungai, kebun, hingga penuh berkah seiring bertambahnya zikir.',
            tr: 'Tesbih ekranında "Basit | Doğa" butonları arasında geçiş yapabilirsiniz:\n'
                '1. Basit Mod: Klasik dijital daire sayaç.\n'
                '2. Doğa Modu: Zikir çektikçe yağmur, nehirler, bahçeler ve bereket ile canlanan etkileşimli doğa manzarası.',
            fr: 'Dans l\'écran Tasbeeh, vous pouvez choisir entre "Simple" et "Nature" :\n'
                '1. Mode Simple : Le cadran numérique circulaire classique.\n'
                '2. Mode Nature : Un paysage qui se transforme au fil du dhikr (pluie, rivières, jardins et bénédictions) avec gouttes d\'eau à chaque tapotement.',
            hi: 'तस्बीह स्क्रीन में आप "Simple | Nature" टॉगल से चुन सकते हैं:\n'
                '1. सरल मोड: क्लासिक डिजिटल सर्कुलर काउंटर।\n'
                '2. प्रकृति मोड: ज़िक्र के साथ-साथ दृश्य बारिश, नदी, बाग और फूलों में बदलता जाता है।',
            fa: 'در صفحه تسبیح می‌توانید بین دو حالت "ساده | طبیعت" انتخاب کنید:\n'
                '۱. حالت ساده: صفحه شمارنده دایره‌ای دیجیتال کلاسیک.\n'
                '۲. حالت طبیعت: منظره‌ای زنده که با ذکر گفتن شما از بیابان به باران، رودخانه، باغ و بهار تبدیل می‌شود.',
          ),
          badgeText: 'Simple & Nature',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.nature_people_rounded,
        );
      }

      if (is33) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Target: 33 (Tasbeeh-e-Fatimah)',
            ur: 'تسبیح ہدف: 33 (تسبیحِ فاطمہ)',
            sd: 'تسبیح هدف: 33 (تسبیح فاطمه)',
            ar: 'هدف التسبيح: 33 (تسبيح فاطمة)',
            bn: 'তাসবীহ লক্ষ্য: ৩৩ (তাসবীহে ফাতিমা)',
            id: 'Target Tasbih: 33 (Tasbih Fatimah)',
            tr: 'Tesbih Hedefi: 33 (Tesbihat)',
            fr: 'Objectif Tasbih : 33 (Tasbih Fatimah)',
            hi: 'तस्बीह लक्ष्य: 33 (तस्बीह-ए-फ़ातिमा)',
            fa: 'هدف تسبیح: ۳۳ (تسبیحات حضرت زهرا)',
          ),
          subtitle: _l10n(settings,
            en: '33-count target for post-Salah Sunnah Dhikr.',
            ur: 'فرض نماز کے بعد سنت اذکار (تسبیحِ فاطمہ) کے لیے 33 کا ہدف۔',
            sd: 'فرض نماز کان پوءِ 33 ڀيرا ذڪر لاءِ هدف.',
            ar: 'هدف 33 تسبيحة للأذكار المسنونة بعد كل صلاة مفروضة.',
          ),
          conversationalReply: _l10n(settings,
            en: 'In Digital Tasbeeh, selecting "33" sets your counter target to 33 beads per cycle — specially designed for Tasbeeh-e-Fatimah after every Fard prayer:\n'
                '• 33× SubhanAllah\n'
                '• 33× Alhamdulillah\n'
                '• 33× (or 34×) Allahu Akbar\n\n'
                'As you tap, the circular progress ring fills up to 100%. On the 33rd tap, the app vibrates/alerts to let you know one cycle is complete and increments your Completed Cycles counter automatically.',
            ur: 'ڈیجیٹل تسبیح میں "33" منتخب کرنے کا مطلب ہے کہ آپ کا ہدف فی چکر 33 دانے مقرر ہو جائے گا — جو فرض نماز کے بعد تسبیحِ فاطمہ پڑھنے کے لیے خاص طور پر بنایا گیا ہے:\n'
                '• 33 مرتبہ سبحان اللہ\n'
                '• 33 مرتبہ الحمد للہ\n'
                '• 33 (یا 34) مرتبہ اللہ اکبر\n\n'
                '33 مکمل ہوتے ہی رنگ 100% بھر جائے گا، فون وائبریٹ/الارم دے گا اور آپ کا مکمل چکر (Cycle) خودکار شمار ہو جائے گا۔',
            sd: 'تسبیح ۾ "33" جو مطلب آهي تسبیح فاطمه (33 ڀيرا سبحان الله، 33 الحمدلله، 33/34 الله اڪبر). 33 مڪمل ٿيڻ تي وائبريشن ۽ سائيڪل مڪمل ٿي ويندو.',
            ar: 'اختيار "33" في المسبحة يضبط الهدف على 33 تسبيحة في كل دورة، وهو مخصص لأذكار ما بعد الصلاة (سبحان الله 33، الحمد لله 33، الله أكبر 33/34) مع اهتزاز عند اكتمال الدورة.',
          ),
          badgeText: 'Target: 33',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.fingerprint_rounded,
        );
      }

      if (is100) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Target: 100',
            ur: 'تسبیح ہدف: 100',
            sd: 'تسبیح هدف: 100',
            ar: 'هدف التسبيح: 100',
          ),
          subtitle: _l10n(settings,
            en: '100-count target for daily Sunnah Azkar.',
            ur: 'روزانہ 100 مرتبہ مسنون اذکار (استغفار، درود، سبحان اللہ وبحمدہ) کا ہدف۔',
            sd: 'روزاني 100 ڀيرا ذڪر لاءِ هدف.',
            ar: 'هدف 100 للأذكار اليومية المسنونة.',
          ),
          conversationalReply: _l10n(settings,
            en: 'In Digital Tasbeeh, selecting "100" sets your target to 100 counts per cycle — ideal for daily Sunnah Azkar such as:\n'
                '• 100× SubhanAllahi wa bihamdihi\n'
                '• 100× Astaghfirullah\n'
                '• 100× Durood Sharif or La ilaha illallah\n\n'
                'The circular progress badge shows your live percentage (0% to 100%) and vibrates/alerts as soon as you complete 100 counts.',
            ur: 'ڈیجیٹل تسبیح میں "100" منتخب کرنے سے آپ کا ہدف 100 مقرر ہو جاتا ہے — جو روزانہ کے مسنون اذکار کے لیے بہترین ہے:\n'
                '• 100 مرتبہ سبحان اللہ وبحمدہ\n'
                '• 100 مرتبہ استغفار\n'
                '• 100 مرتبہ درود شریف یا کلمہ طیبہ\n\n'
                '100 مکمل ہوتے ہی وائبریشن/آواز کے ساتھ آپ کا چکر مکمل شمار ہو جاتا ہے۔',
            sd: 'تسبیح ۾ "100" روزاني 100 ڀيرا استغفار، درود شريف يا سبحان الله وبحمده پڙهڻ لاءِ هدف آهي.',
            ar: 'اختيار "100" يضبط الهدف على 100 تسبيحة للأذكار اليومية مثل الاستغفار والصلاة على النبي ﷺ وسبحان الله وبحمده 100 مرة.',
          ),
          badgeText: 'Target: 100',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.fingerprint_rounded,
        );
      }

      if (is500) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Target: 500',
            ur: 'تسبیح ہدف: 500',
            sd: 'تسبیح هدف: 500',
            ar: 'هدف التسبيح: 500',
          ),
          subtitle: _l10n(settings,
            en: '500-count target for extended daily Wazifa & Durood.',
            ur: 'طویل وظائف، درود شریف اور استغفار کے لیے 500 کا ہدف۔',
            sd: 'وظيفن ۽ درود شريف لاءِ 500 جو هدف.',
            ar: 'هدف 500 للأوراد اليومية المطولة.',
          ),
          conversationalReply: _l10n(settings,
            en: 'In Digital Tasbeeh, selecting "500" sets your counter target to 500 counts per cycle — ideal for extended daily Wazifa, Durood Sharif, or Istighfar sessions. The progress ring tracks your percentage up to 500 and triggers a completion alert + cycle increment when you reach 500.',
            ur: 'ڈیجیٹل تسبیح میں "500" منتخب کرنے سے آپ کا ہدف 500 مقرر ہو جاتا ہے — جو طویل روزانہ وظائف، درود شریف اور استغفار کے لیے موزوں ہے۔ 500 مکمل ہوتے ہی الرٹ اور چکر مکمل شمار ہوتا ہے۔',
            sd: 'تسبیح ۾ "500" وڏي روزاني ذڪر ۽ درود شريف لاءِ هدف آهي.',
            ar: 'اختيار "500" يضبط هدف المسبحة على 500 تسبيحة للأوراد المطولة مع تنبيه عند الاكتمال.',
          ),
          badgeText: 'Target: 500',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.fingerprint_rounded,
        );
      }

      if (is1000) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Target: 1000',
            ur: 'تسبیح ہدف: 1000',
            sd: 'تسبیح هدف: 1000',
            ar: 'هدف التسبيح: 1000',
          ),
          subtitle: _l10n(settings,
            en: '1000-count target for major daily Dhikr & Durood.',
            ur: 'بڑے روزانہ اذکار (1000 مرتبہ درود، کلمہ یا استغفار) کا ہدف۔',
            sd: '1000 ڀيرا روزاني ذڪر لاءِ هدف.',
            ar: 'هدف 1000 للأذكار اليومية الكبرى.',
          ),
          conversationalReply: _l10n(settings,
            en: 'In Digital Tasbeeh, selecting "1000" sets your counter target to 1000 counts per cycle — ideal for major daily Dhikr goals (like 1000× Durood Sharif, Istighfar, or Kalima). The progress ring tracks 0% to 100% and alerts you as soon as 1000 is reached.',
            ur: 'ڈیجیٹل تسبیح میں "1000" منتخب کرنے سے آپ کا ہدف 1000 مقرر ہو جاتا ہے — جو روزانہ 1000 مرتبہ درود شریف، استغفار یا کلمہ طیبہ پڑھنے کے لیے بہترین ہے۔ 1000 مکمل ہوتے ہی فون آپ کو وائبریشن/آواز سے مطلع کر دیتا ہے۔',
            sd: 'تسبیح ۾ "1000" روزاني 1000 ڀيرا درود شريف يا ذڪر مڪمل ڪرڻ لاءِ هدف آهي.',
            ar: 'اختيار "1000" يضبط هدف المسبحة على 1000 تسبيحة لمتابعة الأذكار الكبرى حتى الاكتمال.',
          ),
          badgeText: 'Target: 1000',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.fingerprint_rounded,
        );
      }

      if (isNone) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          title: _l10n(settings,
            en: 'Tasbeeh Target: None (Unlimited)',
            ur: 'تسبیح ہدف: لامحدود (بغیر حد)',
            sd: 'تسبیح هدف: لامحدود',
            ar: 'هدف التسبيح: مفتوح (بدون حد)',
          ),
          subtitle: _l10n(settings,
            en: 'Free unlimited counting with no target limit.',
            ur: 'بغیر کسی مقررہ حد کے آزادانہ ذکر شمار کریں۔',
            sd: 'بغير ڪنهن حد جي ذڪر ڳڻيو.',
            ar: 'عد مفتوح بدون حد أقصى.',
          ),
          conversationalReply: _l10n(settings,
            en: 'Selecting "None" in Digital Tasbeeh puts the counter in unlimited free-counting mode so you can keep counting Dhikr without stopping at a fixed target.',
            ur: 'ڈیجیٹل تسبیح میں "None" منتخب کرنے سے کاؤنٹر لامحدود موڈ میں چلا جاتا ہے، یعنی آپ بغیر کسی حد کے جتنا چاہیں ذکر شمار کر سکتے ہیں۔',
            sd: 'تسبیح ۾ "None" چونڊڻ سان اوهان بغير ڪنهن حد جي ذڪر ڳڻي سگهو ٿا.',
            ar: 'اختيار "بدون حد" يتيح لك التسبيح بحرية دون التوقف عند رقم محدد.',
          ),
          badgeText: 'Unlimited',
          actionLabel: _l10n(settings, en: 'Open Tasbeeh', ur: 'تسبیح کھولیں', sd: 'تسبیح کوليو', ar: 'فتح التسبيح'),
          targetTabIndex: 6,
          icon: Icons.fingerprint_rounded,
        );
      }

      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _t(settings, 'Digital Tasbeeh Counter', 'ڈیجیٹل تسبیح کاؤنٹر', 'ڊجيٽل تسبیح ڪائونٽر', 'مسبحة الكترونية'),
        subtitle: _t(settings, 'Targets: None, 33, 100, 500, 1000 with sound & vibration.', 'اہداف: None, 33, 100, 500, 1000 مع آواز اور وائبریشن۔', 'آواز ۽ وائبريشن سان اذڪار ڳڻيو.', 'عداد التسبيح الرقمي مع الصوت والاهتزاز.'),
        conversationalReply: _t(settings, 
          'The Digital Tasbeeh Counter is on the 7th tab. You can choose targets (None, 33 for Tasbeeh-e-Fatimah, 100, 500, or 1000), enable sound & vibration feedback, track completed cycles, and switch themes. Tap below to open.',
          'ڈیجیٹل تسبیح کاؤنٹر 7 ویں ٹیب پر موجود ہے۔ اس میں None، 33 (تسبیحِ فاطمہ)، 100، 500 اور 1000 کے اہداف، وائبریشن، آواز اور چکر (Cycles) کا شمار شامل ہے۔ کھولنے کے لیے نیچے دبائیں۔',
          'ڊجيٽل تسبیح ڪائونٽر 7 هين نمبر تي موجود آهي. ان ۾ 33، 100، 500 ۽ 1000 جا هدف شامل آهن.',
          'المسبحة الإلكترونية متاحة في علامة التبويب السابعة بأهداف (33، 100، 500، 1000 أو مفتوح). اضغط أدناه للبدء.',
        ),
        actionLabel: _t(settings, 'Open Tasbeeh', 'تسبیح کھولیں', 'تسبیح کوليو', 'فتح التسبيح'),
        targetTabIndex: 6,
        icon: Icons.fingerprint_rounded,
      );
    }

    // 15. Holy Quran (15-Line & 16-Line Mushaf + Translations)
    if (hasAny(['quran', 'qrn', 'قرآن', 'القرآن', 'mushaf', '15 line', '15-line', '16 line', '16-line', '15 سطری', '16 سطری', 'surah', 'surat', 'parah', 'sipara', 'juz', 'تلاوت', 'kuran', 'coran'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'Holy Quran (15-Line & 16-Line Mushaf)',
          ur: 'قرآن پاک (15 اور 16 سطری مصحف و تراجم)',
          sd: 'قرآن پاڪ (15 ۽ 16 سٽي مصحف ۽ ترجمو)',
          ar: 'القرآن الكريم (مصحف 15 و 16 سطراً والتراجم)',
          bn: 'পবিত্র কুরআন (১৫ ও ১৬ লাইনের মুসহাফ ও অনুবাদ)',
          id: 'Al-Qur\'an (Mushaf 15 & 16 Baris + Terjemahan)',
          tr: 'Kuran-ı Kerim (15 ve 16 Satır Mushaf & Meal)',
          fr: 'Saint Coran (Mushaf 15 & 16 Lignes + Traduction)',
          hi: 'पवित्र क़ुरआन (15 व 16 लाइन मुसहफ़ और अनुवाद)',
          fa: 'قرآن کریم (مصحف ۱۵ و ۱۶ خطی همراه با ترجمه)',
        ),
        subtitle: _l10n(settings,
          en: 'Both 15-Line & 16-Line Quran Mushaf, Surah/Parah index & translations.',
          ur: '15 سطری اور 16 سطری دونوں مصاحف، سورت و پارہ فہرست اور تراجم۔',
          sd: '15 ۽ 16 سٽي قرآن پاڪ، سورتن ۽ پارن جي لسٽ ۽ ترجمو.',
          ar: 'يتوفر مصحف 15 سطراً ومصحف 16 سطراً مع الفهرس والتراجم.',
          bn: '১৫ ও ১৬ লাইনের মুসহাফ, সূরা ও পারার সূচিপত্র এবং অনুবাদ।',
          id: 'Tersedia Mushaf 15 baris & 16 baris dengan indeks Surah/Juz.',
          tr: '15 ve 16 satırlı Mushaf seçenekleri, Sure/Cüz fihristi ve meal.',
          fr: 'Éditions 15 et 16 lignes du Mushaf avec index des sourates et juz.',
          hi: '15 लाइन और 16 लाइन दोनों मुसहफ़, सूरह/पारा सूची व अनुवाद।',
          fa: 'هر دو نسخه ۱۵ خطی و ۱۶ خطی مصحف همراه با فهرست سوره‌ها و ترجمه.',
        ),
        conversationalReply: _l10n(settings,
          en: 'Sukkur Salah includes TWO complete Holy Quran Mushaf editions on the Quran tab (5th tab):\n'
              '1. 15-Line Mushaf (Saudi / Hifz standard)\n'
              '2. 16-Line Mushaf (Pakistani / Indo-Pak standard)\n\n'
              'You also get full 114-Surah & 30-Parah (Juz) index, Ayah translations, bookmarks, night reading mode, and auto-resume. Tap below to open.',
          ur: 'سکھر صلاۃ کے قرآن ٹیب (5 واں ٹیب) میں قرآنِ پاک کے دو مکمل مصاحف موجود ہیں:\n'
              '1. 15 سطری مصحف (حفاظِ کرام و سعودی معیار)\n'
              '2. 16 سطری مصحف (پاکستانی / برصغیر معیار)\n\n'
              'اس کے علاوہ 114 سورتوں اور 30 پاروں کی فہرست، تراجم، بک مارکس اور نائٹ موڈ بھی شامل ہیں۔ کھولنے کے لیے نیچے دبائیں۔',
          sd: 'قرآن ٽئب ۾ 15 سٽي ۽ 16 سٽي ٻئي مڪمل قرآن پاڪ، سورتن ۽ پارن جي فهرست ۽ ترجمو موجود آهي. پڙهڻ لاءِ هيٺ دٻايو.',
          ar: 'يتضمن تبويب القرآن الكريم نسختين كاملتين: مصحف 15 سطراً ومصحف 16 سطراً، مع فهرس السور والأجزاء والتراجم والعلامات المرجعية.',
          bn: 'কুরআন ট্যাবে ১৫ লাইন এবং ১৬ লাইন — উভয় মুসহাফই সম্পূর্ণভাবে রয়েছে, সাথে সূরা ও পারা সূচিপত্র এবং অনুবাদ।',
          id: 'Tab Al-Qur\'an menyediakan DUA edisi lengkap: Mushaf 15 baris dan Mushaf 16 baris, lengkap dengan indeks Surah/Juz dan terjemahan.',
          tr: 'Kuran sekmesinde hem 15 satır hem de 16 satır Mushaf sürümleri, sure/cüz fihristi ve mealler yer almaktadır.',
          fr: 'L\'onglet Coran propose deux éditions complètes : Mushaf 15 lignes et Mushaf 16 lignes, avec index et traductions.',
          hi: 'क़ुरआन टैब में 15 लाइन और 16 लाइन दोनों मुसहफ़, 114 सूरह व 30 पारे और अनुवाद उपलब्ध हैं।',
          fa: 'در تب قرآن هر دو نسخه کامل مصحف ۱۵ خطی و ۱۶ خطی همراه با فهرست سوره‌ها، جزءها و ترجمه موجود است.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Quran',
          ur: 'قرآن کھولیں',
          sd: 'قرآن کوليو',
          ar: 'فتح القرآن',
          bn: 'কুরআন খুলুন',
          id: 'Buka Al-Qur\'an',
          tr: 'Kuran\'ı Aç',
          fr: 'Ouvrir le Coran',
          hi: 'क़ुरआन खोलें',
          fa: 'مشاهده قرآن',
        ),
        targetTabIndex: 4,
        icon: Icons.menu_book_rounded,
      );
    }

    // 16. Islamic Books (Ahmiyat-e-Ramzan & Munajat-e-Maqbool + Manzils 1–7)
    final isManzilgahMosque = q.contains('manzilgah') || q.contains('منزل گاہ') || q.contains('منزلگاه');
    final isManzilQuery = !isManzilgahMosque &&
        hasAny(['manzil', 'manzils', 'منزل', 'منازل']);
    final isRamzanBookQuery = hasAny(['ahmiyat', 'ehmiyat', 'اہمیّت', 'اہمیت', 'اهميت', 'ramzan book', 'ramadan book', 'کتاب رمضان']);
    final isMunajatQuery = hasAny(['munajat', 'munajaat', 'مناجات', 'maqbool']);

    if (isManzilQuery || isRamzanBookQuery || isMunajatQuery || hasAny(['book', 'books', 'bks', 'کتاب', 'ڪتاب', 'كتب', 'dua', 'duain', 'دعائیں'])) {
      if (isManzilQuery) {
        int? manzilNum;
        final numMatch = RegExp(r'(?:manzil|منزل)\s*(?:no\.?|number|نمبر)?\s*(\d)').firstMatch(q);
        if (numMatch != null) {
          manzilNum = int.tryParse(numMatch.group(1)!);
        } else if (RegExp(r'\b(1|1st|first|pehli|pahli)\b').hasMatch(q) || q.contains('پہلی') || q.contains('پهرين')) {
          manzilNum = 1;
        } else if (RegExp(r'\b(2|2nd|second|doosri|dusri)\b').hasMatch(q) || q.contains('دوسری') || q.contains('ٻي') || q.contains('ٻين')) {
          manzilNum = 2;
        } else if (RegExp(r'\b(3|3rd|third|teesri|tisri)\b').hasMatch(q) || q.contains('تیسری') || q.contains('ٽين')) {
          manzilNum = 3;
        } else if (RegExp(r'\b(4|4th|fourth|chauthi|chothi)\b').hasMatch(q) || q.contains('چوتھی') || q.contains('چوٿين')) {
          manzilNum = 4;
        } else if (RegExp(r'\b(5|5th|fifth|panchwin|panchvi)\b').hasMatch(q) || q.contains('پانچویں') || q.contains('پنجين')) {
          manzilNum = 5;
        } else if (RegExp(r'\b(6|6th|sixth|chhati|chhatti)\b').hasMatch(q) || q.contains('چھٹی') || q.contains('ڇھين') || q.contains('ڇهين')) {
          manzilNum = 6;
        } else if (RegExp(r'\b(7|7th|seventh|satwin|satvi)\b').hasMatch(q) || q.contains('ساتویں') || q.contains('ستين')) {
          manzilNum = 7;
        }

        const manzilMeta = {
          1: ['1st Manzil (Saturday)', 'پہلی منزل (ہفتہ)', 'پهرين منزل (هفتو)', 'المنزل الأول (السبت)'],
          2: ['2nd Manzil (Sunday)', 'دوسری منزل (اتوار)', 'ٻين منزل (آچر)', 'المنزل الثاني (الأحد)'],
          3: ['3rd Manzil (Monday)', 'تیسری منزل (پیر)', 'ٽين منزل (سومر)', 'المنزل الثالث (الاثنين)'],
          4: ['4th Manzil (Tuesday)', 'چوتھی منزل (منگل)', 'چوٿين منزل (اڱارو)', 'المنزل الرابع (الثلاثاء)'],
          5: ['5th Manzil (Wednesday)', 'پانچویں منزل (بدھ)', 'پنجين منزل (اربع)', 'المنزل الخامس (الأربعاء)'],
          6: ['6th Manzil (Thursday)', 'چھٹی منزل (جمعرات)', 'ڇهين منزل (خميس)', 'المنزل السادس (الخميس)'],
          7: ['7th Manzil (Friday)', 'ساتویں منزل (جمعہ)', 'ستين منزل (جمعو)', 'المنزل السابع (الجمعة)'],
        };

        const manzilPages = {
          1: 10,
          2: 28,
          3: 48,
          4: 66,
          5: 86,
          6: 102,
          7: 120,
        };

        if (manzilNum != null && manzilNum >= 1 && manzilNum <= 7) {
          final meta = manzilMeta[manzilNum]!;
          final page = manzilPages[manzilNum]!;
          final title = _t(settings, meta[0], meta[1], meta[2], meta[3]);
          return AssistantResult(
            type: AssistantResultType.appNavigation,
            routeName: 'munajat_manzil',
            bookPageNumber: page,
            bookTitle: title,
            title: _t(settings, 
              'Munajat-e-Maqbool — ${meta[0]}',
              'مناجاتِ مقبول — ${meta[1]}',
              'مناجات مقبول — ${meta[2]}',
              'المناجاة المقبولة — ${meta[3]}',
            ),
            subtitle: _t(settings, 
              'Page $page • Daily accepted prayers by Hazrat Maulana Ashraf Ali Thanvi (RA).',
              'صفحہ $page • حضرت مولانا اشرف علی تھانوی رحمہ اللہ کی مرتب کردہ مسنون دعائیں۔',
              'صفحو $page • حضرت مولانا اشرف علي ٿانوي رحمه الله جون مسنون دعائون.',
              'صفحة $page • أدعية مأثورة يومية للشيخ أشرف علي التهانوي رحمه الله.',
            ),
            conversationalReply: _t(settings, 
              '${meta[0]} (Page $page) of Munajat-e-Maqbool is ready to read. Tap below to open it directly in the reader:',
              'مناجاتِ مقبول کی ${meta[1]} (صفحہ $page) پڑھنے کے لیے تیار ہے۔ ریڈر میں کھولنے کے لیے نیچے بٹن دبائیں:',
              'مناجات مقبول جي ${meta[2]} تيار آهي. پڙهڻ لاءِ هيٺ بٽڻ دٻايو:',
              '${meta[3]} جاهز للقراءة في المناجاة المقبولة. اضغط أدناه لفتحه في القارئ:',
            ),
            badgeText: meta[0],
            actionLabel: _t(settings, 'Open ${meta[0]}', '${meta[1]} کھولیں', '${meta[2]} کوليو', 'فتح ${meta[3]}'),
            targetTabIndex: 5,
            icon: Icons.auto_stories_rounded,
          );
        }

        // General Manzil query (all 7 Manzils) -> Open Munajat Index
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          routeName: 'munajat_index',
          title: _t(settings, 
            'Munajat-e-Maqbool (7 Daily Manzils)',
            'مناجاتِ مقبول (7 روزانہ منازل)',
            'مناجات مقبول (7 منزلون)',
            'المناجاة المقبولة (7 منازل يومية)',
          ),
          subtitle: _t(settings, 
            'Saturday to Friday daily Quranic & Prophetic prayers.',
            'ہفتہ تا جمعہ روزانہ کی مسنون دعائیں۔',
            'هفتي کان جمعي تائين روزاني دعائون.',
            'أدعية يومية من السبت إلى الجمعة.',
          ),
          conversationalReply: _t(settings, 
            'Munajat-e-Maqbool (by Hazrat Maulana Ashraf Ali Thanvi RA) is divided into 7 daily Manzils:\n'
            '• 1st Manzil — Saturday\n• 2nd Manzil — Sunday\n• 3rd Manzil — Monday\n• 4th Manzil — Tuesday\n• 5th Manzil — Wednesday\n• 6th Manzil — Thursday\n• 7th Manzil — Friday\n\nTap below to open the 7-Manzil index:',
            'مناجاتِ مقبول (از حضرت مولانا اشرف علی تھانوی رحمہ اللہ) کو 7 روزانہ منازل میں تقسیم کیا گیا ہے:\n'
            '• پہلی منزل — ہفتہ\n• دوسری منزل — اتوار\n• تیسری منزل — پیر\n• چوتھی منزل — منگل\n• پانچویں منزل — بدھ\n• چھٹی منزل — جمعرات\n• ساتویں منزل — جمعہ\n\nمناجات کی فہرست کھولنے کے لیے نیچے بٹن دبائیں۔',
            'مناجات مقبول 7 روزاني منزلن (هفتي کان جمعي تائين) تي مشتمل آهي. فهرست کولڻ لاءِ هيٺ دٻايو.',
            'تنقسم المناجاة المقبولة إلى 7 منازل يومية من السبت إلى الجمعة. اضغط أدناه لفتح الفهرس.',
          ),
          badgeText: '7 Manzils',
          actionLabel: _t(settings, 'Open Munajat Index', 'فہرست مناجات کھولیں', 'مناجات جي لسٽ کوليو', 'فتح فهرس المناجاة'),
          targetTabIndex: 5,
          icon: Icons.auto_stories_outlined,
        );
      }

      // Check Ahmiyat-e-Ramzan queries
      if (isRamzanBookQuery) {
        int? topicNum;
        final numMatch = RegExp(r'(?:topic|chapter|bab|baab|موضوع|باب|نمبر)\s*(\d{1,2})').firstMatch(q);
        if (numMatch != null) {
          topicNum = int.tryParse(numMatch.group(1)!);
        } else {
          if (RegExp(r'\b(1|1st|first|pehla|pahla)\b').hasMatch(q) || q.contains('پہلا') || q.contains('پھريون')) {
            topicNum = 1;
          } else if (RegExp(r'\b(2|2nd|second|doosra|dusra)\b').hasMatch(q) || q.contains('دوسرا') || q.contains('ٻيو')) {
            topicNum = 2;
          } else if (RegExp(r'\b(3|3rd|third|teesra|tisra)\b').hasMatch(q) || q.contains('تیسرا') || q.contains('ٽيون')) {
            topicNum = 3;
          } else if (RegExp(r'\b(4|4th|fourth|chautha|chotha)\b').hasMatch(q) || q.contains('چوتھا') || q.contains('چوٿون')) {
            topicNum = 4;
          } else if (RegExp(r'\b(5|5th|fifth|panchwan)\b').hasMatch(q) || q.contains('پانچواں') || q.contains('پنجون')) {
            topicNum = 5;
          } else if (RegExp(r'\b(6|6th|sixth|chatha)\b').hasMatch(q) || q.contains('چھٹا') || q.contains('ڇھون')) {
            topicNum = 6;
          } else if (RegExp(r'\b(7|7th|seventh|saatwan)\b').hasMatch(q) || q.contains('ساتواں') || q.contains('ستون')) {
            topicNum = 7;
          } else if (RegExp(r'\b(8|8th|eighth|aathwan)\b').hasMatch(q) || q.contains('آٹھواں') || q.contains('اٺون')) {
            topicNum = 8;
          } else if (RegExp(r'\b(9|9th|ninth|nawwan)\b').hasMatch(q) || q.contains('نواں') || q.contains('نائين')) {
            topicNum = 9;
          } else if (RegExp(r'\b(10|10th|tenth|daswan)\b').hasMatch(q) || q.contains('دسواں') || q.contains('ڏهون')) {
            topicNum = 10;
          }
        }

        if (topicNum != null && topicNum >= 1 && topicNum <= AhmiyatRamzanData.topics.length) {
          final topic = AhmiyatRamzanData.topics[topicNum - 1];
          final qLang = detectQueryLanguage(_currentQuery, settings: settings);
          final topicTitle = topic.getTitle(qLang);
          return AssistantResult(
            type: AssistantResultType.appNavigation,
            routeName: 'ahmiyat_ramzan_topic',
            bookPageNumber: topic.page,
            bookTitle: topicTitle,
            title: _t(settings, 
              'Ahmiyat-e-Ramzan — Topic $topicNum',
              'اہمیتِ رمضان — باب $topicNum: $topicTitle',
              'اهميت رمضان — باب $topicNum: $topicTitle',
              'أهمية رمضان — الموضوع $topicNum',
            ),
            subtitle: _t(settings, 
              'Page ${topic.page} • $topicTitle',
              'صفحہ ${topic.page} • $topicTitle',
              'صفحو ${topic.page} • $topicTitle',
              'صفحة ${topic.page} • $topicTitle',
            ),
            conversationalReply: _t(settings, 
              'Topic $topicNum: "$topicTitle" (Page ${topic.page}) of Ahmiyat-e-Ramzan is ready to read. Tap below to open it directly in the reader:',
              'اہمیتِ رمضان کا باب $topicNum: "$topicTitle" (صفحہ ${topic.page}) پڑھنے کے لیے تیار ہے۔ ریڈر میں کھولنے کے لیے نیچے بٹن دبائیں:',
              'اهميت رمضان جو باب $topicNum: "$topicTitle" تيار آهي. پڙهڻ لاءِ هيٺ دٻايو:',
              'الموضوع $topicNum: "$topicTitle" جاهز للقراءة في كتاب أهمية رمضان. اضغط أدناه لفتحه في القارئ:',
            ),
            badgeText: 'Topic $topicNum',
            actionLabel: _t(settings, 
              'Open Chapter $topicNum',
              'باب $topicNum کھولیں',
              'باب $topicNum کوليو',
              'فتح الموضوع $topicNum',
            ),
            targetTabIndex: 5,
            icon: Icons.menu_book_rounded,
          );
        }

        // Ahmiyat-e-Ramzan Index (no topic specified)
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          routeName: 'ahmiyat_ramzan_index',
          title: _t(settings, 
            'Ahmiyat-e-Ramzan (Index)',
            'اہمیتِ رمضان (فہرست ابواب)',
            'اهميت رمضان (فهرست)',
            'أهمية رمضان (الفهرس)',
          ),
          subtitle: _t(settings, 
            'Complete topics & rulings of Ramadan-ul-Mubarak.',
            'رمضان المبارک کے فضائل، احکام اور مسائل کی مکمل فہرست۔',
            'رمضان المبارڪ جي فضائل ۽ احڪام جي مڪمل فهرست.',
            'فهرس موضوعات وأحكام شهر رمضان المبارك.',
          ),
          conversationalReply: _t(settings, 
            'Ahmiyat-e-Ramzan index contains all 14 chapters and topics of Ramadan rulings and virtues. Tap below to open the index:',
            'اہمیتِ رمضان کی فہرست 14 ابواب اور فضائل و مسائل پر مشتمل ہے۔ فہرست کھولنے کے لیے نیچے بٹن دبائیں:',
            'اهميت رمضان جي فھرست کولڻ لاءِ هيٺ ڏنل بٽڻ دٻايو:',
            'يحتوي فهرس كتاب أهمية رمضان على 14 موضوعاً وباباً. اضغط أدناه لفتح الفهرس:',
          ),
          badgeText: '14 Topics',
          actionLabel: _t(settings, 
            'Open Ahmiyat-e-Ramzan Index',
            'فہرست اہمیتِ رمضان کھولیں',
            'اهميت رمضان جي لسٽ کوليو',
            'فتح فهرس أهمية رمضان',
          ),
          targetTabIndex: 5,
          icon: Icons.menu_book_rounded,
        );
      }

      // Check Munajat-e-Maqbool general query
      if (isMunajatQuery) {
        return AssistantResult(
          type: AssistantResultType.appNavigation,
          routeName: 'munajat_index',
          title: _t(settings, 
            'Munajat-e-Maqbool (7 Daily Manzils)',
            'مناجاتِ مقبول (7 روزانہ منازل)',
            'مناجات مقبول (7 منزلون)',
            'المناجاة المقبولة (7 منازل يومية)',
          ),
          subtitle: _t(settings, 
            'Saturday to Friday daily Quranic & Prophetic prayers.',
            'ہفتہ تا جمعہ روزانہ کی مسنون دعائیں۔',
            'هفتي کان جمعي تائين روزاني دعائون.',
            'أدعية يومية من السبت إلى الجمعة.',
          ),
          conversationalReply: _t(settings, 
            'Munajat-e-Maqbool index contains all 7 daily Manzils from Saturday to Friday. Tap below to open the Munajat index:',
            'مناجاتِ مقبول کی فہرست ہفتہ تا جمعہ تمام 7 روزانہ منازل پر مشتمل ہے۔ مناجات کی فہرست کھولنے کے لیے نیچے بٹن دبائیں:',
            'مناجات مقبول جي لسٽ ۾ 7 روزاني منزلون موجود آهن. فهرست کولڻ لاءِ هيٺ دٻايو:',
            'يحتوي فهرس المناجاة المقبولة على المنازل اليومية السبعة. اضغط أدناه لفتح الفهرس:',
          ),
          badgeText: '7 Manzils',
          actionLabel: _t(settings, 'Open Munajat Index', 'فہرست مناجات کھولیں', 'مناجات جي لسٽ کوليو', 'فتح فهرس المناجاة'),
          targetTabIndex: 5,
          icon: Icons.auto_stories_outlined,
        );
      }

      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _t(settings, 'Islamic Books & Reader', 'اسلامی کتب و مناجات', 'اسلامي ڪتاب ۽ مناجات', 'الكتب الإسلامية والمناجاة'),
        subtitle: _t(settings, 'Read Ahmiyat-e-Ramzan & Munajat-e-Maqbool (7 Manzils).', 'اہمیتِ رمضان اور مناجاتِ مقبول (7 منازل) پڑھیں۔', 'اهميت رمضان ۽ مناجات مقبول پڙهو.', 'قراءة الكتب الإسلامية والمناجاة.'),
        conversationalReply: _t(settings, 
          'Read "Ahmiyat-e-Ramzan" (virtues & rulings of fasting by Hazrat Dr. Hafeezullah Sahib db) and "Munajat-e-Maqbool" (7 daily Manzils of accepted prayers from Saturday to Friday by Hazrat Maulana Ashraf Ali Thanvi ra) on the Books tab (6th tab). Tap below.',
          '"اہمیتِ رمضان" (فضائل و احکامِ روزہ از حضرت ڈاکٹر حفیظ اللہ صاحب دامت برکاتہم) اور "مناجاتِ مقبول" (ہفتہ تا جمعہ 7 روزانہ منازل از حضرت مولانا اشرف علی تھانوی رحمہ اللہ) کتب ٹیب میں موجود ہیں۔ پڑھنے کے لیے نیچے دیے گئے بٹن پر دبائیں۔',
          'ڪتاب ٽئب مان اهميت رمضان ۽ مناجات مقبول پڙهو.',
          'كتاب أهمية رمضان والمناجاة المقبولة (7 منازل يومية) متاحان في تبويب الكتب. اضغط أدناه للقراءة.',
        ),
        actionLabel: _t(settings, 'Open Books', 'کتب کھولیں', 'ڪتاب کوليو', 'فتح الكتب'),
        targetTabIndex: 5,
        icon: Icons.auto_stories_outlined,
      );
    }

    // 17. Nearby Mosque Finder (Google Maps)
    if (hasAny(['near', 'closest', 'nearby', 'qareeb', 'qarib', 'pas', 'قریب', 'ويجهو', 'اقرب', 'map', 'نزدیک'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _t(settings, 'Nearby Mosque Finder', 'قریبی مساجد کی تلاش', 'ويجهين مسجدن جي ڳولا', 'الباحث عن المساجد القريبة'),
        subtitle: _t(settings, 'Find nearby mosques on Google Maps with walking distance.', 'گوگل میپس پر قریبی مساجد اور فاصلہ معلوم کریں۔', 'گوگل ميپس تي ويجهيون مسجدون ڳوليو.', 'العثور على أقرب المساجد على الخريطة.'),
        conversationalReply: _t(settings, 
          'You can locate mosques nearby from your current GPS location, calculate walking or driving distance, and open Google Maps navigation. Tap below to open.',
          'اپنی موجودہ لوکیشن سے قریبی مساجد کا فاصلہ معلوم کرنے اور گوگل میپس پر راستہ دیکھنے کے لیے نیچے دبائیں۔',
          'پنهنجي ويجهو موجود مسجدن جو فاصلو معلوم ڪرڻ لاءِ هيٺ دٻايو.',
          'يمكنك العثور على أقرب المساجد مع المسافة بدقة. اضغط أدناه للبدء.',
        ),
        actionLabel: _t(settings, 'Find Nearby Mosques', 'قریبی مساجد دیکھیں', 'ويجهيون مسجدون ڏسو', 'ابحث عن المساجد'),
        routeName: 'mosque_finder',
        icon: Icons.near_me_rounded,
      );
    }

    // 18. World Prayer Timings & City Search
    if (hasAny(['world', 'world timing', 'any city', 'other city', 'change city', 'switch city', 'shahar', 'shehar', 'دنیا', 'دوسرا شہر', 'ورلڈ'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'World Prayer Timings (235,000+ Cities)', 'دنیا بھر کی نمازیں (235,000+ شہر)', 'دنيا جي نمازون (235,000+ شهر)', 'مواقيت الصلاة لجميع مدن العالم'),
        subtitle: _t(settings, 'Instant offline astronomical prayer times for any city worldwide.', 'دنیا کے کسی بھی شہر کے اوقاتِ نماز بنا انٹرنیٹ کے دیکھیں۔', 'دنيا جي ڪنهن به شهر جا نماز وقت ڏسو.', 'مواقيت الصلاة الدقيقة لأكثر من 235 ألف مدينة.'),
        conversationalReply: _t(settings, 
          'Sukkur Salah includes an offline database of over 235,000 world cities! You can switch from Sukkur Jantri mode to any world city (Karachi, Lahore, Islamabad, Makkah, Madinah, London, Dubai, etc.) with astronomical calculation (Hanafi & Shafi\'i). Tap below to search any city.',
          'ایپ میں دنیا بھر کے 235,000 سے زائد شہروں کا مکمل آف لائن ڈیٹا موجود ہے! آپ سکھر جنتری سے کسی بھی دنیا کے شہر (کراچی، لاہور، اسلام آباد، مکہ، مدینہ، لندن، دبئی وغیرہ) پر باآسانی سوئچ کر سکتے ہیں۔ شہر تلاش کرنے کے لیے نیچے دبائیں۔',
          'دنيا جي ڪنهن به شهر جي نماز جا وقت ڏسڻ لاءِ هيٺ دٻايو.',
          'يتضمن التطبيق مواقيت الصلاة لأكثر من 235 ألف مدينة حول العالم دون إنترنت. اضغط أدناه للبحث.',
        ),
        actionLabel: _t(settings, 'Search World Cities', 'شہر تلاش کریں', 'شهر ڳوليو', 'البحث عن مدينة'),
        routeName: 'city_search',
        icon: Icons.public_rounded,
      );
    }

    // 19. Monthly Schedule & Official Sukkur Jantri Table (Shows real current month summary!)
    if (hasAny(['monthly', 'this month', 'months', 'month', 'salana', 'mahina', 'schedule', 'scheduale', 'jantri table', 'ماہانہ', 'اس مہینے', 'شیڈیول', 'جنتری', 'مہینہ', 'مهينو'])) {
      final monthName = DateFormat('MMMM yyyy').format(date);
      final daysInMonth = DateTime(date.year, date.month + 1, 0).day;
      final firstDay = TimingsData.instance.sukkurTimingFor(DateTime(date.year, date.month, 1));
      final midDay = TimingsData.instance.sukkurTimingFor(DateTime(date.year, date.month, 15));
      final lastDay = TimingsData.instance.sukkurTimingFor(DateTime(date.year, date.month, daysInMonth));
      final todayT = TimingsData.instance.sukkurTimingFor(date);

      final summaryLines = StringBuffer();
      if (firstDay != null && midDay != null && lastDay != null) {
        summaryLines.writeln('Official Sukkur Jantri — $monthName ($daysInMonth days):');
        summaryLines.writeln('• 1st: Sehar ${firstDay.subahSadiq} | Fajar ${firstDay.fajar} | Zuhar ${firstDay.zuhar} | Asr ${firstDay.asrHanafi} | Maghrib ${firstDay.maghrib} | Isha ${firstDay.isha}');
        summaryLines.writeln('• 15th: Sehar ${midDay.subahSadiq} | Fajar ${midDay.fajar} | Zuhar ${midDay.zuhar} | Asr ${midDay.asrHanafi} | Maghrib ${midDay.maghrib} | Isha ${midDay.isha}');
        summaryLines.writeln('• ${daysInMonth}th: Sehar ${lastDay.subahSadiq} | Fajar ${lastDay.fajar} | Zuhar ${lastDay.zuhar} | Asr ${lastDay.asrHanafi} | Maghrib ${lastDay.maghrib} | Isha ${lastDay.isha}');
        summaryLines.write('\nTap below to view the full $daysInMonth-day Monthly Schedule table.');
      }

      final replyEn = summaryLines.isNotEmpty
          ? summaryLines.toString()
          : 'The Monthly Schedule (3rd tab) presents the complete 365-day official Sukkur Jantri table authored by Hazrat Dr. Hafeezullah Sahib (db). Tap below to open.';

      final replyUr = (firstDay != null && midDay != null && lastDay != null)
          ? 'سرکاری سکھر جنتری — $monthName ($daysInMonth دن):\n'
            '• یکم: انتہائے سحر ${firstDay.subahSadiq} | فجر ${firstDay.fajar} | ظہر ${firstDay.zuhar} | عصر ${firstDay.asrHanafi} | مغرب ${firstDay.maghrib} | عشاء ${firstDay.isha}\n'
            '• 15 تاریخ: انتہائے سحر ${midDay.subahSadiq} | فجر ${midDay.fajar} | ظہر ${midDay.zuhar} | عصر ${midDay.asrHanafi} | مغرب ${midDay.maghrib} | عشاء ${midDay.isha}\n'
            '• $daysInMonth تاریخ: انتہائے سحر ${lastDay.subahSadiq} | فجر ${lastDay.fajar} | ظہر ${lastDay.zuhar} | عصر ${lastDay.asrHanafi} | مغرب ${lastDay.maghrib} | عشاء ${lastDay.isha}\n\n'
            'مکمل ماہانہ شیڈیول دیکھنے کے لیے نیچے بٹن پر دبائیں۔'
          : 'ماہانہ شیڈیول (تیسرا ٹیب) حضرت ڈاکٹر حفیظ اللہ صاحب دامت برکاتہم کی مستند 365 روزہ سکھر جنتری پیش کرتا ہے۔ دیکھنے کے لیے نیچے دبائیں۔';

      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _t(settings, 
          'Sukkur Jantri — $monthName',
          'سکھر جنتری — $monthName',
          'سکر جنتري — $monthName',
          'تقويم سكر — $monthName',
        ),
        subtitle: _t(settings, 
          'Full $daysInMonth-day official Sukkur Jantri by Hazrat Dr. Hafeezullah Sahib.',
          'حضرت ڈاکٹر حفیظ اللہ صاحب کی مستند $daysInMonth روزہ سکھر جنتری۔',
          'حضرت ڊاڪٽر حفيظ الله صاحب جي مستند جنتري.',
          'التقويم الشهري المعتمد لسكر.',
        ),
        conversationalReply: _t(settings, 
          replyEn,
          replyUr,
          'سڄي مهيني ($monthName) جو شيڊيول ڏسڻ لاءِ هيٺ ڏنل بٽڻ دٻايو.',
          'يعرض الجدول الشهري تقويم سكر المعتمد لشهر $monthName كاملاً. اضغط أدناه للعرض.',
        ),
        timingsMap: todayT != null
            ? {
                'Intiha-e-Sehar': todayT.subahSadiq,
                'Fajar': todayT.fajar,
                'Tulu Aftab (Sunrise)': todayT.tuluAftab,
                'Ishraq': todayT.ishraq,
                'Zawal': todayT.zawalAftab,
                'Zuhar': todayT.zuhar,
                'Misl-e-Awwal': todayT.mislEAwwal,
                'Asr (Hanafi)': todayT.asrHanafi,
                'Maghrib (Iftar)': todayT.maghrib,
                'Isha': todayT.isha,
              }
            : null,
        badgeText: monthName,
        actionLabel: _t(settings, 'Open Monthly Schedule', 'ماہانہ شیڈیول کھولیں', 'مهينووار شيڊيول کوليو', 'فتح الجدول الشهري'),
        targetTabIndex: 2,
        icon: Icons.view_list_rounded,
      );
    }

    // 20a. How to Add a New Mosque / Register Masjid & Update Timings
    if (hasAny(['add masjid', 'add mosque', 'how to add masjid', 'how to add mosque', 'register masjid', 'register mosque', 'new masjid', 'new mosque', 'add new masjid', 'add new mosque', 'masjid registration', 'masjid add', 'masjid kaise add', 'masjid kaise shamil', 'masjid shamil', 'masjid darj', 'masjid register', 'نئی مسجد', 'مسجد کیسے شامل', 'مسجد شامل', 'مسجد کا اندراج', 'مسجد ایڈ', 'مسجد رجسٹریشن', 'مسجد ڪيئن شامل', 'نئين مسجد', 'إضافة مسجد', 'تسجيل مسجد', 'cami ekle', 'ajouter mosquée', 'tambah masjid'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Add New Mosque & Jama\'at Timings',
          ur: 'نئی مسجد اور جماعت کے اوقات کا اندراج',
          sd: 'نئين مسجد ۽ جماعت جا وقت داخل ڪريو',
          ar: 'إضافة مسجد جديد وتحديث مواقيت الجماعة',
          bn: 'নতুন মসজিদ ও জামাতের সময় যুক্ত করুন',
          id: 'Tambah Masjid Baru & Jadwal Jamaah',
          tr: 'Yeni Cami ve Cemaat Vakti Ekleme',
          fr: 'Ajouter une Nouvelle Mosquée & Horaires',
          hi: 'नई मस्जिद और जमात के समय का पंजीकरण',
          fa: 'ثبت مسجد جدید و اوقات نماز جماعت',
        ),
        subtitle: _l10n(settings,
          en: 'WhatsApp: 00923317127861 • mmsafiullah@yahoo.com',
          ur: 'واٹس ایپ: 00923317127861 • ای میل: mmsafiullah@yahoo.com',
          sd: 'واٽس ايپ: 00923317127861 • اي ميل: mmsafiullah@yahoo.com',
          ar: 'واتساب: 00923317127861 • بريد: mmsafiullah@yahoo.com',
          bn: 'হোয়াটসঅ্যাপ: 00923317127861 • ইমেইল: mmsafiullah@yahoo.com',
          id: 'WhatsApp: 00923317127861 • Email: mmsafiullah@yahoo.com',
          tr: 'WhatsApp: 00923317127861 • E-posta: mmsafiullah@yahoo.com',
          fr: 'WhatsApp : 00923317127861 • E-mail : mmsafiullah@yahoo.com',
          hi: 'व्हाट्सएप: 00923317127861 • ईमेल: mmsafiullah@yahoo.com',
          fa: 'واتساپ: 00923317127861 • ایمیل: mmsafiullah@yahoo.com',
        ),
        conversationalReply: _l10n(settings,
          en: 'To add a new mosque or update Jama\'at timings in Sukkur Salah, please contact:\n'
              '• Phone / WhatsApp: 00923317127861\n'
              '• Email: mmsafiullah@yahoo.com\n\n'
              'Please provide the Mosque name, Area/Address, and current Jama\'at timings.',
          ur: 'سکھر صلاۃ ایپ میں نئی مسجد کا اندراج کروانے یا جماعت کے اوقات شامل کرنے کے لیے رابطہ فرمائیں:\n'
              '• فون / واٹس ایپ: 00923317127861\n'
              '• ای میل: mmsafiullah@yahoo.com\n\n'
              'برائے مہربانی مسجد کا نام، علاقہ/پتہ اور جماعت کے اوقات فراہم کریں۔',
          sd: 'سکر صلاۃ ايپ ۾ نئين مسجد داخل ڪرائڻ يا جماعت جا وقت اپڊيٽ ڪرائڻ لاءِ رابطو ڪريو:\n'
              '• فون / واٽس ايپ: 00923317127861\n'
              '• اي ميل: mmsafiullah@yahoo.com\n\n'
              'مهرباني ڪري مسجد جو نالو، علائقو/پتو ۽ جماعت جا وقت موڪليو.',
          ar: 'لإضافة مسجد جديد أو تحديث مواقيت الجماعة في تطبيق سكر صلاة، يرجى التواصل عبر:\n'
              '• الهاتف / واتساب: 00923317127861\n'
              '• البريد الإلكتروني: mmsafiullah@yahoo.com\n\n'
              'يرجى تزويدنا باسم المسجد، المنطقة/العنوان، ومواقيت صلاة الجماعة الحالية.',
          bn: 'সুক্কুর সালাহ অ্যাপে নতুন মসজিদ যুক্ত করতে বা জামাতের সময় আপডেট করতে যোগাযোগ করুন:\n'
              '• ফোন / হোয়াটসঅ্যাপ: 00923317127861\n'
              '• ইমেইল: mmsafiullah@yahoo.com\n\n'
              'অনুগ্রহ করে মসজিদের নাম, এলাকা/ঠিকানা এবং বর্তমান জামাতের সময় জানান।',
          id: 'Untuk menambahkan masjid baru atau memperbarui jadwal jamaah di Sukkur Salah, silakan hubungi:\n'
              '• Telepon / WhatsApp: 00923317127861\n'
              '• Email: mmsafiullah@yahoo.com\n\n'
              'Mohon sertakan nama masjid, wilayah/alamat, dan jadwal sholat jamaah saat ini.',
          tr: 'Sukkur Salah uygulamasına yeni bir cami eklemek veya cemaat vakitlerini güncellemek için lütfen iletişime geçin:\n'
              '• Telefon / WhatsApp: 00923317127861\n'
              '• E-posta: mmsafiullah@yahoo.com\n\n'
              'Lütfen cami adını, bölge/adres bilgisini ve güncel cemaat vakitlerini iletin.',
          fr: 'Pour ajouter une nouvelle mosquée ou mettre à jour les horaires de Jama\'at dans Sukkur Salah, veuillez contacter :\n'
              '• Téléphone / WhatsApp : 00923317127861\n'
              '• E-mail : mmsafiullah@yahoo.com\n\n'
              'Veuillez indiquer le nom de la mosquée, le quartier/l\'adresse et les horaires de prière en congrégation actuels.',
          hi: 'सुक्कुर सलाह ऐप में नई मस्जिद जोड़ने या जमात का समय अपडेट करवाने के लिए संपर्क करें:\n'
              '• फ़ोन / व्हाट्सएप: 00923317127861\n'
              '• ईमेल: mmsafiullah@yahoo.com\n\n'
              'कृपया मस्जिद का नाम, इलाका/पता और वर्तमान जमात का समय प्रदान करें।',
          fa: 'برای افزودن مسجد جدید یا به‌روزرسانی اوقات جماعت در برنامه سکر صلاة، لطفاً تماس بگیرید:\n'
              '• تلفن / واتساپ: 00923317127861\n'
              '• ایمیل: mmsafiullah@yahoo.com\n\n'
              'لطفاً نام مسجد، منطقه/آدرس و اوقات فعلی نماز جماعت را ارسال فرمایید.',
        ),
        actionLabel: _l10n(settings, en: 'WhatsApp / Call', ur: 'واٹس ایپ / کال', sd: 'واٽس ايپ / ڪال', ar: 'واتساب / اتصال'),
        routeName: 'contact_options',
        icon: Icons.add_business_rounded,
      );
    }

    // 20b. More Information / App Contact / Inquiries & Feedback
    if (hasAny(['contact', 'contact us', 'support', 'feedback', 'complaint', 'rabta', 'email', 'phone', 'whatsapp', 'helpline', 'inquiry', 'inquiries', 'more info', 'more information', 'app info', 'phone number', 'email address', 'email id', 'contact number', 'developer contact', 'رابطہ', 'مدد', 'شکایت', 'معلومات', 'فون نمبر', 'ای میل', 'رابطہ نمبر', 'واٹس ایپ', 'اتصل بنا', 'رقم الهاتف', 'البريد الإلكتروني', 'iletişim', 'numéro'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Contact Us & Support',
          ur: 'رابطہ اور معلومات (Contact Us)',
          sd: 'رابطو ۽ مدد',
          ar: 'اتصل بنا والدعم',
          bn: 'যোগাযোগ ও সহায়তা',
          id: 'Hubungi Kami & Dukungan',
          tr: 'Bize Ulaşın ve Destek',
          fr: 'Contactez-Nous & Support',
          hi: 'संपर्क करें और सहायता',
          fa: 'تماس با ما و پشتیبانی',
        ),
        subtitle: _l10n(settings,
          en: 'WhatsApp: 00923317127861 • mmsafiullah@yahoo.com',
          ur: 'واٹس ایپ: 00923317127861 • ای میل: mmsafiullah@yahoo.com',
          sd: 'واٽس ايپ: 00923317127861 • اي ميل: mmsafiullah@yahoo.com',
          ar: 'واتساب: 00923317127861 • بريد: mmsafiullah@yahoo.com',
          bn: 'হোয়াটসঅ্যাপ: 00923317127861 • ইমেইল: mmsafiullah@yahoo.com',
          id: 'WhatsApp: 00923317127861 • Email: mmsafiullah@yahoo.com',
          tr: 'WhatsApp: 00923317127861 • E-posta: mmsafiullah@yahoo.com',
          fr: 'WhatsApp : 00923317127861 • E-mail : mmsafiullah@yahoo.com',
          hi: 'व्हाट्सएप: 00923317127861 • ईमेल: mmsafiullah@yahoo.com',
          fa: 'واتساپ: 00923317127861 • ایمیل: mmsafiullah@yahoo.com',
        ),
        conversationalReply: _l10n(settings,
          en: 'For any inquiries, information, suggestions, or assistance regarding Sukkur Salah, you can reach out directly via:\n'
              '• Phone / WhatsApp: 00923317127861\n'
              '• Email: mmsafiullah@yahoo.com',
          ur: 'سکھر صلاۃ ایپ سے متعلق کسی بھی قسم کی معلومات، سوالات، تجاویز یا رہنمائی کے لیے آپ براہِ راست رابطہ کر سکتے ہیں:\n'
              '• فون / واٹس ایپ: 00923317127861\n'
              '• ای میل: mmsafiullah@yahoo.com',
          sd: 'سکر صلاۃ ايپ بابت ڪنهن به سوال، تجويز، معلومات يا مدد لاءِ اوهان رابطو ڪري سگهو ٿا:\n'
              '• فون / واٽس ايپ: 00923317127861\n'
              '• اي ميل: mmsafiullah@yahoo.com',
          ar: 'لأي استفسار أو معلومات أو اقتراحات أو مساعدة بخصوص تطبيق سكر صلاة، يمكنك التواصل مباشرة عبر:\n'
              '• الهاتف / واتساب: 00923317127861\n'
              '• البريد الإلكتروني: mmsafiullah@yahoo.com',
          bn: 'সুক্কুর সালাহ সম্পর্কিত যেকোনো তথ্য, জিজ্ঞাসা, মতামত বা সহায়তার জন্য সরাসরি যোগাযোগ করতে পারেন:\n'
              '• ফোন / হোয়াটসঅ্যাপ: 00923317127861\n'
              '• ইমেইল: mmsafiullah@yahoo.com',
          id: 'Untuk pertanyaan, informasi, saran, atau bantuan terkait Sukkur Salah, Anda dapat menghubungi langsung melalui:\n'
              '• Telepon / WhatsApp: 00923317127861\n'
              '• Email: mmsafiullah@yahoo.com',
          tr: 'Sukkur Salah hakkında her türlü soru, bilgi, öneri veya destek için doğrudan bizimle iletişime geçebilirsiniz:\n'
              '• Telefon / WhatsApp: 00923317127861\n'
              '• E-posta: mmsafiullah@yahoo.com',
          fr: 'Pour toute question, information, suggestion ou assistance concernant Sukkur Salah, vous pouvez nous joindre directement via :\n'
              '• Téléphone / WhatsApp : 00923317127861\n'
              '• E-mail : mmsafiullah@yahoo.com',
          hi: 'सुक्कुर सलाह के संबंध में किसी भी जानकारी, प्रश्न, सुझाव یا सहायता کے लिए आप सीधे संपर्क कर सकते हैं:\n'
              '• फ़ोन / व्हाट्सएप: 00923317127861\n'
              '• ईमेल: mmsafiullah@yahoo.com',
          fa: 'برای هرگونه سوال، اطلاعات، پیشنهاد یا راهنمایی درباره برنامه سکر صلاة، می‌توانید مستقیماً ارتباط برقرار کنید:\n'
              '• تلفن / واتساپ: 00923317127861\n'
              '• ایمیل: mmsafiullah@yahoo.com',
        ),
        actionLabel: _l10n(settings, en: 'WhatsApp / Call', ur: 'واٹس ایپ / کال', sd: 'واٽس ايپ / ڪال', ar: 'واتساب / اتصال'),
        routeName: 'contact_options',
        icon: Icons.support_agent_rounded,
      );
    }

    // 20b. Check for Update
    if (hasAny(['check update', 'check for update', 'app update', 'new update', 'latest update', 'update app', 'اپڈیٹ', 'نیا ورژن', 'تحديث التطبيق', 'güncelleme'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Check for App Update',
          ur: 'ایپ اپڈیٹ چیک کریں',
          sd: 'ايپ اپڊيٽ چڪاس ڪريو',
          ar: 'التحقق من وجود تحديث',
          bn: 'অ্যাপ আপডেট পরীক্ষা করুন',
          id: 'Periksa Pembaruan Aplikasi',
          tr: 'Güncellemeleri Kontrol Et',
          fr: 'Vérifier les Mises à Jour',
          hi: 'ऐप अपडेट जांचें',
          fa: 'بررسی بروزرسانی برنامه',
        ),
        subtitle: _l10n(settings,
          en: 'Check Play Store for the latest Sukkur Salah version and features.',
          ur: 'گوگل پلے اسٹور پر سکھر صلاۃ کا نیا ورژن چیک کریں۔',
          sd: 'نئين ورجن لاءِ چڪاس ڪريو.',
          ar: 'تحقق من توفر أحدث إصدار من سكر صلاة على المتجر.',
        ),
        conversationalReply: _l10n(settings,
          en: 'To check if a newer version of Sukkur Salah is available:\n'
              '1. Tap "Open Side Menu" below (or tap ☰ at top-left).\n'
              '2. Tap "Check for Update". If an update is available, you will be taken directly to the Play Store to update.',
          ur: 'ایپ کا نیا ورژن چیک کرنے کا طریقہ:\n'
              '1. نیچے "سائیڈ مینو کھولیں" پر دبائیں (یا اوپر ☰ آئیکن دبائیں)۔\n'
              '2. "Check for Update" پر ٹیپ کریں۔ اگر نیا ورژن دستیاب ہوا تو پلے اسٹور سے فوراً اپڈیٹ کر سکیں گے۔',
          sd: 'اپڊيٽ چڪاس ڪرڻ لاءِ سائيڊ مينيو (☰) کولي "Check for Update" دٻايو.',
          ar: 'للتحقق من التحديثات: افتح القائمة الجانبية (☰) ثم اضغط على "التحقق من التحديث".',
        ),
        actionLabel: _l10n(settings, en: 'Open Side Menu', ur: 'سائیڈ مینو کھولیں', sd: 'مينيو کوليو', ar: 'فتح القائمة'),
        routeName: 'drawer',
        icon: Icons.system_update_rounded,
      );
    }

    // 20b2. Download / Install App from Google Play Store
    if (hasAny([
      'download', 'install', 'get app', 'where to download', 'where to install',
      'where can i download', 'where can i install', 'where can we download',
      'how to download', 'how to install', 'download app', 'install app',
      'download sukkur salah', 'install sukkur salah', 'where to get', 'where can i get',
      'kahan se download', 'kahan se install', 'kahan se milegi', 'kahan se milega',
      'kaise download', 'kaise install', 'play store link', 'download link', 'install link', 'playstore link',
      'ڈاؤن لوڈ', 'انسٹال', 'کہاں سے ملے گی', 'کہاں سے ملے گا', 'کیسے ڈاؤن لوڈ', 'کہاں سے ڈاؤن لوڈ', 'کیسے انسٹال', 'کہاں سے انسٹال', 'ڈاؤنلوڈ',
      'ڊائون لوڊ', 'ڊائونلوڊ', 'انسٽال', 'ڪٿان ملندي', 'ڪٿان ملندو', 'ڪيئن ڊائون لوڊ', 'ڪٿان ڊائون لوڊ', 'ڪيئن انسٽال', 'ڪٿان انسٽال',
      'تنزيل', 'تحميل', 'تثبيت', 'من أين أحمل', 'من أين أنزل', 'كيفية تنزيل', 'تنزيل التطبيق', 'تحميل التطبيق', 'تثبيت التطبيق',
      'دانلود', 'نصب', 'از کجا دانلود کنم', 'چگونه نصب کنم', 'دانلود برنامه', 'نصب برنامه',
      'डाउनलोड', 'इंस्टॉल', 'कहाँ से डाउनलोड', 'कैसे डाउनलोड', 'कहाँ से इंस्टॉल', 'कैसे इंस्टॉल',
      'ডাউনলোড', 'ইনস্টল', 'কোথা থেকে ডাউনলোড', 'কীভাবে ডাউনলোড', 'কীভাবে ইনস্টল',
      'indir', 'yükle', 'nereden indirilir', 'nasıl indirilir', 'nasıl yüklenir', 'uygulamayı indir',
      'unduh', 'instal', 'di mana mengunduh', 'cara mengunduh', 'cara menginstal', 'unduh aplikasi', 'instal aplikasi',
      'télécharger', 'installer', 'où télécharger', 'comment télécharger', 'comment installer', 'télécharger l\'application',
    ])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Download & Install Sukkur Salah',
          ur: 'سکھر صلاۃ ڈاؤن لوڈ اور انسٹال کریں',
          sd: 'سکر صلاۃ ڊائون لوڊ ۽ انسٽال ڪريو',
          ar: 'تنزيل وتثبيت سكر صلاة',
          bn: 'সুক্কুর সালাহ ডাউনলোড ও ইনস্টল করুন',
          id: 'Unduh & Instal Sukkur Salah',
          tr: 'Sukkur Salah İndir ve Yükle',
          fr: 'Télécharger & Installer Sukkur Salah',
          hi: 'सुक्कुर सलाह डाउनलोड और इंस्टॉल करें',
          fa: 'دانلود و نصب سکر صلاة',
          roman: 'Sukkur Salah Download & Install Karein',
        ),
        subtitle: _l10n(settings,
          en: 'Available on Google Play Store for Android.',
          ur: 'اینڈرائیڈ کے لیے گوگل پلے اسٹور پر دستیاب ہے۔',
          sd: 'اينڊرائيڊ لاءِ گوگل پلي اسٽور تي دستياب آهي.',
          ar: 'متوفر على متجر جوجل بلاي لأجهزة أندرويد.',
          bn: 'অ্যান্ড্রয়েডের জন্য গুগল প্লে স্টোরে উপলব্ধ।',
          id: 'Tersedia di Google Play Store untuk Android.',
          tr: 'Android için Google Play Store\'da mevcuttur.',
          fr: 'Disponible sur Google Play Store pour Android.',
          hi: 'एंड्रॉइड के लिए गूगल प्ले स्टोर पर उपलब्ध है।',
          fa: 'در دسترس در گوگل پلی استور برای اندروید.',
          roman: 'Android ke liye Google Play Store par dastiyab hai.',
        ),
        conversationalReply: _l10n(settings,
          en: 'You can download and install the Sukkur Salah app directly from the Google Play Store. Simply search for "Sukkur Salah" on the Google Play Store or tap the button below to open the official Play Store page.',
          ur: 'آپ سکھر صلاۃ (Sukkur Salah) ایپ کو گوگل پلے اسٹور (Google Play Store) سے باآسانی ڈاؤن لوڈ اور انسٹال کر سکتے ہیں۔ پلے اسٹور پر "Sukkur Salah" تلاش کریں یا نیچے دیے گئے بٹن پر کلک کریں۔',
          sd: 'توهان سکر صلاۃ (Sukkur Salah) ايپ گوگل پلي اسٽور (Google Play Store) تان آسانيءَ سان ڊائون لوڊ ۽ انسٽال ڪري سگهو ٿا. پلي اسٽور تي "Sukkur Salah" ڳوليو يا هيٺ ڏنل بٽڻ تي ٽيپ ڪريو.',
          ar: 'يمكنك تنزيل وتثبيت تطبيق سكر صلاة (Sukkur Salah) مباشرة من متجر جوجل بلاي (Google Play Store). ابحث عن "Sukkur Salah" في متجر جوجل بلاي أو اضغط على الزر أدناه.',
          bn: 'আপনি গুগল প্লে স্টোর (Google Play Store) থেকে খুব সহজেই সুক্কুর সালাহ (Sukkur Salah) অ্যাপটি ডাউনলোড এবং ইনস্টল করতে পারেন। প্লে স্টোরে "Sukkur Salah" লিখে অনুসন্ধান করুন অথবা নিচের বোতামে চাপ দিন।',
          id: 'Anda dapat mengunduh dan menginstal aplikasi Sukkur Salah langsung dari Google Play Store. Cukup cari "Sukkur Salah" di Google Play Store atau ketuk tombol di bawah.',
          tr: 'Sukkur Salah uygulamasını Google Play Store\'dan kolayca indirip yükleyebilirsiniz. Google Play Store\'da "Sukkur Salah" araması yapın veya aşağıdaki butona dokunun.',
          fr: 'Vous pouvez télécharger et installer l\'application Sukkur Salah directement depuis le Google Play Store. Recherchez simplement "Sukkur Salah" sur le Google Play Store ou appuyez sur le bouton ci-dessous.',
          hi: 'आप सुक्कुर सलाह (Sukkur Salah) ऐप को گوگل پلے اسٹور (Google Play Store) से आसानी से डाउनलोड और इंस्टॉल कर सकते हैं। प्ले स्टोर पर "Sukkur Salah" खोजें या नीचे दिए गए बटन पर टैप करें।',
          fa: 'شما می‌توانید برنامه سکر صلاة (Sukkur Salah) را به راحتی از گوگل پلی استور (Google Play Store) دانلود و نصب کنید. کافیست عبارت "Sukkur Salah" را در گوگل پلی جستجو کنید یا دکمه زیر را لمس نمایید.',
          roman: 'Aap Sukkur Salah app ko Google Play Store se ba-asani download aur install kar sakte hain. Google Play Store par "Sukkur Salah" search karein ya neeche diye gaye button par tap karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Google Play Store',
          ur: 'گوگل پلے اسٹور کھولیں',
          sd: 'گوگل پلي اسٽور کوليو',
          ar: 'فتح متجر جوجل بلاي',
          bn: 'গুগল প্লে স্টোর খুলুন',
          id: 'Buka Google Play Store',
          tr: 'Google Play Store\'u Aç',
          fr: 'Ouvrir Google Play Store',
          hi: 'गूगल प्ले स्टोर खोलें',
          fa: 'باز کردن گوگل پلی استور',
          roman: 'Google Play Store Kholein',
        ),
        routeName: 'play_store',
        icon: Icons.shop_rounded,
      );
    }

    // 20c. Rate the App
    if (hasAny(['rate', 'rating', 'review', 'play store', '5 star', 'ریٹنگ', 'تقييم', 'değerlendir'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Rate Sukkur Salah on Play Store',
          ur: 'ایپ کو ریٹنگ دیں (Rate the App)',
          sd: 'ايپ کي ريٽنگ ڏيو',
          ar: 'تقييم التطبيق على المتجر',
          bn: 'অ্যাপটি রেট করুন',
          id: 'Nilai Aplikasi di Play Store',
          tr: 'Uygulamayı Değerlendir',
          fr: 'Évaluer l\'Application',
          hi: 'ऐप को रेट करें',
          fa: 'امتیاز به برنامه',
        ),
        subtitle: _l10n(settings,
          en: 'Support this Islamic app with a review on Google Play.',
          ur: 'اس دینی ایپ کی حوصلہ افزائی کے لیے پلے اسٹور پر ریٹنگ دیں۔',
          sd: 'پلي اسٽور تي ايپ کي ريٽنگ ڏيو.',
          ar: 'ادعم التطبيق بتقييمك على متجر جوجل بلاي.',
        ),
        conversationalReply: _l10n(settings,
          en: 'To rate Sukkur Salah on Google Play Store:\n'
              '1. Tap "Open Side Menu" below (or tap ☰ at top-left).\n'
              '2. Tap "Rate the App" — it opens the Google Play Store page directly where you can leave your rating and feedback.',
          ur: 'سکھر صلاۃ کو گوگل پلے اسٹور پر ریٹنگ دینے کا طریقہ:\n'
              '1. نیچے "سائیڈ مینو کھولیں" پر دبائیں (یا اوپر ☰ آئیکن دبائیں)۔\n'
              '2. "Rate the App" پر ٹیپ کریں — گوگل پلے اسٹور کا صفحہ براہِ راست کھل جائے گا۔',
          sd: 'ريٽنگ ڏيڻ لاءِ سائيڊ مينيو (☰) کولي "Rate the App" تي ٽيپ ڪريو.',
          ar: 'لتقييم التطبيق: افتح القائمة الجانبية (☰) واضغط على "تقييم التطبيق" لفتح متجر جوجل بلاي مباشرة.',
        ),
        actionLabel: _l10n(settings, en: 'Open Side Menu', ur: 'سائیڈ مینو کھولیں', sd: 'مينيو کوليو', ar: 'فتح القائمة'),
        routeName: 'drawer',
        icon: Icons.star_rate_rounded,
      );
    }

    // 20d. Invite Friends to Sukkur Salah
    if (hasAny(['invite', 'invite friends', 'refer', 'share app', 'app share', 'دوستوں کو دعوت', 'ایپ شیئر', 'دعوة الأصدقاء', 'arkadaşlarını davet'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Invite Friends to Sukkur Salah',
          ur: 'دوستوں کو سکھر صلاۃ کی دعوت دیں',
          sd: 'دوستن کي سکر صلاۃ جي دعوت ڏيو',
          ar: 'دعوة الأصدقاء إلى سكر صلاة',
          bn: 'বন্ধুদের আমন্ত্রণ জানান',
          id: 'Undang Teman ke Sukkur Salah',
          tr: 'Arkadaşları Davet Et',
          fr: 'Inviter des Amis à Sukkur Salah',
          hi: 'दोस्तों को सुक्कुर सलाह में आमंत्रित करें',
          fa: 'دعوت از دوستان به برنامه',
        ),
        subtitle: _l10n(settings,
          en: 'Share the app download link with family & friends as Sadaqah Jariyah.',
          ur: 'صدقہ جاریہ کے طور پر ایپ کا لنک اپنے اہلِ خانہ اور دوستوں کے ساتھ شیئر کریں۔',
          sd: 'صدقو جاريو سمجهي دوستن سان ايپ شيئر ڪريو.',
          ar: 'شارك رابط تحميل التطبيق مع العائلة والأصدقاء كصدقة جارية.',
        ),
        conversationalReply: _l10n(settings,
          en: 'To invite friends and family to download Sukkur Salah:\n'
              '1. Tap "Open Side Menu" below (or tap ☰ at top-left).\n'
              '2. Tap "Invite Friends to Sukkur Salah" — it opens your phone\'s Share sheet with the direct Play Store link ready to send on WhatsApp or any app.',
          ur: 'دوستوں اور اہلِ خانہ کو سکھر صلاۃ ایپ شیئر کرنے کا طریقہ:\n'
              '1. نیچے "سائیڈ مینو کھولیں" پر دبائیں (یا اوپر ☰ آئیکن دبائیں)۔\n'
              '2. "Invite Friends to Sukkur Salah" پر ٹیپ کریں اور واٹس ایپ یا کسی بھی ایپ پر لنک شیئر کریں۔',
          sd: 'دوستن کي دعوت ڏيڻ لاءِ سائيڊ مينيو (☰) کولي "Invite Friends to Sukkur Salah" دٻايو.',
          ar: 'لدعوة الأصدقاء: افتح القائمة الجانبية (☰) ثم اضغط على "دعوة الأصدقاء" لمشاركة رابط التحميل مباشرة.',
        ),
        actionLabel: _l10n(settings, en: 'Open Side Menu', ur: 'سائیڈ مینو کھولیں', sd: 'مينيو کوليو', ar: 'فتح القائمة'),
        routeName: 'drawer',
        icon: Icons.share_rounded,
      );
    }

    // 20e. Current App Version
    if (hasAny(['version', 'current version', 'app version', '1.6.4', '1.6.3', '1.6.2', '1.6.1', '1.6.0', '1.5.9', '1.5.8', '1.5.7', '1.5.6', '1.5.5', '1.5.4', '1.5.3', 'ورژن', 'الإصدار', 'sürüm'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Current App Version',
          ur: 'ایپ کا موجودہ ورژن',
          sd: 'ايپ جو موجوده ورجن',
          ar: 'إصدار التطبيق الحالي',
        ),
        subtitle: _l10n(settings,
          en: 'Check your installed Sukkur Salah version at the bottom of the Side Menu.',
          ur: 'سائیڈ مینو کے آخر میں اپنا موجودہ ایپ ورژن دیکھیں۔',
          sd: 'سائيڊ مينيو جي هيٺيان ورجن ڏسو.',
          ar: 'تحقق من رقم الإصدار أسفل القائمة الجانبية.',
        ),
        conversationalReply: _l10n(settings,
          en: 'You can see your installed Sukkur Salah version (e.g. Current version 1.6.4) at the very bottom of the Side Menu (☰). Tap "Check for Update" just above it to verify you have the latest release.',
          ur: 'آپ سائیڈ مینو (☰) کے بالکل نیچے اپنا انسٹال شدہ ورژن (مثلاً Current version 1.6.4) دیکھ سکتے ہیں، اور اسی مینو میں "Check for Update" سے نیا ورژن چیک کر سکتے ہیں۔',
          sd: 'سائيڊ مينيو (☰) جي بلڪل هيٺيان اوهان ايپ جو ورجن ڏسي سگهو ٿا.',
          ar: 'يمكنك رؤية رقم إصدار التطبيق الحالي في أسفل القائمة الجانبية (☰).',
        ),
        actionLabel: _l10n(settings, en: 'Open Side Menu', ur: 'سائیڈ مینو کھولیں', sd: 'مينيو کوليو', ar: 'فتح القائمة'),
        routeName: 'drawer',
        icon: Icons.verified_rounded,
      );
    }

    // 20. App Navigation / Side Menu (Drawer) & Languages
    if (hasAny(['language', 'زبان', 'ٻولي', 'لغة', 'menu', 'drawer', 'option', 'feature', 'kahan h', 'kahan hai', 'kidhar h', 'side bar', 'مینو', 'ترتیبات', 'آپشن'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _t(settings, 'App Settings & Navigation Drawer', 'ایپ ترتیبات و سائیڈ مینو', 'ايپ سيٽنگس ۽ سائيڊ مينيو', 'إعدادات التطبيق والقائمة الجانبية'),
        subtitle: _t(settings, 'Language selector (10 languages), theme colors, and full options.', '10 زبانیں، تھیم کلرز، اور تمام اختیارات تک رسائی۔', '10 ٻوليون ۽ سموريون سيٽنگس.', 'تغيير اللغة، وتخصيص التطبيق.'),
        conversationalReply: _t(settings, 
          'Tap the top-left menu icon (☰) to open the Side Menu. Here you can access:\n'
          '• Prayer Alerts & Live Lockscreen Countdown\n'
          '• Language (10 languages) & Dark Mode (Auto/On/Off)\n'
          '• Prayer Widgets (+) & Settings (Azan, Auto-Silent, Hijri Date, Clock Styles)\n'
          '• Notification Health, Contact Us, Check for Update\n'
          '• Sukkur Salah Instructions, About, Rate the App, Invite Friends & Current Version.',
          'سائیڈ مینو (☰) کھول کر آپ تمام اختیارات استعمال کر سکتے ہیں:\n'
          '• نماز الرٹس، 10 زبانیں اور ڈارک موڈ\n'
          '• ہوم اسکرین ویجٹس (+) اور سیٹنگز (اذان، آٹو سائلنٹ، ہجری تاریخ، کلاک اسٹائل)\n'
          '• نوٹیفکیشن ہیلتھ، رابطہ، اپڈیٹ چیک، ہدایات، تعارف، ریٹنگ، دوستوں کو دعوت اور ورژن۔',
          'سائيڊ مينيو مان ٻولي، ڊارڪ موڊ، وجيٽس، سيٽنگس، هدايتون ۽ رابطي جا آپشن کوليو.',
          'افتح القائمة الجانبية (☰) للوصول إلى تنبيهات الصلاة، اللغات العشر، الوضع الداكن، الودجات، الإعدادات، فحص التنبيهات، التحديثات، ودعوة الأصدقاء.',
        ),
        actionLabel: _t(settings, 'Open Side Menu', 'سائیڈ مینو کھولیں', 'مينيو کوليو', 'فتح القائمة'),
        routeName: 'drawer',
        icon: Icons.menu_rounded,
      );
    }

    // 21. Hidayat & Sukkur Salah Instructions (Precautionary Rules for Sehri & Iftar)
    if (hasAny(['hidayat', 'hidayaat', 'hidayath', 'instructions', 'instruction', 'salah instructions', 'guidance', 'rules', 'ihtiyat', 'sehar khatam', 'iftar time rule', 'ahkam', 'ہدایات', 'ہدایت', 'احتیاط', 'احکام', 'شرعی احکام', 'رہنمائی', 'talimat', 'ارشادات'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'Instructions & Guidelines (Hidayat)',
          ur: 'ہدایات و شرعی احتیاطی احکام',
          sd: 'هدايتون ۽ شرعي حڪم',
          ar: 'الإرشادات والأحكام الشرعية للمواقيت',
          bn: 'হিদায়াত ও শরয়ী নির্দেশিকা',
          id: 'Petunjuk & Panduan Syariah Waktu Sholat',
          tr: 'Talimatlar ve Şeri Hükümler',
          fr: 'Directives & Règles de la Charia',
          hi: 'हिदायत और नमाज़ के शरई अहकाम',
          fa: 'دستورالعمل‌ها و احکام شرعی اوقات',
        ),
        subtitle: _l10n(settings,
          en: 'Safe caution minutes for Sehri & Iftar.',
          ur: 'سحری اور افطار کے شرعی احتیاطی منٹ۔',
          sd: 'سحري ۽ افطار جا احتياطي حڪم.',
          ar: 'توجيهات فقهية واحتياطات شرعية لوقتي السحر والإفطار.',
          bn: 'সেহরি ও ইফতারের সতর্কতা এবং শরয়ী নির্দেশনা।',
          id: 'Panduan syariah dan menit kehati-hatian untuk Imsak dan Buka Puasa.',
          tr: 'Sahur ve iftar için şeri kurallar ve ihtiyat dakikaları.',
          fr: 'Règles islamiques et minutes de précaution pour le jeûne.',
          hi: 'सेहरी और इफ़्तार के शरई नियम और सावधानियाँ।',
          fa: 'احکام فقهی و دقایق احتیاط سحر و افطار.',
        ),
        conversationalReply: _l10n(settings,
          en: 'The Instructions (Hidayat) page explains simple rules for prayer times, like safe caution minutes for Sehri and Iftar:\n'
              '1. Sehri Caution: Finish eating 2-3 minutes before Subah Sadiq.\n'
              '2. Iftar Caution: Break fast 2-3 minutes after Sunset for safety.\n'
              '3. Prohibited times: Avoid praying during Sunrise, Zawal, and Sunset.\n\n'
              'Tap below to open the Instructions page.',
          ur: 'ہدایات کے صفحے میں سحری، افطار اور نماز کے شرعی احتیاطی احکام آسان الفاظ میں بتائے گئے ہیں:\n'
              '1. سحری کا احتیاط: صبح صادق ختم ہونے سے 2-3 منٹ قبل کھانا پینا بند کریں۔\n'
              '2. افطار کا احتیاط: غروبِ آفتاب کے 2-3 منٹ بعد اطمینان کے ساتھ روزہ افطار کریں۔\n'
              '3. ممنوعہ اوقات: طلوع، زوال اور غروب کے وقت نماز پڑھنا مکروہِ تحریمی ہے۔\n\n'
              'ہدایات کھولنے کے لیے نیچے دیے گئے بٹن پر دبائیں۔',
          sd: 'هدايتن واري صفحي ۾ سحري، افطار ۽ نماز جا ضروري شرعي اصول بيان ڪيل آهن. هدايتون کولڻ لاءِ هيٺ دٻايو.',
          ar: 'توضح صفحة الإرشادات (الهداية) أحكاماً سهلة للاحتياط في وقتي السحر والإفطار والأوقات المكروهة للصلاة. اضغط أدناه لفتحها.',
          bn: 'হিদায়াত পাতায় সেহরি, ইফতারের সতর্কতা ও নামাজের নিষিদ্ধ ওয়াক্ত সম্পর্কে সহজ নির্দেশনা দেওয়া হয়েছে। পাতাটি খুলতে নিচে চাপুন।',
          id: 'Halaman Petunjuk (Hidayat) memuat aturan mudah menit kehati-hatian Imsak dan Buka Puasa serta waktu terlarang sholat. Ketuk di bawah untuk membuka.',
          tr: 'Talimatlar sayfası, sahur ve iftar için ihtiyat dakikalarını ve kerahet vakitlerini açıklar. Açmak için aşağıya dokunun.',
          fr: 'La page des Directives (Hidayat) explique simplement les règles de précaution pour le jeûne et les heures interdites. Appuyez ci-dessous pour ouvrir.',
          hi: 'हिदायत पृष्ठ पर सेहरी व इफ़्तार के लिए सावधानी के मिनट और नमाज़ کے आसान नियम समझाए गए हैं। खोलने के لیے نیچے दबाएं।',
          fa: 'صفحه دستورالعمل‌ها (هدایات) احکام ساده و دقایق احتیاط سحر و افطار و اوقات مکروه را بیان می‌کند. دکمه زیر را لمس کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Instructions (ہدایات)',
          ur: 'ہدایات کھولیں',
          sd: 'هدايتون پڙهو',
          ar: 'فتح الإرشادات',
          bn: 'হিদায়াত পড়ুন',
          id: 'Buka Petunjuk',
          tr: 'Talimatları Aç',
          fr: 'Ouvrir Directives',
          hi: 'हिदायत खोलें',
          fa: 'مشاهده دستورالعمل‌ها',
        ),
        routeName: 'hidayat',
        icon: Icons.menu_book_rounded,
      );
    }

    // 22. Developer & Creation / Launch Date
    if (hasAny(['developer', 'developer name', 'developer kon', 'who made', 'who developed', 'kis ne banai', 'kis ne banaya', 'who created', 'founder', 'creator', 'author', 'kab bani', 'kab launch hui', 'launch date', 'when was it made', 'when made', 'when launch', 'when is it made', 'available in store', 'july 2026', 'ڈویلپر', 'کس نے بنائی', 'کس نے بنایا', 'کب بنی', 'کب لانچ', 'بانی', 'موجد', 'ٺاهيندڙ', 'ڪنهن ٺاهي', 'ڪڏهن ٺهي', 'من طور', 'تاريخ الإطلاق', 'geliştirici'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'Developer & Launch Information',
          ur: 'ایپ ڈویلپر اور لانچ کی تاریخ',
          sd: 'ايپ ڊولپر ۽ لانچ جي تاريخ',
          ar: 'مطور التطبيق وتاريخ الإطلاق',
          bn: 'অ্যাপ ডেভেলপার ও চালুর তারিখ',
          id: 'Pengembang & Tanggal Peluncuran',
          tr: 'Geliştirici ve Çıkış Tarihi',
          fr: 'Développeur & Date de Lancement',
          hi: 'डेवलपर और लॉन्च की जानकारी',
          fa: 'توسعه‌دهنده و تاریخ عرضه',
        ),
        subtitle: _l10n(settings,
          en: 'Dr. Safiullah Kaleem • July 2026',
          ur: 'ڈاکٹر صفی اللہ کلیم • جولائی 2026',
          sd: 'ڊاڪٽر صفي الله ڪليم • جولاءِ 2026',
          ar: 'د. صفي الله كليم • يوليو 2026',
          bn: 'ডা. সফিউল্লাহ কলিম • জুলাই ২০২৬',
          id: 'Dr. Safiullah Kaleem • Juli 2026',
          tr: 'Dr. Safiullah Kelim • Temmuz 2026',
          fr: 'Dr Safiullah Kaleem • Juillet 2026',
          hi: 'डॉक्टर सफ़ीउल्लाह कलीम • जुलाई 2026',
          fa: 'دکتر صفی‌الله کلیم • ژوئیه 2026',
        ),
        conversationalReply: _l10n(settings,
          en: 'Sukkur Salah was developed by Dr. Safiullah Kaleem, son of Hazrat Dr. Kaleemullah Sahib. The app was launched and made available in the store in July 2026. Tap below to view the About page.',
          ur: 'سکھر صلاۃ ایپ کو ڈاکٹر صفی اللہ کلیم (فرزندِ حضرت ڈاکٹر کلیم اللہ صاحب) نے تیار کیا ہے۔ یہ ایپ جولائی 2026 میں لانچ اور اسٹور پر دستیاب ہوئی ہے۔ مزید تفصیل کے لیے نیچے دبائیں۔',
          sd: 'سکر صلاۃ ايپ کي ڊاڪٽر صفي الله ڪليم (فرزند حضرت ڊاڪٽر ڪليم الله صاحب) تيار ڪيو آهي. هيءَ ايپ جولاءِ 2026 ۾ لانچ ۽ اسٽور تي پيش ڪئي وئي. وڌيڪ ڏسڻ لاءِ هيٺ دٻايو.',
          ar: 'تم تطوير تطبيق سكر صلاة بواسطة الدكتور صفي الله كليم نجل حضرة الدكتور كليم الله رحمه الله. تم إطلاق التطبيق وإتاحته على المتجر في يوليو 2026. اضغط أدناه لفتح صفحة حول التطبيق.',
          bn: 'সুক্কুর সালাহ হযরত ডা. কলিমুল্লাহ সাহেবের সুযোগ্য সন্তান ডা. সফিউল্লাহ কলিম তৈরি করেছেন। এটি জুলাই ২০২৬-এ স্টোরে উন্মুক্ত ও চালু হয়। বিস্তারিত জানতে নিচে চাপুন।',
          id: 'Sukkur Salah dikembangkan oleh Dr. Safiullah Kaleem, putra dari Hazrat Dr. Kaleemullah Sahib. Aplikasi ini diluncurkan dan tersedia di toko aplikasi sejak Juli 2026. Ketuk di bawah untuk membuka halaman Tentang.',
          tr: 'Sukkur Salah, Hazret Dr. Kelimullah\'ın oğlu Dr. Safiullah Kelim tarafından geliştirilmiş olup Temmuz 2026\'da mağazada kullanıma sunulmuştur. Detaylar için aşağıya dokunun.',
          fr: 'Sukkur Salah a été développé par le Dr Safiullah Kaleem, fils de Hazrat Dr Kaleemullah. L\'application a été lancée et rendue disponible sur le store en juillet 2026. Appuyez ci-dessous pour voir la page À Propos.',
          hi: 'सुक्कुर सलाह को हज़रत डॉक्टर कलीमुल्लाह साहब के सुपुत्र डॉक्टर सफ़ीउल्लाह कलीम ने तैयार किया है। यह ऐप जुलाई 2026 में स्टोर पर उपलब्ध हुई। अधिक जानकारी کے लिए नीचे दबाएं।',
          fa: 'برنامه سکر صلاة توسط دکتر صفی‌الله کلیم، فرزند حضرت دکتر کلیم‌الله ساخته شده و در ژوئیه 2026 در استور عرضه گردیده است. برای اطلاعات بیشتر دکمه زیر را لمس کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'About Sukkur Salah',
          ur: 'ایپ کا تعارف پڑھیں',
          sd: 'ايپ جو تعارف',
          ar: 'حول التطبيق',
          bn: 'অ্যাপ পরিচিতি',
          id: 'Tentang Sukkur Salah',
          tr: 'Hakkında',
          fr: 'À Propos',
          hi: 'ऐप के बारे में',
          fa: 'درباره برنامه',
        ),
        routeName: 'about',
        icon: Icons.person_rounded,
      );
    }

    // 23. Who is Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu)
    if (hasAny(['dr hafeez ullah', 'dr hafeezullah', 'dr hafizullah', 'dr hafiz ullah', 'hafeezullah', 'hafizullah', 'doctor hafeezullah', 'doctor hafizullah', 'hazrat dr', 'حضرت ڈاکٹر حفیظ اللہ', 'ڈاکٹر حفیظ اللہ', 'ڈاکٹر حفیظ', 'حفیظ اللہ صاحب', 'ڊاڪٽر حفيظ الله', 'الشيخ حفيظ الله'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'Hazrat Dr. Hafeezullah Sahib (QS)',
          ur: 'حضرت ڈاکٹر حفیظ اللہ صاحب قدس سرہ',
          sd: 'حضرت ڊاڪٽر حفيظ الله صاحب قدس سره',
          ar: 'حضرة الدكتور حفيظ الله رحمه الله',
          bn: 'হযরত ডা. হাফিজুল্লাহ সাহেব (কুদ্দিসা সিররুহু)',
          id: 'Hazrat Dr. Hafeezullah Sahib (QS)',
          tr: 'Hazret Dr. Hafizullah Sahib (k.s.)',
          fr: 'Hazrat Dr Hafeezullah Sahib (QS)',
          hi: 'हज़रत डॉक्टर हफ़ीज़ुल्लाह साहब (क़ुद्दिस सिर्रुहू)',
          fa: 'حضرت دکتر حفیظ‌الله صاحب قدس‌سره',
        ),
        subtitle: _l10n(settings,
          en: 'Great Saint of Sukkur • Buried in Jannat-ul-Baqi',
          ur: 'سکھر کے عظیم ولی اللہ • مدینہ منورہ (جنت البقیع)',
          sd: 'سکر جا عظيم ولي • مديني منوره (جنت البقيع)',
          ar: 'من كبار أولياء سكر • مدفون في جنة البقيع',
          bn: 'সুক্কুরের মহান বুযুর্গ • জান্নাতুল বাক্বী মদিনা',
          id: 'Wali agung dari Sukkur • Dimakamkan di Jannat-ul-Baqi',
          tr: 'Sukkur\'un büyük velisi • Cennetü\'l-Baki\'de medfun',
          fr: 'Grand saint de Sukkur • Inhumé à Jannat-ul-Baqi',
          hi: 'सुक्कुर के महान वलीउल्लाह • जन्नतुल बक़ी मदीना',
          fa: 'ولی بزرگ سکر • مدفون در جنت‌البقیع مدینه',
        ),
        conversationalReply: _l10n(settings,
          en: 'Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu) was a great saint and Islamic scholar from Sukkur. He did immense service for the people. One of his greatest services is the Sukkur Jantri, which he made to provide accurate prayer times specially for the people of Sukkur. He is buried in Jannat-ul-Baqi in Madinah Munawwarah.',
          ur: 'حضرت ڈاکٹر حفیظ اللہ صاحب قدس سرہ سکھر کے عظیم ولی اللہ اور بزرگ تھے۔ انہوں نے لوگوں کی بہت خدمت کی۔ ان کا بڑا کارنامہ \'سکھر جنتری\' ہے، جو انہوں نے خاص طور پر سکھر کے لوگوں کے لیے درست اوقات فراہم کرنے کے لیے بنائی۔ آپ کی قبر مبارک مدینہ منورہ میں جنت البقیع میں ہے۔',
          sd: 'حضرت ڊاڪٽر حفيظ الله صاحب قدس سره سکر جا وڏا ولي ۽ بزرگ هئا. پاڻ ماڻهن جي تمام گهڻي خدمت ڪئي، خاص طور تي سکر جنتري ٺاهي سکر وارن کي نماز جا درست وقت ڏنا. آپ جي قبر مبارڪ مديني منوره ۾ جنت البقيع ۾ آهي.',
          ar: 'حضرة الدكتور حفيظ الله رحمه الله قدس سره كان من كبار أولياء الله وعلمائه في سكر. قدّم خدمات جليلة للناس، ومن أعظمها إعداد تقويم سكر الدائم لمواقيت الصلاة خاصة لأهل سكر. وقبره المبارك في جنة البقيع بالمدينة المنورة.',
          bn: 'হযরত ডা. হাফিজুল্লাহ সাহেব (কুদ্দিসা সিররুহু) সুক্কুরের প্রখ্যাত বুযুর্গ ও আলেম ছিলেন। তিনি মানুষের অনেক খেদমত করেছেন, যার মধ্যে অন্যতম হলো সুক্কুর জান্ত্রী প্রণয়ন যা তিনি বিশেষ করে সুক্কুরবাসীর সঠিক নামাজের সময়ের জন্য তৈরি করেছিলেন। তিনি মদিনা শরিফের জান্নাতুল বাক্বীতে সমাহিত আছেন।',
          id: 'Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu) adalah seorang wali agung dan ulama dari Sukkur yang banyak berkhidmah untuk umat. Jasa terbesarnya adalah menyusun Jantri Sukkur abadi untuk menyediakan waktu sholat yang akurat khusus bagi warga Sukkur. Beliau dimakamkan di Jannat-ul-Baqi, Madinah Munawwarah.',
          tr: 'Hazret Dr. Hafizullah Sahib (kuddise sirruh), Sukkur\'un büyük velilerindendir. İnsanlara çok büyük hizmetleri olmuş, özellikle Sukkur halkı için doğru vakitleri sunan Sukkur Takvimini hazırlamıştır. Kabri Medine-i Münevvere\'de Cennetü\'l-Baki\'dedir.',
          fr: 'Hazrat Dr Hafeezullah Sahib (QS) était un grand saint et savant de Sukkur. Il a rendu d\'immenses services, notamment la création du calendrier perpétuel de Sukkur pour garantir des horaires précis. Il repose au cimetière de Jannat-ul-Baqi à Médine.',
          hi: 'हज़रत डॉक्टर हफ़ीज़ुल्लाह साहब (क़ुद्दिस सिर्रुहू) सुक्कुर के महान वलीउल्लाह और बुज़ुर्ग थे। उन्होंने लोगों की बहुत ख़िदमत की। उनका सबसे बड़ा कारनामा \'सुक्कुर जंत्री\' है, जो उन्होंने ख़ास तौर पर सुक्कुर के लोगों के लिए सटीक समय प्रदान करने के लिए बनाई। आपकी क़ब्र मुबारक मदीना शरीफ़ में जन्नतुल बक़ी में है।',
          fa: 'حضرت دکتر حفیظ‌الله صاحب قدس‌سره از اولیای بزرگ و علمای سکر بودند که خدمات فراوانی ارائه کردند؛ از جمله تدوین تقویم دائمی سکر برای اوقات دقیق نماز. آرامگاه ایشان در جنت‌البقیع مدینه منوره قرار دارد.',
        ),
        actionLabel: _l10n(settings,
          en: 'About Hazrat Dr. Hafeezullah (RA)',
          ur: 'حضرت ڈاکٹر حفیظ اللہ (رح)',
          sd: 'حضرت ڊاڪٽر حفيظ الله (رح)',
          ar: 'عن الشيخ حفيظ الله',
          bn: 'হযরত ডা. হাফিজুল্লাহ পরিচিতি',
          id: 'Tentang Dr. Hafeezullah',
          tr: 'Dr. Hafizullah Hakkında',
          fr: 'À Propos de Dr Hafeezullah',
          hi: 'डॉक्टर हफ़ीज़ुल्लाह साहब का परिचय',
          fa: 'درباره حضرت دکتر حفیظ‌الله',
        ),
        routeName: 'about',
        icon: Icons.menu_book_rounded,
      );
    }

    // 24. Why It Was Made / About Sukkur Salah (Purpose)
    if (hasAny(['why it is made', 'why made', 'why this app', 'purpose', 'about', 'about app', 'about sukkur salah', 'app info', 'kyun banai', 'kyun banaya', 'kis liye banai', 'kis maqsad', 'maqsad', 'sanad', 'tasdeeq', 'تعارف', 'کیوں بنائی', 'کس مقصد', 'مقصد', 'سند', 'تصدیق', 'مستند', 'حقوق', 'معلومات', 'ڇو ٺاهي', 'ايپ بابت', 'لماذا تم انشاء التطبيق', 'عن التطبيق', 'hakkında'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'About Sukkur Salah & Purpose',
          ur: 'سکھر صلاۃ کا تعارف و مقصد',
          sd: 'سکر صلاۃ جو تعارف ۽ مقصد',
          ar: 'عن تطبيق سكر صلاة والهدف منه',
          bn: 'সুক্কুর সালাহ পরিচিতি ও উদ্দেশ্য',
          id: 'Tentang Sukkur Salah & Tujuan',
          tr: 'Sukkur Salah Hakkında ve Amacı',
          fr: 'À Propos de Sukkur Salah & Objectif',
          hi: 'सुक्कुर सलाह का परिचय व उद्देश्य',
          fa: 'درباره سکر صلاة و هدف برنامه',
        ),
        subtitle: _l10n(settings,
          en: '100% Free & Authentic Islamic App',
          ur: 'مستند اور بالکل مفت اسلامی ایپ',
          sd: 'مستند ۽ مڪمل مفت اسلامي ايپ',
          ar: 'تطبيق إسلامي معتمد ومجاني تماماً',
          bn: 'নির্ভুল এবং সম্পূর্ণ ফ্রি ইসলামিক অ্যাপ',
          id: 'Aplikasi Islam Resmi & 100% Gratis',
          tr: 'Güvenilir ve Tamamen Ücretsiz İslami Uygulama',
          fr: 'Application Islamique Authentique et Gratuite',
          hi: 'प्रामाणिक और पूरी तरह मुफ़्त इस्लामिक ऐप',
          fa: 'برنامه اسلامی معتبر و کاملاً رایگان',
        ),
        conversationalReply: _l10n(settings,
          en: 'Sukkur Salah was made to help Muslims easily get 100% accurate prayer and Jama\'at times, read the Holy Quran, and read Islamic books offline completely free. Tap below to see the About page.',
          ur: 'سکھر صلاۃ کا مقصد مسلمانوں کو نماز کے درست اوقات، باجماعت نماز، قرآن پاک اور اسلامی کتب بالکل مفت فراہم کرنا ہے۔ تفصیل کے لیے نیچے دبائیں۔',
          sd: 'سکر صلاۃ جو مقصد مسلمانن کي نماز ۽ جماعت جا درست وقت، قرآن پاڪ ۽ اسلامي ڪتاب مڪمل مفت مهيا ڪرڻ آهي. تفصيل لاءِ هيٺ دٻايو.',
          ar: 'تم إنشاء تطبيق سكر صلاة لتيسير معرفة مواقيت الصلاة الدقيقة وجماعة المساجد وقراءة القرآن الكريم والكتب الإسلامية مجاناً بالكامل وبدون إنترنت. اضغط أدناه لفتح صفحة حول التطبيق.',
          bn: 'মুসলমানদের নির্ভুল নামাজের সময়, জামাত, কুরআন তেলাওয়াত এবং দ্বীনি কিতাব সম্পূর্ণ ফ্রিতে পড়ার সুবিধার্থে সুক্কুর সালাহ তৈরি করা হয়েছে। বিস্তারিত দেখতে নিচে চাপুন।',
          id: 'Sukkur Salah dibuat untuk membantu umat Islam mendapatkan jadwal sholat & jamaah yang 100% akurat, membaca Al-Qur\'an, dan kitab-kitab Islam secara gratis tanpa internet. Ketuk di bawah untuk melihat halaman Tentang.',
          tr: 'Sukkur Salah, Müslümanların doğru namaz ve cemaat vakitlerine ulaşmaları, Kuran ve İslami kitapları ücretsiz okuyabilmeleri için hazırlanmıştır. Hakkında sayfasını açmak için aşağıya dokunun.',
          fr: 'Sukkur Salah a été créé pour permettre d\'obtenir des horaires de prière et de congrégation précis, de lire le Saint Coran et des livres islamiques gratuitement hors-ligne. Appuyez ci-dessous pour voir la page À Propos.',
          hi: 'सुक्कुर सलाह का उद्देश्य मुसलमानों को सटीक नमाज़ व जमात کے समय, पवित्र क़ुरआन और इस्लामी किताबें बिल्कुल मुफ़्त मुहैया कराना है। विवरण देखने کے لیے نیچے दबाएं।',
          fa: 'برنامه سکر صلاة برای دسترسی آسان به اوقات دقیق نماز، جماعت مساجد، تلاوت قرآن و مطالعه کتب اسلامی به صورت کاملاً رایگان ساخته شده است. برای مشاهده صفحه درباره برنامه دکمه زیر را لمس کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'About Sukkur Salah',
          ur: 'ایپ کا تعارف پڑھیں',
          sd: 'تفصيل پڙهو',
          ar: 'حول التطبيق',
          bn: 'অ্যাপ পরিচিতি',
          id: 'Tentang Aplikasi',
          tr: 'Hakkında',
          fr: 'À Propos',
          hi: 'ऐप के बारे में',
          fa: 'درباره برنامه',
        ),
        routeName: 'about',
        icon: Icons.info_outline_rounded,
      );
    }

    // 25. Scope: Is this app for Sukkur only or Whole World / All Cities?
    if (hasAny(['for sukkur', 'only for sukkur', 'sirf sukkur', 'sukkur only', 'whole world', 'all cities', 'all world', 'world', 'har shehar', 'tamam shehar', 'puri duniya', 'pure world', 'other cities', 'duniya bhar', 'کیا یہ صرف سکھر کے لیے ہے', 'صرف سکھر', 'پوری دنیا', 'تمام شہر', 'ہر شہر', 'ٻين شهرن لاءِ', 'ڇا هي صرف سکر لاءِ آهي', 'هل التطبيق لسكر فقط', 'لكل العالم', 'جميع المدن', 'toute la terre', 'bütün dünya', 'seluruh dunia'])) {
      return AssistantResult(
        type: AssistantResultType.appNavigation,
        title: _l10n(settings,
          en: 'Global & Worldwide Prayer Times',
          ur: 'پوری دنیا اور تمام شہروں کے اوقات',
          sd: 'پوري دنيا ۽ سمورن شهرن جا وقت',
          ar: 'مواقيت الصلاة لكل العالم ولجميع المدن',
          bn: 'সারা বিশ্ব ও সকল শহরের নামাজের সময়',
          id: 'Jadwal Sholat Seluruh Dunia & Semua Kota',
          tr: 'Bütün Dünya ve Tüm Şehirler İçin Vakitler',
          fr: 'Horaires pour le Monde Entier & Toutes les Villes',
          hi: 'पूरी दुनिया और सभी शहरों के नमाज़ समय',
          fa: 'اوقات نماز برای تمام جهان و همه شهرها',
        ),
        subtitle: _l10n(settings,
          en: 'Accurate for Sukkur & Any City Worldwide',
          ur: 'سکھر اور دنیا کے تمام شہروں کے لیے درست',
          sd: 'سکر ۽ دنيا جي سمورن شهرن لاءِ بلڪل درست',
          ar: 'دقيق لسكر ولأي مدينة في العالم',
          bn: 'সুক্কুর সহ বিশ্বের যেকোনো শহরের জন্য নির্ভুল',
          id: 'Akurat untuk Sukkur & Kota Mana Pun di Dunia',
          tr: 'Sukkur ve Dünyadaki Her Şehir İçin Doğru',
          fr: 'Précis pour Sukkur et Toutes les Villes du Monde',
          hi: 'सुक्कुर और दुनिया के किसी भी शहर के लिए सटीक',
          fa: 'دقیق برای سکر و هر شهری در سراسر جهان',
        ),
        conversationalReply: _l10n(settings,
          en: 'Yes, this app is for the whole world! While it has the special Sukkur Jantri and mosque timings for Sukkur, you can use it in any city in the world. Simply search for your city or turn on GPS to get accurate prayer times anywhere. Tap below to search your city.',
          ur: 'جی ہاں، یہ ایپ پوری دنیا کے لیے ہے! سکھر کے لیے خاص جنتری اور مساجد کے اوقات موجود ہیں، لیکن آپ اسے دنیا کے کسی بھی شہر میں استعمال کر سکتے ہیں۔ بس اپنا شہر تلاش کریں یا لوکیشن آن کریں۔ دنیا کے شہر تلاش کرنے کے لیے نیچے دبائیں۔',
          sd: 'ها، هيءَ ايپ پوري دنيا لاءِ آهي! سکر لاءِ خاص جنتري ۽ مساجدن جا وقت موجود آهن، پر اوهان دنيا جي ڪنهن به شهر جا نماز وقت حاصل ڪري سگهو ٿا. شهر ڳولڻ لاءِ هيٺ دٻايو.',
          ar: 'نعم، هذا التطبيق لكل العالم! يحتوي على تقويم سكر الخاص ومساجدها، كما يمكنك استخدامه في أي مدينة حول العالم بالبحث عن مدينتك أو بتشغيل خدمة الموقع (GPS). اضغط أدناه للبحث عن المدن.',
          bn: 'হ্যাঁ, এই অ্যাপটি সারা বিশ্বের জন্য! সুক্কুরের বিশেষ জান্ত্রী ও মসজিদের সময়সূচির পাশাপাশি আপনি বিশ্বের যেকোনো শহরের নির্ভুল নামাজের সময় জানতে পারবেন। শহর খুঁজতে নিচে চাপুন।',
          id: 'Ya, aplikasi ini untuk seluruh dunia! Selain memiliki Jantri khusus dan jadwal masjid Sukkur, Anda dapat menggunakannya di kota mana pun di dunia. Cukup cari kota Anda atau aktifkan GPS. Ketuk di bawah untuk mencari kota.',
          tr: 'Evet, bu uygulama bütün dünya içindir! Sukkur takviminin ve cami vakitlerinin yanı sıra dünyanın her şehrinde namaz vakitlerini bulabilirsiniz. Şehir aramak için aşağıya dokunun.',
          fr: 'Oui, cette application est pour le monde entier ! En plus du calendrier spécial de Sukkur et des mosquées, vous pouvez l\'utiliser dans n\'importe quelle ville du monde. Appuyez ci-dessous pour rechercher votre ville.',
          hi: 'हाँ, यह ऐप पूरी दुनिया के लिए है! सुक्कुर की विशेष जंत्री और मस्जिदों के साथ-साथ आप दुनिया के किसी भी शहर का सटीक नमाज़ समय पा सकते हैं। अपना शहर खोजने کے لیے نیچے दबाएं।',
          fa: 'بله، این برنامه برای تمام دنیاست! علاوه بر تقویم خاص سکر و مساجد آن، می‌توانید در هر شهری از جهان با جستجوی شهر یا روشن کردن GPS از اوقات دقیق استفاده کنید. برای جستجوی شهر دکمه زیر را لمس کنید.',
        ),
        actionLabel: _l10n(settings,
          en: 'Search Global Cities',
          ur: 'دنیا بھر کے شہر تلاش کریں',
          sd: 'دنيا جا شهر ڳوليو',
          ar: 'البحث عن المدن العالمية',
          bn: 'বিশ্বের শহর খুঁজুন',
          id: 'Cari Kota Dunia',
          tr: 'Dünya Şehirlerini Ara',
          fr: 'Rechercher une Ville',
          hi: 'वैश्विक शहर खोजें',
          fa: 'جستجوی شهرهای جهان',
        ),
        routeName: 'city_search',
        icon: Icons.public_rounded,
      );
    }

    // 26. How to Add or Register a New Mosque in the App
    if (hasAny(['add masjid', 'add mosque', 'register masjid', 'register mosque', 'new masjid', 'new mosque', 'masjid add', 'masjid register', 'masjid shamil', 'masjid darj', 'hamari masjid add', 'apni masjid add', 'masjid kaise add karein', 'masjid kahan add kare', 'masjid list me nahi hai', 'masjid nahi mil rahi add', 'نئی مسجد', 'مسجد شامل', 'مسجد رجسٹر', 'مسجد کا اندراج', 'مسجد داخل', 'ہماری مسجد نہیں ہے', 'نئين مسجد', 'مسجد شامل ڪريو', 'پنهنجي مسجد شامل ڪريو', 'إضافة مسجد', 'تسجيل مسجد', 'إضافة جامع', 'নতুন মসজিদ', 'মসজিদ যুক্ত করুন', 'नई मस्जिद', 'मस्जिद जोड़ें', 'tambah masjid', 'daftarkan masjid', 'yeni cami ekle', 'cami kaydet', 'ajouter une mosquée', 'enregistrer mosquee', 'ثبت مسجد', 'افزودن مسجد'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Add / Register a New Mosque',
          ur: 'ایپ میں نئی مسجد شامل یا رجسٹر کریں',
          sd: 'ايپ ۾ نئين مسجد شامل يا رجسٽر ڪريو',
          ar: 'إضافة أو تسجيل مسجد جديد في التطبيق',
          bn: 'অ্যাপে নতুন মসজিদ যুক্ত বা নিবন্ধন করুন',
          id: 'Tambah atau Daftarkan Masjid Baru',
          tr: 'Uygulamaya Yeni Cami Ekle / Kaydet',
          fr: 'Ajouter ou Enregistrer une Nouvelle Mosquée',
          hi: 'ऐप में नई मस्जिद जोड़ें या पंजीकृत करें',
          fa: 'ثبت و افزودن مسجد جدید در برنامه',
          roman: 'Nayi Masjid Shamil / Register Karein',
        ),
        subtitle: _l10n(settings,
          en: 'WhatsApp: +923317127861 • mmsafiullah@yahoo.com',
          ur: 'واٹس ایپ: 00923317127861 • ای میل: mmsafiullah@yahoo.com',
          sd: 'واٽس ايپ: 00923317127861 • اي ميل: mmsafiullah@yahoo.com',
          ar: 'واتساب: 00923317127861 • بريد: mmsafiullah@yahoo.com',
          bn: 'হোয়াটসঅ্যাপ: +923317127861 • ইমেইল: mmsafiullah@yahoo.com',
          id: 'WhatsApp: +923317127861 • Email: mmsafiullah@yahoo.com',
          tr: 'WhatsApp: +923317127861 • E-posta: mmsafiullah@yahoo.com',
          fr: 'WhatsApp : +923317127861 • E-mail : mmsafiullah@yahoo.com',
          hi: 'व्हाट्सएप: +923317127861 • ईमेल: mmsafiullah@yahoo.com',
          fa: 'واتساپ: 00923317127861 • ایمیل: mmsafiullah@yahoo.com',
          roman: 'WhatsApp: +923317127861 • mmsafiullah@yahoo.com',
        ),
        conversationalReply: _l10n(settings,
          en: 'To add a new mosque to the app:\n\n'
              '1. Open the Jama\'at tab and tap the contact button or message the developer directly.\n'
              '2. Send your mosque name, exact location/address, and initial Jama\'at timings via WhatsApp (+923317127861) or email (mmsafiullah@yahoo.com).\n'
              '3. After verification, your mosque will be added and the committee will receive an exclusive PIN to update prayer times.',
          ur: 'ایپ میں نئی مسجد شامل کرنے کا طریقہ:\n\n'
              '1. جماعت ٹیب میں جائیں اور ڈویلپر سے رابطہ کریں۔\n'
              '2. اپنی مسجد کا نام، مکمل پتہ/محلہ اور پانچوں نمازوں کے اوقاتِ جماعت واٹس ایپ (00923317127861) یا ای میل (mmsafiullah@yahoo.com) پر بھیجیں۔\n'
              '3. تصدیق کے بعد مسجد شامل کر دی جائے گی اور کمیٹی کو اوقات اپڈیٹ کرنے کا محفوظ پن (PIN) کوڈ فراہم کر دیا جائے گا۔',
          sd: 'ايپ ۾ نئين مسجد شامل ڪرائڻ جو طريقو:\n\n'
              '1. جماعت ٽيب ۾ وڃي ڊولپر سان رابطو ڪريو.\n'
              '2. پنهنجي مسجد جو نالو، مڪمل پتو/علائقو ۽ نمازن جا جماعتي وقت واٽس ايپ (00923317127861) يا اي ميل (mmsafiullah@yahoo.com) تي موڪليو.\n'
              '3. تصديق کانپوءِ مسجد شامل ڪئي ويندي ۽ ڪميٽي کي وقت تبديل ڪرڻ لاءِ پن (PIN) ڪوڊ ڏنو ويندو.',
          ar: 'لإضافة مسجد جديد في التطبيق:\n\n'
              '1. افتح تبويب الجماعة وتواصل مباشرة مع المطور.\n'
              '2. أرسل اسم المسجد، عنوانه الدقيق، ومواقيت صلاة الجماعة عبر واتساب (00923317127861) أو البريد (mmsafiullah@yahoo.com).\n'
              '3. بعد المراجعة ستتم إضافة المسجد وتزويد لجنة المسجد برمز PIN لتحديث المواقيت.',
          bn: 'অ্যাপে নতুন মসজিদ যুক্ত করার নিয়ম:\n\n'
              '১. জামাত ট্যাবে যান এবং সরাসরি ডেভেলপারের সাথে যোগাযোগ করুন।\n'
              '২. মসজিদের নাম, সঠিক ঠিকানা ও জামাতের সময়সূচী হোয়াটসঅ্যাপ (+923317127861) বা ইমেইলে (mmsafiullah@yahoo.com) পাঠান।\n'
              '৩. যাচাইয়ের পর মসজিদটি তালিকায় যুক্ত হবে এবং কমিটি সময় পরিবর্তনের জন্য পিন (PIN) কোড পাবে।',
          id: 'Cara menambahkan masjid baru di aplikasi:\n\n'
              '1. Buka tab Jamaah dan hubungi pengembang secara langsung.\n'
              '2. Kirim nama masjid, alamat lengkap, dan jadwal sholat jamaah via WhatsApp (+923317127861) atau email (mmsafiullah@yahoo.com).\n'
              '3. Setelah diverifikasi, masjid akan ditambahkan dan panitia akan menerima PIN untuk memperbarui jadwal.',
          tr: 'Uygulamaya yeni bir cami eklemek için:\n\n'
              '1. Cemaat sekmesini açın ve doğrudan geliştiriciyle iletişime geçin.\n'
              '2. Caminizin adını, açık adresini ve cemaat namaz vakitlerini WhatsApp (+923317127861) veya e-posta (mmsafiullah@yahoo.com) yoluyla gönderin.\n'
              '3. Onaylandıktan sonra cami listeye eklenecek ve komiteye vakitleri güncellemek için özel bir PIN verilecektir.',
          fr: 'Pour ajouter une nouvelle mosquée dans l\'application :\n\n'
              '1. Ouvrez l\'onglet Jama\'at et contactez directement le développeur.\n'
              '2. Envoyez le nom de votre mosquée, son adresse exacte et les horaires de prière via WhatsApp (+923317127861) ou e-mail (mmsafiullah@yahoo.com).\n'
              '3. Après vérification, la mosquée sera ajoutée et un code PIN sera remis au comité pour modifier les horaires.',
          hi: 'ऐप में नई मस्जिद जोड़ने का तरीका:\n\n'
              '1. जमात टैब में जाएं और सीधे डेवलपर से संपर्क करें।\n'
              '2. अपनी मस्जिद का नाम, पूरा पता और जमात का समय व्हाट्सएप (+923317127861) या ईमेल (mmsafiullah@yahoo.com) पर भेजें।\n'
              '3. सत्यापन के बाद मस्जिद जुड़ जाएगी और कमेटी को समय बदलने के लिए गुप्त पिन (PIN) कोड दिया जाएगा।',
          fa: 'نحوه ثبت و اضافه کردن مسجد جدید در برنامه:\n\n'
              '1. به برگه جماعت بروید و مستقیماً با توسعه‌دهنده ارتباط برقرار فرمایید.\n'
              '2. نام مسجد، نشانی دقیق و اوقات نماز جماعت را از طریق واتساپ (00923317127861) یا ایمیل (mmsafiullah@yahoo.com) ارسال فرمایید.\n'
              '3. پس از بررسی، مسجد اضافه شده و پین‌کد مدیریت برای به‌روزرسانی اوقات به هیئت‌امنا داده می‌شود.',
          roman: 'Nayi masjid shamil karne ka tareeqa:\n\n'
              '1. Jamaat tab mein jayein aur developer se rabta karein.\n'
              '2. Apni masjid ka naam, pata aur jamat timings WhatsApp (+923317127861) ya email (mmsafiullah@yahoo.com) par send karein.\n'
              '3. Verification ke baad masjid add ho jayegi aur committee ko timings update karne ke liye PIN code diya jayega.',
        ),
        actionLabel: _l10n(settings,
          en: 'Contact Developer',
          ur: 'ڈویلپر سے رابطہ کریں',
          sd: 'ڊولپر سان رابطو ڪريو',
          ar: 'التواصل مع المطور',
          bn: 'ডেভেলপারের সাথে যোগাযোগ',
          id: 'Hubungi Pengembang',
          tr: 'Geliştiriciyle İletişime Geç',
          fr: 'Contacter le Développeur',
          hi: 'डेवलपर से संपर्क करें',
          fa: 'تماس با توسعه‌دهنده',
          roman: 'Developer se Rabta Karein',
        ),
        routeName: 'contact_options',
        icon: Icons.add_business_rounded,
      );
    }

    // 27. Pin / Favorite a Mosque at the Top of Jama'at List
    if (hasAny(['pin masjid', 'pin mosque', 'favorite masjid', 'favourite masjid', 'favorite mosque', 'favourite mosque', 'top masjid', 'star masjid', 'save masjid', 'masjid pin', 'masjid favorite', 'pasandeeda masjid', 'masjid upar', 'masjid ko pin', 'مسجد پن', 'پسندیدہ مسجد', 'مسجد محفوظ', 'مسجد مٿي', 'پنهنجي مسجد پن', 'تثبيت المسجد', 'المسجد المفضل', 'মসজিদ পিন', 'পছন্দের মসজিদ', 'पिन मस्जिद', 'पसंदीदा मस्जिद', 'sematkan masjid', 'masjid favorit', 'camiyi sabitle', 'favori cami', 'epingler mosquee', 'mosquee favorite', 'سنجاق کردن مسجد', 'مسجد برگزیده'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Pin Mosque to Top of List',
          ur: 'پسندیدہ مسجد کو فہرست میں سب سے اوپر پن کریں',
          sd: 'پسنديده مسجد کي لسٽ ۾ سڀ کان مٿي پن ڪريو',
          ar: 'تثبيت المسجد في أعلى قائمة المساجد',
          bn: 'মসজিদকে তালিকার শীর্ষে পিন করুন',
          id: 'Sematkan Masjid di Teratas Daftar',
          tr: 'Camiyi Listenin Başına Sabitle',
          fr: 'Épingler la Mosquée en Haut de Liste',
          hi: 'मस्जिद को सूची में सबसे ऊपर पिन करें',
          fa: 'سنجاق کردن مسجد در بالای لیست',
          roman: 'Masjid ko Top Par Pin Karein',
        ),
        subtitle: _l10n(settings,
          en: 'Keep your neighborhood mosque always first',
          ur: 'اپنے محلے کی مسجد کو ہمیشہ سب سے اوپر رکھیں',
          sd: 'پنهنجي پاڙي جي مسجد کي سدائين مٿي رکو',
          ar: 'اجعل مسجد حيك في الصدارة دائماً',
          bn: 'আপনার এলাকার মসজিদ সর্বদা সবার উপরে রাখুন',
          id: 'Simpan masjid Anda selalu di posisi teratas',
          tr: 'Mahallenizin camisini her zaman en üstte tutun',
          fr: 'Gardez votre mosquée de quartier toujours en premier',
          hi: 'अपने मोहल्ले की मस्जिद हमेशा सबसे ऊपर रखें',
          fa: 'مسجد محله خود را همیشه در صدر قرار دهید',
          roman: 'Apni mohalle ki masjid hamesha upar rakhein',
        ),
        conversationalReply: _l10n(settings,
          en: 'To pin your local mosque to the top of the list:\n\n'
              '1. Go to the Jama\'at tab.\n'
              '2. Find your neighborhood mosque card.\n'
              '3. Tap the Pin icon (📌) at the top right of the mosque card.\n\n'
              'Your pinned mosque will always stay prominently at the top of the list whenever you open the app.',
          ur: 'اپنی مسجد کو سب سے اوپر پن کرنے کا طریقہ:\n\n'
              '1. جماعت ٹیب میں جائیں۔\n'
              '2. اپنے محلے کی مسجد کا کارڈ تلاش کریں۔\n'
              '3. کارڈ کے اوپر دائیں کونے پر موجود پن آئیکون (📌) پر کلک کریں۔\n\n'
              'آپ کی پن کردہ مسجد اب ایپ کھولتے ہی ہمیشہ فہرست میں سب سے اوپر دکھائی دے گی۔',
          sd: 'پنهنجي مسجد کي سڀ کان مٿي رکڻ جو طريقو:\n\n'
              '1. جماعت ٽيب ۾ وڃو.\n'
              '2. پنهنجي پاڙي جي مسجد جو ڪارڊ ڳوليو.\n'
              '3. مسجد ڪارڊ جي مٿئين حصي ۾ پن آئڪن (📌) تي ٽيپ ڪريو.\n\n'
              'اوهان جي پن ڪيل مسجد هاڻي ايپ کوليندي ئي هميشه مٿي نظر ايندي.',
          ar: 'لتثبيت مسجدك في أعلى القائمة:\n\n'
              '1. انتقل إلى تبويب الجماعة.\n'
              '2. ابحث عن بطاقة مسجد حيك.\n'
              '3. اضغط على أيقونة التثبيت (📌) في أعلى بطاقة المسجد.\n\n'
              'سيبقى مسجدك المثبت دائماً في صدارة القائمة في كل مرة تفتح فيها التطبيق.',
          bn: 'মসজিদকে তালিকার শীর্ষে পিন করার নিয়ম:\n\n'
              '১. জামাত ট্যাবে যান।\n'
              '২. আপনার এলাকার মসজিদ কার্ডটি খুঁজুন।\n'
              '৩. কার্ডের কোনায় পিন আইকন (📌) চাপুন।\n\n'
              'আপনার পিন করা মসজিদটি এখন অ্যাপ খুললেই সর্বদা তালিকার শীর্ষে প্রদর্শিত হবে।',
          id: 'Cara menyematkan masjid di posisi teratas:\n\n'
              '1. Buka tab Jamaah.\n'
              '2. Cari kartu masjid lingkungan Anda.\n'
              '3. Ketuk ikon Pin (📌) di kanan atas kartu masjid.\n\n'
              'Masjid yang disematkan akan selalu muncul di posisi teratas saat membuka aplikasi.',
          tr: 'Caminizi listenin başına sabitlemek için:\n\n'
              '1. Cemaat sekmesine gidin.\n'
              '2. Mahallenizin cami kartını bulun.\n'
              '3. Kartın sağ üstündeki Sabitle (📌) simgesine dokunun.\n\n'
              'Sabitlenen caminiz uygulamayı her açtığınızda listenin en üstünde kalacaktır.',
          fr: 'Pour épingler votre mosquée en haut de la liste :\n\n'
              '1. Rendez-vous dans l\'onglet Jama\'at.\n'
              '2. Trouvez la fiche de votre mosquée locale.\n'
              '3. Appuyez sur l\'icône Épingle (📌) en haut de la fiche.\n\n'
              'Votre mosquée favorite restera toujours en tête de liste à l\'ouverture de l\'application.',
          hi: 'अपनी मस्जिद को सबसे ऊपर पिन करने का तरीका:\n\n'
              '1. जमात टैब में जाएं।\n'
              '2. अपनी मस्जिद का कार्ड ढूंढें।\n'
              '3. कार्ड के ऊपर दिए गए पिन आइकन (📌) पर टैप करें।\n\n'
              'आपकी पिन की गई मस्जिद ऐप खोलते ही हमेशा सबसे ऊपर रहेगी।',
          fa: 'برای سنجاق کردن مسجد در بالای فهرست:\n\n'
              '1. به برگه جماعت بروید.\n'
              '2. کارت مسجد محله خود را بیابید.\n'
              '3. روی نماد پین (📌) در بالای کارت کلیک کنید.\n\n'
              'مسجد سنجاق‌شده همواره با باز کردن برنامه در صدر فهرست نمایش داده می‌شود.',
          roman: 'Apni masjid ko top par pin karne ka tareeqa:\n\n'
              '1. Jamaat tab mein jayein.\n'
              '2. Apni masjid ka card search karein.\n'
              '3. Card ke upar diye gaye Pin icon (📌) par tap karein.\n\n'
              'Aapki pinned masjid hamesha list mein sab se upar nazar aayegi.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Masajid Directory',
          ur: 'مساجد کی فہرست کھولیں',
          sd: 'مساجد جي لسٽ کوليو',
          ar: 'فتح قائمة المساجد',
          bn: 'মসজিদ তালিকা খুলুন',
          id: 'Buka Daftar Masjid',
          tr: 'Cami Listesini Aç',
          fr: 'Ouvrir les Mosquées',
          hi: 'मस्जिद सूची खोलें',
          fa: 'مشاهده لیست مساجد',
          roman: 'Masajid List Kholein',
        ),
        targetTabIndex: 8,
        icon: Icons.push_pin_rounded,
      );
    }

    // 28. Verified Badge & Green Dot on Mosque Cards
    if (hasAny(['green dot', 'green badge', 'verified badge', 'verified masjid', 'sabz nishan', 'hara nishan', 'green mark', 'masjid tick', 'tasdeeq shuda', 'سبز نشان', 'تصدیق شدہ', 'علامة خضراء', 'مسجد موثق', 'সবুজ চিহ্ন', 'যাচাইকৃত মসজিদ', 'हरा निशान', 'सत्यापित मस्जिद', 'tanda hijau', 'masjid terverifikasi', 'yeşil işaret', 'onaylı cami', 'point vert', 'mosquee verifiee', 'نشان سبز', 'مسجد تأیید شده'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Verified Mosque Timings (Green Dot)',
          ur: 'مساجد کے تصدیق شدہ اوقات (سبز نشان)',
          sd: 'مساجد جا تصديق ٿيل وقت (سائو نشان)',
          ar: 'مواقيت المساجد الموثقة (العلامة الخضراء)',
          bn: 'যাচাইকৃত মসজিদের সময়সূচী (সবুজ চিহ্ন)',
          id: 'Jadwal Masjid Terverifikasi (Tanda Hijau)',
          tr: 'Onaylı Cami Vakitleri (Yeşil İşaret)',
          fr: 'Horaires de Mosquée Vérifiés (Point Vert)',
          hi: 'सत्यापित मस्जिद समय (हरा निशान)',
          fa: 'اوقات تأیید شده مسجد (نشان سبز)',
          roman: 'Verified Masjid Timings (Green Dot)',
        ),
        subtitle: _l10n(settings,
          en: 'Officially maintained by the Mosque Committee',
          ur: 'مسجد کمیٹی اور امام صاحب کی جانب سے باقاعدہ تصدیق شدہ',
          sd: 'مسجد ڪميٽي ۽ امام صاحب پاران تصديق ٿيل',
          ar: 'معتمد رسمياً من إمام ولجنة المسجد',
          bn: 'মসজিদ কমিটি ও ইমাম দ্বারা আনুষ্ঠানিকভাবে পরিচালিত',
          id: 'Resmi diperbarui oleh Komite Masjid',
          tr: 'Cami Komitesi tarafından resmi olarak güncellendi',
          fr: 'Officiellement vérifié par le comité de la mosquée',
          hi: 'मस्जिद कमेटी द्वारा आधिकारिक रूप से सत्यापित',
          fa: 'به‌روزرسانی رسمی توسط کمیته و امام مسجد',
          roman: 'Committee aur Imam Sahib se verified timings',
        ),
        conversationalReply: _l10n(settings,
          en: 'The Green Dot (🟢) and "Verified" badge on a mosque card indicate that the Jama\'at timings are authentic and have been directly updated by the authorized Mosque Committee or Imam using their secure PIN.\n\n'
              'You can rely on these timings with full peace of mind. The card also displays the date and time when the committee last updated the schedule.',
          ur: 'مسجد کارڈ پر سبز نشان (🟢) یا تصدیق کا نشان ظاہر کرتا ہے کہ اس مسجد کے اوقاتِ جماعت بالکل درست ہیں اور مسجد کمیٹی یا امام صاحب نے اپنے مخصوص پن (PIN) کوڈ کے ذریعے تصدیق کیے ہیں۔\n\n'
              'آپ ان اوقات پر مکمل اعتماد کر سکتے ہیں۔ کارڈ میں یہ بھی درج ہوتا ہے کہ کمیٹی نے آخری بار اوقات کب اپڈیٹ کیے۔',
          sd: 'مسجد ڪارڊ تي سائو نشان (🟢) ظاهر ڪري ٿو ته هن مسجد جا جماعتي وقت بلڪل صحيح آهن ۽ مسجد ڪميٽي يا امام صاحب پنهنجي پن (PIN) ڪوڊ ذريعي باقاعده تصديق ڪيا آهن.\n\n'
              'اوهان انهن وقتن تي پورو ڀروسو ڪري سگهو ٿا. ڪارڊ تي آخري اپڊيٽ جي تاريخ به لکيل هوندي آهي.',
          ar: 'تشير النقطة الخضراء (🟢) وشارة "موثق" إلى أن مواقيت صلاة الجماعة معتمدة ومحدثة مباشرة بواسطة إمام أو لجنة المسجد عبر الرمز السري المخصص (PIN).\n\n'
              'يمكنك الاعتماد على هذه المواعيد بكل طمأنينة. كما توضح البطاقة تاريخ ووقت آخر تحديث قامت به اللجنة.',
          bn: 'মসজিদ কার্ডে সবুজ বিন্দু (🟢) এবং "Verified" ব্যাজ নির্দেশ করে যে জামাতের সময়সূচীটি সম্পূর্ণ সঠিক এবং অনুমোদিত মসজিদ কমিটি বা ইমাম দ্বারা তাদের পিন (PIN) কোড ব্যবহার করে সরাসরি আপডেট করা হয়েছে।\n\n'
              'আপনি নিশ্চিত মনে এই সময়সূচী অনুসরণ করতে পারেন। কার্ডে সর্বশেষ আপডেটের তারিখও প্রদর্শিত থাকে।',
          id: 'Tanda hijau (🟢) dan lencana "Verified" pada kartu masjid menandakan jadwal sholat jamaah akurat dan telah diperbarui langsung oleh panitia atau imam masjid menggunakan PIN resmi mereka.\n\n'
              'Anda dapat mengandalkan jadwal ini dengan tenang. Kartu juga menampilkan tanggal terakhir pembaruan.',
          tr: 'Cami kartındaki yeşil nokta (🟢) ve "Onaylı" rozeti, cemaat namaz vakitlerinin doğru olduğunu ve cami komitesi veya imam tarafından güvenli PIN ile güncellendiğini gösterir.\n\n'
              'Bu vakitlere güvenle uyabilirsiniz. Kart üzerinde son güncelleme tarihi de yer almaktadır.',
          fr: 'Le point vert (🟢) et le badge "Vérifié" indiquent que les horaires de prière en congrégation ont été validés directement par l\'imam ou le comité de la mosquée à l\'aide de leur code PIN.\n\n'
              'Vous pouvez vous fier à ces horaires en toute sérénité. La date de dernière mise à jour est également affichée.',
          hi: 'मस्जिद कार्ड पर हरा निशान (🟢) और "Verified" बैज दर्शाता है कि जमात का समय पूरी तरह सटीक है और इसे मस्जिद कमेटी या इमाम साहब ने सीधे अपने पिन कोड से अपडेट किया है।\n\n'
              'आप पूरे इत्मीनान से इन समयों पर भरोसा कर सकते हैं। कार्ड पर अंतिम अपडेट की तारीख भी दिखती है।',
          fa: 'نشان سبز (🟢) و نشان "تأیید شده" نشان می‌دهد که اوقات نماز جماعت صحیح است و توسط کمیته یا امام مسجد با استفاده از پین‌کد امن به‌روزرسانی شده است.\n\n'
              'می‌توانید با اطمینان کامل بر این اوقات تکیه کنید. تاریخ آخرین تغییر نیز در کارت درج شده است.',
          roman: 'Masjid card par green dot (🟢) aur verified badge ka matlab hai ke jamat timings authenticated hain aur committee ne apne PIN code se update kiye hain. Aap mukammal itminan se in par amal kar sakte hain.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Mosques Directory',
          ur: 'مساجد ڈائریکٹری دیکھیں',
          sd: 'مساجد ڊائريڪٽري ڏسو',
          ar: 'عرض دليل المساجد',
          bn: 'মসজিদ তালিকা দেখুন',
          id: 'Lihat Direktori Masjid',
          tr: 'Cami Rehberini Gör',
          fr: 'Voir le Répertoire des Mosquées',
          hi: 'मस्जिद निर्देशिका देखें',
          fa: 'مشاهده راهنمای مساجد',
          roman: 'Masajid Directory Dekhein',
        ),
        targetTabIndex: 8,
        icon: Icons.verified_rounded,
      );
    }

    // 29. 100% Free & Zero Advertisements (Sadaqah Jariyah)
    if (hasAny(['is app free', 'free app', 'ad free', 'ads', 'advertisement', 'commercial', 'kya app free hai', 'paise', 'charges', 'ishtihar', 'fees', 'free hai', 'اشتہار', 'اشتہارات', 'مفت', 'کیا یہ مفت ہے', 'فری', 'مفت ايپ', 'اشتهار', 'هل التطبيق مجاني', 'بدون إعلانات', 'বিজ্ঞাপন মুক্ত', 'বিজ্ঞাপন', 'क्या ऐप मुफ़्त है', 'विज्ञापन', 'apakah gratis', 'tanpa iklan', 'ücretsiz mi', 'reklamsız', 'gratuit', 'sans pub', 'رایگان', 'بدون تبلیغات'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: '100% Free & Zero Advertisements',
          ur: '100 فیصد مفت اور مکمل اشتہارات سے پاک',
          sd: '100 سيڪڙو مفت ۽ اشتهارن کان پاڪ',
          ar: 'مجاني 100٪ وخالٍ تماماً من الإعلانات',
          bn: 'শতভাগ নিখরচায় ও সম্পূর্ণ বিজ্ঞাপনমুক্ত',
          id: '100% Gratis & Tanpa Iklan Sama Sekali',
          tr: '%100 Ücretsiz ve Kesinlikle Reklamsız',
          fr: '100 % Gratuit et Garanti Sans Publicité',
          hi: '100% मुफ़्त और पूरी तरह विज्ञापनों से मुक्त',
          fa: '۱۰۰٪ رایگان و کاملاً بدون تبلیغات',
          roman: '100% Free Aur Zero Ads',
        ),
        subtitle: _l10n(settings,
          en: 'Sadaqah Jariyah for Hazrat Dr. Hafeezullah Sahib (R.A.)',
          ur: 'حضرت ڈاکٹر حفیظ اللہ صاحب (رح) کے ایصالِ ثواب کے لیے صدقۂ جاریہ',
          sd: 'حضرت ڊاڪٽر حفيظ الله صاحب (رح) جي صدقئه جاريه لاءِ',
          ar: 'صدقة جارية عن روح حضرة الدكتور حفيظ الله رحمه الله',
          bn: 'হযরত ডাঃ হাফিজুল্লাহ সাহেব (রহ.)-এর সদকায়ে জারিয়াহ',
          id: 'Amal Jariyah untuk Hadrat Dr. Hafeezullah Sahib (R.A.)',
          tr: 'Hazreti Dr. Hafizullah Sahib (R.A.) anısına Sadaka-i Cariye',
          fr: 'Aumône continue (Sadaqah Jariyah) pour Dr Hafeezullah (R.A.)',
          hi: 'हज़रत डॉ. हफ़ीज़ुल्लाह साहिब (र.अ.) के लिए सदक़ा-ए-जारिया',
          fa: 'صدقه جاریه برای حضرت دکتر حفیظ‌الله صاحب (رح)',
          roman: 'Sadaqah Jariyah for Dr. Hafeezullah Sahib (R.A.)',
        ),
        conversationalReply: _l10n(settings,
          en: 'Sukkur Salah is 100% free with absolutely ZERO advertisements, popups, or fees.\n\n'
              'It has been developed purely for the pleasure of Allah Almighty and as a continuous charity (Sadaqah Jariyah) in loving memory of Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu). There will never be any paid subscription or advertisements.',
          ur: 'سکھر صلاۃ ایپ 100 فیصد مفت ہے اور اس میں ایک بھی اشتہار (Ad)، بینر یا کوئی فیس نہیں ہے۔\n\n'
              'یہ ایپ خالصتاً رضائے الٰہی اور حضرت ڈاکٹر حفیظ اللہ صاحب (قدس سرہ) کے ایصالِ ثواب و صدقۂ جاریہ کے طور پر فی سبیل اللہ بنائی گئی ہے۔ یہ ہمیشہ ہر مسلمان کے لیے بالکل مفت اور اشتہارات سے پاک رہے گی۔',
          sd: 'سکر صلاۃ ايپ 100 سيڪڙو مفت آهي ۽ ان ۾ ڪوبه اشتهار يا پئسا ڪونهن.\n\n'
              'هيءَ ايپ فقط الله تعاليٰ جي رضا ۽ حضرت ڊاڪٽر حفيظ الله صاحب (رح) جي روح کي ثواب پهچائڻ لاءِ صدقئه جاريه آهي. هيءَ هميشه مفت رهندي.',
          ar: 'تطبيق سكر صلاة مجاني 100٪ وخالٍ تماماً من أي إعلانات تجارية أو اشتراكات مدفوعة.\n\n'
              'تم إنشاء هذا التطبيق خالصاً لوجه الله تعالى وصدقة جارية عن روح حضرة الدكتور حفيظ الله رحمه الله، وسيظل دائماً خدمة مجانية مباركة لجميع المسلمين.',
          bn: 'সুক্কুর সালাহ অ্যাপটি শতভাগ নিখরচায় এবং এতে কোনো বিজ্ঞাপন বা সাবস্ক্রিপশন ফি নেই।\n\n'
              'এটি শুধুমাত্র মহান আল্লাহর সন্তুষ্টি এবং হযরত ডাঃ হাফিজুল্লাহ সাহেব (রহ.)-এর স্মরণে সদকায়ে জারিয়াহ হিসেবে তৈরি করা হয়েছে। এটি চিরকাল বিজ্ঞাপনমুক্ত ও বিনামূল্যে থাকবে।',
          id: 'Sukkur Salah 100% gratis dan TANPA iklan komersial maupun biaya apa pun.\n\n'
              'Aplikasi ini dibangun semata-mata mengharap ridha Allah dan sebagai amal jariyah mengenang Hadrat Dr. Hafeezullah Sahib (R.A.). Bebas iklan untuk selamanya.',
          tr: 'Sukkur Salah %100 ücretsizdir ve kesinlikle hiçbir reklam veya ücret içermez.\n\n'
              'Bu uygulama yalnızca Allah rızası için ve Hazreti Dr. Hafizullah Sahib (R.A.) anısına sadaka-i cariye olarak geliştirilmiştir. Her zaman ücretsiz ve reklamsız kalacaktır.',
          fr: 'Sukkur Salah est 100 % gratuit et sans aucune publicité commerciale ni abonnement payant.\n\n'
              'Développé uniquement pour la satisfaction d\'Allah et comme aumône continue (Sadaqah Jariyah) à la mémoire de Hazrat Dr Hafeezullah Sahib (R.A.).',
          hi: 'सुक्कुर सलाह ऐप 100% मुफ़्त है और इसमें कोई विज्ञापन (Ads) या शुल्क नहीं है।\n\n'
              'यह ऐप विशुद्ध रूप से अल्लाह तआला की रज़ा और हज़रत डॉ. हफ़ीज़ुल्लाह साहिब (र.अ.) के ईसाले सवाब व सदक़ा-ए-जारिया के तौर पर बनाई गई है। यह हमेशा मुफ़्त रहेगी।',
          fa: 'برنامه سکھر صلاۃ ۱۰۰٪ رایگان و کاملاً عاری از هرگونه تبلیغات تجاری یا اشتراک است.\n\n'
              'این برنامه صرفاً برای رضایت خداوند و صدقه جاریه برای حضرت دکتر حفیظ‌الله صاحب (رح) ساخته شده و برای همیشه رایگان خواهد ماند.',
          roman: 'Sukkur Salah app 100% free hai aur isme koi commercial ad ya charges nahi hain. Yeh khalisatan Allah ki raza aur Hazrat Dr. Hafeezullah Sahib (R.A.) ke sadaqah jariyah ke liye fi sabilillah banayi gayi hai.',
        ),
        actionLabel: _l10n(settings,
          en: 'About Sukkur Salah',
          ur: 'سکھر صلاۃ کے متعلق',
          sd: 'سکر صلاۃ بابت',
          ar: 'حول سكر صلاة',
          bn: 'সুক্কুর সালাহ সম্পর্কে',
          id: 'Tentang Sukkur Salah',
          tr: 'Sukkur Salah Hakkında',
          fr: 'À Propos de Sukkur Salah',
          hi: 'सुक्कुर सलाह के बारे में',
          fa: 'درباره سکھر صلاۃ',
          roman: 'About Sukkur Salah',
        ),
        routeName: 'about',
        icon: Icons.volunteer_activism_rounded,
      );
    }

    // 30. Offline Mode & Internet Connectivity
    if (hasAny(['offline', 'without internet', 'no internet', 'internet ke baghair', 'bina internet', 'offline chalegi', 'internet chahiye', 'data chahiye', 'wifi chahiye', 'کیا بغیر انٹرنیٹ', 'بغیر انٹرنیٹ', 'آف لائن', 'بنا انٽرنيٽ', 'آف لائن ڪم', 'بدون إنترنت', 'أوفلاين', 'অফলাইন', 'ইন্টারনেট ছাড়া', 'बिना इंटरनेट', 'ऑफ़लाइन', 'tanpa internet', 'internetsiz', 'hors ligne', 'sans internet', 'بدون اینترنت', 'آفلاین'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: '100% Offline Functionality',
          ur: '100 فیصد آف لائن سہولت',
          sd: '100 سيڪڙو آف لائن هلندڙ',
          ar: 'يعمل دون إنترنت بنسبة 100٪',
          bn: 'শতভাগ অফলাইনে ব্যবহারযোগ্য',
          id: '100% Berfungsi Tanpa Internet',
          tr: '%100 Çevrimdışı Çalışma',
          fr: 'Fonctionne à 100 % Hors Ligne',
          hi: '100% ऑफ़लाइन कार्यक्षमता',
          fa: 'عملکرد ۱۰۰٪ آفلاین بدون اینترنت',
          roman: '100% Offline Chalti Hai',
        ),
        subtitle: _l10n(settings,
          en: 'Prayer times, Quran, Books, Tasbeeh & Compass need no Wi-Fi',
          ur: 'نماز اوقات، قرآن پاک، کتب، تسبیح اور قبلہ انٹرنیٹ کے بغیر دستیاب',
          sd: 'نماز وقت، قرآن پاڪ، ڪتاب، تسبيح ۽ قبلو بنا انٽرنيٽ هلن ٿا',
          ar: 'المواقيت والقرآن والكتب والتسبيح والقبلة تعمل دون اتصال',
          bn: 'নামাজের সময়, কুরআন, বই, তাসবীহ ও কিবলা ইন্টারনেটের প্রয়োজন নেই',
          id: 'Jadwal sholat, Al-Qur\'an, Kitab, Tasbih & Kiblat tanpa kuota',
          tr: 'Namaz vakitleri, Kur\'an, kitaplar, zikirmatik ve pusula internetsiz çalışır',
          fr: 'Horaires, Coran, Livres, Tasbeeh et Boussole fonctionnent hors ligne',
          hi: 'नमाज़ समय, क़ुरआन, किताबें, तस्बीह और क़िबला बिना इंटरनेट चलते हैं',
          fa: 'اوقات، قرآن، کتب، تسبیح و قبله کاملاً بدون اینترنت کار می‌کنند',
          roman: 'Jantri, Quran, Books, Tasbeeh & Compass baghair internet chalte hain',
        ),
        conversationalReply: _l10n(settings,
          en: 'Yes! Sukkur Salah operates 100% offline.\n\n'
              '• The full official Sukkur Jantri prayer schedule is embedded on-device.\n'
              '• The Holy Quran (15-line & 16-line), Munajat-e-Maqbool, Ahmiyat-e-Ramzan, Digital Tasbeeh, and Qibla Compass require zero internet.\n\n'
              'Internet is only used optionally when you search online world cities or sync updated mosque Jama\'at timings.',
          ur: 'جی ہاں! سکھر صلاۃ ایپ 100 فیصد آف لائن کام کرتی ہے۔\n\n'
              '• سکھر جنتری کے تمام 365 دنوں کے اوقات ایپ کے اندر مستقل محفوظ ہیں۔\n'
              '• 15 اور 16 سطری قرآن پاک، مناجات مقبول، اہمیت رمضان، ڈیجیٹل تسبیح اور قبلہ کمپاس مکمل طور پر بغیر انٹرنیٹ چلتے ہیں۔\n\n'
              'انٹرنیٹ صرف اس وقت درکار ہوتا ہے جب آپ دنیا کے نئے شہر تلاش کریں یا مساجد کے تازہ ترین اوقات کلاؤڈ سے سنک کریں۔',
          sd: 'ها بلڪل! سکر صلاۃ ايپ 100 سيڪڙو آف لائن ڪم ڪري ٿي.\n\n'
              '• سکر جنتري جا سمورا 365 ڏينهن جا وقت ايپ ۾ موجود آهن.\n'
              '• 15 ۽ 16 سٽن وارو قرآن پاڪ، مناجات مقبول، اهميت رمضان، تسبيح ۽ قبلو سڀ بنا نيٽ جي هلن ٿا.\n\n'
              'انٽرنيٽ فقط نوان عالمي شهر سرچ ڪرڻ يا مسجدن جي تازه ترين اوقات سنڪ ڪرڻ لاءِ گهرجي.',
          ar: 'نعم! يعمل تطبيق سكر صلاة دون اتصال بالإنترنت بنسبة 100٪.\n\n'
              '• جميع مواقيت تقويم سكر لكامل أيام السنة مخزنة محلياً في الجهاز.\n'
              '• المصحف الشريف (15 و 16 سطرًا)، ومناجاة مقبول، وأهمية رمضان، والمسبحة وبوصلة القبلة تعمل دون إنترنت.\n\n'
              'يلزم الاتصال بالإنترنت اختيارياً فقط عند البحث عن مدن العالم أو مزامنة تحديثات المساجد.',
          bn: 'হ্যাঁ! সুক্কুর সালাহ অ্যাপটি শতভাগ অফলাইনে কাজ করে।\n\n'
              '• সুক্কুর জান্ত্রির ৩৬৫ দিনের সম্পূর্ণ সময়সূচী অ্যাপের ভেতর সংরক্ষিত।\n'
              '• আল-কুরআন (১৫ ও ১৬ লাইন), মুনাজাত-এ-মাকবুল, রমজানের গুরুত্ব, তাসবীহ ও কিবলা কম্পাস সম্পূর্ণ ইন্টারনেট ছাড়াই ব্যবহার করা যায়।\n\n'
              'শুধুমাত্র বিশ্বের নতুন শহর খোঁজা বা মসজিদের নতুন সময় সিঙ্ক করার সময় ইন্টারনেটের প্রয়োজন হয়।',
          id: 'Ya! Sukkur Salah berfungsi 100% offline.\n\n'
              '• Seluruh jadwal Jantri Sukkur 365 hari tersimpan di dalam perangkat Anda.\n'
              '• Al-Qur\'an (15 & 16 baris), Munajat-e-Maqbool, Kitab Ramadhan, Tasbih, dan Kompas Kiblat dapat digunakan tanpa internet sama sekali.\n\n'
              'Internet hanya dibutuhkan secara opsional saat mencari kota dunia atau menyinkronkan jadwal masjid terbaru.',
          tr: 'Evet! Sukkur Salah %100 çevrimdışı çalışır.\n\n'
              '• Sukkur takviminin 365 günlük tüm vakitleri uygulamanın içinde saklıdır.\n'
              '• 15 ve 16 satırlı Kur\'an-ı Kerim, Münacat-ı Makbul, Ramazan kitabı, zikirmatik ve kıble pusulası internet olmadan çalışır.\n\n'
              'İnternet yalnızca isteğe bağlı olarak dünya şehirlerini ararken veya cami vakitlerini güncellerken kullanılır.',
          fr: 'Oui ! Sukkur Salah fonctionne à 100 % hors ligne.\n\n'
              '• Tous les horaires officiels de Sukkur pour les 365 jours de l\'année sont intégrés à l\'application.\n'
              '• Le Saint Coran (15 et 16 lignes), Munajat-e-Maqbool, le livre de Ramadan, le Tasbeeh et la Boussole fonctionnent sans aucune connexion.\n\n'
              'Internet n\'est utile que pour rechercher des villes du monde ou actualiser les horaires des mosquées.',
          hi: 'हाँ! सुक्कुर सलाह ऐप 100% ऑफ़लाइन काम करता है।\n\n'
              '• सुक्कुर जंत्री के पूरे 365 दिनों के नमाज़ समय ऐप के अंदर मौजूद हैं।\n'
              '• पवित्र क़ुरआन (15 और 16 लाइन), मुनाजात-ए-मक़बूल, अहमियत-ए-रमज़ान, तस्बीह और क़िबला बिना इंटरनेट चलते हैं।\n\n'
              'इंटरनेट केवल दुनिया के शहर खोजने या मस्जिदों के नए समय सिंक करने के लिए ही आवश्यक है।',
          fa: 'بله! برنامه سکھر صلاۃ ۱۰۰٪ آفلاین کار می‌کند.\n\n'
              '• تمام اوقات تقویم سکھر برای ۳۶۵ روز سال در داخل برنامه ذخیره شده است.\n'
              '• قرآن کریم (۱۵ و ۱۶ سطری)، مناجات مقبول، اهمیت رمضان، تسبیح و قطب‌نما نیازی به اینترنت ندارند.\n\n'
              'اینترنت تنها برای جستجوی شهرهای جهانی یا همگام‌سازی اوقات جدید مساجد استفاده می‌شود.',
          roman: 'Jee haan! Sukkur Salah app 100% offline kaam karti hai. Sukkur Jantri ke tamam 365 dino ke auqat, 15 aur 16 line Quran, Munajat, Ahmiyat-e-Ramzan, Tasbeeh aur Qibla baghair internet chalte hain. Internet sirf masajid sync ya world search ke liye zaroori hota hai.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Today\'s Timings',
          ur: 'آج کے اوقات دیکھیں',
          sd: 'اڄ جا وقت ڏسو',
          ar: 'عرض مواقيت اليوم',
          bn: 'আজকের সময় দেখুন',
          id: 'Lihat Jadwal Hari Ini',
          tr: 'Bugünün Vakitlerini Gör',
          fr: 'Voir les Horaires d\'Aujourd\'hui',
          hi: 'आज के नमाज़ समय देखें',
          fa: 'مشاهده اوقات امروز',
          roman: 'Aaj Ke Auqat Dekhein',
        ),
        targetTabIndex: 1,
        icon: Icons.wifi_off_rounded,
      );
    }

    // 31. Privacy, Security & Zero Location Tracking
    if (hasAny(['privacy', 'data safe', 'track location', 'data leak', 'secure', 'private', 'data collect', 'shakhsi maloomat', 'secret', 'پرائیویسی', 'ڈیٹا محفوظ', 'رازداری', 'خصوصية البيانات', 'গোপনীয়তা', 'ডेटा गोपनीयता', 'डेटा गोपनीयता', 'privasi', 'gizlilik', 'confidentialité', 'حریم خصوصی'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Privacy & Data Security',
          ur: 'پرائیویسی اور ڈیٹا کی مکمل حفاظت',
          sd: 'پرائيويسي ۽ ڊيٽا جي مڪمل حفاظت',
          ar: 'الخصوصية وأمان البيانات',
          bn: 'গোপনীয়তা ও ডেটা সুরক্ষা',
          id: 'Privasi & Keamanan Data',
          tr: 'Gizlilik ve Veri Güvenliği',
          fr: 'Confidentialité et Sécurité des Données',
          hi: 'गोपनीयता और डेटा सुरक्षा',
          fa: 'حریم خصوصی و امنیت داده‌ها',
          roman: 'Privacy Aur Data Security',
        ),
        subtitle: _l10n(settings,
          en: 'Zero data tracking, no personal information collected',
          ur: 'کوئی ذاتی معلومات جمع نہیں کی جاتی، مکمل رازداری',
          sd: 'ڪابه ذاتي معلومات گڏ نه ڪئي ويندي آهي',
          ar: 'لا يتم جمع أي بيانات شخصية مطلقاً',
          bn: 'কোনো ব্যক্তিগত তথ্য সংগ্রহ বা ট্র্যাক করা হয় না',
          id: 'Tidak ada data pribadi yang dikumpulkan atau dilacak',
          tr: 'Hiçbir kişisel veri toplanmaz veya izlenmez',
          fr: 'Aucune donnée personnelle n\'est collectée ni partagée',
          hi: 'कोई व्यक्तिगत जानकारी एकत्र या ट्रैक नहीं की जाती',
          fa: 'هیچ داده شخصی ردیابی یا ذخیره نمی‌شود',
          roman: 'Koi personal data collect ya track nahi hota',
        ),
        conversationalReply: _l10n(settings,
          en: 'Your privacy is 100% protected in Sukkur Salah:\n\n'
              '• No personal data, account, or contacts are collected.\n'
              '• Your GPS location is computed strictly on your device to calculate sun position and Qibla direction.\n'
              '• No location coordinates or usage logs are ever stored on any external server.',
          ur: 'سکھر صلاۃ میں آپ کی پرائیویسی مکمل طور پر محفوظ ہے:\n\n'
              '• کوئی بھی ذاتی ڈیٹا، فون نمبر، یا رابطہ فہرست اکٹھی نہیں کی جاتی۔\n'
              '• آپ کا جی پی ایس مقام صرف آپ کے فون پر نماز کے اوقات اور قبلہ رخ معلوم کرنے کے لیے حساب کیا جاتا ہے۔\n'
              '• آپ کی لوکیشن یا ڈیٹا کبھی کسی سرور پر محفوظ یا شیئر نہیں کیا جاتا۔',
          sd: 'سکر صلاۃ ۾ اوهان جي پرائيويسي 100 سيڪڙو محفوظ آهي:\n\n'
              '• ڪابه ذاتي ڊيٽا، اڪائونٽ يا رابطا گڏ نه ڪيا ويندا آهن.\n'
              '• اوهان جو لوڪيشن فقط فون اندر نماز جا وقت ۽ قبلو معلوم ڪرڻ لاءِ ڪتب ايندو آهي.\n'
              '• اوهان جي ڪابه معلومات ڪنهن سرور تي محفوظ نه ٿيندي آهي.',
          ar: 'خصوصيتك محمية بنسبة 100٪ في تطبيق سكر صلاة:\n\n'
              '• لا يتم جمع أي بيانات شخصية أو جهات اتصال مطلقاً.\n'
              '• يُستخدم موقعك الجغرافي (GPS) داخل جهازك فقط لحساب زوايا الشمس واتجاه القبلة.\n'
              '• لا تُرسل أو تُخزن أي بيانات للموقع على أي خوادم خارجية.',
          bn: 'সুক্কুর সালাহ-এ আপনার গোপনীয়তা সম্পূর্ণ সুরক্ষিত:\n\n'
              '• কোনো ব্যক্তিগত তথ্য, অ্যাকাউন্ট বা পরিচিতি তালিকা সংগ্রহ করা হয় না।\n'
              '• নামাজের সময় এবং কিবলা নির্ধারণের জন্য জিপিএস লোকেশন শুধুমাত্র আপনার ফোনের ভেতরেই হিসাব করা হয়।\n'
              '• কোনো বাহ্যিক সার্ভারে আপনার তথ্য পাঠানো বা সংরক্ষণ করা হয় না।',
          id: 'Privasi Anda 100% terlindungi di Sukkur Salah:\n\n'
              '• Tidak ada data pribadi, akun, atau kontak yang dikumpulkan.\n'
              '• Lokasi GPS hanya diproses secara lokal di perangkat untuk menghitung jadwal matahari dan arah kiblat.\n'
              '• Tidak ada data lokasi yang dikirim atau disimpan di server luar.',
          tr: 'Sukkur Salah\'ta gizliliğiniz %100 güvence altındadır:\n\n'
              '• Hiçbir kişisel veri, hesap veya kişi listesi toplanmaz.\n'
              '• GPS konumunuz yalnızca cihazınızda güneş açılarını ve kıble yönünü hesaplamak için işlenir.\n'
              '• Hiçbir konum bilgisi harici bir sunucuya gönderilmez veya kaydedilmez.',
          fr: 'Votre vie privée est protégée à 100 % dans Sukkur Salah :\n\n'
              '• Aucune donnée personnelle, compte ou contact n\'est collecté.\n'
              '• Votre position GPS est traitée uniquement en local sur votre appareil pour calculer les heures solaires et la Qibla.\n'
              '• Aucune information de localisation n\'est transmise ni stockée sur des serveurs externes.',
          hi: 'सुक्कुर सलाह में आपकी गोपनीयता 100% सुरक्षित है:\n\n'
              '• कोई भी व्यक्तिगत डेटा, अकाउंट या संपर्क सूची एकत्र नहीं की जाती।\n'
              '• नमाज़ के समय और क़िबला दिशा जानने के लिए जीपीएस केवल आपके फ़ोन पर ही प्रोसेस होता है।\n'
              '• आपकी कोई भी जानकारी किसी बाहरी सर्वर पर नहीं भेजी जाती।',
          fa: 'حریم خصوصی شما ۱۰۰٪ در سکھر صلاۃ محفوظ است:\n\n'
              '• هیچ اطلاعات شخصی، حساب کاربری یا مخاطبینی جمع‌آوری نمی‌شود.\n'
              '• مکان GPS فقط در داخل گوشی شما برای محاسبه زاویه خورشید و جهت قبله استفاده می‌شود.\n'
              '• هیچ اطلاعات مکانی در سرور خارجی ذخیره نمی‌گردد.',
          roman: 'Aapki privacy 100% secure hai. Koi personal information collect nahi ki jaati. Location sirf phone par prayer timings aur Qibla calculate karne ke liye use hoti hai, kisi server par save nahi hoti.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Privacy & About',
          ur: 'پرائیویسی اور تفصیلات دیکھیں',
          sd: 'پرائيويسي تفصيل ڏسو',
          ar: 'عرض سياسة الخصوصية',
          bn: 'গোপনীয়তা ও বিবরণ দেখুন',
          id: 'Lihat Privasi & Info',
          tr: 'Gizlilik ve Bilgi Gör',
          fr: 'Voir Confidentialité & Infos',
          hi: 'गोपनीयता विवरण देखें',
          fa: 'مشاهده جزئیات حریم خصوصی',
          roman: 'Privacy Details Dekhein',
        ),
        routeName: 'about',
        icon: Icons.security_rounded,
      );
    }

    // 32. Asr Juristic Calculation Method (Hanafi vs Shafi'i / Maliki / Hanbali)
    if (hasAny(['asr method', 'hanafi asr', 'shafi asr', 'asr calculation', 'misl e awal', 'misl e sani', 'asr ka time', 'asr do guna', 'asr ik guna', 'asr difference', 'عصر حنفی', 'عصر شافعی', 'مثل اول', 'مثل ثانی', 'طريقة حساب العصر', 'আসর হানাফী', 'हनाफी अस्र', 'शाफ़ई अस्र', 'waktu ashar hanafi', 'hanefi asr', 'asr hanéfite', 'روش عصر حنفی'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Asr Juristic Calculation Method',
          ur: 'نمازِ عصر کا فقہی طریقہ کار',
          sd: 'نماز عصر جو فقهي طريقو',
          ar: 'طريقة حساب وقت صلاة العصر',
          bn: 'আসর নামাজের ফিকহী গণনা পদ্ধতি',
          id: 'Metode Perhitungan Waktu Sholat Ashar',
          tr: 'İkindi Namazı Fıkhi Hesaplama Yöntemi',
          fr: 'Méthode Juridique de Calcul d\'Asr',
          hi: 'अस्र नमाज़ की फ़िक़्ही गणना विधि',
          fa: 'روش فقهی محاسبه نماز عصر',
          roman: 'Asr Juristic Method (Hanafi vs Shafi)',
        ),
        subtitle: _l10n(settings,
          en: 'Hanafi (Misl-e-Sani) vs Shafi\'i/Standard (Misl-e-Awwal)',
          ur: 'حنفی (مثلِ ثانی) بمقابلہ شافعی، مالکی، حنبلی (مثلِ اول)',
          sd: 'حنفي (مثل ثاني) بمقابله شافعي (مثل اول)',
          ar: 'الحنفي (المثل الثاني) مقابل الشافعي والجمهور (المثل الأول)',
          bn: 'হানাফী (মিছলে সানী) বনাম শাফেঈ/জমহুর (মিছলে আউয়াল)',
          id: 'Hanafi (Bayangan 2x) vs Syafi\'i/Mayoritas (Bayangan 1x)',
          tr: 'Hanefi (İki Misli) ve Şafii/Cumhur (Bir Misli)',
          fr: 'Hanafi (Deux ombres) vs Chaféite/Majorité (Une ombre)',
          hi: 'हनाफी (मिस्ल-ए-सानी) बनाम शाफ़ई/मानक (मिस्ल-ए-अव्वल)',
          fa: 'حنفی (مثل ثانی) در برابر شافعی و جمهور (مثل اول)',
          roman: 'Hanafi (Misl-e-Sani) vs Shafi/Standard (Misl-e-Awwal)',
        ),
        conversationalReply: _l10n(settings,
          en: 'In Islamic jurisprudence, Asr prayer start time has two authentic opinions:\n\n'
              '1. Hanafi: Starts when an object\'s shadow becomes twice its length plus midday shadow (Misl-e-Sani). This is the default in Sukkur Jantri.\n'
              '2. Shafi\'i, Maliki & Hanbali: Starts earlier, when an object\'s shadow equals its length plus midday shadow (Misl-e-Awwal).\n\n'
              'For world cities, you can switch the Asr juristic method anytime in Settings.',
          ur: 'نمازِ عصر کے آغاز میں فقہی اعتبار سے دو معروف آراء ہیں:\n\n'
              '1. حنفی مسلک: عصر کا وقت اس وقت شروع ہوتا ہے جب سایہ اصلی کے علاوہ ہر چیز کا سایہ اس کے دو گنا ہو جائے (مثلِ ثانی)۔ سکھر جنتری میں حنفی وقت نافذ ہے۔\n'
              '2. شافعی، مالکی اور حنبلی مسلک: عصر کا وقت ایک گنا سایہ ہونے پر ہی شروع ہو جاتا ہے (مثلِ اول)۔\n\n'
              'دنیا کے شہروں کے لیے آپ سیٹنگز میں جا کر باآسانی عصر کا طریقہ تبدیل کر سکتے ہیں۔',
          sd: 'نماز عصر جي شروعات بابت ٻه اهم رايا آهن:\n\n'
              '1. احناف وٽ: عصر جو وقت تڏهن ٿئي ٿو جڏهن هر شيءِ جو پاڇو ٻيڻو ٿئي (مثل ثاني). سکر جنتري هن اصول تي آهي.\n'
              '2. شوافع وٽ: پاڇو هڪ ڀيرو برابر ٿيڻ سان عصر شروع ٿئي ٿي (مثل اول).\n\n'
              'ٻين شهرن لاءِ اوهان سيٽنگز ۾ وڃي عصر جو طريقو آسانيءَ سان تبديل ڪري سگهو ٿا.',
          ar: 'في الفقه الإسلامي، ينقسم وقت بداية صلاة العصر إلى رأيين معتبرين:\n\n'
              '1. مذهب الحنفية: يبدأ وقت العصر عندما يصير ظل الشيء مثليه سوى ظل الزوال (المثل الثاني). وهو المعتمد في جدول سكر.\n'
              '2. مذهب الشافعية والمالكية والحنابلة: يبدأ العصر عندما يصير ظل الشيء مثله سوى ظل الزوال (المثل الأول).\n\n'
              'يمكنك تبديل طريقة حساب العصر لمدن العالم عبر شاشة الإعدادات.',
          bn: 'ইসলামিক ফিকহে আসর নামাজের সূচনা সম্পর্কে দুটি মতামত রয়েছে:\n\n'
              '১. হানাফী মাযহাব: আসরের সময় শুরু হয় যখন কোনো বস্তুর ছায়া তার দ্বিগুণের সমান হয় (মিছলে সানী)। সুক্কুর জান্ত্রিতে এটি ডিফল্ট।\n'
              '২. শাফেঈ, মালেকী ও হাম্বলী: আসর শুরু হয় ছায়া এক গুণ সমান হলেই (মিছলে আউয়াল)।\n\n'
              'বিশ্বের শহরগুলোর জন্য আপনি সেটিংসে গিয়ে আসরের পদ্ধতি পরিবর্তন করতে পারেন।',
          id: 'Dalam fikih Islam, awal waktu shalat Ashar memiliki dua pendapat:\n\n'
              '1. Mazhab Hanafi: Dimulai saat panjang bayangan benda mencapai dua kali lipat panjang aslinya (Misl-e-Sani). Ini adalah standar Jantri Sukkur.\n'
              '2. Mazhab Syafi\'i, Maliki & Hanbali: Dimulai lebih awal saat panjang bayangan sama dengan panjang benda (Misl-e-Awwal).\n\n'
              'Untuk kota dunia, Anda dapat mengubah metode Ashar kapan saja di Pengaturan.',
          tr: 'İslam fıkhında ikindi namazı vaktinin başlangıcı hakkında iki görüş vardır:\n\n'
              '1. Hanefi Mezhebi: Bir cismin gölgesi zeval gölgesi hariç kendisinin iki katına ulaştığında başlar (Misli Sani). Sukkur takviminde bu geçerlidir.\n'
              '2. Şafii, Maliki ve Hanbeli: Bir cismin gölgesi kendisi kadar olduğunda başlar (Misli Evvel).\n\n'
              'Dünya şehirleri için İkindi hesaplama yöntemini Ayarlar menüsünden değiştirebilirsiniz.',
          fr: 'En jurisprudence islamique, le début de la prière d\'Asr repose sur deux avis reconnus :\n\n'
              '1. École Hanafite : Asr débute lorsque l\'ombre d\'un objet atteint deux fois sa taille (Misl-e-Sani). C\'est la règle du calendrier Sukkur.\n'
              '2. Écoles Chaféite, Malikite et Hanbalite : Asr commence dès que l\'ombre égale la taille de l\'objet (Misl-e-Awwal).\n\n'
              'Pour les villes du monde, vous pouvez modifier ce mode dans les Paramètres.',
          hi: 'इस्लामी फ़िक़्ह में अस्र नमाज़ के समय के दो प्रामाणिक मत हैं:\n\n'
              '1. हनाफ़ी मत: अस्र का समय तब शुरू होता है जब किसी वस्तु की छाया उसकी दोगुनी हो जाए (मिस्ल-ए-सानी)। सुक्कुर जंत्री इसी पर आधारित है।\n'
              '2. शाफ़ई, मालिकी और हनबली: छाया एक गुना होने पर ही अस्र शुरू हो जाता है (मिस्ल-ए-अव्वल)।\n\n'
              'दुनिया के शहरों के लिए आप सेटिंग्स में जाकर अस्र का तरीका बदल सकते हैं।',
          fa: 'در فقه اسلامی، برای آغاز وقت نماز عصر دو دیدگاه معتبر وجود دارد:\n\n'
              '1. مذهب حنفی: وقت عصر زمانی آغاز می‌شود که سایه هر چیز دو برابر طول آن شود (مثل ثانی). تقویم سکھر بر این مبنا است.\n'
              '2. مذهب شافعی، مالکی و حنبلی: وقت عصر با یک برابر شدن سایه آغاز می‌شود (مثل اول).\n\n'
              'برای شهرهای جهان می‌توانید این روش را در بخش تنظیمات تغییر دهید.',
          roman: 'Hanafi maslak ke mutabiq Asr ka waqt saya do guna hone par shuru hota hai (Misl-e-Sani), jabke Shafi\'i, Maliki aur Hanbali maslak mein saya ek guna hone par shuru ho jata hai (Misl-e-Awwal). World cities ke liye Settings mein jakar method change kar sakte hain.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Settings',
          ur: 'سیٹنگز کھولیں',
          sd: 'سيٽنگز کوليو',
          ar: 'فتح الإعدادات',
          bn: 'সেটিংস খুলুন',
          id: 'Buka Pengaturan',
          tr: 'Ayarları Aç',
          fr: 'Ouvrir les Paramètres',
          hi: 'सेटिंग्स खोलें',
          fa: 'باز کردن تنظیمات',
          roman: 'Settings Kholein',
        ),
        routeName: 'settings',
        icon: Icons.tune_rounded,
      );
    }

    // 33. The 3-Minute Precaution Rule (Sukkur Jantri Rule)
    if (hasAny(['3 minute', '3 min', 'precaution', 'ehtiyat', '3 minute ehtiyat', '3 minute kyu', 'teen minute', '3 mint', '3 منٹ', 'تین منٹ', 'احتیاط', '۳ منٹ احتیاط', '3 منٽ', 'احتياط ڇو', 'احتياط ٣ دقائق', '৩ মিনিটের সতর্কতা', '3 मिनट सावधानी', 'kehati-hatian 3 menit', '3 dakika ihtiyat', 'précaution 3 minutes', 'احتیاط ۳ دقیقه'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'The 3-Minute Precaution Rule',
          ur: 'تین منٹ کی احتیاط کا شرعی ضابطہ',
          sd: 'ٽن منٽن جي احتياط جو فقهي اصول',
          ar: 'قاعدة الاحتياط لثلاث دقائق في المواقيت',
          bn: 'নামাজে ৩ মিনিটের সতর্কতামূলক বিধান',
          id: 'Aturan Kehati-hatian 3 Menit',
          tr: '3 Dakikalık İhtiyat Kuralı',
          fr: 'La Règle de Précaution des 3 Minutes',
          hi: '3 मिनट की सावधानी का नियम',
          fa: 'قاعده احتیاط ۳ دقیقه‌ای در اوقات',
          roman: '3 Minute Precaution Rule',
        ),
        subtitle: _l10n(settings,
          en: 'Authentic guideline by Hazrat Sayyid Kakakhel & Dr. Hafeezullah (R.A.)',
          ur: 'ماہر فلکیات حضرت سید کاکاخیل و حضرت ڈاکٹر حفیظ اللہ (رح) کا فیصلہ',
          sd: 'ماهر فلڪيات سيد ڪاڪاخيل ۽ ڊاڪٽر حفيظ الله (رح) جو حڪم',
          ar: 'توجيه العلامة الفلكي السيد كاكاخيل والدكتور حفيظ الله رحمهما الله',
          bn: 'জ্যোতির্বিদ সাইয়্যেদ কাকাখেল ও ডাঃ হাফিজুল্লাহ (রহ.)-এর নির্দেশনা',
          id: 'Panduan astronomi Hadrat Sayyid Kakakhel & Dr. Hafeezullah (R.A.)',
          tr: 'Hazreti Seyyid Kakakhel ve Dr. Hafizullah (R.A.) fetvası',
          fr: 'Directive astronomique de Sayyid Kakakhel et Dr Hafeezullah (R.A.)',
          hi: 'हज़रत सैय्यद काकाखेल और डॉ. हफ़ीज़ुल्लाह (र.अ.) का नियम',
          fa: 'رهنمود فلكی حضرت سید کاکاخیل و دکتر حفیظ‌الله (رح)',
          roman: 'Sayyid Kakakhel & Dr. Hafeezullah (R.A.) Guideline',
        ),
        conversationalReply: _l10n(settings,
          en: 'Astronomical scholar Hazrat Sayyid Kakakhel Sahib and Hazrat Dr. Hafeezullah Sahib (R.A.) decreed that prayer timings computed by astronomical formulas must include a 3-minute precaution:\n\n'
              '1. Prayer & Iftar: Must be observed 3 minutes AFTER the calculated time.\n'
              '2. Sehri (Fasting Cutoff): Eating and drinking must strictly end 3 minutes BEFORE the calculated Subah Sadiq / Fajr time.\n\n'
              'This guarantees your fast and prayers remain fully valid and safe beyond any minor horizon or calculation differences. Read full instructions in the Hidayat tab.',
          ur: 'ماہرِ فلکیات حضرت سید کاکاخیل صاحب اور حضرت ڈاکٹر حفیظ اللہ صاحب (رح) کا فرمانا ہے کہ حسابی تخریج کے بعد احتیاط واجب ہے:\n\n'
              '1. تمام نمازیں اور افطار: حسابی وقت سے 3 منٹ بعد ادا کی جائیں۔\n'
              '2. سحری کا اختتام: صبح صادق / فجر کے حسابی وقت سے 3 منٹ پہلے کھانا پینا بند کر دیا جائے۔\n\n'
              'یہ احتیاط روزہ اور نماز کو کسی بھی حسابی یا جغرافیائی فرق سے محفوظ رکھتی ہے۔ مکمل ہدایات کے لیے ہدایت اسکرین ملاحظہ فرمائیں۔',
          sd: 'ماهر فلڪيات حضرت سيد ڪاڪاخيل ۽ حضرت ڊاڪٽر حفيظ الله صاحب (رح) جو فيصلو آهي ته حسابي وقتن ۾ 3 منٽن جي احتياط لازم آهي:\n\n'
              '1. سموريون نمازون ۽ افطار: لکيل وقت کان 3 منٽ پوءِ ڪيا وڃن.\n'
              '2. سحري جو خاتمو: فجر جي لکيل وقت کان 3 منٽ اڳ کائڻ پيئڻ بند ڪيو وڃي.\n\n'
              'هيءَ احتياط روزي ۽ نماز کي بلڪل محفوظ رکي ٿي. هدايت پڙهڻ لاءِ هيٺ ڪلڪ ڪريو.',
          ar: 'قرر العالم الفلكي حضرة السيد كاكاخيل وحضرة الدكتور حفيظ الله رحمهما الله وجوب مراعاة احتياط مدته 3 دقائق في المواقيت المحسوبة فلكياً:\n\n'
              '1. الصلوات والإفطار: تؤدى بعد الوقت المكتوب بـ 3 دقائق.\n'
              '2. الإمساك في السحور: يجب التوقف عن الأكل والشرب قبل وقت الفجر بـ 3 دقائق.\n\n'
              'هذا الاحتياط يضمن صحة الصيام والصلاة ويحفظها من أي تفاوت أفقي. للمزيد اقرأ شاشة الهداية.',
          bn: 'বিশিষ্ট জ্যোতির্বিদ হযরত সাইয়্যেদ কাকাখেল এবং হযরত ডাঃ হাফিজুল্লাহ সাহেব (রহ.) নির্দেশ দিয়েছেন যে গণনাকৃত সময়ের সাথে ৩ মিনিটের সতর্কতা যুক্ত করা আবশ্যক:\n\n'
              '১. নামাজ ও ইফতার: প্রদত্ত সময়ের ৩ মিনিট পর আদায় করতে হবে।\n'
              '২. সেহরির সমাপ্তি: ফজরের সময়ের ৩ মিনিট আগেই খাওয়া-দাওয়া বন্ধ করতে হবে।\n\n'
              'এই সতর্কতা আপনার রোজা ও নামাজকে সকল প্রকার ভুলভ্রান্তি থেকে নিশ্চিতভাবে নিরাপদ রাখে। বিস্তারিত নির্দেশনার জন্য হেদায়েত পেজটি পড়ুন।',
          id: 'Pakar astronomi Hadrat Sayyid Kakakhel dan Hadrat Dr. Hafeezullah Sahib (R.A.) menetapkan aturan kehati-hatian 3 menit:\n\n'
              '1. Sholat & Buka Puasa: Dilaksanakan 3 menit SETELAH waktu perhitungan.\n'
              '2. Imsak / Sahur: Makan dan minum wajib dihentikan 3 menit SEBELUM waktu Subuh.\n\n'
              'Kehati-hatian ini memastikan sholat dan puasa Anda tetap sah tanpa keraguan. Buka panduan Hidayat di bawah.',
          tr: 'Astronomi alimi Seyyid Kakakhel ve Dr. Hafizullah Sahib (R.A.), hesaplanan vakitlerde 3 dakikalık bir ihtiyatın uygulanması gerektiğini belirtmişlerdir:\n\n'
              '1. Namazlar ve İftar: Yazılı vaktin 3 dakika sonrasında eda edilmelidir.\n'
              '2. Sahur: İmsak/Sabah namazı vaktinden 3 dakika önce yeme içme kesinlikle kesilmelidir.\n\n'
              'Bu ihtiyat, namaz ve oruçlarınızı her türlü hesaplama farkından korur. Detaylar için Hidayat bölümünü okuyun.',
          fr: 'L\'éminent astronome Hazrat Sayyid Kakakhel et Hazrat Dr Hafeezullah Sahib (R.A.) ont établi la règle de précaution des 3 minutes :\n\n'
              '1. Prières et Iftar : doivent être accomplis 3 minutes APRÈS l\'heure calculée.\n'
              '2. Fin du Suhoor : cesser de manger et boire 3 minutes AVANT l\'heure de Fajr.\n\n'
              'Cette précaution garantit la validité absolue de votre jeûne et de vos prières. Consultez l\'écran Hidayat.',
          hi: 'खगोल शास्त्री हज़रत सैय्यद काकाखेल और हज़रत डॉ. हफ़ीज़ुल्लाह साहिब (र.अ.) का फ़रमान है कि नमाज़ के समय में 3 मिनट की सावधानी अनिवार्य है:\n\n'
              '1. नमाज़ और इफ़्तार: लिखे हुए समय के 3 मिनट बाद अदा करें।\n'
              '2. सेहरी की समाप्ति: फ़ज्र के लिखे हुए समय से 3 मिनट पहले खाना-पीना बंद कर दें।\n\n'
              'यह सावधानी आपके रोज़े और नमाज़ को पूरी तरह सुरक्षित रखती है। हिदायत पढ़ने के लिए नीचे दबाएं।',
          fa: 'عالم برجسته فلکی حضرت سید کاکاخیل و حضرت دکتر حفیظ‌الله (رح) مقرر فرموده‌اند که در اوقات حسابی، احتیاط ۳ دقیقه‌ای لازم است:\n\n'
              '1. نمازها و افطار: ۳ دقیقه پس از وقت درج‌شده ادا شوند.\n'
              '2. پایان سحری: ۳ دقیقه پیش از اذان صبح، خوردن و آشامیدن کاملاً قطع شود.\n\n'
              'این احتیاط، صحت روزه و نماز را تضمین می‌نماید. برای مطالعه بیشتر به بخش هدایات بروید.',
          roman: 'Hazrat Sayyid Kakakhel aur Dr. Hafeezullah (R.A.) ke mutabiq 3 minute ki ehtiyat wajib hai: Tamam namazein aur Iftar hisabi time ke 3 minute baad ada karein, aur Sehri hisabi Fajar se 3 minute pehle band karein taake roza aur namaz mehfooz rahe.',
        ),
        actionLabel: _l10n(settings,
          en: 'Read Hidayat Guide',
          ur: 'ہدایات پڑھیں',
          sd: 'هدايتون پڙهو',
          ar: 'قراءة الإرشادات والتعليمات',
          bn: 'হেদায়েত গাইড পড়ুন',
          id: 'Baca Panduan Hidayat',
          tr: 'Hidayat Rehberini Oku',
          fr: 'Lire les Directives Hidayat',
          hi: 'हिदायत पढ़ें',
          fa: 'مطالعه بخش هدایات',
          roman: 'Hidayat Guide Padhein',
        ),
        routeName: 'hidayat',
        icon: Icons.rule_rounded,
      );
    }

    // 34. Full Azan Audio vs Beep & Android Background Battery Optimization
    if (hasAny(['full azan', 'azan stop', 'azan cut', 'azan nahi baji', 'puri azan', 'poori azan', 'azan band', 'azan awaz', 'sound setting', 'battery fix', 'azan cut off', 'پوری اذان', 'اذان بند', 'اذان کیوں نہیں بجی', 'اذان جو آواز', 'الأذان كامل', 'كامل الأذان', 'পুরো আযান', 'পूरी अज़ान', 'पूरी अज़ान', 'adzan lengkap', 'tam ezan sesi', 'azan complet', 'اذان کامل'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Full Azan Playback & Battery Fix',
          ur: 'مکمل اذان پلے بیک اور بیٹری آپٹیمائزیشن',
          sd: 'مڪمل اذان آواز ۽ بيٽري آپٽيمائيزيشن',
          ar: 'تشغيل الأذان كاملاً وحل مشكلة تحسين البطارية',
          bn: 'সম্পূর্ণ আযান প্লেব্যাক ও ব্যাটারি সমস্যার সমাধান',
          id: 'Putar Adzan Lengkap & Pengaturan Baterai',
          tr: 'Tam Ezan Çalma ve Pil İyileştirme Çözümü',
          fr: 'Lecture Complète de l\'Azan & Optimisation Batterie',
          hi: 'पूरी अज़ान प्लेबैक और बैटरी ऑप्टिमाइज़ेशन',
          fa: 'پخش کامل اذان و تنظیم بهینه‌سازی باتری',
          roman: 'Full Azan Playback & Battery Fix',
        ),
        subtitle: _l10n(settings,
          en: 'Fix Azan cutting off or not playing on lock screen',
          ur: 'اذان درمیان میں رکنے یا نہ بجنے کا فوری حل',
          sd: 'اذان اڌ ۾ بند ٿيڻ يا نه وڄڻ جو حل',
          ar: 'حل توقف صوت الأذان أو عدم تشغيله في شاشة القفل',
          bn: 'লক স্ক্রিনে আযান বন্ধ হয়ে যাওয়া বা না বাজার সমাধান',
          id: 'Perbaiki adzan yang terpotong saat layar terkunci',
          tr: 'Ezanın kilit ekranında kesilmesi veya çalmamasının çözümü',
          fr: 'Résoudre le problème d\'Azan coupé en écran verrouillé',
          hi: 'स्क्रीन लॉक होने पर अज़ान रुकने का आसान समाधान',
          fa: 'رفع مشکل قطع شدن اذان در صفحه قفل گوشی',
          roman: 'Azan rukne ya na bajne ka aasan solution',
        ),
        conversationalReply: _l10n(settings,
          en: 'If Azan cuts off early or does not play on lock screen:\n\n'
              '1. Go to Notification Health screen in the app.\n'
              '2. Turn OFF "Battery Optimization" for Sukkur Salah so Android does not kill the sound player in the background.\n'
              '3. Enable "Autostart" and "Display pop-up windows while running in the background" (especially on Xiaomi, Vivo, Oppo, Samsung).\n'
              '4. In Reminders tab, ensure Alert Mode is set to "Azan Sound" and media volume is turned up.',
          ur: 'اگر اذان درمیان میں کٹ جائے یا لاک اسکرین پر نہ بجے تو یہ حل کریں:\n\n'
              '1. ایپ میں "نوٹیفکیشن ہیلتھ" اسکرین کھولیں۔\n'
              '2. سکھر صلاۃ کے لیے "بیٹری آپٹیمائزیشن" (Battery Optimization) بند کریں تاکہ اینڈرائیڈ بیک گراؤنڈ میں آواز بند نہ کرے۔\n'
              '3. شیاؤمی، ویوو، اوپو یا سام سنگ پر "Autostart" کی اجازت دیں۔\n'
              '4. ریمائنڈرز ٹیب میں الرٹ موڈ کو "Azan Sound" پر رکھیں اور میڈیا والیوم بلند رکھیں۔',
          sd: 'جيڪڏهن اذان اڌ ۾ بند ٿئي يا لاڪ اسڪرين تي نه وڄي ته هي ڪم ڪريو:\n\n'
              '1. ايپ ۾ "نوٽيفڪيشن هيلٿ" کوليو.\n'
              '2. سکر صلاۃ لاءِ "Battery Optimization" بند ڪريو ته جيئن فون آواز کي روڪي نه.\n'
              '3. Xiaomi، Vivo، يا Samsung فون تي "Autostart" فعال ڪريو.\n'
              '4. ريمائنڊرز ۾ ايلرٽ موڊ کي "اذان آواز" تي رکو ۽ ميڊيا واليم وڌايو.',
          ar: 'إذا انقطع صوت الأذان أو لم يعمل عند قفل الشاشة:\n\n'
              '1. افتح شاشة "صحة الإشعارات" (Notification Health) في التطبيق.\n'
              '2. عطّل "تحسين البطارية" (Battery Optimization) لتطبيق سكر صلاة حتى لا يوقف النظام المشغل في الخلفية.\n'
              '3. فعّل إذن "التشغيل التلقائي" (Autostart) خاصة في هواتف شاومي وسامسونج وأوبو وفيفو.\n'
              '4. في تبويب التنبيهات، تأكد من اختيار نمط "صوت الأذان" مع رفع مستوى صوت الوسائط.',
          bn: 'যদি আযান মাঝপথে কেটে যায় বা লক স্ক্রিনে না বাজে:\n\n'
              '১. অ্যাপের "নোটিফিকেশন হেলথ" স্ক্রিন খুলুন।\n'
              '২. সুক্কুর সালাহ অ্যাপের জন্য "Battery Optimization" বন্ধ করুন যাতে অ্যান্ড্রয়েড ব্যাকগ্রাউন্ডে অডিও বন্ধ না করে।\n'
              '৩. শাওমি, ভিভো বা স্যামসাং ফোনে "Autostart" পারমিশন চালু করুন।\n'
              '৪. রিমাইন্ডার ট্যাবে অ্যালার্ট মোড "Azan Sound" নির্বাচন করে মিডিয়া ভলিউম বাড়িয়ে রাখুন।',
          id: 'Jika suara adzan terpotong atau tidak berbunyi saat layar mati:\n\n'
              '1. Buka layar "Kesehatan Notifikasi" di aplikasi.\n'
              '2. Matikan "Optimisasi Baterai" untuk Sukkur Salah agar Android tidak mematikan pemutar suara di latar belakang.\n'
              '3. Aktifkan izin "Mulai Otomatis" (Autostart) pada ponsel Xiaomi, Vivo, Oppo, atau Samsung.\n'
              '4. Di tab Pengingat, pastikan Mode Peringatan disetel ke "Suara Adzan".',
          tr: 'Ezan sesi kilit ekranında erken kesiliyor veya çalmıyorsa:\n\n'
              '1. Uygulamada "Bildirim Sağlığı" ekranını açın.\n'
              '2. Android\'in arka planda ses çaları durdurmaması için Sukkur Salah uygulamasında "Pil Tasarrufu/İyileştirmesi"ni kapatın.\n'
              '3. Xiaomi, Vivo veya Samsung cihazlarda "Otomatik Başlatma" iznini açın.\n'
              '4. Hatırlatıcılar sekmesinde Uyarı Modunu "Ezan Sesi" olarak seçin.',
          fr: 'Si l\'Azan s\'interrompt ou ne sonne pas sur l\'écran de verrouillage :\n\n'
              '1. Ouvrez l\'écran "Santé des Notifications" dans l\'application.\n'
              '2. Désactivez l\'"Optimisation de la batterie" pour Sukkur Salah afin qu\'Android ne coupe pas l\'audio en arrière-plan.\n'
              '3. Activez le "Démarrage automatique" (Autostart) sur Xiaomi, Vivo, Samsung, etc.\n'
              '4. Dans l\'onglet Rappels, vérifiez que le mode d\'alerte est réglé sur "Son de l\'Azan".',
          hi: 'यदि स्क्रीन लॉक होने पर अज़ान पूरी न बजे या रुक जाए:\n\n'
              '1. ऐप में "नोटिफिकेशन हेल्थ" स्क्रीन खोलें।\n'
              '2. सुक्कुर सलाह के लिए "Battery Optimization" को बंद करें ताकि बैकग्राउंड में आवाज़ बंद न हो।\n'
              '3. शाओमी, वीवो या सैमसंग फोन में "Autostart" की अनुमति चालू करें।\n'
              '4. रिमाइंडर्स टैब में अलर्ट मोड को "Azan Sound" पर रखें और मीडिया आवाज़ बढ़ाएं।',
          fa: 'اگر اذان در صفحه قفل قطع می‌شود یا پخش نمی‌گردد:\n\n'
              '1. صفحه "سلامت اعلان‌ها" را در برنامه باز کنید.\n'
              '2. گزینه "بهینه‌سازی باتری" (Battery Optimization) را برای سکھر صلاۃ خاموش فرمایید.\n'
              '3. در گوشی‌های شیائومی، سامسونگ یا ویوو اجازه "Autostart" را فعال نمایید.\n'
              '4. در برگه یادآورها حالت هشدار را روی "صدای اذان" قرار داده و صدای مدیا را بالا ببرید.',
          roman: 'Agar Azan lock screen par cut ho jaye to app mein "Notification Health" kholein aur Sukkur Salah ke liye Battery Optimization ko OFF karein. Xiaomi/Samsung par Autostart on karein aur Reminders tab mein Alert Mode ko Azan Sound par rakhein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Notification Health',
          ur: 'نوٹیفکیشن ہیلتھ کھولیں',
          sd: 'نوٽيفڪيشن هيلٿ کوليو',
          ar: 'فتح صحة الإشعارات',
          bn: 'নোটিফিকেশন হেলথ খুলুন',
          id: 'Buka Kesehatan Notifikasi',
          tr: 'Bildirim Sağlığını Aç',
          fr: 'Ouvrir Santé des Notifications',
          hi: 'नोटिफिकेशन हेल्थ खोलें',
          fa: 'باز کردن سلامت اعلان‌ها',
          roman: 'Notification Health Kholein',
        ),
        routeName: 'notif_health',
        icon: Icons.battery_charging_full_rounded,
      );
    }

    // 35. Pre-Jama'at Reminders (15 Minutes Before Prayer/Jamat)
    if (hasAny(['pre jamat', 'before jamat', 'jamat reminder', '15 min before', 'pehle alert', 'jamat se pehle', 'waqt se pehle reminder', '10 min pehle', 'نماز سے پہلے الرٹ', 'جماعت سے پہلے الرٹ', 'پهرين الرٽ', 'تنبيه قبل الصلاة', 'নামাজের আগে সতর্কতা', 'नमाज़ से पहले अलर्ट', 'pengingat sebelum jamaah', 'namazdan önce bildirim', 'rappel avant priere', 'هشدار قبل از نماز'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Pre-Prayer & Jama\'at Reminders',
          ur: 'نماز اور جماعت سے پہلے الرٹ اور ریمائنڈر',
          sd: 'نماز ۽ جماعت کان اڳ الرٽ ۽ ياد ڏياريندڙ',
          ar: 'تنبيهات ما قبل الصلاة والجماعة (قبل 15 دقيقة)',
          bn: 'নামাজ ও জামাতের পূর্ববর্তী সতর্কতা',
          id: 'Pengingat Sebelum Sholat & Jamaah',
          tr: 'Namaz ve Cemaatten Önce Uyarı',
          fr: 'Rappels Avant la Prière et la Jama\'at',
          hi: 'नमाज़ और जमात से पहले अलर्ट',
          fa: 'یادآور قبل از اقامه نماز و جماعت',
          roman: 'Pre-Prayer & Jamaat Reminders',
        ),
        subtitle: _l10n(settings,
          en: 'Get notified 10–15 minutes before prayer to prepare for mosque',
          ur: 'مسجد کی تیاری کے لیے نماز سے 10 یا 15 منٹ قبل الرٹ پائیں',
          sd: 'مسجد جي تياريءَ لاءِ نماز کان 15 منٽ اڳ اطلاع حاصل ڪريو',
          ar: 'احصل على إشعار قبل 10-15 دقيقة للاستعداد للوضوء والمسجد',
          bn: 'মসজিদে যাওয়ার প্রস্তুতির জন্য ১০-১৫ মিনিট আগে অ্যালার্ট পান',
          id: 'Dapatkan notifikasi 10-15 menit sebelum sholat untuk persiapan',
          tr: 'Camiye gitmek için namazdan 10-15 dakika önce uyarı alın',
          fr: 'Soyez averti 10 à 15 minutes avant pour vous préparer à la mosquée',
          hi: 'मस्जिद की तैयारी के लिए नमाज़ से 10-15 मिनट पहले अलर्ट प्राप्त करें',
          fa: 'برای آمادگی و حضور در مسجد ۱۰ تا ۱۵ دقیقه قبل مطلع شوید',
          roman: 'Namaz se 10-15 min pehle alert payein taake tayari karein',
        ),
        conversationalReply: _l10n(settings,
          en: 'You can easily set pre-prayer reminders:\n\n'
              '1. Go to the Reminders tab.\n'
              '2. Tap any prayer (Fajr, Zuhr, Asr, Maghrib, Isha).\n'
              '3. Enable "Pre-Prayer Reminder" and select your preferred offset (e.g., 10 minutes or 15 minutes before).\n\n'
              'Your phone will alert you ahead of time so you can complete Wudhu and comfortably reach the mosque for Jama\'at.',
          ur: 'نماز سے قبل یاددہانی کا طریقہ:\n\n'
              '1. ریمائنڈرز ٹیب میں جائیں۔\n'
              '2. جس نماز کے لیے الرٹ لگانا ہو (فجر، ظہر، عصر، مغرب، عشاء) اس پر کلک کریں۔\n'
              '3. "Pre-Prayer Reminder" آن کریں اور وقت منتخب کریں (مثلاً نماز سے 10 یا 15 منٹ قبل)۔\n\n'
              'آپ کو وقت سے پہلے نرم آواز میں الرٹ مل جائے گا تاکہ آپ باآسانی وضو کر کے جماعت میں شریک ہو سکیں۔',
          sd: 'نماز کان اڳ الرٽ لڳائڻ جو طريقو:\n\n'
              '1. ريمائنڊرز ٽيب ۾ وڃو.\n'
              '2. ڪنهن به نماز (فجر، ظہر، عصر، مغرب، عشاء) تي ٽيپ ڪريو.\n'
              '3. "Pre-Prayer Reminder" آن ڪري 10 يا 15 منٽ اڳ جو وقت چونڊيو.\n\n'
              'اوهان کي باجماعت نماز جي تياري ۽ وضو لاءِ اڳواٽ الرٽ ملي ويندو.',
          ar: 'لضبط تنبيهات ما قبل الصلاة والجماعة:\n\n'
              '1. انتقل إلى تبويب التنبيهات (Reminders).\n'
              '2. اضغط على أي صلاة (الفجر، الظهر، العصر، المغرب، العشاء).\n'
              '3. فعّل خيار التنبيه المسبق (Pre-Prayer Reminder) واختر المدة المرغوبة (10 أو 15 دقيقة قبل الوقت).\n\n'
              'سينبهك الهاتف قبل الأذان بالوقت الكافي لإتمام الوضوء والوصول إلى المسجد.',
          bn: 'নামাজের পূর্বে অ্যালার্ট সেট করার নিয়ম:\n\n'
              '১. রিমাইন্ডার ট্যাবে যান।\n'
              '২. যেকোনো নামাজের (ফজর, যোহর, আসর, মাগরিব, এশা) ওপর ট্যাপ করুন।\n'
              '৩. "Pre-Prayer Reminder" চালু করে ১০ বা ১৫ মিনিট পূর্বের সময় নির্বাচন করুন।\n\n'
              'ফোনে সময়মতো সংকেত বাজবে যাতে আপনি ওজু করে মসজিদে জামাতে পৌঁছাতে পারেন।',
          id: 'Cara mengatur pengingat sebelum sholat:\n\n'
              '1. Buka tab Pengingat.\n'
              '2. Ketuk sholat yang diinginkan (Subuh, Dzuhur, Ashar, Maghrib, Isya).\n'
              '3. Aktifkan "Pre-Prayer Reminder" dan pilih waktu (misalnya 10 atau 15 menit sebelumnya).\n\n'
              'Ponsel akan memberi notifikasi lebih awal sehingga Anda dapat berwudhu dan menuju masjid tepat waktu.',
          tr: 'Namazdan önce hatırlatıcı ayarlamak için:\n\n'
              '1. Hatırlatıcılar sekmesini açın.\n'
              '2. Vakti seçin (Sabah, Öğle, İkindi, Akşam, Yatsı).\n'
              '3. "Pre-Prayer Reminder" seçeneğini aktif edin ve süreyi belirleyin (örneğin 10 veya 15 dakika önce).\n\n'
              'Camiye vaktinde yetişebilmeniz için telefonunuz sizi önceden uyaracaktır.',
          fr: 'Pour activer un rappel avant la prière :\n\n'
              '1. Rendez-vous dans l\'onglet Rappels.\n'
              '2. Cliquez sur la prière souhaitée (Fajr, Dhuhr, Asr, Maghrib, Isha).\n'
              '3. Activez "Pre-Prayer Reminder" et choisissez le délai (ex: 10 ou 15 minutes avant).\n\n'
              'Vous recevrez une alerte préalable pour faire vos ablutions et vous rendre à la mosquée.',
          hi: 'नमाज़ से पहले अलर्ट सेट करने का तरीका:\n\n'
              '1. रिमाइंडर्स टैब में जाएं।\n'
              '2. जिस नमाज़ के लिए रिमाइंडर लगाना हो उस पर टैप करें।\n'
              '3. "Pre-Prayer Reminder" चालू करें और समय चुनें (जैसे 10 या 15 मिनट पहले)।\n\n'
              'फ़ोन आपको पहले ही सतर्क कर देगा ताकि आप वुज़ू करके आसानी से जमात में पहुंच सकें।',
          fa: 'برای تنظیم هشدار قبل از وقت نماز:\n\n'
              '1. به برگه یادآورها بروید.\n'
              '2. روی نماز مورد نظر لمس فرمایید.\n'
              '3. گزینه "Pre-Prayer Reminder" را فعال کرده و زمان دلخواه (۱۰ یا ۱۵ دقیقه قبل) را انتخاب کنید.\n\n'
              'گوشی پیش از اذان به شما اطلاع می‌دهد تا وضو گرفته و در نماز جماعت حاضر شوید.',
          roman: 'Namaz se pehle alert lagane ke liye Reminders tab mein jayein, prayer par tap karein aur "Pre-Prayer Reminder" on karke 10 ya 15 minute pehle select karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Reminders Tab',
          ur: 'ریمائنڈرز ٹیب کھولیں',
          sd: 'ريمائنڊرز ٽيب کوليو',
          ar: 'فتح تبويب التنبيهات',
          bn: 'রিমাইন্ডার ট্যাব খুলুন',
          id: 'Buka Tab Pengingat',
          tr: 'Hatırlatıcılar Sekmesini Aç',
          fr: 'Ouvrir les Rappels',
          hi: 'रिमाइंडर्स टैब खोलें',
          fa: 'باز کردن برگه یادآورها',
          roman: 'Reminders Tab Kholein',
        ),
        targetTabIndex: 3,
        icon: Icons.notifications_active_rounded,
      );
    }

    // 36. Azan Sound Selection & Voice Preview
    if (hasAny(['azan sound', 'change azan', 'azan tune', 'makkah azan', 'madinah azan', 'azan preview', 'awaz badlo', 'azan ki awaz', 'اذان کا لہجہ', 'اذان کی آواز', 'مکہ اذان', 'مدینہ اذان', 'اذان جو آواز تبديل', 'صوت الأذان', 'নরম আযান', 'अज़ान की आवाज़', 'suara adzan', 'ezan sesi değiştir', 'changer voix azan', 'تغییر صدای اذان'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Azan Audio Preview & Voice Selection',
          ur: 'اذان کی آواز اور لہجے کا انتخاب',
          sd: 'اذان جو آواز ۽ سريلو لهجو چونڊيو',
          ar: 'معاينة صوت الأذان واختيار المؤذن',
          bn: 'আযানের সুর ও মুয়াজ্জিন নির্বাচন',
          id: 'Pratinjau & Pilihan Suara Adzan',
          tr: 'Ezan Sesi Önizleme ve Müezzin Seçimi',
          fr: 'Aperçu et Sélection de la Voix de l\'Azan',
          hi: 'अज़ान की आवाज़ और अंदाज़ का चुनाव',
          fa: 'پیش‌نمایش و انتخاب صدای اذان',
          roman: 'Azan Voice Selection & Preview',
        ),
        subtitle: _l10n(settings,
          en: 'Listen to Makkah, Madinah, Al-Aqsa, and classic Azan voices',
          ur: 'مکہ مکرمہ، مدینہ منورہ اور خوبصورت لحن میں اذان سنیں اور منتخب کریں',
          sd: 'مڪي شريف ۽ مديني منوره جا سريلا آواز ٻڌو',
          ar: 'استمع لأذان الحرم المكي والحرم المدني والمسجد الأقصى',
          bn: 'মক্কা ও মদিনা শরীফের সুললিত আযান শুনুন ও সেট করুন',
          id: 'Dengarkan suara adzan Makkah, Madinah, dan Masjidil Aqsha',
          tr: 'Mekke, Medine ve Mescid-i Aksa ezanlarını dinleyin ve seçin',
          fr: 'Écoutez et choisissez les voix de La Mecque, Médine ou Al-Aqsa',
          hi: 'मक्का और मदीना शरीफ़ की खूबसूरत अज़ान सुनें और चुनें',
          fa: 'شنیدن و انتخاب نوای اذان مکه، مدینه و اقصی',
          roman: 'Makkah, Madinah aur Al-Aqsa azan voices select karein',
        ),
        conversationalReply: _l10n(settings,
          en: 'You can customize the Azan sound in the app:\n\n'
              '1. Tap the button below to open the Azan Preview sheet.\n'
              '2. Tap the Play button on any Azan to hear its beautiful recitation (Makkah, Madinah, Al-Aqsa, or Takbeer).\n'
              '3. Select your favorite Azan to use for daily prayer notifications.',
          ur: 'ایپ میں اذان کی آواز منتخب کرنے کا طریقہ:\n\n'
              '1. نیچے دیئے گئے بٹن پر کلک کر کے اذان پریویو شیٹ کھولیں۔\n'
              '2. مکہ مکرمہ، مدینہ منورہ، بیت المقدس یا روایتی اذان کی آواز پلے بٹن سے سنیں۔\n'
              '3. اپنی پسندیدہ اذان کو نوٹیفکیشن کے لیے منتخب فرمائیں۔',
          sd: 'اذان جو آواز چونڊڻ جو طريقو:\n\n'
              '1. هيٺ دٻائي اذان پريويو اسڪرين کوليو.\n'
              '2. مڪي ۽ مديني واري روح پرور اذان جو آواز ٻڌو.\n'
              '3. پنهنجو من پسند آواز نمازن لاءِ مقرر ڪريو.',
          ar: 'يمكنك اختيار صوت الأذان المفضل لديك بسهولة:\n\n'
              '1. اضغط على الزر أدناه لفتح قائمة معاينة أصوات الأذان.\n'
              '2. استمع إلى أذان الحرم المكي أو المدني أو الأقصى بالضغط على زر التشغيل.\n'
              '3. اختر الصوت الذي تفضله ليكون نغمة الأذان للصلوات الخمس.',
          bn: 'অ্যাপে আযানের সুর পরিবর্তন করার নিয়ম:\n\n'
              '১. নিচে চাপ দিয়ে আযান প্রিভিউ শিট খুলুন।\n'
              '২. মক্কা বা মদিনা শরীফের মনোরম আযান প্লে বাটনে চাপ দিয়ে শুনুন।\n'
              '৩. আপনার পছন্দের আযানটি নোটিফিকেশন হিসেবে নির্বাচন করুন।',
          id: 'Anda dapat menyesuaikan suara adzan di aplikasi:\n\n'
              '1. Ketuk tombol di bawah untuk membuka pratinjau suara adzan.\n'
              '2. Putar dan dengarkan lantunan adzan Makkah, Madinah, atau Al-Aqsha.\n'
              '3. Pilih suara favorit Anda untuk digunakan sebagai pengingat sholat.',
          tr: 'Uygulamadaki ezan sesini kolayca değiştirebilirsiniz:\n\n'
              '1. Ezan Önizleme sayfasını açmak için aşağıdaki butona dokunun.\n'
              '2. Mekke veya Medine ezanlarını dinlemek için Oynat butonuna basın.\n'
              '3. Beğendiğiniz ezan sesini namaz bildirimleriniz için seçin.',
          fr: 'Personnalisez la voix de l\'Azan selon vos préférences :\n\n'
              '1. Appuyez ci-dessous pour ouvrir la liste des voix d\'Azan.\n'
              '2. Écoutez les magnifiques enregistrements de La Mecque ou Médine.\n'
              '3. Définissez votre voix préférée pour les alertes de prière.',
          hi: 'ऐप में अज़ान की आवाज़ बदलने का तरीका:\n\n'
              '1. नीचे दिए गए बटन पर टैप करके अज़ान प्रीव्यू खोलें।\n'
              '2. मक्का या मदीना शरीफ़ की खूबसूरत अज़ान प्ले करके सुनें।\n'
              '3. अपनी पसंदीदा अज़ान को नमाज़ के अलर्ट के लिए सेट करें।',
          fa: 'نحوه تغییر و انتخاب نوای اذان:\n\n'
              '1. با لمس دکمه زیر برگه پیش‌نمایش اذان را باز کنید.\n'
              '2. نوای دلنشین اذان مکه، مدینه یا اقصی را بشنوید.\n'
              '3. نوای دلخواه خود را برای اوقات نماز تنظیم نمایید.',
          roman: 'Azan ki awaz change karne ke liye neeche button par tap karein, Makkah ya Madinah azan preview sunein aur apni pasandeeda voice select karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Preview Azan Sounds',
          ur: 'اذان کی آوازیں سنیں',
          sd: 'اذان جو آواز ٻڌو',
          ar: 'معاينة أصوات الأذان',
          bn: 'আযানের শব্দ শুনুন',
          id: 'Pratinjau Suara Adzan',
          tr: 'Ezan Seslerini Dinle',
          fr: 'Écouter les Sons d\'Azan',
          hi: 'अज़ान की आवाज़ें सुनें',
          fa: 'شنیدن صداهای اذان',
          roman: 'Azan Sounds Preview Karein',
        ),
        routeName: 'azan_sound',
        icon: Icons.music_note_rounded,
      );
    }

    // 37. 15-Line vs 16-Line Quran Mushaf Selection
    if (hasAny(['15 line', '16 line', 'mushaf line', 'hifz quran', '15 satori', '16 satori', '15 سطری', '16 سطری', 'حفظ کا قرآن', '١٥ سطري', '١٦ سطري', '15 লাইনের কুরআন', '16 লাইনের কুরআন', '15 লাইন क़ुरआन', '16 लाइन क़ुरआन', 'al quran 15 baris', '15 satırlı kuran', 'coran 15 lignes', 'قرآن ۱۵ سطری', 'قرآن ۱۶ سطری'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: '15-Line & 16-Line Quran Mushaf',
          ur: '15 سطری اور 16 سطری قرآنِ پاک کے نسخے',
          sd: '15 ۽ 16 سٽن وارا قرآن پاڪ جا نسخا',
          ar: 'المصحف الشريف ١٥ سطراً و ١٦ سطراً',
          bn: '১৫ ও ১৬ লাইনের কুরআনুল কারীম',
          id: 'Mushaf Al-Qur\'an 15 & 16 Baris',
          tr: '15 ve 16 Satırlı Kur\'an-ı Kerim Mushafı',
          fr: 'Le Noble Coran en 15 et 16 Lignes',
          hi: '15 लाइन और 16 लाइन पवित्र क़ुरआन',
          fa: 'مصحف قرآن کریم ۱۵ سطری و ۱۶ سطری',
          roman: '15-Line & 16-Line Quran Mushaf',
        ),
        subtitle: _l10n(settings,
          en: 'Saudi Madinah standard & Subcontinent Huffaz Mushaf with translations',
          ur: 'مدینہ منورہ طرز اور برصغیر کے حفاظ کرام کا معیاری نسخہ بمع ترجمہ',
          sd: 'مدينه منوره طرز ۽ سنڌ و پاڪ جي حفاظن جو معياري نسخو',
          ar: 'مصحف المدينة النبوية ومصحف الحفاظ مع الترجمة',
          bn: 'মদিনা ও উপমহাদেশের হাফেজি কুরআন অনুবাদের সুবিধাসহ',
          id: 'Standar Madinah & Mushaf Huffaz dilengkapi terjemahan',
          tr: 'Medine baskısı ve hafızlar için 16 satırlı meal seçeneği',
          fr: 'Standard Médine et Mushaf des Huffaz avec traductions',
          hi: 'मदीना शैली और हाफ़िज़े क़ुरआन के लिए अनुवाद सहित',
          fa: 'نسخه مدینه منوره و نسخه حفاظ به همراه ترجمه',
          roman: 'Madinah 15-line & Huffaz 16-line Mushaf with translation',
        ),
        conversationalReply: _l10n(settings,
          en: 'Sukkur Salah provides both authentic Quran Mushaf formats:\n\n'
              '1. 15-Line Mushaf: The international Madinah standard where every page ends with a complete verse.\n'
              '2. 16-Line Mushaf: The widely preferred format across the Subcontinent for memorization (Hifz).\n\n'
              'You can easily switch between them, zoom smoothly, read verse-by-verse Urdu or English translations, and jump to any Surah or Parah instantly.',
          ur: 'سکھر صلاۃ ایپ میں قرآن پاک کے دونوں معتبر نسخے موجود ہیں:\n\n'
              '1. 15 سطری مصحف: بین الاقوامی مدینہ منورہ کا معیاری نسخہ جس کے ہر صفحے کے آخر پر آیت ختم ہوتی ہے۔\n'
              '2. 16 سطری مصحف: برصغیر پاک و ہند کے حفاظ کرام کا پسندیدہ و مستند نسخہ۔\n\n'
              'آپ قرآن ٹیب میں جا کر دونوں نسخوں میں سوئچ کر سکتے ہیں، صفحات زوم کر سکتے ہیں اور اردو یا انگریزی ترجمہ بھی ساتھ پڑھ سکتے ہیں۔',
          sd: 'سکر صلاۃ ايپ ۾ قرآن پاڪ جا ٻئي مستند نسخا موجود آهن:\n\n'
              '1. 15 سٽن وارو نسخو: مديني منوره جو عالمي نسخو جنهن جي هر صفحي تي آيت مڪمل ٿئي ٿي.\n'
              '2. 16 سٽن وارو نسخو: حفظ ڪندڙن لاءِ برصغير جو پسنديده نسخو.\n\n'
              'اوهان قرآن ٽيب ۾ وڃي آسانيءَ سان پڙهي سگهو ٿا ۽ گڏوگڏ ترجمو به ڏسي سگهو ٿا.',
          ar: 'يوفر تطبيق سكر صلاة نسختين أصيلتين للمصحف الشريف:\n\n'
              '1. مصحف ١٥ سطراً: النسخة العالمية المعتمدة لمصحف المدينة النبوية حيث تنتهي كل صفحة برأس آية.\n'
              '2. مصحف ١٦ سطراً: النسخة الشائعة والمعتمدة لدى حفاظ القرآن في شبه القارة الهندية.\n\n'
              'يمكنك التبديل بينهما، وتكبير الصفحات، وقراءة الترجمة آية بآية بكل سهولة في تبويب القرآن.',
          bn: 'সুক্কুর সালাহ অ্যাপে কুরআনের দুটি নির্ভরযোগ্য রূপ রয়েছে:\n\n'
              '১. ১৫ লাইনের মুসহাফ: আন্তর্জাতিক মদিনা শরীফের স্ট্যান্ডার্ড সংস্করণ যেখানে প্রতি পৃষ্ঠার শেষে আয়াত সমাপ্ত হয়।\n'
              '২. ১৬ লাইনের মুসহাফ: হিফজের জন্য বহুল ব্যবহৃত উপমহাদেশীয় হাফেজী কুরআন।\n\n'
              'কুরআন ট্যাবে গিয়ে আপনি উভয় সংস্করণের মাঝে পরিবর্তন করতে পারবেন এবং অনুবাদও পড়তে পারবেন।',
          id: 'Sukkur Salah menyediakan dua format mushaf Al-Qur\'an:\n\n'
              '1. Mushaf 15 Baris: Standar internasional Madinah di mana setiap halaman berakhir dengan akhir ayat.\n'
              '2. Mushaf 16 Baris: Format populer untuk para penghafal Al-Qur\'an (Huffaz).\n\n'
              'Anda dapat beralih format, memperbesar teks, dan membaca terjemahan ayat per ayat di tab Al-Qur\'an.',
          tr: 'Sukkur Salah iki güvenilir Mushaf formatı sunar:\n\n'
              '1. 15 Satırlı Mushaf: Her sayfanın bir ayetle bittiği uluslararası Medine baskısı.\n'
              '2. 16 Satırlı Mushaf: Hafızların ezber için tercih ettiği geleneksel nüsha.\n\n'
              'Kur\'an sekmesinden istediğiniz nüshayı seçebilir, büyütebilir ve Türkçe/İngilizce meal ile okuyabilirsiniz.',
          fr: 'Sukkur Salah propose deux formats authentiques du Coran :\n\n'
              '1. Mushaf 15 Lignes : Le standard international de Médine où chaque page se termine par un verset.\n'
              '2. Mushaf 16 Lignes : Le format privilégié pour la mémorisation (Hifz).\n\n'
              'Basculez facilement entre les deux et lisez les traductions dans l\'onglet Coran.',
          hi: 'सुक्कुर सलाह ऐप में पवित्र क़ुरआन के दोनों प्रामाणिक नुस्खे उपलब्ध हैं:\n\n'
              '1. 15 लाइन क़ुरआन: अंतरराष्ट्रीय मदीना शरीफ़ का मानक नुस्खा जिसके हर पन्ने पर आयत समाप्त होती है।\n'
              '2. 16 लाइन क़ुरआन: हाफ़िज़ों द्वारा हिफ़्ज़ के लिए उपयोग किया जाने वाला पारंपरिक नुस्खा।\n\n'
              'क़ुरआन टैब में जाकर आप दोनों में बदल सकते हैं और अनुवाद भी पढ़ सकते हैं।',
          fa: 'برنامه سکھر صلاۃ هر دو نسخه معتبر قرآن کریم را ارائه می‌دهد:\n\n'
              '1. مصحف ۱۵ سطری: نسخه استاندارد بین‌المللی مدینه منوره که هر صفحه با پایان آیه خاتمه می‌یابد.\n'
              '2. مصحف ۱۶ سطری: نسخه رایج حفاظ برای حفظ قرآن مجید.\n\n'
              'در برگه قرآن می‌توانید بین این دو نسخه جابجا شوید و ترجمه را نیز مطالعه فرمایید.',
          roman: 'Sukkur Salah mein 15-line Madinah standard aur 16-line Huffaz Mushaf dono maujood hain. Quran tab mein jakar dono mein switch karein, zoom karein aur translation padhein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Holy Quran',
          ur: 'قرآنِ پاک کھولیں',
          sd: 'قرآن پاڪ کوليو',
          ar: 'فتح القرآن الكريم',
          bn: 'পবিত্র কুরআন খুলুন',
          id: 'Buka Al-Qur\'an',
          tr: 'Kur\'an-ı Kerim\'i Aç',
          fr: 'Ouvrir le Saint Coran',
          hi: 'पवित्र क़ुरआन खोलें',
          fa: 'باز کردن قرآن کریم',
          roman: 'Holy Quran Kholein',
        ),
        targetTabIndex: 4,
        icon: Icons.menu_book_rounded,
      );
    }

    // 38. Munajat-e-Maqbool 7 Manzils Explanation
    if (hasAny(['munajat e maqbool', 'munajat maqbool', '7 manzil', 'haftawar duain', 'thanvi', 'seven manzils', 'مناجات مقبول', 'سات منزلیں', 'ہفتہ وار دعائیں', 'مناجات مقبول ڇا آهي', 'مناجاة مقبول', 'মুনাজাত-এ-মাকবুল', 'मुनाजात-ए-मक़बूल', 'munajatul maqbul', 'münacat-ı makbul', 'munajat e maqbool 7'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Munajat-e-Maqbool (7 Daily Manzils)',
          ur: 'مناجاتِ مقبول (سات روزانہ منزلیں)',
          sd: 'مناجات مقبول (ست ڏهاڙي منزلون)',
          ar: 'مناجاة مقبول (سبع منازل يومية للأدعية)',
          bn: 'মুনাজাত-এ-মাকবুল (দৈনিক ৭টি মঞ্জিল)',
          id: 'Munajat-e-Maqbool (7 Manzil Harian)',
          tr: 'Münacat-ı Makbul (Haftalık 7 Menzil)',
          fr: 'Munajat-e-Maqbool (7 Manzils Quotidiennes)',
          hi: 'मुनाजात-ए-मक़बूल (7 दैनिक मंज़िलें)',
          fa: 'مناجات مقبول (۷ منزل دعای روزانه)',
          roman: 'Munajat-e-Maqbool (7 Manzils)',
        ),
        subtitle: _l10n(settings,
          en: 'Compiled by Hakim al-Ummah Maulana Ashraf Ali Thanvi (R.A.)',
          ur: 'حکیم الامت حضرت مولانا اشرف علی تھانوی (رح) کی جامع مرتب کردہ دعائیں',
          sd: 'حڪيم الامت مولانا اشرف علي ٿانوي (رح) جون مسنون دعائون',
          ar: 'مجموعة الأدعية المأثورة المنسوبة لحكيم الأمة مولانا أشرف علي التهانوي',
          bn: 'হাকীমুল উম্মত মাওলানা আশরাফ আলী থানভী (রহ.) সংকলিত',
          id: 'Kumpulan doa harian oleh Maulana Ashraf Ali Thanvi (R.A.)',
          tr: 'Hakimü\'l-Ümme Mevlana Eşref Ali Tehanevi (R.A.) derlemesi',
          fr: 'Recueil d\'invocations par Maulana Ashraf Ali Thanvi (R.A.)',
          hi: 'हकीमुल उम्मत मौलाना अशरफ़ अली थानवी (र.अ.) द्वारा संकलित',
          fa: 'گردآوری ادعیه مسنونه توسط مولانا اشرف‌علی تهانوی (رح)',
          roman: 'Maulana Ashraf Ali Thanvi (R.A.) Dua Compilation',
        ),
        conversationalReply: _l10n(settings,
          en: 'Munajat-e-Maqbool is an esteemed collection of authentic Quranic and Prophetic supplications compiled by Hazrat Maulana Ashraf Ali Thanvi (R.A.).\n\n'
              'It is systematically arranged into 7 Manzils corresponding to each day of the week (Monday through Sunday), allowing believers to recite comprehensive duas for forgiveness, faith, and well-being every single day.\n\n'
              'Tap below to read the 7 Manzils with smooth navigation.',
          ur: 'مناجاتِ مقبول قرآنی آیات اور احادیثِ مبارکہ پر مشتمل جامع ترین مسنون دعاؤں کا مجموعہ ہے جسے حکیم الامت حضرت مولانا اشرف علی تھانوی (رح) نے مرتب فرمایا۔\n\n'
              'اسے ہفتے کے سات دنوں (پیر تا اتوار) کے حساب سے 7 منزلوں میں تقسیم کیا گیا ہے تاکہ ہر مسلمان روزانہ ایک منزل پڑھ کر دنیا و آخرت کی تمام خیرات و برکات حاصل کر سکے۔\n\n'
              'مناجات مقبول پڑھنے کے لیے نیچے دیے گئے بٹن پر کلک کریں۔',
          sd: 'مناجات مقبول قرآن پاڪ ۽ حديثن جي مسنون دعائن جو بي بها گلدستو آهي، جنهن کي حڪيم الامت مولانا اشرف علي ٿانوي (رح) مرتب ڪيو.\n\n'
              'هن کي هفتي جي ستن ڏينهن (سومر کان آچر) مطابق 7 منزلن ۾ ورهايو ويو آهي ته جيئن هر ڏينهن مسنون دعائون پڙهي سگهجن.\n\n'
              'پڙهڻ لاءِ هيٺ ڪلڪ ڪريو.',
          ar: 'مناجاة مقبول هي مجموعة جامعة من الأدعية القرآنية والنبوية المأثورة، قام بجمعها وترتيبها حكيم الأمة مولانا أشرف علي التهانوي رحمه الله.\n\n'
              'قُسّمت هذه الأدعية بدقة إلى 7 منازل توافق أيام الأسبوع من الإثنين إلى الأحد، لتيسير القراءة اليومية للمسلم ونيل البركات والرحمات.\n\n'
              'اضغط أدناه لفتح مناجاة مقبول وتلاوة منازلها السبع.',
          bn: 'মুনাজাত-এ-মাকবুল হলো পবিত্র কুরআন ও হাদিসের বিশুদ্ধ দোয়াসমূহের এক অনন্য সংকলন, যা সংকলন করেছেন হাকীমুল উম্মত হযরত মাওলানা আশরাফ আলী থানভী (রহ.)।\n\n'
              'সপ্তাহের সাত দিনের (সোমবার থেকে রবিবার) সাথে মিল রেখে এটিকে ৭টি মঞ্জিলে বিন্যস্ত করা হয়েছে যাতে প্রত্যহ একটি মঞ্জিল সহজে তিলাওয়াত করা যায়।\n\n'
              'মুনাজাত-এ-মাকবুল পাঠ করতে নিচে চাপুন।',
          id: 'Munajat-e-Maqbool adalah kumpulan doa-doa mustajab dari Al-Qur\'an dan As-Sunnah yang disusun oleh Maulana Ashraf Ali Thanvi (R.A.).\n\n'
              'Disusun ke dalam 7 Manzil harian (Senin hingga Ahad) sehingga umat Islam dapat mengamalkannya dengan mudah setiap hari.\n\n'
              'Ketuk di bawah untuk membaca Munajat-e-Maqbool.',
          tr: 'Münacat-ı Makbul, Mevlana Eşref Ali Tehanevi (R.A.) tarafından Kur\'an ve sünnetteki dualardan derlenmiş eşsiz bir dua mecmuasıdır.\n\n'
              'Haftanın her gününe (Pazartesi\'den Pazar\'a) bir menzil düşecek şekilde 7 bölüme ayrılmıştır.\n\n'
              '7 menzili okumak için aşağıdaki butona dokunun.',
          fr: 'Munajat-e-Maqbool est un recueil béni d\'invocations coraniques et prophétiques assemblé par Maulana Ashraf Ali Thanvi (R.A.).\n\n'
              'Il est divisé en 7 Manzils correspondant aux jours de la semaine (du lundi au dimanche) pour une lecture quotidienne aisée.\n\n'
              'Appuyez ci-dessous pour lire Munajat-e-Maqbool.',
          hi: 'मुनाजात-ए-मक़बूल क़ुरआन और हदीस की प्रामाणिक दुआओं का संग्रह है जिसे हकीमुल उम्मत मौलाना अशरफ़ अली थानवी (र.अ.) ने संकलित किया।\n\n'
              'इसे सप्ताह के सातों दिनों (सोमवार से रविवार) के हिसाब से 7 मंज़िलों में विभाजित किया गया है ताकि प्रतिदिन एक मंज़िल पढ़ी जा सके।\n\n'
              'मुनाजात-ए-मक़बूल पढ़ने के लिए नीचे दबाएं।',
          fa: 'مناجات مقبول مجموعه‌ای ارزشمند از دعاهای قرآنی و نبوی است که توسط حکیم‌الامت مولانا اشرف‌علی تهانوی (رح) گردآوری شده است.\n\n'
              'این مجموعه به ۷ منزل بر اساس روزهای هفته (دوشنبه تا یکشنبه) تقسیم شده تا مؤمنان هر روز به دعا و مناجات بپردازند.\n\n'
              'برای خواندن مناجات مقبول دکمه زیر را لمس فرمایید.',
          roman: 'Munajat-e-Maqbool Quran o Hadith ki masnoon duon ka majmua hai jise Maulana Ashraf Ali Thanvi (R.A.) ne 7 manzils (Monday to Sunday) mein arrange kiya hai. Padhne ke liye neeche click karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Munajat-e-Maqbool',
          ur: 'مناجاتِ مقبول کھولیں',
          sd: 'مناجات مقبول کوليو',
          ar: 'فتح مناجاة مقبول',
          bn: 'মুনাজাত-এ-মাকবুল খুলুন',
          id: 'Buka Munajat-e-Maqbool',
          tr: 'Münacat-ı Makbul\'ü Aç',
          fr: 'Ouvrir Munajat-e-Maqbool',
          hi: 'मुनाजात-ए-मक़बूल खोलें',
          fa: 'باز کردن مناجات مقبول',
          roman: 'Munajat-e-Maqbool Kholein',
        ),
        targetTabIndex: 5,
        icon: Icons.auto_stories_rounded,
      );
    }

    // 39. Ahmiyat-e-Ramzan Booklet Overview
    if (hasAny(['ahmiyat e ramzan', 'ahmiyat ramzan', 'ramzan book', 'importance of ramadan', 'fazail e ramzan', 'ramzan fazilat', 'اہمیت رمضان', 'فضائل رمضان', 'رمضان ڪتاب', 'اهميت رمضان', 'أهمية رمضان', 'রমজানের গুরুত্ব', 'अहमियत-ए-रमज़ान', 'keutamaan ramadhan', 'ramazanın önemi', 'importance du ramadan'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Ahmiyat-e-Ramzan Booklet',
          ur: 'کتابچہ اہمیتِ رمضان المبارک',
          sd: 'ڪتابچو اهميت رمضان المبارڪ',
          ar: 'كتيب أهمية شهر رمضان المبارك',
          bn: 'আহমিয়াতে রমজান পুস্তিকা',
          id: 'Buku Keutamaan Bulan Ramadhan',
          tr: 'Ramazan\'ın Önemi Risalesi',
          fr: 'Livret de l\'Importance du Ramadan',
          hi: 'पुस्तिका अहमियत-ए-रमज़ान',
          fa: 'کتابچه اهمیت رمضان المبارک',
          roman: 'Ahmiyat-e-Ramzan Booklet',
        ),
        subtitle: _l10n(settings,
          en: 'Authored by Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu)',
          ur: 'مصنف: حضرت ڈاکٹر حفیظ اللہ صاحب (قدس سرہ)',
          sd: 'مصنف: حضرت ڊاڪٽر حفيظ الله صاحب (رح)',
          ar: 'تأليف: حضرة الدكتور حفيظ الله رحمه الله',
          bn: 'রচয়িতা: হযরত ডাঃ হাফিজুল্লাহ সাহেব (রহ.)',
          id: 'Karya: Hadrat Dr. Hafeezullah Sahib (R.A.)',
          tr: 'Müellif: Hazreti Dr. Hafizullah Sahib (R.A.)',
          fr: 'Auteur : Hazrat Dr Hafeezullah Sahib (R.A.)',
          hi: 'लेखक: हज़रत डॉ. हफ़ीज़ुल्लाह साहिब (र.अ.)',
          fa: 'اثر: حضرت دکتر حفیظ‌الله صاحب (رح)',
          roman: 'By Hazrat Dr. Hafeezullah Sahib (R.A.)',
        ),
        conversationalReply: _l10n(settings,
          en: 'The booklet "Ahmiyat-e-Ramzan" was written by Hazrat Dr. Hafeezullah Sahib (Qaddasallahu Sirrahu).\n\n'
              'It explains the profound spiritual rewards of fasting, the inner wisdom of Ramadan, practical rulings on Sehri and Iftar, and guidance on maximizing good deeds during this blessed month.\n\n'
              'You can read the entire illustrated text offline in the app.',
          ur: 'کتابچہ "اہمیتِ رمضان" حضرت ڈاکٹر حفیظ اللہ صاحب (قدس سرہ) کا ایک گراں قدر تصنیف ہے۔\n\n'
              'اس میں ماہِ صیام کے فضائل و برکات، روزے کے باطنی مقاصد، سحری و افطاری کے ضروری احکام اور رمضان کی راتوں کو زندہ کرنے کے پر تاثیر رہنما اصول بیان کیے گئے ہیں۔\n\n'
              'آپ ایپ میں یہ مکمل کتابچہ بغیر انٹرنیٹ کے باآسانی پڑھ سکتے ہیں۔',
          sd: 'ڪتابچو "اهميت رمضان" حضرت ڊاڪٽر حفيظ الله صاحب (رح) جو لکيل هڪ قيمتي روحاني ڪتاب آهي.\n\n'
              'هن ۾ رمضان جا فضائل، روزي جو روحاني مقصد، سحري ۽ افطاري جا اهم احڪام بيان ڪيا ويا آهن.\n\n'
              'اوهان بنا نيٽ جي هي پورو ڪتاب پڙهي سگهو ٿا.',
          ar: 'كتيب "أهمية رمضان" هو أثر مبارك خطه حضرة الدكتور حفيظ الله رحمه الله.\n\n'
              'يبين الكتيب أسرار الصيام وفضائل الشهر الكريم، وأحكام السحور والإفطار، وآداب إحياء ليالي رمضان بالعبادة والذكر.\n\n'
              'يمكنك قراءة الكتيب كاملاً وبسهولة دون إنترنت داخل التطبيق.',
          bn: '"আহমিয়াতে রমজান" পুস্তিকাটি হযরত ডাঃ হাফিজুল্লাহ সাহেব (রহ.) কর্তৃক রচিত একটি অমূল্য গ্রন্থ।\n\n'
              'এতে রোজার গভীর আধ্যাত্মিক মর্যাদা, মাহে রমজানের ফজিলত, সেহরি ও ইফতারের সঠিক বিধান এবং রাত জেগে ইবাদতের পথনির্দেশ সংক্ষেপে আলোচনা করা হয়েছে।\n\n'
              'আপনি অফলাইনে সম্পূর্ণ বইটি পড়তে পারবেন।',
          id: 'Buku "Ahmiyat-e-Ramzan" ditulis oleh Hadrat Dr. Hafeezullah Sahib (R.A.).\n\n'
              'Membahas rahasia puasa, keutamaan agung bulan suci Ramadhan, adab sahur dan berbuka, serta petunjuk menghidupkan malam Ramadhan dengan amal shalih.\n\n'
              'Dapat dibaca secara lengkap dan offline di aplikasi.',
          tr: '"Ahmiyat-e-Ramzan" risalesi Hazreti Dr. Hafizullah Sahib (R.A.) tarafından kaleme alınmıştır.\n\n'
              'Orucun hikmetlerini, Ramazan ayının eşsiz bereketlerini, sahur ve iftar edeplerini açıklar.\n\n'
              'Kitapçığı internetsiz olarak uygulamada okuyabilirsiniz.',
          fr: 'Le livret "Ahmiyat-e-Ramzan" a été rédigé par Hazrat Dr Hafeezullah Sahib (R.A.).\n\n'
              'Il dévoile les vertus du jeûne, les bénédictions du mois sacré, les règles du Suhoor et de l\'Iftar, et comment vivifier ses nuits.\n\n'
              'Accessible en lecture intégrale hors ligne dans l\'application.',
          hi: 'पुस्तिका "अहमियत-ए-रमज़ान" हज़रत डॉ. हफ़ीज़ुल्लाह साहिब (र.अ.) द्वारा लिखी गई एक अनमोल पुस्तक है।\n\n'
              'इसमें रोज़े के आध्यात्मिक लाभ, रमज़ान की बरकतें, सेहरी और इफ़्तार के नियम और इबादत के तरीके बयान किए गए हैं।\n\n'
              'आप इसे ऑफ़लाइन आसानी से पढ़ सकते हैं।',
          fa: 'کتابچه "اهمیت رمضان" نوشته حضرت دکتر حفیظ‌الله صاحب (رح) است.\n\n'
              'این اثر به تبیین برکات ماه مبارک، حکمت‌های روزه‌داری، احکام سحری و افطار و آداب شب‌زنده‌داری می‌پردازد.\n\n'
              'می‌توانید کل این کتابچه را به‌صورت آفلاین مطالعه فرمایید.',
          roman: 'Ahmiyat-e-Ramzan booklet Hazrat Dr. Hafeezullah Sahib (R.A.) ki tasneef hai jisme Ramadan ke fazail aur roze ke ahkam bayan kiye gaye hain. Padhne ke liye neeche tap karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Read Ahmiyat-e-Ramzan',
          ur: 'اہمیتِ رمضان پڑھیں',
          sd: 'اهميت رمضان پڙهو',
          ar: 'قراءة كتيب أهمية رمضان',
          bn: 'আহমিয়াতে রমজান পড়ুন',
          id: 'Baca Ahmiyat-e-Ramzan',
          tr: 'Ahmiyat-e-Ramzan\'ı Oku',
          fr: 'Lire Ahmiyat-e-Ramzan',
          hi: 'अहमियत-ए-रमज़ान पढ़ें',
          fa: 'مطالعه اهمیت رمضان',
          roman: 'Ahmiyat-e-Ramzan Padhein',
        ),
        routeName: 'ahmiyat_ramzan_index',
        icon: Icons.menu_book_rounded,
      );
    }

    // 40. Digital Tasbeeh Nature Scenes, Haptics & Sound
    if (hasAny(['tasbeeh sound', 'tasbeeh vibration', 'nature scene', 'tasbeeh theme', 'tasbeeh target', 'tasbeeh reset', 'tasbeeh background', 'تسبیح کی آواز', 'تسبیح وائبریشن', 'نیچر سین', 'تسبیح کا پس منظر', 'تسبيح آواز', 'تسبيح وائبريشن', 'مشهد الطبيعة', 'صوت المسبحة', 'اهتزاز المسبحة', 'তাসবীহ শব্দ', 'তাসবীহ ভাইব্রেশন', 'তस्बीह आवाज़', 'तस्बीह आवाज़', 'तस्बीह वाइब्रेशन', 'suara tasbih', 'getaran tasbih', 'tesbih sesi', 'tesbih titreşimi', 'son tasbih', 'vibration chapelet', 'صدای تسبیح', 'لرزش تسبیح'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Digital Tasbeeh Nature Scenes & Feedback',
          ur: 'ڈیجیٹل تسبیح، قدرتی مناظر، آواز و وائبریشن',
          sd: 'ڊيجيٽل تسبيح، قدرتي نظارا، آواز ۽ وائبريشن',
          ar: 'المسبحة الإلكترونية: مناظر طبيعية، صوت واهتزاز',
          bn: 'ডিজিটাল তাসবীহ: মনোরম দৃশ্য, শব্দ ও কম্পন',
          id: 'Tasbih Digital: Suasana Alam, Suara & Getaran',
          tr: 'Zikirmatik: Doğa Manzaraları, Ses ve Titreşim',
          fr: 'Tasbeeh Numérique : Paysages Naturels, Son et Vibration',
          hi: 'डिजिटल तस्बीह: प्राकृतिक दृश्य, आवाज़ और कंपन',
          fa: 'تسبیح دیجیتال: مناظر طبیعی، صدا و لرزش',
          roman: 'Tasbeeh Nature Scenes, Sound & Vibration',
        ),
        subtitle: _l10n(settings,
          en: 'Customize haptics, click sounds, 33/100/1000 targets, and backgrounds',
          ur: '33، 100 اور 1000 کے اہداف، کلک آواز، وائبریشن اور متحرک پس منظر',
          sd: '33، 100 جا هدف، آواز، وائبريشن ۽ سهڻا پس منظر',
          ar: 'تخصيص أهداف الذكر (33/100/1000)، الاهتزاز، والصوت، والخلفيات الطبيعية',
          bn: '৩৩/১০০/১০০০ গণনা লক্ষ্য, ক্লিক শব্দ, কম্পন ও চমৎকার ব্যাকগ্রাউন্ড',
          id: 'Kustomisasi target (33/100/1000), getaran, suara klik, dan latar belakang',
          tr: '33/100/1000 hedefleri, tıklama sesi, titreşim ve doğa arka planları',
          fr: 'Personnalisez les objectifs (33/100/1000), le retour haptique et les paysages',
          hi: '33/100/1000 लक्ष्य, क्लिक आवाज़, कंपन और प्राकृतिक बैकग्राउंड',
          fa: 'تنظیم اهداف ذکر، لرزش، صدای تیک و پس‌زمینه‌های زنده طبیعت',
          roman: '33/100 targets, click sound, vibration aur nature scenes',
        ),
        conversationalReply: _l10n(settings,
          en: 'The Digital Tasbeeh offers a serene, rich experience:\n\n'
              '1. Scenic Backgrounds: Tap the palette icon to switch between relaxing Nature Scenes (waterfall, forest, twilight) or minimalist mode.\n'
              '2. Haptic & Sound Feedback: Enable gentle vibrations and realistic mechanical click sounds.\n'
              '3. Target Presets: Select preset limits of 33, 100, 500, 1000, or count freely without limits.\n'
              '4. Auto-Save: Your count is saved automatically even if you exit the app.',
          ur: 'ڈیجیٹل تسبیح کا روح پرور اور جدید نظام:\n\n'
              '1. قدرتی مناظر: پیلٹ آئیکون پر کلک کر کے پرسکون قدرتی مناظر (آبشار، سرسبز جنگل، شام کا منظر) یا سادہ موڈ میں تبدیل کریں۔\n'
              '2. آواز اور وائبریشن: ہر ذکر پر نرم وائبریشن اور کلک کی آواز آن یا آف کریں۔\n'
              '3. ہدف کی تعداد: 33، 100، 500، 1000 یا بغیر حد کے کھلا شمار منتخب کریں۔\n'
              '4. خودکار بچت: آپ کا ذکر محفوظ رہتا ہے چاہے آپ ایپ بند کر دیں۔',
          sd: 'ڊيجيٽل تسبيح جا بهترين فيچرز:\n\n'
              '1. قدرتي نظارا: آبشار، ٻيلو ۽ پرامن مناظر چونڊيو.\n'
              '2. آواز ۽ وائبريشن: هر ٽيپ تي وائبريشن يا ڪلڪ آواز لڳايو.\n'
              '3. حد مقرر ڪريو: 33، 100، 500، 1000 يا بي حد تسبیح پڙهو.\n'
              '4. خودڪار سيو: ايپ بند ڪرڻ سان به اوهان جو ڳڻپ محفوظ رهي ٿو.',
          ar: 'توفر المسبحة الإلكترونية تجربة ذكر إيمانية متكاملة:\n\n'
              '1. مناظر طبيعية هادئة: اضغط على أيقونة الألوان للاختيار بين مشاهد الطبيعة (شلال، غابة، غروب) أو النمط البسيط.\n'
              '2. الصوت والاهتزاز: يمكنك تفعيل الاهتزاز اللمسي وصوت النقرة الواقعي مع كل تسبيحة.\n'
              '3. أهداف الذكر: اختر الحد المناسب (33، 100، 500، 1000) أو عدّ مفتوح.\n'
              '4. الحفظ التلقائي: يتم حفظ عدد تسبيحاتك تلقائياً حتى عند إغلاق التطبيق.',
          bn: 'ডিজিটাল তাসবীহ একটি চমৎকার ও প্রশান্তিময় অভিজ্ঞতা প্রদান করে:\n\n'
              '১. মনোরম প্রাকৃতিক দৃশ্য: প্যালেট আইকনে চাপ দিয়ে ঝর্ণা, বন বা সন্ধ্যার দৃশ্যপট নির্বাচন করুন।\n'
              '২. শব্দ ও ভাইব্রেশন: প্রতি তাসবীহে মৃদু কম্পন ও ক্লিকে শব্দ চালু বা বন্ধ করুন।\n'
              '৩. গণনার লক্ষ্যমাত্রা: ৩৩, ১০০, ৫০০, ১০০০ বা সীমাহীন গণনা বেছে নিন।\n'
              '৪. অটো সেভ: অ্যাপ বন্ধ করলেও আপনার জিকিরের সংখ্যা হারিয়ে যাবে না।',
          id: 'Tasbih Digital memberikan pengalaman zikir yang tenang dan mendalam:\n\n'
              '1. Pemandangan Alam: Ketuk ikon palet untuk memilih latar alam (air terjun, hutan, senja) atau mode minimalis.\n'
              '2. Suara & Getaran: Aktifkan getaran halus dan bunyi klik mekanik di setiap ketukan.\n'
              '3. Target Zikir: Pilih target 33, 100, 500, 1000, atau hitungan bebas.\n'
              '4. Simpan Otomatis: Jumlah zikir tersimpan secara otomatis.',
          tr: 'Zikirmatik huzurlu bir zikir deneyimi sunar:\n\n'
              '1. Doğa Manzaraları: Şelale, orman ve alacakaranlık manzaraları ile sade mod arasında geçiş yapın.\n'
              '2. Ses ve Titreşim: Her dokunuşta hafif titreşim ve tıklama sesini etkinleştirin.\n'
              '3. Hedef Seçimi: 33, 100, 500, 1000 veya serbest sayım belirleyin.\n'
              '4. Otomatik Kayıt: Uygulamayı kapatsanız dahi sayınız korunur.',
          fr: 'Le Tasbeeh numérique offre une expérience d\'évocation apaisante :\n\n'
              '1. Paysages Naturels : Choisissez des arrière-plans zen (cascade, forêt, crépuscule) ou le mode épuré.\n'
              '2. Son et Vibration : Activez le retour tactile et le son de clic à chaque prière.\n'
              '3. Objectifs : Choisissez 33, 100, 500, 1000 ou un décompte libre.\n'
              '4. Sauvegarde automatique : Votre progression est conservée automatiquement.',
          hi: 'डिजिटल तस्बीह का शांत और सुंदर अनुभव:\n\n'
              '1. प्राकृतिक दृश्य: पैलेट आइकन पर टैप करके झरना, जंगल या शाम के शांत दृश्य चुनें।\n'
              '2. आवाज़ और कंपन: हर ज़िक्र पर हल्का कंपन और क्लिक की आवाज़ ऑन/ऑफ करें।\n'
              '3. लक्ष्य सीमा: 33, 100, 500, 1000 या असीमित गिनती चुनें।\n'
              '4. ऑटो-सेव: ऐप बंद करने पर भी आपकी गिनती सुरक्षित रहती है।',
          fa: 'تسبیح دیجیتال تجربه‌ای آرام‌بخش و معنوی را فراهم می‌آورد:\n\n'
              '1. مناظر زنده طبیعت: با لمس نماد پالت، مناظر آبشار، جنگل یا حالت ساده را انتخاب کنید.\n'
              '2. صدا و لرزش: لرزش لمسی و صدای ملایم کلیک را فعال یا غیرفعال فرمایید.\n'
              '3. تعیین حد ذکر: شمارش ۳۳، ۱۰۰، ۵۰۰، ۱۰۰۰ یا آزاد را برگزینید.\n'
              '4. ذخیره خودکار: شمارش شما حتی با خروج از برنامه محفوظ می‌ماند.',
          roman: 'Tasbeeh mein waterfall/forest ke nature scenes lagayein, 33/100 targets set karein, aur gentle vibration ya click sound on karein. Count hamesha auto-save rehta hai.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Digital Tasbeeh',
          ur: 'ڈیجیٹل تسبیح کھولیں',
          sd: 'ڊيجيٽل تسبيح کوليو',
          ar: 'فتح المسبحة الإلكترونية',
          bn: 'ডিজিটাল তাসবীহ খুলুন',
          id: 'Buka Tasbih Digital',
          tr: 'Zikirmatiği Aç',
          fr: 'Ouvrir le Chapelet Tasbeeh',
          hi: 'डिजिटल तस्बीह खोलें',
          fa: 'باز کردن تسبیح دیجیتال',
          roman: 'Digital Tasbeeh Kholein',
        ),
        targetTabIndex: 6,
        icon: Icons.fingerprint_rounded,
      );
    }

    // 41. Qibla Compass Calibration (Figure-8 Motion) & Troubleshooting
    if (hasAny(['qibla wrong', 'compass wrong', 'calibrate compass', 'qibla issue', 'qibla ghalat', 'compass hil raha', 'qibla ghum raha', 'qibla compass issue', 'قبلہ غلط', 'کمپاس کیلیبریٹ', 'قطب نما صحيح ناهي', 'معايرة البوصلة', 'البوصلة لا تعمل', 'اتجاه القبلة خاطئ', 'কিবলা ভুল', 'কম্পাস ক্যালিব্রেট', 'क़िबला गलत', 'कंपास कैलिब्रेट', 'kalibrasi kompas', 'arah kiblat salah', 'pusula kalibrasyonu', 'kıble yanlış', 'calibrer boussole', 'boussole qibla fausse', 'کالیبره قطب نما', 'جهت قبله اشتباه'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Qibla Compass Calibration (Figure-8 Motion)',
          ur: 'قبلہ کمپاس کی درستگی (8 کا ہندسہ بنا کر کیلیبریٹ کریں)',
          sd: 'قبلا قطب نما جي درستگي (8 جو انگ ٺاهي درست ڪريو)',
          ar: 'معايرة بوصلة القبلة (حركة الرقم 8 في الهواء)',
          bn: 'কিবলা কম্পাস ক্যালিব্রেশন (৮ আকৃতির গতি)',
          id: 'Kalibrasi Kompas Kiblat (Gerakan Angka 8)',
          tr: 'Kıble Pusulası Kalibrasyonu (8 Hareketi)',
          fr: 'Étalonnage de la Boussole Qibla (Mouvement en 8)',
          hi: 'क़िबला कंपास कैलिब्रेशन (8 के आकार में घुमाएं)',
          fa: 'کالیبراسیون قطب‌نمای قبله (حرکت عدد ۸ انگلیسی در هوا)',
          roman: 'Qibla Compass Calibration (Figure-8 Motion)',
        ),
        subtitle: _l10n(settings,
          en: 'Calibrate phone magnetometer sensor for accurate Kaaba direction',
          ur: 'کعبۃ اللہ کے درست رخ کے لیے فون سینسر کو درست کریں',
          sd: 'خاني ڪعبي جي صحيح رخ لاءِ سينسر درست ڪريو',
          ar: 'معايرة حساس المغناطيسية للحصول على أدق اتجاه للكعبة المشرفة',
          bn: 'কাবা শরীফের সঠিক দিকের জন্য ফোনের সেন্সর নির্ভুল করুন',
          id: 'Kalibrasi sensor kompas ponsel untuk arah Ka\'bah yang akurat',
          tr: 'Kabe yönünün tam tespiti için telefon manyetometresini ayarlayın',
          fr: 'Calibrez le magnétomètre du téléphone pour une direction précise',
          hi: 'सटीक काबा दिशा के लिए फ़ोन के मैग्नेटोमीटर को सही करें',
          fa: 'کالیبره کردن حسگر مغناطیسی گوشی برای قبله‌یابی دقیق',
          roman: 'Sahi Kaaba direction ke liye phone sensor calibrate karein',
        ),
        conversationalReply: _l10n(settings,
          en: 'If the Qibla needle is spinning or pointing in the wrong direction:\n\n'
              '1. Figure-8 Movement: Wave your phone in the air making a smooth "Figure-8" (∞) gesture for 5 seconds to recalibrate the magnetic sensor.\n'
              '2. Remove Magnetic Cases: Phone covers with metal plates or magnetic clasps severely distort compass accuracy.\n'
              '3. Keep Away from Metal: Stay clear of laptops, refrigerators, and reinforced concrete walls.\n'
              '4. Turn ON GPS: Ensure device Location/GPS is enabled for accurate geographic azimuth.',
          ur: 'اگر قبلہ کمپاس کی سوئی گھوم رہی ہو یا رخ غلط بتا رہی ہو تو یہ حل اپنائیں:\n\n'
              '1. ہندسہ 8 کا موشن: فون کو ہاتھ میں پکڑ کر ہوا میں 5 سیکنڈ کے لیے انگریزی کے "8" کے ہندسے کی طرح لہرائیں تاکہ سینسر کیلیبریٹ ہو جائے۔\n'
              '2. مقناطیسی کور ہٹائیں: اگر فون پر مقناطیس والا کور یا دھاتی اسٹینڈ لگا ہو تو اسے اتار دیں۔\n'
              '3. الیکٹرانکس سے فاصلہ: لیپ ٹاپ، بجلی کے بورڈ یا لوہے کی چیزوں سے دور ہو کر بیٹھیں۔\n'
              '4. لوکیشن (GPS) آن کریں تاکہ ایپ آپ کے مقام کے عین مطابق زاویہ نکال سکے۔',
          sd: 'جيڪڏهن قبلي جو رخ صحيح نه پيو اچي ته هي تدبير اختيار ڪريو:\n\n'
              '1. فون کي هٿ ۾ وٺي هوا ۾ انگريزي 8 (Figure-8) وانگر 5 سيڪنڊ ڦيرايو.\n'
              '2. مقناطيس وارو فون ڪور لاٿو ڇو ته اهو قطب نما کي خراب ڪري ٿو.\n'
              '3. لوهي شين يا ڪمپيوٽر کان ٿورو پري ٿيو.\n'
              '4. فون جو لوڪيشن (GPS) آن رکو.',
          ar: 'إذا كانت إبرة القبلة تدور عشوائياً أو تشير إلى اتجاه خاطئ:\n\n'
              '1. حركة الرقم 8: حرّك هاتفك في الهواء بهدوء على شكل رقم (8) بالإنجليزية لمدة 5 ثوانٍ لإعادة معايرة حساس البوصلة.\n'
              '2. انزع الأغطية المغناطيسية: أغطية الهواتف التي تحتوي على مغناطيس أو قطع معدنية تشوش دقة البوصلة بشدة.\n'
              '3. ابتعد عن الأجهزة الإلكترونية: ابتعد عن الحواسيب والأسلاك الكهربائية والأجسام المعدنية.\n'
              '4. فعّل خدمة الموقع (GPS) لضبط إحداثيات موقعك بدقة متناهية.',
          bn: 'যদি কিবলা কম্পাসের কাঁটা ঘোরে বা ভুল দিক নির্দেশ করে:\n\n'
              '১. ৮ আকৃতির গতি: ফোনটি হাতে নিয়ে বাতাসে ইংরেজি "8" অক্ষরের মতো ৫ সেকেন্ড ঘুরিয়ে সেন্সর ক্যালিব্রেট করুন।\n'
              '২. ম্যাগনেটিক কভার খুলুন: ফোনে কোনো ম্যাগনেট বা ধাতব কভার থাকলে তা খুলে ফেলুন।\n'
              '৩. ইলেকট্রনিক্স থেকে দূরে থাকুন: ল্যাপটপ, টিভি বা লোহার বস্তু থেকে দূরে গিয়ে দাঁড়ান।\n'
              '৪. ফোনের GPS লোকেশন চালু রাখুন যাতে সঠিক কোণ গণনা করা যায়।',
          id: 'Jika jarum kiblat berputar atau mengarah ke arah yang salah:\n\n'
              '1. Gerakan Angka 8: Gerakkan ponsel di udara membentuk pola angka 8 (∞) selama 5 detik untuk mengkalibrasi sensor kompas.\n'
              '2. Lepas Casing Magnet: Casing yang memiliki magnet atau logam dapat merusak akurasi kompas.\n'
              '3. Jauhi Benda Logam: Hindari berada dekat laptop, kulkas, atau tiang besi.\n'
              '4. Aktifkan GPS untuk perhitungan azimut yang sangat presisi.',
          tr: 'Kıble ibresi dönüyor veya yanlış yön gösteriyorsa:\n\n'
              '1. 8 Hareketi: Manyetik sensörü sıfırlamak için telefonunuzu havada 5 saniye boyunca "8" çizecek şekilde sallayın.\n'
              '2. Mıknatıslı Kılıfları Çıkarın: Mıknatıslı veya metal plakalı kılıflar pusulayı bozar.\n'
              '3. Metallerden Uzak Durun: Bilgisayar, elektrik kabloları ve demir eşyalardan uzaklaşın.\n'
              '4. Doğru açı hesaplaması için telefonunuzun GPS konumunu açık tutun.',
          fr: 'Si l\'aiguille de la Qibla tourne ou pointe dans la mauvaise direction :\n\n'
              '1. Mouvement en 8 : Agitez doucement votre téléphone dans les airs en dessinant un 8 pendant 5 secondes pour réétalonner la boussole.\n'
              '2. Retirez les coques magnétiques : Les aimants et plaques de métal faussent gravement le capteur.\n'
              '3. Éloignez-vous des métaux : Évitez les ordinateurs, réfrigérateurs et structures métalliques.\n'
              '4. Activez le GPS pour une précision géographique maximale.',
          hi: 'यदि क़िबला कंपास की सुई घूम रही हो या गलत दिशा बता रही हो:\n\n'
              '1. 8 का मोशन: फ़ोन को हाथ में लेकर हवा में अंग्रेजी के "8" के आकार में 5 सेकंड घुमाएं ताकि सेंसर कैलिब्रेट हो सके।\n'
              '2. मैग्नेटिक कवर हटाएं: फ़ोन के कवर में चुंबक या धातु हो तो उसे निकाल दें।\n'
              '3. इलेक्ट्रॉनिक उपकरणों से दूर रहें: लैपटॉप, तारों या लोहे की वस्तुओं से दूर हटें।\n'
              '4. सटीक दिशा के लिए फ़ोन का GPS चालू रखें।',
          fa: 'اگر عقربه قبله می‌چرخد یا جهت نادرست را نشان می‌دهد:\n\n'
              '1. حرکت شکل عدد ۸: گوشی را در هوا به شکل عدد ۸ انگلیسی به مدت ۵ ثانیه بچرخانید تا حسگر مغناطیسی مجدداً تنظیم شود.\n'
              '2. قاب‌های آهنربایی را جدا کنید: قاب‌های مگنت‌دار یا فلزی دقت قطب‌نما را مختل می‌کنند.\n'
              '3. از وسایل فلزی و لپ‌تاپ فاصله بگیرید.\n'
              '4. لوکیشن (GPS) گوشی را برای محاسبه دقیق روشن نگه دارید.',
          roman: 'Agar Qibla direction sahi na aaye to phone ko hawa mein figure-8 (∞) motion mein 5 seconds ke liye ghumayein taake sensor calibrate ho. Metal/magnetic case utaar dein aur GPS on rakhein.',
        ),
        actionLabel: _l10n(settings,
          en: 'Open Qibla Compass',
          ur: 'قبلہ کمپاس کھولیں',
          sd: 'قبلا قطب نما کوليو',
          ar: 'فتح بوصلة القبلة',
          bn: 'কিবলা কম্পাস খুলুন',
          id: 'Buka Kompas Kiblat',
          tr: 'Kıble Pusulasını Aç',
          fr: 'Ouvrir la Boussole Qibla',
          hi: 'क़िबला कंपास खोलें',
          fa: 'باز کردن قطب‌نمای قبله',
          roman: 'Qibla Compass Kholein',
        ),
        targetTabIndex: 7,
        icon: Icons.explore_rounded,
      );
    }

    // 42. Suhoor & Iftar Fasting Duas (Roza Rakhne aur Kholne ki Dua)
    if (hasAny(['sehri ki dua', 'iftar ki dua', 'roza dua', 'fasting dua', 'sehri dua', 'iftari dua', 'dua e iftar', 'dua e sehri', 'roza rakhne ki dua', 'roza kholne ki dua', 'سحری کی دعا', 'افطار کی دعا', 'روزہ رکھنے کی دعا', 'افطاري جي دعا', 'سحري جي دعا', 'دعاء السحور', 'دعاء الإفطار', 'রোজার নিয়ত', 'ইফতারের দোয়া', 'रोज़ा रखने की दुआ', 'इफ़्तार की दुआ', 'doa buka puasa', 'doa sahur', 'iftar duası', 'sahur duası', 'dua de rupture du jeune', 'دعای افطار', 'دعای روزه'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Suhoor & Iftar Fasting Duas',
          ur: 'سحری اور افطار کی مسنون دعائیں',
          sd: 'سحري ۽ افطار جون مسنون دعائون',
          ar: 'أدعية السحور ونية الصوم والإفطار',
          bn: 'সেহরি ও ইফতারের মাসনুন দোয়া',
          id: 'Doa Sahur & Buka Puasa',
          tr: 'Sahur Niyeti ve İftar Duaları',
          fr: 'Invocations du Suhoor et de l\'Iftar',
          hi: 'सेहरी और इफ़्तार की मसनून दुआएं',
          fa: 'ادعیه مسنونه سحری، نیت روزه و افطار',
          roman: 'Sehri Aur Iftar Ki Duain',
        ),
        subtitle: _l10n(settings,
          en: 'Masnoon supplications for beginning and breaking the fast',
          ur: 'روزہ رکھنے کی نیت اور روزہ افطار کرنے کی دعائیں',
          sd: 'روزي رکڻ جي نيت ۽ افطاريءَ جون دعائون',
          ar: 'الأدعية المأثورة عند بدء الصيام وعند الإفطار',
          bn: 'রোজা রাখার নিয়ত ও রোজা ভাঙার সময় পঠিত দোয়া',
          id: 'Lafal niat puasa dan doa saat berbuka puasa',
          tr: 'Oruca niyet ve iftar açarken okunacak dualar',
          fr: 'Invocations prophétiques pour l\'intention du jeûne et la rupture',
          hi: 'रोज़ा रखने की नीयत और रोज़ा खोलने की दुआएं',
          fa: 'دعاهای مأثور هنگام نیت روزه و هنگام افطار',
          roman: 'Roza rakhne aur kholne ki masnoon duain',
        ),
        conversationalReply: _l10n(settings,
          en: 'Masnoon Duas for Fasting:\n\n'
              '1. Dua for Suhoor (Intention to Fast):\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              '"I intend to keep the fast tomorrow for the month of Ramadan."\n\n'
              '2. Dua for Iftar (Breaking Fast):\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              '"O Allah, I fasted for You and I break my fast with Your sustenance."\n\n'
              'Remember to end Sehri 3 minutes before Fajr and observe Iftar 3 minutes after sunset according to the precaution rule.',
          ur: 'روزے کی مسنون دعائیں:\n\n'
              '1. سحری / روزہ رکھنے کی دعا (نیت):\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'ترجمہ: "اور میں نے ماہِ رمضان کے کل کے روزے کی نیت کی۔"\n\n'
              '2. افطار / روزہ کھولنے کی دعا:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'ترجمہ: "اے اللہ! میں نے تیرے ہی لیے روزہ رکھا اور تیرے ہی رزق سے افطار کیا۔"\n\n'
              'احتیاطی قاعدے کے تحت سحری حسابی فجر سے 3 منٹ قبل ختم کریں اور افطار غروبِ آفتاب کے 3 منٹ بعد کریں۔',
          sd: 'روزي جون مسنون دعائون:\n\n'
              '1. سحري / روزي رکڻ جي دعا:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'ترجمو: "۽ مون رمضان شريف جي سڀاڻي واري روزي جي نيت ڪئي."\n\n'
              '2. افطاري جي دعا:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'ترجمو: "اي الله! مون تنهنجي ئي واسطي روزو رکيو ۽ تنهنجي ئي ڏنل رزق سان افطار ڪيو."\n\n'
              'سحري لکيل وقت کان 3 منٽ اڳ بند ڪريو ۽ افطار 3 منٽ پوءِ ڪريو.',
          ar: 'الأدعية المأثورة للصيام:\n\n'
              '1. دعاء نية الصيام عند السحور:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              '(نويت صيام غدٍ من شهر رمضان مباركاً لوجه الله تعالى).\n\n'
              '2. دعاء الإفطار عند المغرب:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'وكذلك: "ذَهَبَ الظَّمَأُ وَابْتَلَّتِ الْعُرُوقُ وَثَبَتَ الأَجْرُ إِنْ شَاءَ اللَّهُ".\n\n'
              'يرجى تذكر الإمساك قبل الفجر بـ 3 دقائق والإفطار بعد الغروب بـ 3 دقائق وفق قاعدة الاحتياط.',
          bn: 'রোজার মাসনুন দোয়াসমূহ:\n\n'
              '১. সেহরির সময় রোজার নিয়ত:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'অনুবাদ: "আমি পবিত্র মাহে রমজানের আগামীকালের রোজা রাখার নিয়ত করলাম।"\n\n'
              '২. ইফতারের দোয়া:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'অনুবাদ: "হে আল্লাহ! আমি তোমার সন্তুষ্টির জন্যই রোজা রেখেছি এবং তোমার রিযিক দিয়েই ইফতার করছি।"\n\n'
              'সতর্কতা অনুযায়ী সেহরি ফজরের ৩ মিনিট পূর্বে শেষ করুন এবং সূর্যাস্তের ৩ মিনিট পর ইফতার করুন।',
          id: 'Doa-doa Masnun untuk Puasa:\n\n'
              '1. Niat Puasa saat Sahur:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'Artinya: "Aku berniat puasa esok hari di bulan Ramadhan."\n\n'
              '2. Doa saat Berbuka Puasa:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'Artinya: "Ya Allah, untuk-Mu aku berpuasa dan dengan rezeki-Mu aku berbuka."\n\n'
              'Ingat untuk mengakhiri sahur 3 menit sebelum Subuh dan berbuka 3 menit setelah Maghrib sesuai aturan kehati-hatian.',
          tr: 'Oruç İle İlgili Masnun Dualar:\n\n'
              '1. Sahurda Oruca Niyet:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'Anlamı: "Ramazan ayının yarınki orucuna niyet ettim."\n\n'
              '2. İftar Açma Duası:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'Anlamı: "Allah\'ım! Senin rızan için oruç tuttum ve Senin rızkınla iftarımı açtım."\n\n'
              'İhtiyat gereği sahuru vaktin 3 dakika öncesinde tamamlayıp, iftarı 3 dakika sonrasında açınız.',
          fr: 'Invocations prophétiques pour le jeûne :\n\n'
              '1. Intention du Suhoor (Jeûne) :\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'Sens : "J\'ai l\'intention de jeûner demain pour le mois de Ramadan."\n\n'
              '2. Invocation de l\'Iftar (Rupture du jeûne) :\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'Sens : "Ô Allah, c\'est pour Toi que j\'ai jeûné et c\'est avec Ta subsistance que je romps mon jeûne."\n\n'
              'Terminez le Suhoor 3 minutes avant Fajr et rompez le jeûne 3 minutes après le coucher du soleil par précaution.',
          hi: 'रोज़े की मसनून दुआएं:\n\n'
              '1. सेहरी / रोज़ा रखने की नीयत:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'अनुवाद: "और मैंने रमज़ानुल मुबारक के कल के रोज़े की नीयत की।"\n\n'
              '2. इफ़्तार / रोज़ा खोलने की दुआ:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'अनुवाद: "ऐ अल्लाह! मैंने तेरे ही लिए रोज़ा रखा और तेरे ही रिज़्क़ से इफ़्तार किया।"\n\n'
              'सावधानी के तहत सेहरी फ़ज्र से 3 मिनट पहले खत्म करें और इफ़्तार सूर्यास्त के 3 मिनट बाद करें।',
          fa: 'ادعیه مسنونه روزه‌داری:\n\n'
              '1. دعای نیت روزه هنگام سحر:\n'
              'وَبِصَوْمِ غَدٍ نَّوَيْتُ مِنْ شَهْرِ رَمَضَانَ\n'
              'ترجمه: "و نیت کردم به روزه فردا از ماه مبارک رمضان."\n\n'
              '2. دعای افطار هنگام مغرب:\n'
              'اللَّهُمَّ إِنِّي لَكَ صُمْتُ وَعَلَى رِزْقِكَ أَفْطَرْتُ\n'
              'ترجمه: "بارالها! برای تو روزه گرفتم و با روزی تو افطار نمودم."\n\n'
              'طبق قاعده احتیاط سحری را ۳ دقیقه پیش از اذان صبح تمام کرده و ۳ دقیقه پس از غروب افطار فرمایید.',
          roman: 'Sehri ki dua: "Wa bisawmi ghadin nawaitu min shahri ramadan". Iftar ki dua: "Allahumma inni laka sumtu wa ala rizqika aftartu". Precaution rule ke tehat Sehri 3 minute pehle band karein aur Iftar 3 minute baad karein.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Today\'s Timings',
          ur: 'آج کے اوقات دیکھیں',
          sd: 'اڄ جا وقت ڏسو',
          ar: 'عرض مواقيت اليوم',
          bn: 'আজকের সময়সূচী দেখুন',
          id: 'Lihat Jadwal Hari Ini',
          tr: 'Bugünün Vakitlerini Gör',
          fr: 'Voir les Horaires du Jour',
          hi: 'आज के नमाज़ समय देखें',
          fa: 'مشاهده اوقات امروز',
          roman: 'Aaj Ke Auqat Dekhein',
        ),
        targetTabIndex: 1,
        icon: Icons.restaurant_rounded,
      );
    }

    // 43. Share Timings Cards to WhatsApp & Social Media
    if (hasAny(['share timing', 'share card', 'whatsapp share', 'share jantri', 'send timings', 'timings share', 'share schedule', 'شیئر کریں', 'واٹس ایپ پر شیئر', 'کارڈ شیئر', 'ٽائمنگ شيئر', 'مشاركة المواقيت', 'مشاركة الجدول', 'সময় শেয়ার করুন', 'নমাज़ समय शेयर करें', 'bagikan jadwal', 'vakitleri paylaş', 'partager horaires', 'اشتراک گذاری اوقات'])) {
      return AssistantResult(
        type: AssistantResultType.appFeatureGuide,
        title: _l10n(settings,
          en: 'Share Prayer Timings Cards to WhatsApp',
          ur: 'نماز کے خوبصورت کارڈز واٹس ایپ پر شیئر کریں',
          sd: 'نماز جا سهڻا ڪارڊز واٽس ايپ تي شيئر ڪريو',
          ar: 'مشاركة بطاقات مواقيت الصلاة عبر واتساب',
          bn: 'হোয়াটসঅ্যাপে নামাজের সুন্দর কার্ড শেয়ার করুন',
          id: 'Bagikan Kartu Jadwal Sholat ke WhatsApp',
          tr: 'Namaz Vakitleri Kartlarını WhatsApp\'ta Paylaşın',
          fr: 'Partager les Cartes d\'Horaires sur WhatsApp',
          hi: 'नमाज़ के सुंदर कार्ड्स व्हाट्सएप पर शेयर करें',
          fa: 'اشتراک‌گذاری کارت‌های زیبای اوقات نماز در واتساپ',
          roman: 'Share Prayer Cards to WhatsApp',
        ),
        subtitle: _l10n(settings,
          en: 'Generate high-definition image cards for daily & monthly timings',
          ur: 'روزانہ اور ماہانہ اوقات کے فل ایچ ڈی تصویری کارڈز بنائیں اور بھیجیں',
          sd: 'روزانه ۽ ماهوار وقتن جا فل ايڇ ڊي تصويري ڪارڊ شيئر ڪريو',
          ar: 'إنشاء بطاقات صور عالية الدقة للمواقيت اليومية والشهرية',
          bn: 'দৈনিক ও মাসিক সময়সূচীর এইচডি ইমেজ কার্ড তৈরি ও শেয়ার করুন',
          id: 'Buat kartu gambar beresolusi tinggi untuk jadwal harian & bulanan',
          tr: 'Günlük ve aylık vakitler için yüksek çözünürlüklü görsel kartlar oluşturun',
          fr: 'Générez des cartes en haute définition pour les horaires quotidiens et mensuels',
          hi: 'दैनिक और मासिक समय के फुल एचडी इमेज कार्ड बनाएं और भेजें',
          fa: 'تولید کارت‌های باکیفیت و تصویری اوقات روزانه و ماهانه',
          roman: 'Daily aur monthly schedule ke HD image cards banayein aur share karein',
        ),
        conversationalReply: _l10n(settings,
          en: 'You can easily share beautiful prayer timing cards with family and groups:\n\n'
              '1. On the Today screen, tap the Share icon (📤) in the top header to generate a beautiful daily prayer card with Sehri, Iftar, and all 5 prayers.\n'
              '2. In the Monthly screen, tap Share to send the complete monthly timetable.\n'
              '3. The app instantly generates a high-definition image ready to send directly to WhatsApp, Telegram, Facebook, or status updates.',
          ur: 'خاندان اور دوستوں کے ساتھ نماز کے خوبصورت کارڈ شیئر کرنے کا طریقہ:\n\n'
              '1. "آج" (Today) اسکرین پر اوپر موجود شیئر آئیکون (📤) پر کلک کریں۔\n'
              '2. ایپ سحری، افطار اور پانچوں نمازوں کے اوقات کا انتہائی خوبصورت فل ایچ ڈی کارڈ تیار کرے گی۔\n'
              '3. آپ اسے براہِ راست واٹس ایپ اسٹیٹس، گروپس، فیس بک یا میسنجر پر ایک کلک سے شیئر کر سکتے ہیں۔ ماہانہ اسکرین سے پورا مہینہ بھی شیئر ہو سکتا ہے۔',
          sd: 'خاندان ۽ دوستن سان نماز جا خوبصورت ڪارڊ شيئر ڪرڻ جو طريقو:\n\n'
              '1. "اڄ" واري اسڪرين تي مٿي شيئر بٽڻ (📤) تي ڪلڪ ڪريو.\n'
              '2. ايپ سحري، افطار ۽ پنج وقتي نمازن جو سهڻو تصويري ڪارڊ ٺاهي ڏيندي.\n'
              '3. اوهان ان کي هڪ ڪلڪ سان واٽس ايپ تي پنهنجن دوستن ڏانهن موڪلي سگهو ٿا.',
          ar: 'يمكنك بسهولة مشاركة بطاقات أنيقة لمواقيت الصلاة مع العائلة والأصدقاء:\n\n'
              '1. في شاشة "اليوم"، اضغط على أيقونة المشاركة (📤) في الأعلى.\n'
              '2. يُنشئ التطبيق فوراً بطاقة مصورة فائقة الدقة تشمل مواقيت السحور والإفطار والصلوات الخمس.\n'
              '3. يمكنك إرسالها بنقرة واحدة عبر واتساب وتيليجرام وحالة الواتساب ومواقع التواصل.',
          bn: 'পরিবার ও বন্ধুদের সাথে নামাজের সুন্দর কার্ড শেয়ার করার সহজ উপায়:\n\n'
              '১. "আজকের সময়" পেজে উপরে থাকা শেয়ার আইকনে (📤) চাপুন।\n'
              '২. অ্যাপটি সেহরি, ইফতার ও ৫ ওয়াক্ত নামাজের একটি চমৎকার এইচডি ইমেজ কার্ড তৈরি করবে।\n'
              '৩. এটি সরাসরি হোয়াটসঅ্যাপ স্ট্যাটাস, গ্রুপ বা বন্ধুদের কাছে তাৎক্ষণিক পাঠাতে পারবেন।',
          id: 'Cara mudah membagikan kartu jadwal sholat yang indah ke keluarga dan grup:\n\n'
              '1. Pada layar "Hari Ini", ketuk ikon Bagikan (📤) di bagian atas.\n'
              '2. Aplikasi akan otomatis membuat kartu gambar HD berisi waktu Sahur, Buka Puasa, dan 5 waktu sholat.\n'
              '3. Kirimkan langsung dengan satu ketukan ke WhatsApp, status, atau media sosial lainnya.',
          tr: 'Aileniz ve arkadaşlarınızla namaz vakti kartlarını kolayca paylaşabilirsiniz:\n\n'
              '1. "Bugün" ekranında üstte bulunan Paylaş (📤) simgesine dokunun.\n'
              '2. Uygulama sahur, iftar ve 5 vakit namazı içeren şık bir HD görsel kart hazırlayacaktır.\n'
              '3. Tek dokunuşla doğrudan WhatsApp durumunuza, gruplara veya sosyal medyaya gönderebilirsiniz.',
          fr: 'Partagez de superbes cartes d\'horaires de prière avec vos proches :\n\n'
              '1. Sur l\'écran "Aujourd\'hui", appuyez sur l\'icône Partager (📤) en haut.\n'
              '2. L\'application génère une carte HD incluant le Suhoor, l\'Iftar et les 5 prières.\n'
              '3. Partagez-la directement en un clic sur WhatsApp, statut ou réseaux sociaux.',
          hi: 'परिवार और दोस्तों के साथ नमाज़ के सुंदर कार्ड शेयर करने का तरीका:\n\n'
              '1. "आज" स्क्रीन पर ऊपर शेयर आइकन (📤) पर टैप करें।\n'
              '2. ऐप सेहरी, इफ़्तार और 5 वक्त की नमाज़ का आकर्षक फुल एचडी कार्ड तैयार करेगा।\n'
              '3. इसे एक क्लिक में सीधे व्हाट्सएप, स्टेटस या सोशल मीडिया पर भेजें।',
          fa: 'نحوه اشتراک‌گذاری کارت‌های زیبای اوقات نماز با خانواده و دوستان:\n\n'
              '1. در صفحه "امروز" روی نماد اشتراک‌گذاری (📤) در بالا کلیک کنید.\n'
              '2. برنامه بلافاصله یک کارت تصویری بسیار زیبا شامل سحری، افطار و نمازهای پنجگانه تولید می‌کند.\n'
              '3. می‌توانید با یک کلیک آن را در واتساپ، وضعیت یا گروه‌ها ارسال فرمایید.',
          roman: 'Today screen par upar Share icon (📤) par tap karein. App Sehri, Iftar aur 5 namazo ka HD image card banayegi jise aap ek click mein WhatsApp par share kar sakte hain.',
        ),
        actionLabel: _l10n(settings,
          en: 'View Today\'s Card',
          ur: 'آج کا کارڈ دیکھیں',
          sd: 'اڄ جو ڪارڊ ڏسو',
          ar: 'عرض بطاقة اليوم',
          bn: 'আজকের কার্ড দেখুন',
          id: 'Lihat Kartu Hari Ini',
          tr: 'Bugünün Kartını Gör',
          fr: 'Voir la Carte du Jour',
          hi: 'आज का कार्ड देखें',
          fa: 'مشاهده کارت امروز',
          roman: 'Aaj Ka Card Dekhein',
        ),
        targetTabIndex: 1,
        icon: Icons.share_rounded,
      );
    }

    return null;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 5. HIJRI DATE & ISLAMIC EVENTS
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkHijriAndEvents(String q, SettingsProvider settings) {
    final isHijriDateQuery = q.contains('hijri') ||
        q.contains('islamic date') ||
        q.contains('اسلامی تاریخ') ||
        q.contains('قمری') ||
        q.contains('اسلامي تاريخ') ||
        q.contains('التاريخ الهجري') ||
        q.contains('chand ki date') ||
        q.contains('chand ki tareekh') ||
        q.contains('تاریخ امروز');

    if (isHijriDateQuery) {
      final qLang = detectQueryLanguage(_currentQuery, settings: settings);
      final hijriFormatted = HijriConverter.todayHijri(
        language: qLang,
        adjustment: settings.hijriAdjustment,
      );
      return AssistantResult(
        type: AssistantResultType.hijriEvent,
        title: hijriFormatted,
        subtitle: _t(settings, 
          'Hijri date changes automatically after Maghrib (Sunset).',
          'قمری تاریخ ہر روز مغرب (غروب آفتاب) کے بعد تبدیل ہوتی ہے۔',
          'قمري تاريخ هر روز مغرب (سج لٿي) کان پوءِ بدلبندي آهي.',
          'يتغير التاريخ الهجري تلقائياً بعد غروب الشمس (المغرب).',
        ),
        conversationalReply: _t(settings, 
          'Today\'s Islamic (Hijri) date is: $hijriFormatted. (Note: Hijri date updates every evening after Maghrib).',
          'آج کی اسلامی (قمری) تاریخ: $hijriFormatted ہے۔ (یاد رہے کہ اسلامی تاریخ ہر شام مغرب کے بعد تبدیل ہوتی ہے)۔',
          'اڄ جي اسلامي تاريخ: $hijriFormatted آهي.',
          'التاريخ الهجري اليوم هو: $hijriFormatted. (يتغير التاريخ الهجري بعد صلاة المغرب).',
        ),
        badgeText: _t(settings, 'Hijri Calendar', 'ہجری کیلنڈر', 'هجري ڪئلينڊر', 'التقويم الهجري'),
        icon: Icons.nightlight_round,
      );
    }

    // Specific Islamic Events
    for (final event in HijriEventsData.events) {
      final id = event.id.toLowerCase();
      final title = event.titleKey.toLowerCase();
      if (q.contains(id) ||
          q.contains(title) ||
          (id == 'ashura' && (q.contains('عاشورہ') || q.contains('عاشورا') || q.contains('ashura'))) ||
          (id == 'shab_e_barat' && (q.contains('برات') || q.contains('barat') || q.contains('bar\'at'))) ||
          (id == 'shab_e_miraj' && (q.contains('معراج') || q.contains('miraj'))) ||
          (id == 'shab_e_qadr' && (q.contains('قدر') || q.contains('qadr'))) ||
          (id == 'eid_ul_fitr' && (q.contains('عید الفطر') || q.contains('fitr') || q.contains('عيد الفطر'))) ||
          (id == 'eid_ul_adha' && (q.contains('عید الاضحیٰ') || q.contains('adha') || q.contains('قربانی') || q.contains('بقر عید')))) {
        final evTitle = event.getTitle(settings);
        final evDesc = event.getDescription(settings);
        return AssistantResult(
          type: AssistantResultType.hijriEvent,
          title: evTitle,
          subtitle: evDesc,
          conversationalReply: '$evTitle: $evDesc',
          badgeText: '${event.day} Hijri Month ${event.month}',
          icon: event.icon,
        );
      }
    }

    return null;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 6. QURAN, SURAHS & PARAHS (114 Surahs, 30 Parahs, 15-Line & 16-Line Mushaf)
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkQuran(String rawQ, SettingsProvider settings) {
    final q = normalizeQuery(rawQ);
    final hasQuranWord = q.contains('quran') ||
        q.contains('qrn') ||
        q.contains('قرآن') ||
        q.contains('القرآن') ||
        q.contains('mushaf') ||
        q.contains('مصحف');
    final hasSurahWord = q.contains('surah') ||
        q.contains('surat') ||
        q.contains('sura') ||
        q.contains('سورہ') ||
        q.contains('سورة') ||
        q.contains('سورت');
    final hasParahWord = q.contains('parah') ||
        q.contains('para') ||
        q.contains('sipara') ||
        q.contains('siparah') ||
        q.contains('juz') ||
        q.contains('juzz') ||
        q.contains('پارہ') ||
        q.contains('پاره') ||
        q.contains('سیپارہ') ||
        q.contains('سیپاره') ||
        q.contains('جزء');

    final isReadIntent = q.contains('open') ||
        q.contains('read') ||
        q.contains('kholo') ||
        q.contains('parh') ||
        q.contains('پڑھ') ||
        q.contains('کھول') ||
        q.contains('تلاوت') ||
        q.contains('tilawat') ||
        hasQuranWord ||
        hasSurahWord ||
        hasParahWord;

    // 1. Match Parah / Juz by Number (e.g. "parah 30", "juz 1", "پارہ 1", "sipara 30")
    if (hasParahWord) {
      final parahNumMatch = RegExp(r'(?:parah|para|sipara|siparah|juz|juzz|پارہ|پاره|سیپارہ|سیپاره|جزء)\s*(?:no\.?|number|نمبر)?\s*(\d{1,2})').firstMatch(q);
      if (parahNumMatch != null) {
        final pNum = int.tryParse(parahNumMatch.group(1)!);
        if (pNum != null && pNum >= 1 && pNum <= 30) {
          return _buildParahResult(pNum, settings);
        }
      }
    }

    // 2. Match Parah by Name (e.g. "alif lam meem", "amma yatasa", "tabarakallazi", "الم", "سیقول", "عم")
    for (final p in QuranData.parahs) {
      final pEn = p.english.toLowerCase();
      final pUr = normalizeQuery(p.urdu);
      final pAr = normalizeQuery(p.arabic);
      final pSin = normalizeQuery(p.sindhi);

      bool match = false;
      if (hasParahWord && (q.contains(pEn) || q.contains(pUr) || q.contains(pAr) || q.contains(pSin))) {
        match = true;
      } else if (p.number == 1 && (q.contains('alif lam meem') || (isReadIntent && q.contains('الم')))) {
        match = true;
      } else if (p.number == 29 && (q.contains('tabarakallazi') || q.contains('تبارک الذی') || q.contains('تبارك الذي'))) {
        match = true;
      } else if (p.number == 30 && (q.contains('amma yatasa') || q.contains('juz amma') || q.contains('عم يتساءلون') || q.contains('پارہ عم'))) {
        match = true;
      }

      if (match) {
        return _buildParahResult(p.number, settings);
      }
    }

    // 3. Match Surah by Number (e.g. "surah 36", "surah no 1", "36th surah", "سورہ 36", "سورت 36")
    if (hasSurahWord) {
      final surahNumMatch = RegExp(r'(?:surah|surat|sura|سورہ|سورة|سورت)\s*(?:no\.?|number|نمبر)?\s*(\d{1,3})').firstMatch(q);
      if (surahNumMatch != null) {
        final num = int.tryParse(surahNumMatch.group(1)!);
        if (num != null && num >= 1 && num <= 114) {
          final s = QuranData.surahs[num - 1];
          return _buildSurahResult(s, settings);
        }
      }
    }

    // 4. Match Surah by Name or Aliases across all 114 Surahs
    for (final s in QuranData.surahs) {
      final sEn = s.english.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final sUr = normalizeQuery(s.urdu);
      final sAr = normalizeQuery(s.arabic);
      final sArOnly = normalizeQuery(s.arabicOnly);
      final sSin = normalizeQuery(s.sindhi);
      final cleanQ = q.replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]'), '');

      bool isMatch = false;
      // Disambiguation for prayer-name surahs (Fajr #89, Asr #103)
      if (s.number == 89 || s.number == 103) {
        if (hasSurahWord && (cleanQ.contains(sEn) || q.contains(sUr) || q.contains(sAr))) {
          isMatch = true;
        }
      } else if (hasSurahWord) {
        if (cleanQ.contains(sEn) ||
            q.contains(sUr) ||
            q.contains(sAr) ||
            q.contains(sArOnly) ||
            q.contains(sSin)) {
          isMatch = true;
        } else {
          final aliases = _getSurahAliases(s.number);
          for (final a in aliases) {
            if (q.contains(a)) {
              isMatch = true;
              break;
            }
          }
        }
      } else if (isReadIntent) {
        final aliases = _getSurahAliases(s.number);
        for (final a in aliases) {
          if (q.contains(a)) {
            isMatch = true;
            break;
          }
        }
      }

      if (isMatch) {
        return _buildSurahResult(s, settings);
      }
    }

    // 5. General Quran reading requests (e.g. "open quran", "read quran", "قرآن پڑھنا ہے", "قرآن کھولیں")
    if (hasQuranWord && (isReadIntent || q.contains('15') || q.contains('16') || q.contains('mushaf') || q.contains('مصحف'))) {
      return AssistantResult(
        type: AssistantResultType.quranSurah,
        title: _t(settings, 
          'Holy Quran (Mushaf)',
          'قرآن مجید (مصحف)',
          'قرآن مجيد (مصحف)',
          'القرآن الكريم (المصحف)',
        ),
        subtitle: _t(settings, 
          'Select 15-Line or 16-Line Mushaf to open',
          'پڑھنے کے لیے 15 سطری یا 16 سطری مصحف کا انتخاب کریں',
          'پڙهڻ لاءِ 15 سٽي يا 16 سٽي مصحف چونڊيو',
          'اختر مصحف 15 سطر أو 16 سطر للمتابعة',
        ),
        conversationalReply: _t(settings, 
          'You can read the Holy Quran in both 15-Line and 16-Line Mushaf editions with auto-resume. Select your preferred edition below:',
          'آپ قرآن مجید 15 سطری اور 16 سطری دونوں مصحف میں پڑھ سکتے ہیں۔ اپنی پسند کا مصحف منتخب کریں:',
          'توهان قرآن مجيد 15 سٽي يا 16 سٽي مصحف ۾ پڙهي سگهو ٿا. پنهنجو پسنديده مصحف چونڊيو:',
          'يمكنك قراءة القرآن الكريم بمصحف 15 سطر أو 16 سطر مع الحفظ التلقائي. اختر الطبعة المفضلة أدناه:',
        ),
        actionLabel: _t(settings, 'Read Quran', 'قرآن پڑھیں', 'قرآن پڙهو', 'قراءة القرآن'),
        targetTabIndex: 4,
        icon: Icons.menu_book_rounded,
      );
    }

    return null;
  }

  AssistantResult _buildSurahResult(Surah s, SettingsProvider settings) {
    final title = '${s.number}. ${s.arabic} (${s.english})';
    final desc = '${s.revelationType == "Makkah" || s.revelationType == "Meccan" ? "Makki Surah" : "Madani Surah"} • Total Ayahs: ${s.totalAyahs}';
    return AssistantResult(
      type: AssistantResultType.quranSurah,
      quranSurahNumber: s.number,
      title: title,
      subtitle: desc,
      conversationalReply: _t(settings, 
        'Surah $title ($desc). Select 15-Line or 16-Line Mushaf to open:',
        'سورۃ $title ($desc)۔ کھولنے کے لیے 15 سطری یا 16 سطری مصحف منتخب کریں:',
        'سورت $title ($desc)۔ کولڻ لاءِ 15 سٽي يا 16 سٽي مصحف چونڊيو:',
        'سورة $title ($desc). اختر مصحف 15 سطر أو 16 سطر للمتابعة:',
      ),
      actionLabel: _t(settings, 'Read Surah', 'سورۃ پڑھیں', 'سورت پڙهو', 'قراءة السورة'),
      targetTabIndex: 4,
      icon: Icons.menu_book_rounded,
    );
  }

  AssistantResult _buildParahResult(int parahNum, SettingsProvider settings) {
    final p = QuranData.parahs[parahNum - 1];
    final parahWord = _t(settings, 'Parah', 'پارہ', 'پارو', 'جزء');
    final nameLocal = _t(settings, p.english, p.urdu, p.sindhi, p.arabic);
    final title = '$parahWord $parahNum: ${p.arabic} ($nameLocal)';
    final subtitle = _t(settings, 
      'Select 15-Line or 16-Line Mushaf to open',
      'پڑھنے کے لیے 15 سطری یا 16 سطری مصحف کا انتخاب کریں',
      'پڙهڻ لاءِ 15 سٽي يا 16 سٽي مصحف چونڊيو',
      'اختر مصحف 15 سطر أو 16 سطر للمتابعة',
    );
    return AssistantResult(
      type: AssistantResultType.quranParah,
      quranParahNumber: parahNum,
      title: title,
      subtitle: subtitle,
      conversationalReply: _t(settings, 
        '$title is ready to read. Select 15-Line or 16-Line Mushaf to open:',
        '$title موجود ہے۔ پڑھنے کے لیے 15 سطری یا 16 سطری مصحف کا انتخاب کریں:',
        '$title موجود آهي. کولڻ لاءِ 15 سٽي يا 16 سٽي مصحف چونڊيو:',
        '$title جاهز للقراءة. اختر مصحف 15 سطر أو 16 سطر للفتح:',
      ),
      actionLabel: _t(settings, 'Read Parah', 'پارہ پڑھیں', 'پارو پڙهو', 'قراءة الجزء'),
      targetTabIndex: 4,
      icon: Icons.menu_book_rounded,
    );
  }

  /// Phonetic and multilingual aliases for common surahs
  List<String> _getSurahAliases(int surahNum) {
    switch (surahNum) {
      case 1:
        return ['fatihah', 'fatiha', 'فاتحہ', 'فاتحة', 'الحمد'];
      case 2:
        return ['baqarah', 'baqara', 'baqra', 'بقرة', 'بقرہ', 'بقره'];
      case 3:
        return ['ali imran', 'aal e imran', 'aal imran', 'ale imran', 'عمران'];
      case 4:
        return ['nisa', 'an nisa', 'نساء', 'النساء'];
      case 5:
        return ['maidah', 'maida', 'مائدة', 'مائده'];
      case 6:
        return ['anam', 'al anam', 'انعام', 'الأنعام'];
      case 7:
        return ['araf', 'al araf', 'اعراف', 'الأعراف'];
      case 8:
        return ['anfal', 'al anfal', 'انفال', 'الأنفال'];
      case 9:
        return ['tawbah', 'tauba', 'taubah', 'توبة', 'توبہ'];
      case 10:
        return ['yunus', 'younus', 'يونس'];
      case 11:
        return ['hud', 'هود'];
      case 12:
        return ['yusuf', 'yousuf', 'يوسف'];
      case 13:
        return ['rad', 'ar rad', 'raad', 'رعد', 'الرعد'];
      case 14:
        return ['ibrahim', 'ibraheem', 'ابراهيم', 'إبراهيم'];
      case 15:
        return ['hijr', 'al hijr', 'حجر', 'الحجر'];
      case 16:
        return ['nahl', 'an nahl', 'نحل', 'النحل'];
      case 17:
        return ['isra', 'israa', 'bani israel', 'بنی اسرائیل', 'الإسراء', 'اسراء'];
      case 18:
        return ['kahf', 'kahaf', 'كهف', 'کہف', 'الكهف'];
      case 19:
        return ['maryam', 'mariam', 'مريم', 'مریم'];
      case 20:
        return ['taha', 'ta ha', 'طه', 'طہ'];
      case 21:
        return ['anbiya', 'al anbiya', 'انبياء', 'الأنبياء'];
      case 22:
        return ['hajj', 'al hajj', 'حج', 'الحج'];
      case 23:
        return ['muminun', 'al muminun', 'mominun', 'مؤمنون', 'مومنون'];
      case 24:
        return ['noor', 'nur', 'an nur', 'نور', 'النور'];
      case 25:
        return ['furqan', 'al furqan', 'فرقان', 'الفرقان'];
      case 26:
        return ['shuara', 'ash shuara', 'شعراء', 'الشعراء'];
      case 27:
        return ['naml', 'an naml', 'نمل', 'النمل'];
      case 28:
        return ['qasas', 'al qasas', 'قصص', 'القصص'];
      case 29:
        return ['ankabut', 'al ankabut', 'عنكبوت', 'العنكبوت'];
      case 30:
        return ['rum', 'ar rum', 'روم', 'الروم'];
      case 31:
        return ['luqman', 'لقمان'];
      case 32:
        return ['sajdah', 'sajda', 'سجدة', 'سجدہ'];
      case 33:
        return ['ahzab', 'al ahzab', 'احزاب', 'الأحزاب'];
      case 34:
        return ['saba', 'سبا', 'سبإ'];
      case 35:
        return ['fatir', 'فاطر'];
      case 36:
        return ['yaseen', 'yasin', 'ya seen', 'ya sin', 'يس', 'یس', 'یسین'];
      case 37:
        return ['saffat', 'as saffat', 'صافات', 'الصافات'];
      case 38:
        return ['sad', 'صاد', 'ص'];
      case 39:
        return ['zumar', 'az zumar', 'زمر', 'الزمر'];
      case 40:
        return ['ghafir', 'غافر'];
      case 41:
        return ['fussilat', 'ha mim sajdah', 'فصلت'];
      case 42:
        return ['shura', 'ash shura', 'شوری', 'الشورى'];
      case 43:
        return ['zukhruf', 'az zukhruf', 'زخرف', 'الزخرف'];
      case 44:
        return ['dukhan', 'ad dukhan', 'دخان', 'الدخان'];
      case 45:
        return ['jathiyah', 'jathiya', 'جاثية', 'الجاثية'];
      case 46:
        return ['ahqaf', 'al ahqaf', 'احقاف', 'الأحقاف'];
      case 47:
        return ['muhammad', 'محمد'];
      case 48:
        return ['fath', 'al fath', 'فتح', 'الفتح'];
      case 49:
        return ['hujurat', 'al hujurat', 'حجرات', 'الحجرات'];
      case 50:
        return ['qaf', 'قاف', 'ق'];
      case 51:
        return ['dhariyat', 'zariyat', 'ذاريات', 'الذاريات'];
      case 52:
        return ['tur', 'at tur', 'طور', 'الطور'];
      case 53:
        return ['najm', 'an najm', 'نجم', 'النجم'];
      case 54:
        return ['qamar', 'al qamar', 'قمر', 'القمر'];
      case 55:
        return ['rahman', 'rehman', 'ar rahman', 'رحمن', 'الرحمن'];
      case 56:
        return ['waqiah', 'waqia', 'waqiyah', 'واقعة', 'الواقعة', 'واقعہ'];
      case 57:
        return ['hadid', 'al hadid', 'حديد', 'الحديد'];
      case 58:
        return ['mujadilah', 'mujadila', 'مجادلة', 'المجادلة'];
      case 59:
        return ['hashr', 'al hashr', 'حشر', 'الحشر'];
      case 60:
        return ['mumtahanah', 'ممتحنة', 'الممتحنة'];
      case 61:
        return ['saff', 'as saff', 'صف', 'الصف'];
      case 62:
        return ['jumuah', 'jummah', 'juma', 'جمعة', 'الجمعة', 'جمعہ', 'جمعو'];
      case 63:
        return ['munafiqun', 'منافقون', 'المنافقون'];
      case 64:
        return ['taghabun', 'تغابن', 'التغابن'];
      case 65:
        return ['talaq', 'طلاق', 'الطلاق'];
      case 66:
        return ['tahrim', 'تحريم', 'التحريم'];
      case 67:
        return ['mulk', 'al mulk', 'tabarak', 'تبارك', 'ملك', 'الملك', 'ملک'];
      case 68:
        return ['qalam', 'al qalam', 'قلم', 'القلم', 'نون'];
      case 69:
        return ['haqqah', 'al haqqah', 'حاقة', 'الحاقة'];
      case 70:
        return ['maarij', 'معارج', 'المعارج'];
      case 71:
        return ['nuh', 'nooh', 'نوح'];
      case 72:
        return ['jinn', 'al jinn', 'جن', 'الجن'];
      case 73:
        return ['muzzammil', 'muzammil', 'مزمل', 'المزمل'];
      case 74:
        return ['muddaththir', 'mudassir', 'muddassir', 'مدثر', 'المدثر'];
      case 75:
        return ['qiyamah', 'qiyama', 'قيامة', 'القيامة', 'قیامت'];
      case 76:
        return ['insan', 'al insan', 'dahr', 'انسان', 'الإنسان', 'دہر'];
      case 77:
        return ['mursalat', 'مرسلات', 'المرسلات'];
      case 78:
        return ['naba', 'an naba', 'نباء', 'النبإ', 'عم'];
      case 79:
        return ['naziat', 'an naziat', 'نازعات', 'النازعات'];
      case 80:
        return ['abasa', 'عبس'];
      case 81:
        return ['takwir', 'takweer', 'تكوير', 'التكوير'];
      case 82:
        return ['infitar', 'انفطار', 'الإنفطار'];
      case 83:
        return ['mutaffifin', 'مطففين', 'المطففين'];
      case 84:
        return ['inshiqaq', 'انشقاق', 'الإنشقاق'];
      case 85:
        return ['buruj', 'burooj', 'بروج', 'البروج'];
      case 86:
        return ['tariq', 'طارق', 'الطارق'];
      case 87:
        return ['ala', 'al ala', 'اعلى', 'الأعلى', 'اعلی'];
      case 88:
        return ['ghashiyah', 'ghashiya', 'غاشية', 'الغاشية'];
      case 89:
        return ['fajr', 'al fajr', 'فجر', 'الفجر'];
      case 90:
        return ['balad', 'al balad', 'بلد', 'البلد'];
      case 91:
        return ['shams', 'ash shams', 'شمس', 'الشمس'];
      case 92:
        return ['layl', 'lail', 'al layl', 'ليل', 'الليل'];
      case 93:
        return ['duha', 'zuha', 'ad duha', 'ضحى', 'الضحى', 'ضحی'];
      case 94:
        return ['inshirah', 'sharh', 'ash sharh', 'شرح', 'الشرح', 'انشراح'];
      case 95:
        return ['tin', 'teen', 'at tin', 'تين', 'التين'];
      case 96:
        return ['alaq', 'al alaq', 'علق', 'العلق'];
      case 97:
        return ['qadr', 'al qadr', 'قدر', 'القدر'];
      case 98:
        return ['bayyinah', 'bayyina', 'بينة', 'البينة'];
      case 99:
        return ['zalzalah', 'zilzal', 'زلزلة', 'الزلزلة', 'زلزال'];
      case 100:
        return ['adiyat', 'عاديات', 'العاديات'];
      case 101:
        return ['qariah', 'قارعة', 'القارعة'];
      case 102:
        return ['takathur', 'تكاثر', 'التكاثر'];
      case 103:
        return ['asr', 'al asr', 'عصر', 'العصر'];
      case 104:
        return ['humazah', 'همزة', 'الهمزة'];
      case 105:
        return ['fil', 'feel', 'فيل', 'الفيل'];
      case 106:
        return ['quraish', 'quraysh', 'قريش', 'قريش'];
      case 107:
        return ['maun', 'ماعون', 'الماعون'];
      case 108:
        return ['kawthar', 'kausar', 'كوثر', 'الكوثر'];
      case 109:
        return ['kafirun', 'kafiroon', 'كافرون', 'الكافرون'];
      case 110:
        return ['nasr', 'نصر', 'النصر'];
      case 111:
        return ['masad', 'lahab', 'مسد', 'المسد', 'لهب'];
      case 112:
        return ['ikhlas', 'اخلاص', 'الإخلاص', 'قل هو الله'];
      case 113:
        return ['falaq', 'falak', 'فلق', 'الفلق'];
      case 114:
        return ['nas', 'naas', 'ناس', 'الناس'];
      default:
        return [];
    }
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 7. COUNTDOWN / NEXT PRAYER / IFTAR REMAINING
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkCountdown(String q, SettingsProvider settings, DateTime date) {
    final isCountdownQuery = q.contains('remaining') ||
        q.contains('left') ||
        q.contains('next') ||
        q.contains('اگلی نماز') ||
        q.contains('کتنا وقت') ||
        q.contains('باقی') ||
        q.contains('كم باقي') ||
        q.contains('kitna time') ||
        q.contains('kab hoga') ||
        (q.contains('kab hai') && (q.contains('iftar') || q.contains('sehri')));

    if (!isCountdownQuery) return null;

    final sukkurTiming = TimingsData.instance.sukkurTimingFor(date);
    if (sukkurTiming == null) return null;

    final now = DateTime.now();

    // Specific iftar remaining
    if (q.contains('iftar') || q.contains('افطار') || q.contains('maghrib') || q.contains('مغرب')) {
      final iftarTime = _parseTimingString(date, sukkurTiming.maghrib, isPM: true);
      final diff = iftarTime.difference(now);
      if (!diff.isNegative) {
        final hours = diff.inHours;
        final minutes = diff.inMinutes % 60;
        final diffStr = hours > 0 ? '$hours hr $minutes min' : '$minutes minutes';
        return AssistantResult(
          type: AssistantResultType.countdown,
          title: _t(settings, 'Iftar / Maghrib in Sukkur', 'سکھر میں افطار و مغرب', 'سکر ۾ افطاري ۽ مغرب', 'الإفطار والمغرب في سكر'),
          subtitle: 'Today at ${sukkurTiming.maghrib} PM • Remaining: $diffStr',
          conversationalReply: _t(settings, 
            'Today in Sukkur, Iftar / Maghrib is at ${sukkurTiming.maghrib} PM. Remaining time: $diffStr.',
            'آج سکھر کی جنتری کے مطابق افطار و مغرب کا وقت شام ${sukkurTiming.maghrib} بجے ہے۔ افطار میں $diffStr باقی ہیں۔',
            'اڄ سکر ۾ افطاري شام ${sukkurTiming.maghrib} وڳي آهي. باقي وقت: $diffStr.',
            'موعد الإفطار وصلاة المغرب في سكر اليوم الساعة ${sukkurTiming.maghrib} مساءً. الوقت المتبقي: $diffStr.',
          ),
          badgeText: diffStr,
          highlightedPrayer: 'Maghrib / Iftar',
          highlightedTime: '${sukkurTiming.maghrib} PM',
          icon: Icons.timer_rounded,
        );
      }
    }

    // General next prayer (Official 10-entry Sukkur Jantri timings)
    final prayers = [
      {'name': 'Intiha-e-Sehar', 'nameUr': 'انتہائے سحر', 'time': sukkurTiming.subahSadiq, 'isPM': false},
      {'name': 'Fajar', 'nameUr': 'فجر', 'time': sukkurTiming.fajar, 'isPM': false},
      {'name': 'Tulu Aftab (Sunrise)', 'nameUr': 'طلوع آفتاب', 'time': sukkurTiming.tuluAftab, 'isPM': false},
      {'name': 'Ishraq', 'nameUr': 'اشراق', 'time': sukkurTiming.ishraq, 'isPM': false},
      {'name': 'Zawal', 'nameUr': 'زوال آفتاب', 'time': sukkurTiming.zawalAftab, 'isPM': true},
      {'name': 'Zuhar', 'nameUr': 'ظہر', 'time': sukkurTiming.zuhar, 'isPM': true},
      {'name': 'Asr (Hanafi)', 'nameUr': 'عصر حنفی', 'time': sukkurTiming.asrHanafi, 'isPM': true},
      {'name': 'Maghrib (Iftar)', 'nameUr': 'مغرب و افطار', 'time': sukkurTiming.maghrib, 'isPM': true},
      {'name': 'Isha', 'nameUr': 'عشاء', 'time': sukkurTiming.isha, 'isPM': true},
    ];

    for (final p in prayers) {
      final pTime = _parseTimingString(date, p['time'] as String, isPM: p['isPM'] as bool);
      if (pTime.isAfter(now)) {
        final diff = pTime.difference(now);
        final hours = diff.inHours;
        final minutes = diff.inMinutes % 60;
        final diffStr = hours > 0 ? '$hours hr $minutes min' : '$minutes min';
        final isNonPrayer = isNonPrayerTiming(p['name'] as String);
        final title = isNonPrayer
            ? _t(settings, 'Next: ${p['name']}', 'اگلا وقت: ${p['nameUr']}', 'ايندڙ: ${p['nameUr']}', 'التالي: ${p['name']}')
            : _t(settings, 'Next Prayer: ${p['name']}', 'اگلی نماز: ${p['nameUr']}', 'ايندڙ نماز: ${p['nameUr']}', 'الصلاة القادمة: ${p['name']}');
        final reply = isNonPrayer
            ? _t(settings,
                'The next timing in Sukkur is ${p['name']} at ${p['time']} ${p['isPM'] == true ? "PM" : "AM"}. Time remaining: $diffStr.',
                'سکھر میں اگلا وقت ${p['nameUr']} کا ہے جو ${p['time']} بجے ہوگا۔ باقی وقت: $diffStr ہے۔',
                'سکر ۾ ايندڙ وقت ${p['nameUr']} جو آهي جيڪو ${p['time']} تي ٿيندو. باقي وقت: $diffStr.',
                'الوقت القادم في سكر هو ${p['name']} في تمام الساعة ${p['time']}. الوقت المتبقي: $diffStr.',
              )
            : _t(settings, 
                'The next prayer in Sukkur is ${p['name']} at ${p['time']} ${p['isPM'] == true ? "PM" : "AM"}. Time remaining: $diffStr.',
                'سکھر میں اگلی نماز ${p['nameUr']} ہے جو ${p['time']} بجے شروع ہوگی۔ باقی وقت: $diffStr ہے۔',
                'سکر ۾ ايندڙ نماز جو وقت ${p['time']} آهي. باقي وقت: $diffStr.',
                'الصلاة القادمة في سكر هي ${p['name']} في تمام الساعة ${p['time']}. الوقت المتبقي: $diffStr.',
              );
        return AssistantResult(
          type: AssistantResultType.countdown,
          title: title,
          subtitle: 'At ${p['time']} ${p['isPM'] == true ? "PM" : "AM"} • Remaining: $diffStr',
          conversationalReply: reply,
          badgeText: diffStr,
          highlightedPrayer: p['name'] as String,
          highlightedTime: '${p['time']} ${p['isPM'] == true ? "PM" : "AM"}',
          icon: Icons.hourglass_top_rounded,
        );
      }
    }

    return null;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 8. WORLD CITIES LOOKUP (Instant lookup without scanning 235k rows)
  // ───────────────────────────────────────────────────────────────────────────
  Future<AssistantResult?> _checkWorldCity(String q, SettingsProvider settings, DateTime date) async {
    if (q.contains('sukkur') || q.contains('سکھر') || q.contains('سکر') || q.contains('سكر')) {
      return null;
    }

    // 1. Instant check against quickCities map
    for (final entry in _quickCities.entries) {
      if (q.contains(entry.key)) {
        final lat = entry.value[0] as double;
        final lng = entry.value[1] as double;
        final cityName = entry.value[2] as String;
        final countryName = entry.value[3] as String;

        final timings = _calculateCoordsTimings(lat, lng, date);
        if (timings != null) {
          final rawTarget = _detectPrayerFromQuery(q);
          // World cities use standard 6 calculated timings (no Sukkur +6/+5 offsets)
          final prayerTarget = rawTarget == 'sehri'
              ? 'fajr'
              : (rawTarget == 'zawal' ? 'zuhr' : rawTarget);
          final highlightedTime = prayerTarget != null ? timings[prayerTarget] : null;

          return AssistantResult(
            type: AssistantResultType.worldCity,
            title: '$cityName, $countryName',
            subtitle: 'Astronomical prayer calculation for $cityName',
            conversationalReply: highlightedTime != null
                ? '$cityName me aaj ${prayerTarget!.toUpperCase()} ka waqt $highlightedTime par hai.'
                : '$cityName ($countryName) ke aaj ke auqat-e-namaz darj zail hain:',
            badgeText: 'World Timings',
            highlightedPrayer: prayerTarget,
            highlightedTime: highlightedTime,
            timingsMap: timings,
            icon: Icons.public_rounded,
          );
        }
      }
    }

    // 2. Fallback: only if user explicitly typed short city query
    if (q.split(' ').length <= 2) {
      await CitySearch.instance.load();
      final results = CitySearch.instance.search(q, limit: 1);
      if (results.isNotEmpty) {
        final city = results.first;
        final timings = _calculateCoordsTimings(city.latitude, city.longitude, date);
        if (timings != null) {
          final rawTarget = _detectPrayerFromQuery(q);
          final prayerTarget = rawTarget == 'sehri'
              ? 'fajr'
              : (rawTarget == 'zawal' ? 'zuhr' : rawTarget);
          final highlightedTime = prayerTarget != null ? timings[prayerTarget] : null;

          return AssistantResult(
            type: AssistantResultType.worldCity,
            title: '${city.name}, ${city.countryName}',
            subtitle: 'Astronomical prayer calculation for ${city.name}',
            conversationalReply: highlightedTime != null
                ? _l10n(
                    settings,
                    en: 'In ${city.name}, today\'s ${prayerTarget!.toUpperCase()} prayer time is at $highlightedTime.',
                    ur: '${city.name} میں آج ${prayerTarget.toUpperCase()} کا وقت $highlightedTime پر ہے۔',
                    sd: '${city.name} ۾ اڄ ${prayerTarget.toUpperCase()} جو وقت $highlightedTime تي آهي.',
                    ar: 'في ${city.name}، موعد صلاة ${prayerTarget.toUpperCase()} اليوم في تمام $highlightedTime.',
                    bn: '${city.name} এ আজকের ${prayerTarget.toUpperCase()} নামাজের সময় $highlightedTime এ।',
                    id: 'Di ${city.name}, jadwal salat ${prayerTarget.toUpperCase()} hari ini adalah pukul $highlightedTime.',
                    tr: '${city.name} için bugünkü ${prayerTarget.toUpperCase()} namaz vakti $highlightedTime.',
                    fr: 'À ${city.name}, l\'heure de prière du ${prayerTarget.toUpperCase()} aujourd\'hui est à $highlightedTime.',
                    hi: '${city.name} में आज ${prayerTarget.toUpperCase()} का समय $highlightedTime पर है।',
                    fa: 'در ${city.name}، وقت نماز ${prayerTarget.toUpperCase()} امروز ساعت $highlightedTime است.',
                    roman: '${city.name} me aaj ${prayerTarget.toUpperCase()} ka waqt $highlightedTime par hai.',
                  )
                : _l10n(
                    settings,
                    en: 'Here are today\'s calculated prayer timings for ${city.name}:',
                    ur: '${city.name} کے آج کے اوقاتِ نماز درج ذیل ہیں:',
                    sd: '${city.name} جا اڄوڪا نماز جا وقت هيٺ ڏنل آهن:',
                    ar: 'إليك مواقيت الصلاة المحسوبة لليوم في ${city.name}:',
                    bn: '${city.name} এর আজকের নামাজের সময়সূচি:',
                    id: 'Berikut jadwal salat hari ini untuk ${city.name}:',
                    tr: '${city.name} için bugünün namaz vakitleri:',
                    fr: 'Voici les horaires de prière d\'aujourd\'hui pour ${city.name} :',
                    hi: '${city.name} के आज के नमाज़ के समय:',
                    fa: 'اوقات محاسبه‌شده نماز امروز برای ${city.name}:',
                    roman: '${city.name} ke aaj ke auqat-e-namaz darj zail hain:',
                  ),
            badgeText: 'World Timings',
            highlightedPrayer: prayerTarget,
            highlightedTime: highlightedTime,
            timingsMap: timings,
            icon: Icons.public_rounded,
          );
        }
      }
    }

    return null;
  }

  // ───────────────────────────────────────────────────────────────────────────
  // 9. SUKKUR PRAYER TIMINGS DIRECTLY FROM SUKKUR JANTRI
  // ───────────────────────────────────────────────────────────────────────────
  AssistantResult? _checkSukkurJantri(String q, SettingsProvider settings, DateTime date) {
    // CRITICAL: If user asked about a mosque, jamaat, or "in which", NEVER return the Sukkur Jantri!
    if (q.contains('masjid') ||
        q.contains('masajid') ||
        q.contains('masjiden') ||
        q.contains('jamat') ||
        q.contains('jamaat') ||
        q.contains('jammat') ||
        q.contains('which')) {
      return null;
    }

    final prayerTarget = _detectPrayerFromQuery(q);
    final isExplicitSukkur = q.contains('sukkur') || q.contains('سکھر') || q.contains('سکر') || q.contains('سكر');
    final isGeneralTimingQuery = q.contains('namaz') || q.contains('نماز') || q.contains('time') || q.contains('timing') || q.contains('jantri') || q.contains('جنتری') || q.contains('waqt') || q.contains('وقت');

    if (prayerTarget == null && !isExplicitSukkur && !isGeneralTimingQuery) {
      return null;
    }

    final sukkurTiming = TimingsData.instance.sukkurTimingFor(date);
    if (sukkurTiming == null) return null;

    final jantriMap = {
      'Intiha-e-Sehar': sukkurTiming.subahSadiq,
      'Fajar': sukkurTiming.fajar,
      'Tulu Aftab (Sunrise)': sukkurTiming.tuluAftab,
      'Ishraq': sukkurTiming.ishraq,
      'Zawal': sukkurTiming.zawalAftab,
      'Zuhar': sukkurTiming.zuhar,
      'Misl-e-Awwal': sukkurTiming.mislEAwwal,
      'Asr (Hanafi)': sukkurTiming.asrHanafi,
      'Maghrib (Iftar)': sukkurTiming.maghrib,
      'Isha': sukkurTiming.isha,
    };

    String? highlightedTime;
    String? prayerNameDisplay;

    if (prayerTarget != null) {
      switch (prayerTarget) {
        case 'sehri':
          highlightedTime = '${sukkurTiming.subahSadiq} AM';
          prayerNameDisplay = 'Intiha-e-Sehar (Subah Sadiq)';
          break;
        case 'fajr':
          highlightedTime = '${sukkurTiming.fajar} AM';
          prayerNameDisplay = 'Fajar';
          break;
        case 'sunrise':
          highlightedTime = '${sukkurTiming.tuluAftab} AM';
          prayerNameDisplay = 'Tulu Aftab (Sunrise)';
          break;
        case 'ishraq':
          highlightedTime = '${sukkurTiming.ishraq} AM';
          prayerNameDisplay = 'Ishraq';
          break;
        case 'zawal':
          highlightedTime = '${sukkurTiming.zawalAftab} PM';
          prayerNameDisplay = 'Zawal';
          break;
        case 'zuhr':
          highlightedTime = '${sukkurTiming.zuhar} PM';
          prayerNameDisplay = 'Zuhar';
          break;
        case 'asr':
          highlightedTime = '${sukkurTiming.asrHanafi} PM';
          prayerNameDisplay = 'Asr (Hanafi)';
          break;
        case 'maghrib':
          highlightedTime = '${sukkurTiming.maghrib} PM';
          prayerNameDisplay = 'Maghrib / Iftar';
          break;
        case 'isha':
          highlightedTime = '${sukkurTiming.isha} PM';
          prayerNameDisplay = 'Isha';
          break;
      }
    }

    final dateFormatted = DateFormat('dd MMMM yyyy').format(date);

    final reply = highlightedTime != null
        ? _l10n(
            settings,
            en: 'According to today\'s Sukkur Jantri, $prayerNameDisplay time is at $highlightedTime.',
            ur: 'آج سکھر جنتری کے مطابق $prayerNameDisplay کا وقت $highlightedTime پر ہے۔',
            sd: 'اڄوڪي سکر جنتري موجب $prayerNameDisplay جو وقت $highlightedTime تي آهي.',
            ar: 'وفقاً لتقويم سكر اليوم، فإن موعد $prayerNameDisplay هو $highlightedTime.',
            bn: 'আজকের সুক্কুর জান্ত্রী অনুযায়ী, $prayerNameDisplay এর সময় $highlightedTime এ।',
            id: 'Menurut Jadwal Sukkur Jantri hari ini, waktu $prayerNameDisplay adalah $highlightedTime.',
            tr: 'Bugünkü Sukkur Takvimine göre, $prayerNameDisplay vakti $highlightedTime.',
            fr: 'Selon le calendrier de Sukkur d\'aujourd\'hui, l\'heure de $prayerNameDisplay est à $highlightedTime.',
            hi: 'आज की सुक्कुर जंत्री के अनुसार, $prayerNameDisplay का समय $highlightedTime पर है।',
            fa: 'طبق تقویم امروز سکر، زمان $prayerNameDisplay ساعت $highlightedTime است.',
            roman: 'Aaj Sukkur Jantri ke mutabiq $prayerNameDisplay ka waqt $highlightedTime par hai.',
          )
        : _l10n(
            settings,
            en: 'Here are all official Sukkur Jantri prayer timings for today ($dateFormatted):',
            ur: 'آج ($dateFormatted) کے لیے سکھر جنتری کے تمام اوقاتِ نماز درج ذیل ہیں:',
            sd: 'اڄ ($dateFormatted) لاءِ سکر جنتري جا سمورا نماز جا وقت هيٺ ڏنل آهن:',
            ar: 'إليك جميع مواقيت الصلاة لليوم ($dateFormatted) حسب تقويم سكر:',
            bn: 'আজকের ($dateFormatted) জন্য সুক্কুর জান্ত্রীর সকল নামাজের সময়সূচি:',
            id: 'Berikut semua jadwal salat resmi Sukkur Jantri untuk hari ini ($dateFormatted):',
            tr: 'Bugün ($dateFormatted) için resmi Sukkur Takvimi namaz vakitleri:',
            fr: 'Voici tous les horaires officiels de prière de Sukkur pour aujourd\'hui ($dateFormatted) :',
            hi: 'आज ($dateFormatted) के लिए आधिकारिक सुक्कुर जंत्री के सभी नमाज़ के समय:',
            fa: 'تمام اوقات رسمی نماز امروز ($dateFormatted) بر اساس تقویم سکر:',
            roman: 'Aaj ($dateFormatted) ke liye official Sukkur Jantri ke tamaam auqat darj zail hain:',
          );

    return AssistantResult(
      type: AssistantResultType.sukkurJantri,
      title: prayerTarget != null ? 'Sukkur $prayerNameDisplay Time' : 'Sukkur Salah Jantri Timings',
      subtitle: 'Official Sukkur Jantri for $dateFormatted',
      conversationalReply: reply,
      badgeText: 'Official Sukkur Jantri',
      highlightedPrayer: prayerTarget?.toUpperCase(),
      highlightedTime: highlightedTime,
      timingsMap: jantriMap,
      dayTiming: sukkurTiming,
      icon: Icons.calendar_today_rounded,
    );
  }

  // ───────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ───────────────────────────────────────────────────────────────────────────
  // ───────────────────────────────────────────────────────────────────────────
  // WRONG / INCORRECT TIMING REPORT -> contact the developer
  // ───────────────────────────────────────────────────────────────────────────
  static const String developerWhatsApp = '+92 331 7127861';
  static const String developerEmail = 'mmsafiullah@yahoo.com';

  static const List<String> _wrongWords = [
    'wrong', 'incorrect', 'galat', 'ghalat', 'ghalt', 'mistake', 'error',
    'not correct', 'not right', 'sahi nahi', 'sahi nhi', 'theek nahi',
    'thik nahi', 'correct karo', 'sahi karo', 'theek karo', 'thik karo',
    'how to correct', 'how to fix', 'how to report', 'report', 'fix',
    'غلط', 'درست نہیں', 'صحیح نہیں', 'ٺيڪ ناهي', 'ٺيڪ ڪر', 'خطا', 'درست کر',
    'صحیح کر', 'خاطئ', 'خطا', 'غیر صحیح', 'غير صحيح', 'نادرست', 'اشتباه',
    'ভুল', 'गलत', 'yanlış', 'yanlis', 'faux', 'erron', 'salah waktu',
    'waktu salah', 'keliru',
  ];

  static const List<String> _timingWords = [
    'time', 'timing', 'waqt', 'wakt', 'jamat', 'jamaat', 'jama at', 'jammat',
    'namaz', 'prayer', 'azan', 'adhan', 'azaan',
    'وقت', 'اوقات', 'جماعت', 'نماز', 'ٽائيم', 'ٽائم', 'ٽائيمنگ', 'صلاة',
    'مواقيت', 'جماعة', 'زمان', 'সময়', 'জামাত', 'समय', 'जमात', 'vakit',
    'cemaat', 'heure', 'horaire', 'waktu', 'jamaah',
  ];

  bool _queryHasAny(String q, List<String> words) {
    for (final w in words) {
      if (RegExp(r'^[a-z ]+$').hasMatch(w)) {
        if (RegExp('(^|[^a-z])${RegExp.escape(w)}').hasMatch(q)) return true;
      } else if (q.contains(w)) {
        return true;
      }
    }
    return false;
  }

  /// Detects "wrong / incorrect timing" reports, with or without a masjid
  /// name, and replies with the developer's contact details plus the time
  /// currently shown in the app so the user can quote what they saw.
  AssistantResult? _checkWrongTimingReport(String q, SettingsProvider settings) {
    if (!_queryHasAny(q, _wrongWords)) return null;
    final prayer = _detectPrayerFromQuery(q);
    if (!_queryHasAny(q, _timingWords) && prayer == null) return null;

    const prayerLabels = {
      'sehri': 'Intiha-e-Sehar',
      'fajr': 'Fajr',
      'sunrise': 'Sunrise',
      'ishraq': 'Ishraq',
      'zawal': 'Zawal',
      'zuhr': 'Zuhr',
      'asr': 'Asr',
      'maghrib': 'Maghrib',
      'isha': 'Isha',
      'jummah': 'Jummah',
      'tahajjud': 'Tahajjud',
    };

    final mosque = _checkMosque(q, settings);
    final masjid = mosque?.singleMasjid;
    final timing = mosque?.singleMasjidTiming;

    final contact = _l10n(settings,
      en: 'WhatsApp: $developerWhatsApp\nEmail: $developerEmail',
      ur: 'واٹس ایپ: $developerWhatsApp\nای میل: $developerEmail',
      sd: 'واٽس ايپ: $developerWhatsApp\nاي ميل: $developerEmail',
      ar: 'واتساب: $developerWhatsApp\nالبريد: $developerEmail',
      bn: 'হোয়াটসঅ্যাপ: $developerWhatsApp\nইমেইল: $developerEmail',
      id: 'WhatsApp: $developerWhatsApp\nEmail: $developerEmail',
      tr: 'WhatsApp: $developerWhatsApp\nE-posta: $developerEmail',
      fr: 'WhatsApp : $developerWhatsApp\nE-mail : $developerEmail',
      hi: 'व्हाट्सऐप: $developerWhatsApp\nईमेल: $developerEmail',
      fa: 'واتساپ: $developerWhatsApp\nایمیل: $developerEmail',
      roman: 'WhatsApp: $developerWhatsApp\nEmail: $developerEmail',
    );

    // Time currently shown in the app (for the masjid + prayer asked about).
    String shown = '';
    String masjidName = '';
    if (masjid != null && timing != null) {
      masjidName = masjid.localizedNames[settings.language] ?? masjid.nameKey;
      if (prayer != null) {
        final v = _getMasjidTimingValue(timing, prayer);
        if (v.isNotEmpty) {
          shown = '$masjidName - ${prayerLabels[prayer] ?? prayer}: $v';
        }
      }
      if (shown.isEmpty) {
        shown = '$masjidName - Fajr: ${timing.fajr}, Zuhr: ${timing.zuhar}, '
            'Asr: ${timing.asar}, Maghrib: ${timing.maghrib}, Isha: ${timing.isha}';
      }
    }

    final shownBlock = shown.isEmpty
        ? ''
        : '\n\n${_l10n(settings,
            en: 'Time currently shown in the app:',
            ur: 'ایپ میں اس وقت دکھایا جا رہا وقت:',
            sd: 'ايپ ۾ هن وقت ڏيکاريل وقت:',
            ar: 'الوقت المعروض حالياً في التطبيق:',
            bn: 'অ্যাপে বর্তমানে দেখানো সময়:',
            id: 'Waktu yang saat ini ditampilkan di aplikasi:',
            tr: 'Uygulamada şu anda gösterilen vakit:',
            fr: 'Heure actuellement affichée dans l\'application :',
            hi: 'ऐप में अभी दिखाया गया समय:',
            fa: 'زمان نمایش داده‌شده در برنامه:',
          )}\n$shown';

    final intro = _l10n(settings,
      en: 'To change or correct wrong Jama\'at timings:\n\n'
          '1. Ask the PIN of your masjid from the developer:\n'
          '   • WhatsApp / Phone: $developerWhatsApp\n'
          '   • Email: $developerEmail\n\n'
          '2. When you open your masjid card in the Jama\'at tab, scroll down to "Masjid Committee Login".\n\n'
          '3. Enter your PIN here, and you can easily change and update your masjid\'s Jama\'at timings.\n\n'
          'You can also directly report the correct timings to the developer to update it for you.',
      ur: 'مسجد کے غلط اوقاتِ جماعت درست یا تبدیل کرنے کا طریقہ:\n\n'
          '1. سب سے پہلے ڈویلپر سے اپنی مسجد کا پن (PIN) کوڈ حاصل کریں:\n'
          '   • واٹس ایپ / فون: $developerWhatsApp\n'
          '   • ای میل: $developerEmail\n\n'
          '2. جماعت ٹیب میں جب آپ اپنی مسجد کا کارڈ کھولیں گے تو نیچے "مسجد کمیٹی لاگ ان" (Masjid Committee Login) پر جائیں۔\n\n'
          '3. یہاں پن (PIN) کوڈ درج کریں، اور آپ اپنی مسجد کے اوقاتِ جماعت خود تبدیل کر سکتے ہیں۔\n\n'
          'یا آپ درست اوقات ڈویلپر کو بھیج کر بھی اپڈیٹ کروا سکتے ہیں۔',
      sd: 'مسجد جا غلط باجماعت وقت درست يا تبديل ڪرڻ جو طريقو:\n\n'
          '1. سڀ کان اڳ ڊولپر کان پنهنجي مسجد جو پن (PIN) ڪوڊ حاصل ڪريو:\n'
          '   • واٽس ايپ / فون: $developerWhatsApp\n'
          '   • اي ميل: $developerEmail\n\n'
          '2. جماعت ٽيب ۾ جڏهن اوهان پنهنجي مسجد کوليندا ته هيٺ "مسجد ڪميٽي لاگ ان" (Masjid Committee Login) ۾ وڃو.\n\n'
          '3. هتي پن داخل ڪريو، ۽ اوهان پنهنجي مسجد جا جماعتي وقت تبديل ڪري سگهو ٿا.',
      ar: 'لتصحيح أو تغيير مواقيت صلاة الجماعة الخاطئة:\n\n'
          '1. اطلب الرمز السري (PIN) الخاص بمسجدك من المطوّر:\n'
          '   • واتساب / هاتف: $developerWhatsApp\n'
          '   • البريد الإلكتروني: $developerEmail\n\n'
          '2. عند فتح بطاقة المسجد في تبويب الجماعة، انزل للأسفل إلى "دخول لجنة المسجد" (Masjid Committee Login).\n\n'
          '3. أدخل الرمز السري هنا، ويمكنك تعديل مواقيت الجماعة مباشرة.',
      bn: 'মসজিদের ভুল জামাতের সময় সংশোধন বা পরিবর্তন করার নিয়ম:\n\n'
          '১. ডেভেলপারের কাছ থেকে আপনার মসজিদের পিন (PIN) কোড চেয়ে নিন:\n'
          '   • হোয়াটসঅ্যাপ / ফোন: $developerWhatsApp\n'
          '   • ইমেইল: $developerEmail\n\n'
          '২. জামাত ট্যাবে আপনার মসজিদের কার্ড খুললে নিচে "Masjid Committee Login"-এ যান।\n\n'
          '৩. এখানে পিন প্রবেশ করান, এবং আপনি আপনার মসজিদের জামাতের সময় পরিবর্তন করতে পারবেন।',
      id: 'Untuk mengoreksi atau mengubah jadwal jamaah yang salah:\n\n'
          '1. Minta kode PIN masjid Anda dari pengembang:\n'
          '   • WhatsApp / Telepon: $developerWhatsApp\n'
          '   • Email: $developerEmail\n\n'
          '2. Buka kartu masjid di tab Jamaah, gulir ke bawah ke "Masjid Committee Login".\n\n'
          '3. Masukkan PIN di sini, dan Anda dapat mengubah jadwal sholat jamaah masjid Anda.',
      tr: 'Yanlış cemaat vaktini düzeltmek veya değiştirmek için:\n\n'
          '1. Geliştiriciden caminizin PIN kodunu isteyin:\n'
          '   • WhatsApp / Telefon: $developerWhatsApp\n'
          '   • E-posta: $developerEmail\n\n'
          '2. Cemaat sekmesinde cami kartını açtığınızda alttaki "Masjid Committee Login" bölümüne gidin.\n\n'
          '3. PIN kodunu buraya girin ve caminizin cemaat vakitlerini kolayca değiştirin.',
      fr: 'Pour corriger ou modifier les horaires de Jama\'at erronés d\'une mosquée :\n\n'
          '1. Demandez le code PIN de votre mosquée au développeur :\n'
          '   • WhatsApp / Téléphone : $developerWhatsApp\n'
          '   • E-mail : $developerEmail\n\n'
          '2. Ouvrez la fiche de votre mosquée dans l\'onglet Jama\'at et descendez jusqu\'à "Masjid Committee Login".\n\n'
          '3. Entrez votre PIN ici, et vous pourrez modifier les horaires de prière de votre mosquée.',
      hi: 'मस्जिद की जमात का गलत समय बदलने या सुधारने के लिए:\n\n'
          '1. डेवलपर से अपनी मस्जिद का पिन (PIN) प्राप्त करें:\n'
          '   • व्हाट्सएप / फ़ोन: $developerWhatsApp\n'
          '   • ईमेल: $developerEmail\n\n'
          '2. जमात टैब में मस्जिद कार्ड खोलने पर नीचे "Masjid Committee Login" पर जाएं।\n\n'
          '3. यहाँ पिन दर्ज करें, और आप अपनी मस्जिद की जमात का समय बदल सकते हैं।',
      fa: 'برای تغییر یا تصحیح اوقات نادرست جماعت مسجد:\n\n'
          '1. پین‌کد (PIN) مسجد خود را از توسعه‌دهنده دریافت فرمایید:\n'
          '   • واتساپ / تلفن: $developerWhatsApp\n'
          '   • ایمیل: $developerEmail\n\n'
          '2. در برگه جماعت، کارت مسجد را باز کرده و در پایین به بخش "Masjid Committee Login" بروید.\n\n'
          '3. پین‌کد را اینجا وارد کنید و اوقات جماعت مسجد را تغییر دهید.',
      roman: 'Masjid ke galat auqat-e-jamat durust ya tabdeel karne ka tareeqa:\n\n'
          '1. Sab se pehle developer se apni masjid ka PIN hasil karein:\n'
          '   • WhatsApp / Phone: $developerWhatsApp\n'
          '   • Email: $developerEmail\n\n'
          '2. Jamaat tab mein jab aap apni masjid ka card kholein to neeche "Masjid Committee Login" par jayein.\n\n'
          '3. Yahan PIN code darj karein, aur aap apni masjid ke jamat timings tabdeel kar sakte hain.\n\n'
          'Aap seedha developer ko durust auqat bhej kar bhi update karwa sakte hain.',
    );

    final title = _l10n(settings,
      en: 'Report a Wrong Timing',
      ur: 'غلط وقت کی رپورٹ',
      sd: 'غلط وقت جي رپورٽ',
      ar: 'الإبلاغ عن وقت خاطئ',
      bn: 'ভুল সময়ের রিপোর্ট',
      id: 'Laporkan Waktu yang Salah',
      tr: 'Yanlış Vakti Bildir',
      fr: 'Signaler une heure erronée',
      hi: 'गलत समय की रिपोर्ट',
      fa: 'گزارش زمان نادرست',
      roman: 'Galat Waqt Ki Report',
    );

    return AssistantResult(
      type: AssistantResultType.appFeatureGuide,
      title: title,
      subtitle: masjidName.isNotEmpty ? masjidName : developerEmail,
      conversationalReply: '$intro\n\n$contact$shownBlock',
      icon: Icons.report_problem_rounded,
    );
  }

  String? _detectPrayerFromQuery(String q) {
    for (final entry in _prayerKeywords.entries) {
      for (final keyword in entry.value) {
        if (q.contains(keyword)) {
          return entry.key;
        }
      }
    }
    return null;
  }

  String _getMasjidTimingValue(JamaatTiming t, String prayer) {
    switch (prayer) {
      case 'sehri':
      case 'fajr':
        return t.fajr;
      case 'zawal':
      case 'zuhr':
        return t.zuhar;
      case 'asr':
        return t.asar;
      case 'maghrib':
        return t.maghrib;
      case 'isha':
        return t.isha;
      case 'jummah':
        return t.jummah;
      default:
        return '';
    }
  }

  DateTime _parseTimingString(DateTime base, String timeStr, {bool isPM = false}) {
    final parts = timeStr.replaceAll(RegExp(r'[^\d:]'), '').split(':');
    var h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    if (isPM && h < 12) h += 12;
    return DateTime(base.year, base.month, base.day, h, m);
  }

  Map<String, String>? _calculateCoordsTimings(double lat, double lng, DateTime date) {
    final params = CalculationMethod.karachi.getParameters();
    params.madhab = Madhab.hanafi;

    final dateComponents = DateComponents(date.year, date.month, date.day);
    final zoneName = WorldLocation.timezoneNameFor(lat, lng);
    final utcOffset = WorldLocation.utcOffsetFor(zoneName, lng, date);

    try {
      final p = PrayerTimes(
        Coordinates(lat, lng),
        dateComponents,
        params,
        utcOffset: utcOffset,
      );

      String format(DateTime dt) => DateFormat('hh:mm a').format(dt);

      return {
        'fajr': format(p.fajr),
        'sunrise': format(p.sunrise),
        'zuhr': format(p.dhuhr),
        'asr': format(p.asr),
        'maghrib': format(p.maghrib),
        'isha': format(p.isha),
      };
    } catch (_) {
      return null;
    }
  }

  AssistantResult? _checkGreetings(String q, SettingsProvider settings) {
    final trimmed = q.trim();
    final words = trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    // Only treat short standalone greetings as greetings; multi-word questions
    // (especially Roman Urdu sentences containing "hai" = "is", e.g. "jamat ka time galat hai")
    // must fall through to the real intent handlers.
    if (words.length > 4) return null;

    final isSalam = words.length <= 4 &&
        (trimmed.contains('assalam') ||
            trimmed.contains('asalam') ||
            trimmed.contains('salam') ||
            trimmed.contains('سلام') ||
            trimmed.contains('السلام') ||
            trimmed.contains('اسلام') ||
            trimmed.contains('سلآم') ||
            trimmed.contains('selam') ||
            trimmed.contains('salem')) &&
        !trimmed.contains('time') &&
        !trimmed.contains('waqt') &&
        !trimmed.contains('وقت') &&
        !trimmed.contains('namaz') &&
        !trimmed.contains('jamat') &&
        !trimmed.contains('masjid');

    final isHello = !isSalam &&
        words.length <= 2 &&
        (RegExp(r'^(hello|hi|hey|hola|bonjour|salut|hallo|hai|halo)(\s+(there|ai|bot|assistant|bro|friend))?$')
                .hasMatch(trimmed) ||
            trimmed == 'ہیلو' ||
            trimmed == 'ہائے' ||
            trimmed == 'هيلو' ||
            trimmed == 'مرحبا' ||
            trimmed == 'أهلا' ||
            trimmed == 'اهلا' ||
            trimmed == 'درود' ||
            trimmed == 'नमस्ते' ||
            trimmed == 'হ্যালো' ||
            trimmed == 'merhaba');

    if (isSalam) {
      return AssistantResult(
        type: AssistantResultType.help,
        title: _l10n(settings,
          en: 'Walaikum Assalam',
          ur: 'وعلیکم السلام',
          sd: 'وعليڪم السلام',
          ar: 'وعليكم السلام',
          hi: 'वालेकुम अस्सलाम',
          bn: 'ওয়ালাইকুম আসসালাম',
          tr: 'Ve Aleyküm Selam',
          id: 'Wa\'alaikumussalam',
          fr: 'Wa Alaikum Assalam',
          fa: 'وعلیکم السلام',
        ),
        subtitle: _l10n(settings,
          en: 'Sukkur Salah Assistant',
          ur: 'سکھر صلاۃ اسسٹنٹ',
          sd: 'سکر صلاۃ اسسٽنٽ',
          ar: 'مساعد سكر صلاة الذكي',
        ),
        conversationalReply: _l10n(settings,
          en: 'Walaikum Assalam, how can I help you?',
          ur: 'وعلیکم السلام، میں آپ کی کیا مدد کر سکتا ہوں؟',
          sd: 'وعليڪم السلام، مان اوهان جي ڇا مدد ڪري سگهان ٿو؟',
          ar: 'وعليكم السلام، كيف يمكنني مساعدتك؟',
          hi: 'वालेकुम अस्सलाम, मैं आपकी क्या मदद कर सकता हूँ?',
          bn: 'ওয়ালাইকুম আসসালাম, আমি আপনাকে কীভাবে সাহায্য করতে পারি?',
          tr: 'Ve Aleyküm Selam, size nasıl yardımcı olabilirim?',
          id: 'Wa\'alaikumussalam, ada yang bisa saya bantu?',
          fr: 'Wa Alaikum Assalam, comment puis-je vous aider ?',
          fa: 'وعلیکم السلام، چگونه می‌توانم به شما کمک کنم؟',
        ),
        badgeText: 'Greeting',
        icon: Icons.waving_hand_rounded,
      );
    }

    if (isHello) {
      return AssistantResult(
        type: AssistantResultType.help,
        title: _l10n(settings,
          en: 'Hello',
          ur: 'ہیلو',
          sd: 'هيلو',
          ar: 'مرحباً',
          hi: 'नमस्ते',
          bn: 'হ্যালো',
          tr: 'Merhaba',
          id: 'Halo',
          fr: 'Bonjour',
          fa: 'سلام',
        ),
        subtitle: _l10n(settings,
          en: 'Sukkur Salah Assistant',
          ur: 'سکھر صلاۃ اسسٹنٹ',
          sd: 'سکر صلاۃ اسسٽنٽ',
          ar: 'مساعد سكر صلاة الذكي',
        ),
        conversationalReply: _l10n(settings,
          en: 'How can I help you?',
          ur: 'میں آپ کی کیا مدد کر سکتا ہوں؟',
          sd: 'مان اوهان جي ڇا مدد ڪري سگهان ٿو؟',
          ar: 'كيف يمكنني مساعدتك؟',
          hi: 'मैं आपकी क्या मदद कर सकता हूँ?',
          bn: 'আমি আপনাকে কীভাবে সাহায্য করতে পারি?',
          tr: 'Size nasıl yardımcı olabilirim?',
          id: 'Ada yang bisa saya bantu?',
          fr: 'Comment puis-je vous aider ?',
          fa: 'چگونه می‌توانم به شما کمک کنم؟',
        ),
        badgeText: 'Greeting',
        icon: Icons.waving_hand_rounded,
      );
    }

    return null;
  }

  AssistantResult _buildGeneralHelp(SettingsProvider settings, {String? userQuery}) {
    final title = _l10n(
      settings,
      en: 'Sukkur Salah Assistant',
      ur: 'سکھر صلاۃ اسسٹنٹ',
      sd: 'سکر صلاۃ اسسٽنٽ',
      ar: 'مساعد سكر صلاة الذكي',
      hi: 'सुक्कुर सलाह सहायक',
      bn: 'সুক্কুর সালাহ সহকারী',
      tr: 'Sukkur Salah Asistanı',
      id: 'Asisten Sukkur Salah',
      fr: 'Assistant Sukkur Salah',
      fa: 'دستیار هوشمند سکر صلاة',
      roman: 'Sukkur Salah Assistant',
    );

    final subtitle = _l10n(
      settings,
      en: 'Ask about prayer timings, masjids, or app features',
      ur: 'اوقاتِ نماز، مساجد اور ایپ فیچرز کے سوالات',
      sd: 'نماز جا وقت، مسجدون ۽ فيچرز بابت سوال',
      ar: 'اسأل عن مواقيت الصلاة والمساجد وميزات التطبيق',
      hi: 'नमाज़ के समय, मस्जिदों और ऐप फीचर्स के बारे में पूछें',
      bn: 'নামাজের সময়, মসজিদ এবং অ্যাপের বৈশিষ্ট্য সম্পর্কে জিজ্ঞাসা করুন',
      tr: 'Namaz vakitleri, camiler veya uygulama özellikleri hakkında soru sorun',
      id: 'Tanyakan jadwal salat, masjid, atau fitur aplikasi',
      fr: 'Posez des questions sur les horaires de prière, les mosquées ou les fonctionnalités',
      fa: 'درباره اوقات نماز، مساجد یا ویژگی‌های برنامه بپرسید',
      roman: 'Auqat-e-namaz, masajid aur app features ke mutalliq poochein',
    );

    final badge = _l10n(
      settings,
      en: '100% Offline',
      ur: '100% آف لائن',
      sd: '100% آف لائن',
      ar: 'أوفلاين 100%',
      hi: '100% ऑफलाइन',
      bn: '১০০% অফলাইন',
      tr: '%100 Çevrim dışı',
      id: '100% Offline',
      fr: '100% hors-ligne',
      fa: '۱۰۰٪ آفلاین',
      roman: '100% Offline',
    );

    final reply = userQuery != null && userQuery.isNotEmpty
        ? _l10n(
            settings,
            en: 'I couldn\'t understand that. To check mosque Jama\'at schedules or prayer timings in Sukkur, you can ask:\n• "zuhar at 1 pm in which masjid?"\n• "asr jamat at 4:15?"\n• "isha at 7:15 pm?"\n• "100 feet road" or "new goth mosques"',
            ur: 'معذرت، میں آپ کی بات سمجھ نہیں سکا۔ سکھر میں مساجد کی جماعت کے اوقات جاننے کے لیے آپ اس طرح پوچھ سکتے ہیں:\n• "ظہر 1 بجے کس مسجد میں ہے؟"\n• "عصر 4:15 پر جماعت؟"\n• "عشاء 7:15 بجے؟"\n• "100 فٹ روڈ" یا "نیو گوٹھ کی مساجد"',
            sd: 'معاف ڪجو، مان سمجهي نه سگهيس. سکر ۾ مسجدن جي جماعت بابت پڇڻ لاءِ توهان هن طرح پڇي سگهو ٿا:\n• "ظہر 1 وڳي ڪهڙي مسجد ۾ آهي؟"\n• "عصر جي جماعت 4:15 تي؟"\n• "عشاء 7:15 وڳي؟"\n• "100 فوٽ روڊ" يا "نيو گوٺ جون مسجدون"',
            ar: 'عذراً، لم أفهم طلبك. لمعرفة مواقيت صلاة الجماعة في مساجد سكر، يمكنك أن تسأل:\n• "أي مسجد يقيم الظهر في 1:00؟"\n• "جماعة العصر 4:15؟"\n• "العشاء الساعة 7:15؟"\n• "مساجد شارع 100 قدم" أو "نيو جوت"',
            hi: 'माफ़ कीजिए, मैं समझ नहीं सका। सुक्कुर में मस्जिदों की जमाअत के समय जानने के लिए आप पूछ सकते हैं:\n• "ज़ुहर 1 बजे किस मस्जिद में है?"\n• "अस्र 4:15 पर जमाअत?"\n• "इशा 7:15 बजे?"\n• "100 फीट रोड" या "न्यू गोठ की मस्जिदें"',
            bn: 'দুঃখিত, আমি বুঝতে পারিনি। সুক্কুরে মসজিদের জামাতের সময় জানতে আপনি এভাবে প্রশ্ন করতে পারেন:\n• "কোন মসজিদে ১টায় যোহরের জামাত?"\n• "আসর জামাত ৪:১৫?"\n• "এশা ৭:১৫?"\n• "১০০ ফিট রোড" বা "নিউ গোঠের মসজিদ"',
            tr: 'Üzgünüm, anlayamadım. Sukkur\'daki camilerin cemaat vakitlerini öğrenmek için şöyle sorabilirsiniz:\n• "Öğle 13:00\'te hangi camide?"\n• "İkindi cemaati 16:15\'te nerede?"\n• "Yatsı 19:15\'te?"\n• "100 Feet Road camileri"',
            id: 'Maaf, saya tidak mengerti. Untuk mengetahui jadwal salat berjamaah di Sukkur, Anda dapat bertanya:\n• "Masjid mana yang zuhur jam 13:00?"\n• "Jemaah asar jam 16:15?"\n• "Isya jam 19:15?"\n• "Masjid 100 Feet Road"',
            fr: 'Désolé, je n\'ai pas compris. Pour connaître les horaires de prière en congrégation à Sukkur, vous pouvez demander :\n• "Dans quelle mosquée le dhuhr est à 13h00 ?"\n• "Asr en congrégation à 16h15 ?"\n• "Isha à 19h15 ?"\n• "Mosquées de 100 Feet Road"',
            fa: 'متأسفانه متوجه نشدم. برای اطلاع از اوقات نماز جماعت در مساجد سکر می‌توانید بپرسید:\n• "نماز ظهر ساعت ۱ در کدام مسجد است؟"\n• "جماعت عصر ساعت ۴:۱۵؟"\n• "عشاء ساعت ۷:۱۵؟"\n• "مساجد خیابان ۱۰۰ فوت" یا "نیو گوته"',
            roman: 'Maazrat, main aap ki baat samajh nahi saka. Sukkur mein masajid ki jamat ke auqat janne ke liye aap is tarah pooch sakte hain:\n• "zuhar 1 baje kis masjid mein hai?"\n• "asr 4:15 par jamat?"\n• "isha 7:15 baje?"\n• "100 feet road" ya "new goth ki masajid"',
          )
        : _l10n(
            settings,
            en: 'Assalamu Alaikum! I am your Sukkur Salah AI Assistant. You can ask me about:\n1. Mosque Jama\'at prayer timings (e.g. "zuhar at 1 pm", "asr at 4:15")\n2. Mosques in any area (e.g. "100 feet road", "new goth")\n3. Sukkur Jantri, Sehri & Iftar times\n4. App features (Auto-Silent, Widget, Qibla, Tasbeeh)',
            ur: 'السلام علیکم! میں آپ کا سکھر صلاۃ اسمارٹ معاون ہوں۔ آپ مجھ سے:\n1. مساجد کی جماعت کے اوقات (مثلاً "ظہر 1 بجے", "عصر 4:15")\n2. کسی علاقے کی مساجد (مثلاً "100 فٹ روڈ", "نیو گوٹھ")\n3. سکھر جنتری و افطار کے اوقات\n4. ایپ کے فیچرز (Auto-Silent، وزٹ، قبلہ، تسبیح) کے بارے میں پوچھ سکتے ہیں۔',
            sd: 'اسلام عليڪم! مان اوهان جو سکر صلاۃ اي آئي مددگار آهيان. توهان مون کان:\n1. مسجدن جي جماعت جا وقت (مثلاً "ظہر 1 وڳي", "عصر 4:15")\n2. علائقن جون مسجدون (مثلاً "100 فوٽ روڊ", "نيو گوٺ")\n3. سکر جنتري ۽ سحري و افطار جا وقت\n4. ايپ جا فيچرز (آٽو سائلنٽ، وجيٽ، قبلو، تسبيح) بابت پڇي سگهو ٿا.',
            ar: 'السلام عليكم! أنا مساعد سكر صلاة الذكي. يمكنك سؤالي عن:\n1. مواقيت الجماعة في المساجد (مثال: "الظهر الساعة 1", "العصر 4:15")\n2. مساجد المناطق (مثال: "شارع 100 قدم", "نيو جوت")\n3. جدول سكر صلاة والإفطار والسحور\n4. ميزات التطبيق (الوضع الصامت التلقائي، القبلة، المسبحة)',
            hi: 'अस्सलाम वालेकुम! मैं आपका सुक्कुर सलाह एआई सहायक हूँ। आप मुझसे पूछ सकते हैं:\n1. मस्जिदों में जमाअत के समय (जैसे "ज़ुहर 1 बजे", "अस्र 4:15")\n2. किसी इलाके की मस्जिदें (जैसे "100 फीट रोड", "न्यू गोठ")\n3. सुक्कुर जंत्री, सेहरी व इफ्तार के समय\n4. ऐप फीचर्स (ऑटो साइलेंट, विजेट, किबला, तस्बीह)',
            bn: 'আসসালামু আলাইকুম! আমি আপনার সুক্কুর সালাহ এআই সহকারী। আপনি আমাকে জিজ্ঞাসা করতে পারেন:\n১. মসজিদের জামাতের সময় (যেমন: "যোহর ১টায়", "আসর ৪:১৫")\n২. নির্দিষ্ট এলাকার মসজিদ (যেমন: "১০০ ফিট রোড", "নিউ গোঠ")\n৩. সুক্কুর জান্ত্রি, সেহরি ও ইফতারের সময়\n৪. অ্যাপের সুবিধাসমূহ (অটো সাইলেন্ট, কিবলা, তসবিহ)',
            tr: 'Ve Aleyküm Selam! Ben Sukkur Salah Yapay Zeka Asistanınızım. Bana şunları sorabilirsiniz:\n1. Camilerdeki cemaat vakitleri (örn: "Öğle 13:00", "İkindi 16:15")\n2. Bölgelerdeki camiler (örn: "100 Feet Road")\n3. Sukkur İmsakiyesi, sahur ve iftar vakitleri\n4. Uygulama özellikleri (Otomatik Sessiz, Kıble, Tesbih)',
            id: 'Assalamu\'alaikum! Saya Asisten AI Sukkur Salah Anda. Anda dapat bertanya tentang:\n1. Waktu salat berjamaah di masjid (misal: "zuhur jam 13:00", "asar 16:15")\n2. Masjid di area tertentu (misal: "100 Feet Road")\n3. Jantri Sukkur, waktu sahur & buka puasa\n4. Fitur aplikasi (Mode Hening Otomatis, Kiblat, Tasbih)',
            fr: 'Assalamu Alaikum ! Je suis votre assistant IA Sukkur Salah. Vous pouvez me poser des questions sur :\n1. Les horaires de prière en congrégation (ex. "dhuhr à 13h", "asr à 16h15")\n2. Les mosquées par quartier (ex. "100 Feet Road")\n3. Le calendrier de Sukkur, horaires du Sahoor et de l\'Iftar\n4. Les fonctionnalités de l\'application (Mode silencieux, Qibla, Tasbeeh)',
            fa: 'سلام علیکم! من دستیار هوشمند سکر صلاة هستم. شما می‌توانید درباره این موارد سؤال کنید:\n۱. اوقات نماز جماعت مساجد (مثلاً "ظهر ساعت ۱", "عصر ۴:۱۵")\n۲. مساجد مناطق مختلف (مثلاً "خیابان ۱۰۰ فوت")\n۳. جدول اوقات شرعی سکر، سحر و افطار\n۴. امکانات برنامه (حالت سکوت خودکار، قبله، تسبیح)',
            roman: 'Assalamu Alaikum! Main aap ka Sukkur Salah AI Assistant hoon. Aap mujh se pooch sakte hain:\n1. Masajid ki jamat ke auqat (maslan "zuhar 1 baje", "asr 4:15")\n2. Kisi ilaqay ki masajid (maslan "100 feet road", "new goth")\n3. Sukkur Jantri, Sehri aur Iftar ke auqat\n4. App ke features (Auto-Silent, Widget, Qibla, Tasbeeh)',
          );

    return AssistantResult(
      type: AssistantResultType.help,
      title: title,
      subtitle: subtitle,
      conversationalReply: reply,
      badgeText: badge,
      icon: Icons.tips_and_updates_rounded,
    );
  }
}
