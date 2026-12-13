import 'package:hijri/hijri_calendar.dart';
import '../l10n/world_translations.dart';
import 'urdu_strings.dart';

class HijriDateResult {
  final int hDay;
  final int hMonth;
  final int hYear;
  final int lengthOfMonth;

  const HijriDateResult({
    required this.hDay,
    required this.hMonth,
    required this.hYear,
    required this.lengthOfMonth,
  });

  @override
  String toString() => '$hDay/$hMonth/$hYear ($lengthOfMonth days)';
}

class HijriConverter {
  static const _englishMonths = [
    '', 'Muharram', 'Safar', 'Rabi al-Awwal', 'Rabi al-Thani',
    'Jumada al-Awwal', 'Jumada al-Thani', 'Rajab', "Sha'ban",
    'Ramadan', 'Shawwal', "Dhu al-Qi'dah", 'Dhu al-Hijjah',
  ];

  // Official/Standard Pakistan Ruet-e-Hilal month start dates (YYYY-MM-DD).
  // These support dynamic 29 and 30 day months so day 30 is never skipped.
  static final Map<String, DateTime> _defaultMonthStarts = {
    // 1447 AH
    '1447-01': DateTime(2025, 6, 27),
    '1447-02': DateTime(2025, 7, 27),
    '1447-03': DateTime(2025, 8, 26),
    '1447-04': DateTime(2025, 9, 25),
    '1447-05': DateTime(2025, 10, 24),
    '1447-06': DateTime(2025, 11, 23),
    '1447-07': DateTime(2025, 12, 22),
    '1447-08': DateTime(2026, 1, 21),
    '1447-09': DateTime(2026, 2, 19),
    '1447-10': DateTime(2026, 3, 21),
    '1447-11': DateTime(2026, 4, 19),
    '1447-12': DateTime(2026, 5, 19),

    // 1448 AH (Current Year)
    '1448-01': DateTime(2026, 6, 17), // 1 Muharram 1448 (Pakistan: 17 Jun 2026)
    '1448-02': DateTime(2026, 7, 16), // 1 Safar 1448 (29 days)
    '1448-03': DateTime(2026, 8, 15), // 1 Rabi al-Awwal 1448 (30 days in Pakistan)
    '1448-04': DateTime(2026, 9, 14), // 1 Rabi al-Thani 1448 (Starts 14 Sep -> 13 Sep is 30 Rabi al-Awwal)
    '1448-05': DateTime(2026, 10, 14), // 1 Jumada al-Awwal 1448
    '1448-06': DateTime(2026, 11, 13), // 1 Jumada al-Thani 1448
    '1448-07': DateTime(2026, 12, 12), // 1 Rajab 1448
    '1448-08': DateTime(2027, 1, 11),  // 1 Sha'ban 1448
    '1448-09': DateTime(2027, 2, 9),   // 1 Ramadan 1448
    '1448-10': DateTime(2027, 3, 11),  // 1 Shawwal 1448
    '1448-11': DateTime(2027, 4, 10),  // 1 Dhu al-Qi'dah 1448
    '1448-12': DateTime(2027, 5, 9),   // 1 Dhu al-Hijjah 1448

    // 1449 AH
    '1449-01': DateTime(2027, 6, 8),
    '1449-02': DateTime(2027, 7, 7),
    '1449-03': DateTime(2027, 8, 6),
    '1449-04': DateTime(2027, 9, 4),
    '1449-05': DateTime(2027, 10, 4),
    '1449-06': DateTime(2027, 11, 3),
    '1449-07': DateTime(2027, 12, 2),
    '1449-08': DateTime(2028, 1, 1),
    '1449-09': DateTime(2028, 1, 30),
    '1449-10': DateTime(2028, 2, 29),
    '1449-11': DateTime(2028, 3, 29),
    '1449-12': DateTime(2028, 4, 28),
    '1450-01': DateTime(2028, 5, 27),
  };

  // Active month starts map (defaults merged with any online synced updates).
  static final Map<String, DateTime> _activeMonthStarts =
      Map.from(_defaultMonthStarts);
  static List<MapEntry<String, DateTime>>? _sortedCache;
  static int? _lastConvertKey;
  static HijriDateResult? _lastConvertResult;

  /// Applies updated month starts (e.g. from online Ruet-e-Hilal sync).
  static void applyMonthStarts(Map<String, String> newStarts) {
    final keyPattern = RegExp(r'^\d{4}-\d{2}$');
    newStarts.forEach((key, val) {
      try {
        if (!keyPattern.hasMatch(key)) return;
        final parts = key.split('-');
        final m = int.tryParse(parts[1]);
        if (m == null || m < 1 || m > 12) return;
        final parsed = DateTime.tryParse(val);
        if (parsed != null) {
          _activeMonthStarts[key] = DateTime(parsed.year, parsed.month, parsed.day);
        }
      } catch (_) {}
    });
    _sortedCache = null;
    _lastConvertKey = null;
    _lastConvertResult = null;
  }

  /// Converts a Gregorian date into a Hijri date with exact month lengths.
  static HijriDateResult convertDate(DateTime date) {
    final key = date.year * 10000 + date.month * 100 + date.day;
    if (_lastConvertKey == key && _lastConvertResult != null) {
      return _lastConvertResult!;
    }
    final target = DateTime(date.year, date.month, date.day);
    final targetUtc = DateTime.utc(date.year, date.month, date.day);
    final sorted = _sortedCache ??= (_activeMonthStarts.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value)));

    // Check if target is within our table range
    if (sorted.isNotEmpty &&
        !target.isBefore(sorted.first.value) &&
        targetUtc.difference(DateTime.utc(sorted.last.value.year, sorted.last.value.month, sorted.last.value.day)).inDays < 30) {
      int idx = -1;
      for (int i = 0; i < sorted.length; i++) {
        if (!target.isBefore(sorted[i].value)) {
          idx = i;
        } else {
          break;
        }
      }

      if (idx != -1) {
        final cur = sorted[idx];
        final parts = cur.key.split('-');
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (y != null && m != null && m >= 1 && m <= 12) {
          final start = cur.value;
          final startUtc = DateTime.utc(start.year, start.month, start.day);

          int len = 30;
          if (idx + 1 < sorted.length) {
            final nextStart = sorted[idx + 1].value;
            final nextUtc = DateTime.utc(nextStart.year, nextStart.month, nextStart.day);
            len = nextUtc.difference(startUtc).inDays;
          }

          final d = targetUtc.difference(startUtc).inDays + 1;
          if (d >= 1 && d <= 30) {
            final res = HijriDateResult(
              hDay: d,
              hMonth: m,
              hYear: y,
              lengthOfMonth: len,
            );
            _lastConvertKey = key;
            _lastConvertResult = res;
            return res;
          }
        }
      }
    }

    // Fallback to standard HijriCalendar if outside defined table range
    final h = HijriCalendar.fromDate(target);
    final res = HijriDateResult(
      hDay: h.hDay,
      hMonth: h.hMonth,
      hYear: h.hYear,
      lengthOfMonth: h.lengthOfMonth,
    );
    _lastConvertKey = key;
    _lastConvertResult = res;
    return res;
  }

  /// Returns today's Hijri date result.
  /// If [maghribTime] is provided and current time >= Maghrib,
  /// we add 1 extra day because the Islamic day starts at Maghrib.
  static HijriDateResult getTodayResult({
    int adjustment = 0,
    DateTime? maghribTime,
    DateTime? currentTime,
  }) {
    final now = currentTime ?? DateTime.now();
    final extraDay =
        (maghribTime != null && !now.isBefore(maghribTime)) ? 1 : 0;
    final adjusted = DateTime(now.year, now.month, now.day + adjustment + extraDay);
    return convertDate(adjusted);
  }

  /// Returns today's Hijri date formatted as a localized string.
  static String todayHijri({
    int adjustment = 0,
    String language = 'english',
    DateTime? maghribTime,
    DateTime? currentTime,
  }) {
    final result = getTodayResult(
      adjustment: adjustment,
      maghribTime: maghribTime,
      currentTime: currentTime,
    );
    return _format(result, language);
  }

  /// Returns the Hijri date formatted as a localized string for any date.
  static String hijriForDate(
    DateTime date, {
    int adjustment = 0,
    String language = 'english',
  }) {
    final adjusted = DateTime(date.year, date.month, date.day + adjustment);
    return _format(convertDate(adjusted), language);
  }

  static String _format(HijriDateResult h, String language) {
    final isCoreRtl =
        language == 'urdu' || language == 'sindhi' || language == 'arabic';
    if (isCoreRtl) {
      final months = S.getHijriMonths(language);
      final monthName = (h.hMonth >= 1 && h.hMonth < months.length)
          ? months[h.hMonth]
          : (h.hMonth >= 1 && h.hMonth < _englishMonths.length)
              ? _englishMonths[h.hMonth]
              : 'Month ${h.hMonth}';
      return '${S.toArabicNumerals(h.hDay)} $monthName ${S.toArabicNumerals(h.hYear)}';
    }

    // For other languages
    String englishMonth = (h.hMonth >= 1 && h.hMonth < _englishMonths.length)
        ? _englishMonths[h.hMonth]
        : 'Month ${h.hMonth}';
    String translatedMonth = englishMonth;
    if (worldTranslations.containsKey(language)) {
      translatedMonth =
          worldTranslations[language]?[englishMonth] ?? englishMonth;
    }

    if (language == 'persian') {
      return '${S.toArabicNumerals(h.hDay)} $translatedMonth ${S.toArabicNumerals(h.hYear)}';
    }
    if (language == 'bengali') {
      return '${_toBengaliNum(h.hDay)} $translatedMonth ${_toBengaliNum(h.hYear)}';
    }
    if (language == 'hindi') {
      return '${_toHindiNum(h.hDay)} $translatedMonth ${_toHindiNum(h.hYear)}';
    }

    return '${h.hDay} $translatedMonth ${h.hYear}';
  }

  /// Converts a Hijri date (year, month 1..12, day 1..30) to Gregorian DateTime.
  static DateTime gregorianForHijri(int year, int month, int day) {
    final key = '$year-${month.toString().padLeft(2, '0')}';
    final start = _activeMonthStarts[key];
    if (start != null) {
      return DateTime(start.year, start.month, start.day + (day - 1));
    }
    // Fallback using HijriCalendar package
    try {
      final h = HijriCalendar();
      return h.hijriToGregorian(year, month, day);
    } catch (_) {
      final offsetDays = ((year - 1448) * 354.367 + (month - 1) * 29.53 + (day - 1)).round();
      return DateTime(2026, 6, 17 + offsetDays);
    }
  }

  /// Formats a Hijri date line for event cards according to language.
  static String formatHijriEventDate(int day, int monthIndex1Based, int year, String language, String monthName) {
    if (language == 'urdu' || language == 'sindhi' || language == 'arabic' || language == 'persian') {
      final dStr = S.toArabicNumerals(day);
      final yStr = S.toArabicNumerals(year);
      return '$dStr $monthName $yStr هـ';
    }
    if (language == 'bengali') {
      return '${_toBengaliNum(day)} $monthName ${_toBengaliNum(year)} হিজরী';
    }
    if (language == 'hindi') {
      return '${_toHindiNum(day)} $monthName ${_toHindiNum(year)} हिजरी';
    }
    return '$day $monthName $year AH';
  }

  /// Formats a Gregorian date nicely according to language (e.g. "17 Jun 2026").
  static String formatGregorianDate(DateTime date, String language) {
    const monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const monthsUr = ['جنوری', 'فروری', 'مارچ', 'اپریل', 'مئی', 'جون', 'جولائی', 'اگست', 'ستمبر', 'اکتوبر', 'نومبر', 'دسمبر'];
    const monthsSd = ['جنوري', 'فيبروري', 'مارچ', 'اپريل', 'مئي', 'جون', 'جولاءِ', 'آگسٽ', 'سيپٽمبر', 'آڪٽوبر', 'نومبر', 'ديسمبر'];
    const monthsAr = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
    const monthsBn = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];
    const monthsHi = ['जनवरी', 'फरवरी', 'मार्च', 'अप्रैल', 'मई', 'जून', 'जुलाई', 'अगस्त', 'सितंबर', 'अक्टूबर', 'नवंबर', 'दिसंबर'];

    final d = date.day;
    final mIdx = date.month - 1;
    final y = date.year;

    if (language == 'urdu') {
      return '${S.toArabicNumerals(d)} ${monthsUr[mIdx]} ${S.toArabicNumerals(y)}';
    }
    if (language == 'sindhi') {
      return '${S.toArabicNumerals(d)} ${monthsSd[mIdx]} ${S.toArabicNumerals(y)}';
    }
    if (language == 'arabic' || language == 'persian') {
      return '${S.toArabicNumerals(d)} ${monthsAr[mIdx]} ${S.toArabicNumerals(y)}';
    }
    if (language == 'bengali') {
      return '${_toBengaliNum(d)} ${monthsBn[mIdx]} ${_toBengaliNum(y)}';
    }
    if (language == 'hindi') {
      return '${_toHindiNum(d)} ${monthsHi[mIdx]} ${_toHindiNum(y)}';
    }

    return '$d ${monthsEn[mIdx]} $y';
  }

  static String _toBengaliNum(int n) {
    const w = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const b = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
    var s = n.toString();
    for (int i = 0; i < 10; i++) {
      s = s.replaceAll(w[i], b[i]);
    }
    return s;
  }

  static String _toHindiNum(int n) {
    const w = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const h = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];
    var s = n.toString();
    for (int i = 0; i < 10; i++) {
      s = s.replaceAll(w[i], h[i]);
    }
    return s;
  }
}
