import 'package:flutter/material.dart';
import '../data/timings_data.dart';
import '../l10n/world_translations.dart';
import '../models/namaz_timing.dart';
import '../services/notification_service.dart';
import '../utils/app_theme.dart';
import '../utils/prayer_state.dart';

/// Developer Mode screen that previews the exact notification title & body
/// users receive on their phones across all 10 timings, Sukkur vs World Cities mode,
/// and all 10 supported languages.
class DeveloperNotificationPreviewScreen extends StatefulWidget {
  const DeveloperNotificationPreviewScreen({super.key});

  @override
  State<DeveloperNotificationPreviewScreen> createState() =>
      _DeveloperNotificationPreviewScreenState();
}

class _DeveloperNotificationPreviewScreenState
    extends State<DeveloperNotificationPreviewScreen> {
  bool _isSukkurMode = true;
  String _selectedLang = 'english';
  TimeOfDay _simTime = TimeOfDay.now();

  static const List<(String label, TimeOfDay time)> _presetTimes = [
    ('03:34 AM', TimeOfDay(hour: 3, minute: 34)),
    ('05:31 AM', TimeOfDay(hour: 5, minute: 31)),
    ('06:58 AM', TimeOfDay(hour: 6, minute: 58)),
    ('12:12 PM', TimeOfDay(hour: 12, minute: 12)),
    ('04:10 PM', TimeOfDay(hour: 16, minute: 10)),
    ('05:45 PM', TimeOfDay(hour: 17, minute: 45)),
  ];

  static const List<(String code, String label)> _languages = [
    ('english', 'English'),
    ('urdu', 'اردو (Urdu)'),
    ('sindhi', 'سنڌي (Sindhi)'),
    ('arabic', 'العربية (Arabic)'),
    ('persian', 'فارسی (Persian)'),
    ('hindi', 'हिन्दी (Hindi)'),
    ('bengali', 'বাংলা (Bengali)'),
    ('turkish', 'Türkçe (Turkish)'),
    ('indonesian', 'Indonesia'),
    ('french', 'Français (French)'),
  ];

  static const List<PrayerTime> _samplePrayers = [
    PrayerTime(name: 'Intiha e Sehar', urduName: 'انتہائے سحر', time: '05:29', isPm: false),
    PrayerTime(name: 'Fajar', urduName: 'فجر', time: '05:35', isPm: false),
    PrayerTime(name: 'Tulu Aftab', urduName: 'طلوع آفتاب', time: '06:53', isPm: false),
    PrayerTime(name: 'Ishraq', urduName: 'اشراق', time: '07:13', isPm: false),
    PrayerTime(name: 'Zawal', urduName: 'زوال آفتاب', time: '12:10', isPm: true),
    PrayerTime(name: 'Zuhar', urduName: 'ظہر', time: '12:15', isPm: true),
    PrayerTime(name: 'Misl Awwal', urduName: 'مثل اول', time: '03:20', isPm: true),
    PrayerTime(name: 'Asr Hanafi', urduName: 'عصر حنفی', time: '04:05', isPm: true),
    PrayerTime(name: 'Maghrib', urduName: 'مغرب', time: '05:32', isPm: true),
    PrayerTime(name: 'Isha', urduName: 'عشاء', time: '06:51', isPm: true),
  ];

  static String _stripBidiMarks(String s) =>
      s.replaceAll('\u200F', '').replaceAll('\u202A', '');

  /// Parses `<b>...</b>` tags from NotificationService strings into RichText spans.
  List<TextSpan> _parseHtmlBold(String raw, TextStyle baseStyle) {
    final clean = _stripBidiMarks(raw);
    final spans = <TextSpan>[];
    final regex = RegExp(r'<b>(.*?)</b>');
    int lastEnd = 0;
    for (final match in regex.allMatches(clean)) {
      if (match.start > lastEnd) {
        spans.add(TextSpan(text: clean.substring(lastEnd, match.start)));
      }
      spans.add(TextSpan(
        text: match.group(1),
        style: baseStyle.copyWith(fontWeight: FontWeight.bold),
      ));
      lastEnd = match.end;
    }
    if (lastEnd < clean.length) {
      spans.add(TextSpan(text: clean.substring(lastEnd)));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = rtlLanguages.contains(_selectedLang);
    final langFont = AppTheme.getFontForLanguage(context, _selectedLang);

    final visiblePrayers = _isSukkurMode
        ? _samplePrayers
        : _samplePrayers
            .where((p) => p.name != 'Misl Awwal')
            .map((p) => p.name == 'Asr Hanafi'
                ? PrayerTime(
                    name: p.name,
                    urduName: p.urduName,
                    time: p.time,
                    isPm: p.isPm,
                    displayName: 'Asr',
                  )
                : p)
            .toList();

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D1416) : const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: const Text(
          'Notification Previewer',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        backgroundColor: isDark ? const Color(0xFF141F21) : const Color(0xFF1B4332),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: Column(
        children: [
          // Controls Header: Sukkur vs World Cities + 10-Language Chips
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141F21) : Colors.white,
              border: Border(
                bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Mode Toggle
                Row(
                  children: [
                    Expanded(
                      child: _modeButton(
                        label: '🕌 Sukkur / Jantri (10)',
                        selected: _isSukkurMode,
                        isDark: isDark,
                        onTap: () => setState(() => _isSukkurMode = true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _modeButton(
                        label: '🌍 Other / World Cities',
                        selected: !_isSukkurMode,
                        isDark: isDark,
                        onTap: () => setState(() => _isSukkurMode = false),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Language Selector
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _languages.map((entry) {
                      final selected = _selectedLang == entry.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(
                            entry.$2,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                              color: selected
                                  ? Colors.white
                                  : (isDark ? Colors.white70 : Colors.black87),
                            ),
                          ),
                          selected: selected,
                          selectedColor: const Color(0xFF1B4332),
                          backgroundColor: isDark
                              ? Colors.white.withValues(alpha: 0.07)
                              : Colors.black.withValues(alpha: 0.05),
                          side: BorderSide.none,
                          onSelected: (_) => setState(() => _selectedLang = entry.$1),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          // Preview List
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                // Live Countdown Header Preview (Top Bar & Lock Screen)
                _buildCountdownPreviewCard(isDark, isRtl, langFont),
                const SizedBox(height: 14),
                Text(
                  _isSukkurMode
                      ? 'ALL 10 PRAYER & TIMING ALERTS (SUKKUR)'
                      : 'WORLD / OTHER CITIES ALERTS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.8,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 8),
                ...visiblePrayers.map((p) => _buildAlertPreviewCard(
                      prayer: p,
                      isDark: isDark,
                      isRtl: isRtl,
                      langFont: langFont,
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeButton({
    required String label,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF1B4332)
              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white70 : Colors.black87),
          ),
        ),
      ),
    );
  }

  DayTiming _buildPreviewDayTiming(DateTime now) {
    final real = TimingsData.instance.timingFor(now);
    if (real != null && _isSukkurMode) return real;
    return DayTiming(
      day: now.day,
      subahSadiq: '05:29',
      tuluAftab: '06:53',
      ishraq: '07:13',
      zawalAftab: '12:10',
      mislEAwwal: '03:20',
      asrHanafi: '04:05',
      maghrib: '05:32',
      isha: '06:51',
      isCalculated: !_isSukkurMode,
    );
  }

  String _formatSimClock(TimeOfDay t) {
    final h = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '${h.toString().padLeft(2, '0')}:$m $p';
  }

  Widget _buildCountdownPreviewCard(bool isDark, bool isRtl, String? langFont) {
    final now = DateTime.now();
    final simDt = DateTime(now.year, now.month, now.day, _simTime.hour, _simTime.minute);
    final dayTiming = _buildPreviewDayTiming(simDt);
    final state = computePrayerState(simDt, dayTiming);

    final statusLabel = state == null
        ? 'No active state'
        : (state.isElapsed ? 'Elapsed +' : 'Remaining -');
    final dur = state?.duration ?? Duration.zero;
    final hrs = dur.inHours;
    final mins = dur.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = dur.inSeconds.remainder(60).toString().padLeft(2, '0');
    final notifTimerStr = hrs > 0 ? '$hrs:$mins:$secs' : '$mins:$secs';
    final bannerTimerStr = hrs > 0
        ? '${hrs.toString().padLeft(2, '0')}h ${mins}m ${secs}s'
        : '${mins}m ${secs}s';

    final headerText = state == null
        ? '--'
        : getTimingHeader(
            language: _selectedLang,
            isElapsed: state.isElapsed,
            prayerName: state.prayer.name,
          );
    final prayerName = state == null ? '--' : state.prayer.localizedName(_selectedLang);
    final targetClock = state == null
        ? '--:--'
        : '${state.prayer.displayTime} ${state.prayer.displayIsPm ? "PM" : "AM"}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF182325) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF00897B).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'SIMULATE TIME: LOCK SCREEN & TODAY BAR',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00897B),
                  ),
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: const BorderSide(color: Color(0xFF00897B)),
                ),
                icon: const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF00897B)),
                label: Text(
                  _formatSimClock(_simTime),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF00897B),
                  ),
                ),
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _simTime,
                  );
                  if (picked != null && mounted) {
                    setState(() => _simTime = picked);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Quick time presets
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    label: const Text('Now', style: TextStyle(fontSize: 10.5)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _simTime = TimeOfDay.now()),
                  ),
                ),
                ..._presetTimes.map((preset) {
                  final isSel = _simTime.hour == preset.$2.hour && _simTime.minute == preset.$2.minute;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(
                        preset.$1,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: isSel ? Colors.white : null,
                        ),
                      ),
                      selected: isSel,
                      selectedColor: const Color(0xFF00897B),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _simTime = preset.$2),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 1. Lock Screen / Notification Shade Preview
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF10191B) : const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B4332),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.mosque_rounded, color: Colors.white, size: 14),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Sukkur Salah   $statusLabel  $notifTimerStr',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white60 : Colors.black54,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: state == null
                          ? null
                          : () async {
                              await NotificationService.instance.showPreviewAlert(
                                title: '$headerText: $prayerName',
                                body: '$targetClock  •  $statusLabel $notifTimerStr',
                                isRtl: isRtl,
                              );
                            },
                      child: const Text('Test', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Directionality(
                  textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '$headerText: $prayerName',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          fontFamily: langFont,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        targetClock,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          // 2. Today Screen Top Sky Banner Preview
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1B4332), Color(0xFF00695C)],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Directionality(
              textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$headerText: $prayerName',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            fontFamily: langFont,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${state?.isElapsed == true ? "+" : "−"} $bannerTimerStr',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFA7F3D0),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      targetClock,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertPreviewCard({
    required PrayerTime prayer,
    required bool isDark,
    required bool isRtl,
    String? langFont,
  }) {
    final rawTime = '${prayer.time}${prayer.isPm ? 'PM' : 'AM'}';
    final (title, body) = NotificationService.instance.prayerAlert(
      prayer: prayer,
      language: _selectedLang,
      isSukkurMode: _isSukkurMode,
      rawTime: rawTime,
    );

    final bodyStyle = TextStyle(
      fontSize: 13,
      height: 1.4,
      fontFamily: langFont,
      color: isDark ? Colors.white.withValues(alpha: 0.9) : Colors.black87,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2527) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B4332),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.mosque_rounded, color: Colors.white, size: 15),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Directionality(
                  textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Text(
                    _stripBidiMarks(title),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: langFont,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.notifications_active_outlined, size: 14),
                label: const Text('Test', style: TextStyle(fontSize: 11)),
                onPressed: () async {
                  await NotificationService.instance.showPreviewAlert(
                    title: title,
                    body: body,
                    isRtl: isRtl,
                  );
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Sent "${prayer.displayName ?? prayer.name}" preview to notification bar'),
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Directionality(
            textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: RichText(
              text: TextSpan(
                style: bodyStyle,
                children: _parseHtmlBold(body, bodyStyle),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
