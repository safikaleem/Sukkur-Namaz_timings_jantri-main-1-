import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/settings_provider.dart';
import '../services/jamaat_times_service.dart';
import '../services/masjid_photo_service.dart';
import '../services/developer_gist_service.dart';
import '../services/app_activity_service.dart';
import '../utils/app_theme.dart';
import '../utils/url_helper.dart';
import '../widgets/masjid_photo_manager_box.dart';
import 'developer_gist_manager_screen.dart';
import 'developer_add_masjid_screen.dart';
import '../services/imam_notice_service.dart';

/// Private Developer / Admin Log Screen for tracking Jama'at timing changes across all Masajid.
/// Accessible exclusively with Master PIN: 25081989.
class DeveloperTimingsLogScreen extends StatefulWidget {
  final String initialFilter;

  const DeveloperTimingsLogScreen({
    super.key,
    this.initialFilter = 'all',
  });

  @override
  State<DeveloperTimingsLogScreen> createState() => _DeveloperTimingsLogScreenState();
}

class _DeveloperTimingsLogScreenState extends State<DeveloperTimingsLogScreen>
    with WidgetsBindingObserver {
  String _searchQuery = '';
  String _filter = 'all'; // 'all', 'wa_sent', 'wa_not_sent', 'stale_wa_not_sent', 'imam_confirmed', 'imam_later', 'imam_shown', 'today', 'week', 'month', 'stale', 'default', 'hidden', 'imam_photos'
  bool _isRefreshing = false;
  int _todayAppOpens = 0;
  List<ImamHeartbeat> _imamHeartbeats = [];
  DailyAppStats? _dailyStats;
  LifetimeStats? _lifetimeStats;
  int _activityTab = 0; // 0 = Today, 1 = All-Time
  bool _activityExpanded = false;
  bool _isLoadingActivity = false;
  bool _showTopHeaderControls = true;
  bool _imamPhotosShowHistory = false;
  final ScrollController _scrollController = ScrollController();

  // Tracks a pending WhatsApp launch so we ask "Did you send it?" on return to app
  ({JamaatMasjidInfo masjid, String phone, String personName})? _pendingWhatsAppTarget;
  bool _hasLeftAppForWhatsApp = false;
  bool _isWhatsAppConfirmDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _filter = widget.initialFilter;
    MasjidPhotoService.instance.addListener(_onPhotosChanged);
    ImamNoticeService.loadWhatsAppLogs().then((_) {
      if (mounted) setState(() {});
    });
    _fetchActivityStats();
    _scrollController.addListener(_onScroll);
  }

  void _onPhotosChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MasjidPhotoService.instance.removeListener(_onPhotosChanged);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_pendingWhatsAppTarget != null &&
        (state == AppLifecycleState.inactive ||
            state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden)) {
      _hasLeftAppForWhatsApp = true;
    } else if (state == AppLifecycleState.resumed &&
        _pendingWhatsAppTarget != null &&
        _hasLeftAppForWhatsApp &&
        !_isWhatsAppConfirmDialogOpen) {
      final target = _pendingWhatsAppTarget!;
      _pendingWhatsAppTarget = null;
      _hasLeftAppForWhatsApp = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showWhatsAppReturnConfirmDialog(target);
        }
      });
    }
  }

  void _onScroll() {
    if (_scrollController.position.userScrollDirection == ScrollDirection.reverse) {
      // User is scrolling DOWN into the list -> hide the 4 headers to give full screen
      if (_showTopHeaderControls) {
        setState(() => _showTopHeaderControls = false);
      }
    } else if (_scrollController.position.userScrollDirection == ScrollDirection.forward) {
      // User is scrolling UP (swiping down) -> immediately show all 4 headers
      if (!_showTopHeaderControls) {
        setState(() => _showTopHeaderControls = true);
      }
    }
  }

  Future<void> _fetchActivityStats() async {
    setState(() => _isLoadingActivity = true);
    MasjidPhotoService.instance.fetchAllRemote();
    ImamNoticeService.loadWhatsAppLogs();
    final stats = await AppActivityService.fetchDailyStats();
    final lifetime = await AppActivityService.fetchLifetimeStats();
    final heartbeats = await AppActivityService.fetchImamHeartbeats();
    if (mounted) {
      setState(() {
        _dailyStats = stats;
        _lifetimeStats = lifetime;
        _todayAppOpens = stats.totalOpens;
        _imamHeartbeats = heartbeats;
        _isLoadingActivity = false;
      });
    }
  }

  Future<void> _confirmAndResetTestAnalytics() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1F2937) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          _t('Reset Test Analytics?', 'ٹیسٹ ڈیٹا صاف کریں؟'),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: _urduFont),
        ),
        content: Text(
          _t(
            'This clears today\'s opens, lifetime device counts, and all Imam check-ins from Firestore so you start with clean numbers.',
            'یہ آج کے اوپنز، کل ڈیوائسز، اور تمام امام چیک ان ریکارڈز کو صاف کر دے گا تاکہ نیا ریکارڈ صفر سے شروع ہو۔',
          ),
          style: TextStyle(fontSize: 13, fontFamily: _urduFont),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_t('Cancel', 'منسوخ')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_t('Reset All', 'سب صاف کریں')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isLoadingActivity = true);
    final ok = await AppActivityService.resetTestAnalytics();
    await _fetchActivityStats();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? _t('Test analytics cleared!', 'ٹیسٹ ڈیٹا صاف ہو گیا!')
                : _t('Could not clear some analytics.', 'کچھ ڈیٹا صاف نہیں ہو سکا۔'),
          ),
        ),
      );
    }
  }

  final Map<String, int> _monthMap = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  bool get _isUrdu => ['urdu', 'sindhi', 'arabic', 'persian'].contains(
    Provider.of<SettingsProvider>(context, listen: false).language,
  );
  String _t(String en, String ur) => _isUrdu ? ur : en;
  String? get _urduFont => _isUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

  DateTime? _parseDate(String dateStr) {
    try {
      final clean = dateStr.trim();
      if (clean.isEmpty) return null;
      final parts = clean.split(RegExp(r'\s+'));
      if (parts.length >= 3) {
        final day = int.tryParse(parts[0]);
        final monthStr = parts[1].toLowerCase().substring(0, 3);
        final month = _monthMap[monthStr];
        final year = int.tryParse(parts[2]);
        if (day != null && month != null && year != null) {
          return DateTime(year, month, day);
        }
      }
    } catch (_) {}
    return null;
  }

  DateTime? _getLatestUpdateDate(JamaatTiming timing) {
    DateTime? latest;
    final dates = [
      _parseDate(timing.fajrUpdated),
      _parseDate(timing.zuharUpdated),
      _parseDate(timing.asarUpdated),
      _parseDate(timing.ishaUpdated),
      _parseDate(timing.jummahUpdated),
    ];
    for (final d in dates) {
      if (d != null) {
        if (latest == null || d.isAfter(latest)) {
          latest = d;
        }
      }
    }
    return latest;
  }

  List<String> _getUpdatedPrayersList(JamaatTiming timing, [bool useUrdu = false]) {
    final list = <String>[];
    final fajr = useUrdu ? 'فجر' : 'Fajr';
    final zuhar = useUrdu ? 'ظہر' : 'Zuhar';
    final asar = useUrdu ? 'عصر' : 'Asar';
    final isha = useUrdu ? 'عشاء' : 'Isha';
    final jummah = useUrdu ? 'جمعہ' : 'Jummah';
    if (timing.fajrUpdated.isNotEmpty) list.add('$fajr (${timing.fajrUpdated})');
    if (timing.zuharUpdated.isNotEmpty) list.add('$zuhar (${timing.zuharUpdated})');
    if (timing.asarUpdated.isNotEmpty) list.add('$asar (${timing.asarUpdated})');
    if (timing.ishaUpdated.isNotEmpty) list.add('$isha (${timing.ishaUpdated})');
    if (timing.jummahUpdated.isNotEmpty) list.add('$jummah (${timing.jummahUpdated})');
    return list;
  }

  Future<void> _refreshData() async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    setState(() => _isRefreshing = true);
    _fetchActivityStats();
    final success = await JamaatTimesService.instance.fetchRemoteGistTimings(force: true);
    if (mounted) {
      setState(() => _isRefreshing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? (isUrdu ? 'کلاؤڈ فائر اسٹور اور گسٹ سے اوقات سنک ہو گئے!' : 'Synced live timings from Cloud Firestore & Gist!')
                : (isUrdu ? 'سرور سے رابطہ نہ ہو سکا۔ مقامی کیش دکھایا جا رہا ہے۔' : 'Could not reach server. Showing local cache.'),
            style: TextStyle(fontFamily: urduFont),
          ),
          backgroundColor: success
              ? const Color(0xFF1B4332)
              : const Color(0xFFB00020),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  /// Resolves the Imam's 10-day reminder state for a masjid:
  /// 'confirmed' (Timings OK), 'later' (Remind Later), 'notice_shown' (Popup shown, no choice yet),
  /// 'editing', 'updated', 'linked', or null (no linked Imam record).
  String? _resolveImamReminderState(
    ImamHeartbeat? hb,
    DateTime? latestTimingDate, {
    required bool isOverdue,
    required bool isForceInstant,
  }) {
    if (hb == null) return null;
    if (hb.lastAction == 'editing') return 'editing';

    if (hb.reminderStatus == 'confirmed' || hb.reminderStatus == 'later') {
      if (latestTimingDate != null && hb.reminderActionAt != null) {
        final actionDay = DateTime(
          hb.reminderActionAt!.year,
          hb.reminderActionAt!.month,
          hb.reminderActionAt!.day,
        );
        if (latestTimingDate.isAfter(actionDay)) {
          return 'updated';
        }
      }
      return hb.reminderStatus;
    }

    // Older v1.5.7 builds left `notice_shown = true` even after the Imam saved
    // updated timings (`last_action = 'updated'`). Prioritize `updated` whenever
    // the Imam updated timings or the masjid is no longer overdue.
    if ((hb.reminderStatus == 'updated' || hb.lastAction == 'updated') &&
        (!isOverdue || !hb.noticeShown)) {
      return 'updated';
    }
    if (hb.noticeShown &&
        hb.lastAction != 'updated' &&
        (isOverdue || isForceInstant)) {
      return 'notice_shown';
    }
    if (hb.reminderStatus == 'updated' || hb.lastAction == 'updated') {
      return 'updated';
    }
    return 'linked';
  }

  String _formatImamMoment(ImamHeartbeat hb, {bool useReminderMoment = false}) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final dt = useReminderMoment
        ? (hb.reminderActionAt ?? hb.lastActiveTimestamp)
        : hb.lastActiveTimestamp;
    final rawDate = useReminderMoment && hb.reminderActionDate.isNotEmpty
        ? hb.reminderActionDate
        : hb.lastActiveDate;
    final rawTime = useReminderMoment && hb.reminderActionTime.isNotEmpty
        ? hb.reminderActionTime
        : hb.lastActiveTime;

    if (dt != null) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      final timePart = rawTime.isNotEmpty ? rawTime : '$hh:$mm';
      return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} • $timePart';
    }
    if (rawDate.isNotEmpty && rawTime.isNotEmpty) return '$rawDate • $rawTime';
    if (rawDate.isNotEmpty) return rawDate;
    return rawTime;
  }

  String _formatWaSentMoment(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} • $hour12:$mm $amPm';
  }

  Future<void> _showWhatsAppReturnConfirmDialog(
    ({JamaatMasjidInfo masjid, String phone, String personName}) target,
  ) async {
    if (!mounted || _isWhatsAppConfirmDialogOpen) return;
    _isWhatsAppConfirmDialogOpen = true;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = useUrdu ? target.masjid.getNameFor('urdu') : target.masjid.nameKey;
    final recipientLabel = target.personName.trim().isNotEmpty
        ? '${target.personName.trim()} (${target.phone})'
        : target.phone;

    try {
      final didSend = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
          actionsPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.chat_rounded, color: Color(0xFF16A34A), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  useUrdu
                      ? 'کیا آپ نے واٹس ایپ پیغام بھیج دیا؟'
                      : 'Did you send the WhatsApp message?',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.bold,
                    fontFamily: urduFont,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF141D1F) : const Color(0xFFF0FDF4),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      masjidName,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      recipientLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                useUrdu
                    ? 'اگر آپ نے واٹس ایپ میں صرف چیٹ کھولی لیکن پیغام نہیں بھیجا تو "نہیں بھیجا" منتخب کریں۔'
                    : 'If you opened the chat without pressing Send in WhatsApp, tap "No, Not Sent".',
                style: TextStyle(
                  fontSize: 11.5,
                  fontFamily: urduFont,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
          actions: [
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: isDark ? Colors.white70 : Colors.black87,
                      side: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 17, color: Color(0xFFDC2626)),
                    label: Text(
                      useUrdu ? 'نہیں بھیجا' : 'No, Not Sent',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(Icons.check_circle_rounded, size: 17),
                    label: Text(
                      useUrdu ? 'جی ہاں، بھیج دیا' : 'Yes, Sent',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      );

      if (didSend == true) {
        await ImamNoticeService.markWhatsAppSent(
          masjidId: target.masjid.id,
          contactName: target.personName,
          phone: target.phone,
        );
        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                useUrdu
                    ? '💬 $masjidName کو واٹس ایپ بھیجے گئے میں محفوظ کر لیا گیا!'
                    : '💬 Marked WhatsApp Sent for $masjidName!',
                style: TextStyle(fontFamily: urduFont),
              ),
              backgroundColor: const Color(0xFF15803D),
              duration: const Duration(seconds: 2),
            ),
          );
        }
      }
    } finally {
      _isWhatsAppConfirmDialogOpen = false;
    }
  }

  Future<void> _confirmResetAllWhatsAppMarks(int currentSentCount) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useUrdu = _isUrdu;
    final urduFont = _urduFont;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          useUrdu ? 'تمام واٹس ایپ نشانات صاف کریں؟' : 'Reset All WhatsApp Sent Marks?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
        ),
        content: Text(
          useUrdu
              ? 'یہ تمام مساجد ($currentSentCount) کو دوبارہ "واٹس ایپ نہیں بھیجا گیا" پر سیٹ کر دے گا تاکہ آپ نئے سرے سے پیغامات بھیج سکیں۔'
              : 'This clears all $currentSentCount "WA Sent" marks back to "Not Sent" so you can start a fresh round of WhatsApp reminders.',
          style: TextStyle(fontSize: 13, fontFamily: urduFont),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(useUrdu ? 'منسوخ' : 'Cancel', style: TextStyle(fontFamily: urduFont)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(useUrdu ? 'سب صاف کریں' : 'Reset All', style: TextStyle(fontFamily: urduFont)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ImamNoticeService.clearAllWhatsAppSentMarks();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            useUrdu
                ? 'تمام واٹس ایپ نشانات صاف کر دیے گئے!'
                : 'All WhatsApp Sent marks cleared for a new round!',
            style: TextStyle(fontFamily: urduFont),
          ),
          backgroundColor: const Color(0xFF1B4332),
        ),
      );
    }
  }

  Future<void> _shareReport(
    List<({
      JamaatMasjidInfo masjid,
      JamaatTiming timing,
      DateTime? latestDate,
      List<String> updatedPrayers,
      ImamHeartbeat? heartbeat,
      String? imamState,
      WhatsAppSentRecord? waRecord,
      bool waSentActive,
    })> items,
  ) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isUrdu ? 'شیئر کرنے کے لیے کوئی مسجد نہیں ملی۔' : 'No masajid found in current filter to share.',
            style: TextStyle(fontFamily: urduFont),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    final now = DateTime.now();
    final dayStr = now.day.toString().padLeft(2, '0');
    final monthKeys = _monthMap.keys.toList();
    final monthStr = monthKeys.firstWhere((k) => _monthMap[k] == now.month).toUpperCase();
    final dateFormatted = '$dayStr $monthStr ${now.year}';

    final filterLabel = switch (_filter) {
      'wa_sent' => isUrdu ? 'واٹس ایپ بھیجا گیا (WA Sent)' : 'WhatsApp Sent',
      'wa_not_sent' => isUrdu ? 'واٹس ایپ نہیں بھیجا گیا (WA Not Sent)' : 'WhatsApp Not Sent',
      'stale_wa_not_sent' => isUrdu
          ? '> ${ImamNoticeService.settings.overdueDays} دن سے زائد اور واٹس ایپ باقی'
          : 'Overdue & WhatsApp Not Sent',
      'imam_confirmed' => isUrdu ? 'امام تصدیق: اوقات درست ہیں' : 'Imam Confirmed: Timings OK',
      'imam_later' => isUrdu ? 'امام انتخاب: بعد میں (Remind Later)' : 'Imam Selected: Remind Later',
      'imam_shown' => isUrdu ? 'یاد دہانی دکھائی گئی (جواب باقی)' : 'Reminder Shown (Awaiting Choice)',
      'today' => isUrdu ? 'آج (Today)' : 'Today',
      'week' => isUrdu ? 'اس ہفتے (گزشتہ 7 دن)' : 'This Week (Last 7 Days)',
      'month' => isUrdu ? 'اس ماہ (گزشتہ 30 دن)' : 'This Month (Last 30 Days)',
      'stale' => isUrdu ? '> ${ImamNoticeService.settings.overdueDays} دن سے زائد' : '> ${ImamNoticeService.settings.overdueDays} Days Overdue',
      'default' => isUrdu ? 'غیر تبدیل شدہ (طے شدہ)' : 'Unchanged (Default)',
      'hidden' => isUrdu ? 'پوشیدہ مساجد' : 'Hidden Masajid',
      'imam_photos' => isUrdu ? 'امام کی تصاویر' : 'Imam Photos',
      _ => isUrdu ? 'تمام مساجد' : 'All Masajid',
    };

    final buffer = StringBuffer();
    buffer.writeln(isUrdu ? '🕌 *سکھر صلاۃ - مساجد اپڈیٹ رپورٹ*' : '🕌 *Sukkur Salah - Masajid Timings Update Report*');
    buffer.writeln('📅 Date: $dateFormatted');
    buffer.writeln('📊 Category: $filterLabel (${items.length} Masajid)');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━━━━━━━');

    int counter = 1;
    for (final item in items) {
      final name = isUrdu ? item.masjid.getNameFor('urdu') : item.masjid.nameKey;
      final addr = isUrdu ? item.masjid.getAddressFor('urdu') : item.masjid.addressKey;
      buffer.writeln('$counter. *$name* ($addr)');
      if (item.updatedPrayers.isNotEmpty) {
        for (final p in item.updatedPrayers) {
          buffer.writeln('   • $p');
        }
      } else {
        buffer.writeln(isUrdu ? '   • اوقات: طے شدہ (بنیادی)' : '   • Timings: Default (Base)');
      }
      if (item.heartbeat != null) {
        final hb = item.heartbeat!;
        if (item.imamState == 'confirmed') {
          buffer.writeln(isUrdu
              ? '   • امام جواب: ✔️ اوقات بالکل درست ہیں (${_formatImamMoment(hb, useReminderMoment: true)})'
              : '   • Imam Status: ✔️ Confirmed Timings OK (${_formatImamMoment(hb, useReminderMoment: true)})');
        } else if (item.imamState == 'later') {
          buffer.writeln(isUrdu
              ? '   • امام جواب: 🟡 بعد میں / Remind Later (${_formatImamMoment(hb, useReminderMoment: true)})'
              : '   • Imam Status: 🟡 Selected Remind Later (${_formatImamMoment(hb, useReminderMoment: true)})');
        } else if (item.imamState == 'notice_shown') {
          buffer.writeln(isUrdu
              ? '   • امام جواب: 🔔 یاد دہانی دکھائی گئی — جواب باقی (${_formatImamMoment(hb)})'
              : '   • Imam Status: 🔔 Reminder Shown — Awaiting Choice (${_formatImamMoment(hb)})');
        }
      }
      if (item.waSentActive && item.waRecord != null) {
        final rec = item.waRecord!;
        final who = rec.contactName.isNotEmpty ? ' - ${rec.contactName}' : '';
        buffer.writeln(isUrdu
            ? '   • واٹس ایپ: 💬 بھیج دیا گیا (${_formatWaSentMoment(rec.sentAt)}$who)'
            : '   • WhatsApp: 💬 Sent (${_formatWaSentMoment(rec.sentAt)}$who)');
      } else {
        buffer.writeln(isUrdu ? '   • واٹس ایپ: ⏳ نہیں بھیجا گیا' : '   • WhatsApp: ⏳ Not Sent');
      }
      buffer.writeln();
      counter++;
    }

    buffer.writeln('━━━━━━━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('Generated by Sukkur Namaz Timings App');

    final text = buffer.toString();
    try {
      await Share.share(
        text,
        subject: 'Sukkur Salah - Masajid Timings Report ($dateFormatted)',
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu ? 'رپورٹ کلپ بورڈ پر کاپی ہو گئی!' : 'Report copied to clipboard!',
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFF1B4332),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allMasajid = JamaatTimesService.instance.getMasjidList(includeHidden: true, city: 'all');
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    final heartbeatByMasjid = <String, ImamHeartbeat>{
      for (final hb in _imamHeartbeats)
        if (hb.masjidId.isNotEmpty) hb.masjidId: hb,
    };

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sevenDaysAgo = today.subtract(const Duration(days: 7));
    final overdueDays = ImamNoticeService.settings.overdueDays;
    final overdueCutoff = today.subtract(Duration(days: overdueDays));
    final thirtyDaysAgo = today.subtract(const Duration(days: 30));

    // Collect info with calculated latest update dates, Imam reminder responses & WhatsApp Sent status
    final records = allMasajid.map((m) {
      final timing = JamaatTimesService.instance.getTimingFor(m);
      final latestDate = _getLatestUpdateDate(timing);
      final updatedPrayers = _getUpdatedPrayersList(timing, useUrdu);
      final hb = heartbeatByMasjid[m.id];
      final isOverdue = !m.isHidden && (latestDate == null || latestDate.isBefore(overdueCutoff));
      final isForceInstant = ImamNoticeService.settings.isForceInstant(m.id);
      final imamState = _resolveImamReminderState(
        hb,
        latestDate,
        isOverdue: isOverdue,
        isForceInstant: isForceInstant,
      );
      final waRec = ImamNoticeService.getWhatsAppRecord(m.id);
      final waSentActive = ImamNoticeService.isWhatsAppSentForCycle(m.id, latestDate);
      return (
        masjid: m,
        timing: timing,
        latestDate: latestDate,
        updatedPrayers: updatedPrayers,
        heartbeat: hb,
        imamState: imamState,
        waRecord: waRec,
        waSentActive: waSentActive,
      );
    }).toList();

    // Sort by latest update date first (newest to oldest), then by original order
    records.sort((a, b) {
      if (a.latestDate != null && b.latestDate != null) {
        return b.latestDate!.compareTo(a.latestDate!);
      } else if (a.latestDate != null) {
        return -1;
      } else if (b.latestDate != null) {
        return 1;
      }
      return 0;
    });

    final updatedToday = records.where((r) => r.latestDate != null && !r.latestDate!.isBefore(today)).length;
    final updatedThisWeek = records.where((r) => r.latestDate != null && !r.latestDate!.isBefore(sevenDaysAgo)).length;
    final updatedThisMonth = records.where((r) => r.latestDate != null && !r.latestDate!.isBefore(thirtyDaysAgo)).length;
    final notUpdatedOverdue = records
        .where((r) => !r.masjid.isHidden && (r.latestDate == null || r.latestDate!.isBefore(overdueCutoff)))
        .length;
    final totalDefault = records.where((r) => r.latestDate == null).length;
    final totalHidden = records.where((r) => r.masjid.isHidden).length;
    final totalAllImamPhotos = records
        .where((r) => MasjidPhotoService.instance.isUploadedByImam(r.masjid.id))
        .length;
    final totalImamPhotos = records
        .where((r) => MasjidPhotoService.instance.isUnseenImamPhoto(r.masjid.id))
        .length;
    final totalImamConfirmed = records.where((r) => r.imamState == 'confirmed').length;
    final totalImamLater = records.where((r) => r.imamState == 'later').length;
    final totalImamNoticeShown = records.where((r) => r.imamState == 'notice_shown').length;
    final totalWaSent = records.where((r) => !r.masjid.isHidden && r.waSentActive).length;
    final totalWaNotSent = records.where((r) => !r.masjid.isHidden && !r.waSentActive).length;
    final totalOverdueWaNotSent = records
        .where((r) =>
            !r.masjid.isHidden &&
            (r.latestDate == null || r.latestDate!.isBefore(overdueCutoff)) &&
            r.imamState != 'confirmed' &&
            !r.waSentActive)
        .length;

    // Filtering
    final filtered = records.where((r) {
      // Search query filter
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final name = r.masjid.nameKey.toLowerCase();
        final addr = r.masjid.addressKey.toLowerCase();
        final urduName = r.masjid.getNameFor('urdu').toLowerCase();
        final urduAddr = r.masjid.getAddressFor('urdu').toLowerCase();
        if (!name.contains(q) && !addr.contains(q) && !urduName.contains(q) && !urduAddr.contains(q)) return false;
      }
      // Timeframe & status filter
      if (_filter == 'wa_sent') {
        if (r.masjid.isHidden || !r.waSentActive) return false;
      } else if (_filter == 'wa_not_sent') {
        if (r.masjid.isHidden || r.waSentActive) return false;
      } else if (_filter == 'stale_wa_not_sent') {
        if (r.masjid.isHidden) return false;
        final isStale = r.latestDate == null || r.latestDate!.isBefore(overdueCutoff);
        if (!isStale || r.imamState == 'confirmed' || r.waSentActive) return false;
      } else if (_filter == 'imam_confirmed') {
        if (r.imamState != 'confirmed') return false;
      } else if (_filter == 'imam_later') {
        if (r.imamState != 'later') return false;
      } else if (_filter == 'imam_shown') {
        if (r.imamState != 'notice_shown') return false;
      } else if (_filter == 'today') {
        if (r.latestDate == null || r.latestDate!.isBefore(today)) return false;
      } else if (_filter == 'week') {
        if (r.latestDate == null || r.latestDate!.isBefore(sevenDaysAgo)) return false;
      } else if (_filter == 'month') {
        if (r.latestDate == null || r.latestDate!.isBefore(thirtyDaysAgo)) return false;
      } else if (_filter == 'stale') {
        if (r.masjid.isHidden) return false;
        if (r.latestDate != null && !r.latestDate!.isBefore(overdueCutoff)) return false;
      } else if (_filter == 'default') {
        if (r.latestDate != null) return false;
      } else if (_filter == 'hidden') {
        if (!r.masjid.isHidden) return false;
      } else if (_filter == 'imam_photos') {
        if (_imamPhotosShowHistory) {
          if (!MasjidPhotoService.instance.isUploadedByImam(r.masjid.id)) return false;
        } else {
          if (!MasjidPhotoService.instance.isUnseenImamPhoto(r.masjid.id)) return false;
        }
      }
      return true;
    }).toList();

    if (_filter == 'imam_photos') {
      filtered.sort((a, b) {
        final pa = MasjidPhotoService.instance.getPhoto(a.masjid.id)?.updatedAt ?? '';
        final pb = MasjidPhotoService.instance.getPhoto(b.masjid.id)?.updatedAt ?? '';
        return pb.compareTo(pa);
      });
    }

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF12181A) : const Color(0xFFF4F6F6),
      appBar: AppBar(
        title: Text(
          t('Admin Change Log', 'مساجد لاگ و اوقات'),
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, fontFamily: urduFont),
        ),
        titleSpacing: 0,
        backgroundColor: isDark ? const Color(0xFF1A2426) : const Color(0xFF1B4332),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.add_business_rounded, size: 20),
            tooltip: t('Add New Masjid (All 10 Languages)', 'نئی مسجد شامل کریں'),
            onPressed: () async {
              final added = await Navigator.push<bool>(
                context,
                MaterialPageRoute(builder: (_) => const DeveloperAddMasjidScreen()),
              );
              if (added == true) {
                _refreshData();
              }
            },
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.cloud_upload_rounded, size: 20),
            tooltip: t('Gist Manager (Hijri & Popups)', 'گسٹ مینیجر'),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DeveloperGistManagerScreen()),
              );
            },
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.password_rounded, size: 20),
            tooltip: t('Change Master PIN', 'ماسٹر پن تبدیل کریں'),
            onPressed: _showChangeMasterPinDialog,
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.share_rounded, size: 20),
            tooltip: t('Share / Export Timings Report', 'رپورٹ شیئر کریں'),
            onPressed: () => _shareReport(filtered),
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: const Icon(Icons.tune_rounded, size: 20),
            tooltip: t('Notice & WhatsApp Settings', 'نوٹس و واٹس ایپ ترتیبات'),
            onPressed: () => _showNoticeSettingsDialog(),
          ),
          IconButton(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Icon(Icons.sync_rounded, size: 20),
            tooltip: t('Sync with Cloud Firestore & Gist', 'سنک کریں'),
            onPressed: _isRefreshing ? null : _refreshData,
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded, size: 20),
            tooltip: t('More Options', 'مزید اختیارات'),
            color: isDark ? const Color(0xFF1E282A) : Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (val) async {
              switch (val) {
                case 'preview_notice':
                  final sample = filtered.isNotEmpty ? filtered.first.masjid : allMasajid.first;
                  ImamNoticeService.showNoticeDialog(context, sample, isPreview: true);
                  break;
                case 'reset_wa_logs':
                  await _confirmResetAllWhatsAppMarks(totalWaSent);
                  break;
                case 'unlink_imam':
                  final sm = ScaffoldMessenger.of(context);
                  await JamaatTimesService.instance.unlinkImamMasjid();
                  if (mounted) {
                    setState(() {});
                    sm.showSnackBar(
                      SnackBar(
                        content: Text(
                          useUrdu ? 'امام موڈ کامیابی سے ختم کر دیا گیا!' : 'Imam Mode unlinked successfully!',
                          style: TextStyle(fontFamily: urduFont),
                        ),
                        backgroundColor: const Color(0xFF1B4332),
                      ),
                    );
                  }
                  break;
              }
            },
            itemBuilder: (ctx) => [
              PopupMenuItem<String>(
                value: 'preview_notice',
                child: Row(
                  children: [
                    const Icon(Icons.visibility_rounded, size: 18, color: Color(0xFF0284C7)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('Preview Imam Notice Popup (Test)', 'امام پاپ اپ نوٹس دیکھیں (ٹیسٹ)'),
                        style: TextStyle(fontFamily: urduFont, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'reset_wa_logs',
                child: Row(
                  children: [
                    const Icon(Icons.restart_alt_rounded, size: 18, color: Color(0xFFD97706)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('Reset All WhatsApp Sent Marks ($totalWaSent)', 'تمام واٹس ایپ نشانات صاف کریں ($totalWaSent)'),
                        style: TextStyle(fontFamily: urduFont, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'unlink_imam',
                child: Row(
                  children: [
                    const Icon(Icons.link_off_rounded, size: 18, color: Color(0xFFB00020)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('Unlink Imam Mode (Exit Test)', 'امام موڈ ختم کریں'),
                        style: TextStyle(fontFamily: urduFont, fontSize: 13, fontWeight: FontWeight.bold, color: const Color(0xFFB00020)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // ── Stat Summary Cards ──────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A2426) : const Color(0xFF1B4332),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                _buildStatCard(
                  title: t('Total', 'کل مساجد'),
                  value: '${allMasajid.length}',
                  icon: Icons.mosque_rounded,
                  color: const Color(0xFF81C784),
                  isDark: isDark,
                  urduFont: urduFont,
                ),
                const SizedBox(width: 6),
                _buildStatCard(
                  title: t('Today', 'آج'),
                  value: '$updatedToday',
                  icon: Icons.today_rounded,
                  color: const Color(0xFF4DD0E1),
                  isDark: isDark,
                  urduFont: urduFont,
                ),
                const SizedBox(width: 6),
                _buildStatCard(
                  title: t('This Week', 'اس ہفتے'),
                  value: '$updatedThisWeek',
                  icon: Icons.flash_on_rounded,
                  color: const Color(0xFFFFD54F),
                  isDark: isDark,
                  urduFont: urduFont,
                ),
                const SizedBox(width: 6),
                _buildStatCard(
                  title: t('This Month', 'اس ماہ'),
                  value: '$updatedThisMonth',
                  icon: Icons.trending_up_rounded,
                  color: const Color(0xFF64B5F6),
                  isDark: isDark,
                  urduFont: urduFont,
                ),
                const SizedBox(width: 6),
                _buildStatCard(
                  title: t('> $overdueDays Days', '> $overdueDays دن'),
                  value: '$notUpdatedOverdue',
                  icon: Icons.warning_amber_rounded,
                  color: const Color(0xFFFF8A65),
                  isDark: isDark,
                  urduFont: urduFont,
                ),
              ],
            ),
          ),

          // ── Collapsible Top Controls (4 Items: Live Activity, Master PIN, Search, Filters) ──
          AnimatedCrossFade(
            firstChild: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Live App Activity & Imam Heartbeats Card
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 2),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isDark
                          ? [const Color(0xFF152D26), const Color(0xFF1A2426)]
                          : [const Color(0xFFE8F5E9), Colors.white],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.4 : 0.3),
                    ),
                  ),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeInOut,
                    alignment: Alignment.topCenter,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        onTap: () => setState(() => _activityExpanded = !_activityExpanded),
                        borderRadius: BorderRadius.circular(8),
                        child: Row(
                        children: [
                          const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFF10B981)),
                          const SizedBox(width: 6),
                          Text(
                            t('Live Activity Today', 'آج لائیو استعمال و امام حاضری'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFamily: urduFont,
                              color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46),
                            ),
                          ),
                          Icon(
                            _activityExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                            size: 20,
                            color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF10B981).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.people_alt_rounded, size: 13, color: Color(0xFF10B981)),
                                const SizedBox(width: 4),
                                Text(
                                  _isLoadingActivity
                                      ? '...'
                                      : '${_dailyStats?.totalUsers ?? _todayAppOpens} ${t("Active", "فعال")} · $_todayAppOpens ${t("Opens", "کھولی")}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          if (_activityExpanded)
                            InkWell(
                              onTap: _confirmAndResetTestAnalytics,
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.delete_sweep_rounded,
                                  size: 15,
                                  color: isDark ? Colors.redAccent.shade100 : Colors.red.shade400,
                                ),
                              ),
                            ),
                          InkWell(
                            onTap: _fetchActivityStats,
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.refresh_rounded,
                                size: 15,
                                color: isDark ? Colors.white60 : Colors.black45,
                              ),
                            ),
                          ),
                        ],
                      ),
                       ),
                       if (_activityExpanded) ...[
                      // Lifetime + Today distribution (versions, cities, countries)
                      _buildActivityBreakdown(isDark, urduFont, t),
                      () {
                        final now = DateTime.now();
                        final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                        final yesterday = now.subtract(const Duration(days: 1));
                        final yesterdayStr = '${yesterday.year}-${yesterday.month.toString().padLeft(2, '0')}-${yesterday.day.toString().padLeft(2, '0')}';

                        final visibleHeartbeats = _activityTab == 1
                            ? _imamHeartbeats
                            : _imamHeartbeats.where((hb) {
                                if (hb.lastActiveDate.isNotEmpty) {
                                  return hb.lastActiveDate == todayStr;
                                }
                                if (hb.lastActiveTimestamp != null) {
                                  return hb.lastActiveTimestamp!.year == now.year &&
                                      hb.lastActiveTimestamp!.month == now.month &&
                                      hb.lastActiveTimestamp!.day == now.day;
                                }
                                return false;
                              }).toList();

                        String formatHeartbeatWhen(ImamHeartbeat hb) {
                          if (_activityTab == 0 || hb.lastActiveDate == todayStr) {
                            return '• ${hb.lastActiveTime}';
                          }
                          if (hb.lastActiveDate == yesterdayStr) {
                            return '• ${t("Yesterday", "کل")} ${hb.lastActiveTime}';
                          }
                          if (hb.lastActiveTimestamp != null) {
                            const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                            final dt = hb.lastActiveTimestamp!;
                            return '• ${dt.day} ${m[dt.month - 1]} ${hb.lastActiveTime}';
                          }
                          return '• ${hb.lastActiveDate} ${hb.lastActiveTime}';
                        }

                        if (visibleHeartbeats.isNotEmpty) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 6),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: visibleHeartbeats.map((hb) {
                                    final isPopupShown = hb.noticeShown;
                                    final isInstant = hb.noticeType == 'instant';
                                    final action = hb.effectiveAction; // 'confirmed', 'updated', 'later', 'editing', 'opened'

                                    Color badgeBg;
                                    Color badgeBorder;
                                    IconData actionIcon;
                                    Color actionColor;
                                    String actionLabel;

                                    if (action == 'confirmed') {
                                      badgeBg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
                                      badgeBorder = const Color(0xFF10B981);
                                      actionIcon = Icons.check_circle_rounded;
                                      actionColor = const Color(0xFF10B981);
                                      actionLabel = '✔️ Timings OK';
                                    } else if (action == 'updated') {
                                      badgeBg = isDark ? const Color(0xFF064E3B) : const Color(0xFFD1FAE5);
                                      badgeBorder = const Color(0xFF10B981);
                                      actionIcon = Icons.update_rounded;
                                      actionColor = const Color(0xFF10B981);
                                      actionLabel = '⏱️ Times Updated';
                                    } else if (action == 'later') {
                                      badgeBg = isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7);
                                      badgeBorder = const Color(0xFFF59E0B);
                                      actionIcon = Icons.snooze_rounded;
                                      actionColor = const Color(0xFFD97706);
                                      actionLabel = '🟡 Remind Later';
                                    } else if (action == 'editing') {
                                      badgeBg = isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE);
                                      badgeBorder = const Color(0xFF3B82F6);
                                      actionIcon = Icons.edit_calendar_rounded;
                                      actionColor = const Color(0xFF2563EB);
                                      actionLabel = '✏️ Editing';
                                    } else if (isPopupShown) {
                                      badgeBg = isInstant
                                          ? (isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7))
                                          : (isDark ? const Color(0xFF7C2D12) : const Color(0xFFFFEDD5));
                                      badgeBorder = isInstant ? const Color(0xFFF59E0B) : const Color(0xFFF97316);
                                      actionIcon = isInstant ? Icons.bolt_rounded : Icons.warning_amber_rounded;
                                      actionColor = isInstant ? const Color(0xFFD97706) : const Color(0xFFEA580C);
                                      actionLabel = isInstant ? '⚡ Instant Notice Shown' : '🔔 Reminder Shown';
                                    } else if (action == 'opened') {
                                      badgeBg = isDark ? const Color(0xFF1F2937) : const Color(0xFFF3F4F6);
                                      badgeBorder = const Color(0xFF10B981);
                                      actionIcon = Icons.login_rounded;
                                      actionColor = const Color(0xFF10B981);
                                      actionLabel = '📱 Logged In';
                                    } else {
                                      badgeBg = isDark ? const Color(0xFF1F2937) : const Color(0xFFF3F4F6);
                                      badgeBorder = isDark ? Colors.white12 : Colors.black12;
                                      actionIcon = Icons.check_circle_outline_rounded;
                                      actionColor = const Color(0xFF10B981);
                                      actionLabel = '✔️ Up-to-Date';
                                    }

                                    return Container(
                                      margin: const EdgeInsets.only(right: 8),
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: badgeBg,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: badgeBorder),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            actionIcon,
                                            size: 13,
                                            color: actionColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            hb.masjidName.isNotEmpty ? hb.masjidName : hb.masjidId,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              fontFamily: urduFont,
                                              color: isDark ? Colors.white : Colors.black87,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            formatHeartbeatWhen(hb),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              color: isDark ? Colors.white60 : Colors.black54,
                                            ),
                                          ),
                                          if (hb.appVersion.isNotEmpty) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Text(
                                                hb.appVersion,
                                                style: TextStyle(
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: isDark ? Colors.white70 : Colors.black54,
                                                ),
                                              ),
                                            ),
                                          ],
                                          const SizedBox(width: 5),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: actionColor.withValues(alpha: 0.18),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              actionLabel,
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                                color: actionColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          );
                        } else {
                          return Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: Row(
                              children: [
                                const SizedBox(width: 2),
                                Icon(Icons.info_outline_rounded, size: 11, color: isDark ? Colors.white38 : Colors.black38),
                                const SizedBox(width: 4),
                                Text(
                                  _activityTab == 1
                                      ? t('No linked Imam check-ins recorded yet', 'ابھی تک کسی لنک مسجد کا چیک ان ریکارڈ نہیں ہوا')
                                      : t('No Imam check-ins yet today (Linked mosques appear here live)', 'آج ابھی تک کسی امام کا چیک ان نہیں ہوا (لنک مساجد یہاں لائیو نظر آئیں گی)'),
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontFamily: urduFont,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                      }(),
                       ],
                    ],
                  ),
                   ),
                ),

                // 2. Master PIN Status Banner
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E282A) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFD97706).withValues(alpha: 0.35)
                          : const Color(0xFFD97706).withValues(alpha: 0.25),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD97706).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(Icons.admin_panel_settings_rounded, size: 16, color: Color(0xFFD97706)),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        t('Master PIN: ', 'ماسٹر پن: '),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: urduFont,
                          color: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                      Text(
                        JamaatTimesService.instance.masterAdminPin,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          fontFamily: 'monospace',
                          letterSpacing: 1.2,
                          color: Color(0xFFD97706),
                        ),
                      ),
                      const Spacer(),
                      InkWell(
                        onTap: _showChangeMasterPinDialog,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.edit_rounded,
                                size: 13,
                                color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                t('Change', 'تبدیل کریں'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: urduFont,
                                  color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 3 & 4. Search Bar & Filter Chips
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Column(
                    children: [
                      TextField(
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: t('Search masjid name or area...', 'مسجد کا نام یا علاقہ تلاش کریں...'),
                          hintStyle: TextStyle(
                            color: isDark ? Colors.white38 : Colors.black38,
                            fontSize: 13,
                            fontFamily: urduFont,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1E282A) : Colors.white,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white12 : Colors.black12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _buildFilterChip('all', t('All (${allMasajid.length})', 'تمام (${allMasajid.length})'), isDark, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'wa_sent',
                              t('💬 WA Sent ($totalWaSent)', '💬 واٹس ایپ بھیجا ($totalWaSent)'),
                              isDark,
                              accentColor: const Color(0xFF16A34A),
                              highlightWhenInactive: totalWaSent > 0,
                              urduFont: urduFont,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'wa_not_sent',
                              t('⏳ WA Not Sent ($totalWaNotSent)', '⏳ واٹس ایپ باقی ($totalWaNotSent)'),
                              isDark,
                              accentColor: const Color(0xFF0284C7),
                              highlightWhenInactive: totalWaSent > 0 && totalWaNotSent > 0,
                              urduFont: urduFont,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'stale_wa_not_sent',
                              t('⚠️ Overdue & No WA ($totalOverdueWaNotSent)', '⚠️ زائد مدت و واٹس ایپ باقی ($totalOverdueWaNotSent)'),
                              isDark,
                              accentColor: const Color(0xFFDC2626),
                              highlightWhenInactive: totalOverdueWaNotSent > 0,
                              urduFont: urduFont,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'imam_confirmed',
                              t('✔️ Timings OK ($totalImamConfirmed)', '✔️ اوقات درست ($totalImamConfirmed)'),
                              isDark,
                              accentColor: const Color(0xFF059669),
                              highlightWhenInactive: totalImamConfirmed > 0,
                              urduFont: urduFont,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'imam_later',
                              t('🟡 Remind Later ($totalImamLater)', '🟡 بعد میں ($totalImamLater)'),
                              isDark,
                              accentColor: const Color(0xFFD97706),
                              highlightWhenInactive: totalImamLater > 0,
                              urduFont: urduFont,
                            ),
                            if (totalImamNoticeShown > 0 || _filter == 'imam_shown') ...[
                              const SizedBox(width: 8),
                              _buildFilterChip(
                                'imam_shown',
                                t('🔔 Notice Shown ($totalImamNoticeShown)', '🔔 نوٹس دکھایا گیا ($totalImamNoticeShown)'),
                                isDark,
                                accentColor: const Color(0xFFEA580C),
                                highlightWhenInactive: totalImamNoticeShown > 0,
                                urduFont: urduFont,
                              ),
                            ],
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              'imam_photos',
                              t('📷 Imam Photos ($totalImamPhotos)', '📷 امام تصاویر ($totalImamPhotos)'),
                              isDark,
                              accentColor: const Color(0xFF7C3AED),
                              highlightWhenInactive: totalImamPhotos > 0,
                              urduFont: urduFont,
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip('today', t('Today ($updatedToday)', 'آج ($updatedToday)'), isDark, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip('week', t('This Week ($updatedThisWeek)', 'اس ہفتے ($updatedThisWeek)'), isDark, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip('month', t('This Month ($updatedThisMonth)', 'اس ماہ ($updatedThisMonth)'), isDark, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip('stale', t('> $overdueDays Days ($notUpdatedOverdue)', '> $overdueDays دن ($notUpdatedOverdue)'), isDark, isAlert: notUpdatedOverdue > 0, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip('default', t('Unchanged ($totalDefault)', 'غیر تبدیل شدہ ($totalDefault)'), isDark, urduFont: urduFont),
                            const SizedBox(width: 8),
                            _buildFilterChip('hidden', t('Hidden ($totalHidden)', 'پوشیدہ ($totalHidden)'), isDark, isAlert: totalHidden > 0, urduFont: urduFont),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            secondChild: const SizedBox.shrink(),
            crossFadeState: _showTopHeaderControls ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            duration: const Duration(milliseconds: 250),
          ),

          // ── Imam Photos Sub-Bar (Unseen vs Daily History + Clear All Seen) ──
          if (_filter == 'imam_photos')
            Container(
              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1B2E) : const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.45 : 0.3),
                ),
              ),
              child: Row(
                children: [
                  _buildSegmentTab(
                    label: t('🟣 New ($totalImamPhotos)', '🟣 نئی ($totalImamPhotos)'),
                    isSelected: !_imamPhotosShowHistory,
                    isDark: isDark,
                    urduFont: urduFont,
                    onTap: () => setState(() => _imamPhotosShowHistory = false),
                  ),
                  const SizedBox(width: 6),
                  _buildSegmentTab(
                    label: t('📅 Daily History ($totalAllImamPhotos)', '📅 یومیہ ریکارڈ ($totalAllImamPhotos)'),
                    isSelected: _imamPhotosShowHistory,
                    isDark: isDark,
                    urduFont: urduFont,
                    onTap: () => setState(() => _imamPhotosShowHistory = true),
                  ),
                  const Spacer(),
                  if (totalImamPhotos > 0)
                    InkWell(
                      onTap: () async {
                        final sm = ScaffoldMessenger.of(context);
                        await MasjidPhotoService.instance.markAllImamPhotosSeen();
                        if (mounted) {
                          setState(() {});
                          sm.showSnackBar(
                            SnackBar(
                              content: Text(
                                useUrdu
                                    ? 'تمام نئی تصاویر دیکھی گئیں — الرٹ صفر کر دیا گیا (تصاویر محفوظ ہیں)!'
                                    : 'Cleared all seen alerts to 0 (masjid photos remain live)!',
                                style: TextStyle(fontFamily: urduFont),
                              ),
                              backgroundColor: const Color(0xFF1B4332),
                            ),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF7C3AED),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.done_all_rounded, size: 13, color: Colors.white),
                            const SizedBox(width: 4),
                            Text(
                              t('Clear Seen', 'صاف کریں'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                fontFamily: urduFont,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

          // ── List of Masajid with Update Timestamps ──────────────
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _filter == 'imam_photos' && !_imamPhotosShowHistory
                              ? t('All Imam photo changes cleared ✓ (0 New)', 'تمام نئی تصاویر چیک ہو چکی ہیں ✓')
                              : t('No matching masajid found', 'کوئی مسجد نہیں ملی'),
                          style: TextStyle(
                            color: isDark ? Colors.white54 : Colors.black54,
                            fontSize: 14,
                            fontFamily: urduFont,
                          ),
                        ),
                        if (_filter == 'imam_photos' && !_imamPhotosShowHistory && totalAllImamPhotos > 0) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () => setState(() => _imamPhotosShowHistory = true),
                            icon: const Icon(Icons.history_rounded, size: 16),
                            label: Text(
                              t('View Daily Photo History ($totalAllImamPhotos)', 'یومیہ ریکارڈ دیکھیں ($totalAllImamPhotos)'),
                              style: TextStyle(fontFamily: urduFont, fontSize: 12),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final isOverdue = !item.masjid.isHidden &&
                          (item.latestDate == null || item.latestDate!.isBefore(overdueCutoff));

                      Widget? dayGroupHeader;
                      if (_filter == 'imam_photos') {
                        final curGroup = MasjidPhotoService.instance.getPhoto(item.masjid.id)?.dayGroupKey ?? 'older';
                        final prevGroup = index > 0
                            ? (MasjidPhotoService.instance.getPhoto(filtered[index - 1].masjid.id)?.dayGroupKey ?? 'older')
                            : null;
                        if (curGroup != prevGroup) {
                          final groupLabel = switch (curGroup) {
                            'today' => t('⚡ Today', '⚡ آج تبدیل شدہ تصاویر'),
                            'yesterday' => t('📅 Yesterday', '📅 کل تبدیل شدہ تصاویر'),
                            'week' => t('🗓️ This Week', '🗓️ اس ہفتے'),
                            _ => t('🗂️ Earlier Dates', '🗂️ سابقہ تاریخیں'),
                          };
                          dayGroupHeader = Padding(
                            padding: EdgeInsets.only(top: index == 0 ? 2 : 8, bottom: 8),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.25 : 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    groupLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: urduFont,
                                      color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF6D28D9),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                      }

                      final card = _buildMasjidLogCard(
                        context: context,
                        settings: settings,
                        masjid: item.masjid,
                        timing: item.timing,
                        latestDate: item.latestDate,
                        updatedPrayers: item.updatedPrayers,
                        heartbeat: item.heartbeat,
                        imamState: item.imamState,
                        waRecord: item.waRecord,
                        waSentActive: item.waSentActive,
                        isOverdue: isOverdue,
                        isDark: isDark,
                        useUrdu: useUrdu,
                        urduFont: urduFont,
                      );

                      if (dayGroupHeader != null) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [dayGroupHeader, card],
                        );
                      }
                      return card;
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statChip(String text, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }

  Widget _statChipRow({
    required IconData icon,
    required Color color,
    required String label,
    required List<Widget> chips,
    required bool isDark,
    String? urduFont,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              fontFamily: urduFont,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: chips),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentTab({
    required String label,
    String? countBadge,
    required bool isSelected,
    required bool isDark,
    String? urduFont,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF1B4332) : const Color(0xFFE8F5E9))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          border: isSelected
              ? Border.all(
                  color: isDark ? const Color(0xFF2D6A4F) : const Color(0xFFA5D6A7),
                  width: 1,
                )
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                fontFamily: urduFont,
                color: isSelected
                    ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                    : (isDark ? Colors.white60 : Colors.black54),
              ),
            ),
            if (countBadge != null) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark ? const Color(0xFF2D6A4F) : const Color(0xFF81C784))
                      : (isDark ? Colors.white12 : Colors.black12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  countBadge,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isDark ? Colors.white70 : Colors.black54),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// All-time (each device once) + Today (users & opens) breakdowns with clean tab toggle.
  Widget _buildActivityBreakdown(bool isDark, String? urduFont, String Function(String, String) t) {
    final d = _dailyStats;
    final l = _lifetimeStats;
    final hasToday = d != null && d.totalOpens > 0;
    final hasLife = l != null && l.totalDevices > 0;
    if (!hasToday && !hasLife) return const SizedBox.shrink();

    final todayUsers = d?.totalUsers ?? 0;
    final effectiveLifetime = math.max(l?.totalDevices ?? 0, todayUsers);

    List<String> sortedKeys(Map<String, int> m) =>
        m.keys.toList()..sort((a, b) => (m[b] ?? 0).compareTo(m[a] ?? 0));

    List<Widget> lifeChips(Map<String, int> m, Color c) {
      return sortedKeys(m).map((k) {
        final n = m[k] ?? 0;
        final pct = effectiveLifetime > 0 ? (math.min(n, effectiveLifetime) / effectiveLifetime * 100).toStringAsFixed(0) : '0';
        return _statChip('$k: $n ${t("Devices", "ڈیوائس")} ($pct%)', c);
      }).toList();
    }

    List<Widget> todayChips(Map<String, int> users, Map<String, int> opens, Color c) {
      return sortedKeys(users).map((k) {
        final u = users[k] ?? 0;
        final o = opens[k] ?? u;
        return _statChip('$k: $u ${t("Users", "صارف")} · $o ${t("Opens", "کھولی")}', c);
      }).toList();
    }

    final rows = <Widget>[];

    // 1. Tab Toggle Header: [ ⚡ Today ]  [ 🌐 All-Time ]
    rows.add(
      Row(
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSegmentTab(
                  label: '⚡ ${t("Today", "آج")}',
                  countBadge: hasToday ? '$todayUsers' : null,
                  isSelected: _activityTab == 0,
                  isDark: isDark,
                  urduFont: urduFont,
                  onTap: () => setState(() => _activityTab = 0),
                ),
                const SizedBox(width: 4),
                _buildSegmentTab(
                  label: '🌐 ${t("All-Time", "کل ریکارڈ")}',
                  countBadge: '$effectiveLifetime',
                  isSelected: _activityTab == 1,
                  isDark: isDark,
                  urduFont: urduFont,
                  onTap: () => setState(() => _activityTab = 1),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // 2. Active Tab Content
    if (_activityTab == 0) {
      // ── TODAY VIEW ──
      rows.add(
        Row(
          children: [
            Icon(Icons.bolt_rounded, size: 14, color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46)),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '$todayUsers ${t("Active Today", "آج فعال صارفین")} · ${d?.totalOpens ?? 0} ${t("Total Opens", "کل کھولی گئی")}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  fontFamily: urduFont,
                  color: isDark ? const Color(0xFFA7F3D0) : const Color(0xFF065F46),
                ),
              ),
            ),
          ],
        ),
      );

      if (d != null && d.userVersionCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.system_update_rounded,
          color: const Color(0xFF2563EB),
          label: '${t("Versions", "ورژن")}:',
          chips: todayChips(d.userVersionCounts, d.openVersionCounts, const Color(0xFF2563EB)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
      if (d != null && d.userCityCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.location_on_rounded,
          color: const Color(0xFF059669),
          label: '${t("Cities", "شہر")}:',
          chips: todayChips(d.userCityCounts, d.openCityCounts, const Color(0xFF059669)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
      if (d != null && d.userCountryCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.public_rounded,
          color: const Color(0xFFD97706),
          label: '${t("Countries", "ممالک")}:',
          chips: todayChips(d.userCountryCounts, d.openCountryCounts, const Color(0xFFD97706)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
    } else {
      // ── ALL-TIME VIEW ──
      rows.add(
        Row(
          children: [
            Icon(Icons.devices_rounded, size: 14, color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF)),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '$effectiveLifetime ${t("Total Devices Ever Installed", "کل انسٹال شدہ ڈیوائسز")}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  fontFamily: urduFont,
                  color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1E40AF),
                ),
              ),
            ),
          ],
        ),
      );

      if (l != null && l.versionCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.system_update_rounded,
          color: const Color(0xFF2563EB),
          label: '${t("Versions", "ورژن")}:',
          chips: lifeChips(l.versionCounts, const Color(0xFF2563EB)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
      if (l != null && l.cityCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.location_on_rounded,
          color: const Color(0xFF059669),
          label: '${t("Cities", "شہر")}:',
          chips: lifeChips(l.cityCounts, const Color(0xFF059669)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
      if (l != null && l.countryCounts.isNotEmpty) {
        rows.add(_statChipRow(
          icon: Icons.public_rounded,
          color: const Color(0xFFD97706),
          label: '${t("Countries", "ممالک")}:',
          chips: lifeChips(l.countryCounts, const Color(0xFFD97706)),
          isDark: isDark,
          urduFont: urduFont,
        ));
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isDark ? Colors.black.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: rows,
        ),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
    String? urduFont,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: isDark ? 0.08 : 0.15),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const Spacer(),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 10.5,
                color: Colors.white70,
                fontWeight: FontWeight.w500,
                fontFamily: urduFont,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(
    String key,
    String label,
    bool isDark, {
    bool isAlert = false,
    Color? accentColor,
    bool highlightWhenInactive = false,
    String? urduFont,
  }) {
    final selected = _filter == key;
    final activeBg = accentColor ??
        (isAlert
            ? const Color(0xFFC62828)
            : (isDark ? const Color(0xFF2E7D32) : const Color(0xFF1B4332)));
    final inactiveBorder = accentColor != null && highlightWhenInactive
        ? accentColor.withValues(alpha: 0.65)
        : (isAlert
            ? const Color(0xFFEF4444).withValues(alpha: 0.5)
            : (isDark ? Colors.white12 : Colors.black12));
    final inactiveText = accentColor != null && highlightWhenInactive
        ? (isDark ? const Color(0xFFC4B5FD) : accentColor)
        : (isAlert
            ? const Color(0xFFEF4444)
            : (isDark ? Colors.white70 : Colors.black87));

    return GestureDetector(
      onTap: () => setState(() => _filter = (selected && key != 'all') ? 'all' : key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? activeBg
              : (accentColor != null && highlightWhenInactive
                  ? accentColor.withValues(alpha: isDark ? 0.16 : 0.08)
                  : (isDark ? const Color(0xFF1E282A) : Colors.white)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Colors.transparent : inactiveBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: (selected || (accentColor != null && highlightWhenInactive))
                ? FontWeight.bold
                : FontWeight.normal,
            fontFamily: urduFont,
            color: selected ? Colors.white : inactiveText,
          ),
        ),
      ),
    );
  }

  Widget _buildMasjidLogCard({
    required BuildContext context,
    required SettingsProvider settings,
    required JamaatMasjidInfo masjid,
    required JamaatTiming timing,
    required DateTime? latestDate,
    required List<String> updatedPrayers,
    ImamHeartbeat? heartbeat,
    String? imamState,
    WhatsAppSentRecord? waRecord,
    bool waSentActive = false,
    bool isOverdue = false,
    required bool isDark,
    bool useUrdu = false,
    String? urduFont,
  }) {
    final hasUpdates = latestDate != null;
    final String displayName = useUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    final String displayAddress = useUrdu ? masjid.getAddressFor('urdu') : masjid.addressKey;
    String t(String en, String ur) => useUrdu ? ur : en;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: masjid.isHidden
            ? (isDark ? const Color(0xFF221A1B) : const Color(0xFFFFF5F5))
            : (isDark ? const Color(0xFF1E282A) : Colors.white),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: masjid.isHidden
              ? (isDark ? const Color(0xFFF87171).withValues(alpha: 0.6) : const Color(0xFFEF4444).withValues(alpha: 0.4))
              : (hasUpdates
                  ? (isDark
                      ? const Color(0xFF81C784).withValues(alpha: 0.5)
                      : const Color(0xFF2E7D32).withValues(alpha: 0.35))
                  : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06))),
          width: (hasUpdates || masjid.isHidden) ? 1.4 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Header: Name & Update Badge ──────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            displayName,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              fontFamily: urduFont,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: () async {
                            final updated = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DeveloperAddMasjidScreen(initialMasjid: masjid),
                              ),
                            );
                            if (updated == true) {
                              _refreshData();
                            }
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_note_rounded,
                                  size: 16,
                                  color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  t('Edit Info', 'ترمیم کریں'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: urduFont,
                                    color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      displayAddress,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontFamily: urduFont,
                        color: isDark ? Colors.white54 : Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Committee PIN display, 1-tap copy & edit
                        Builder(
                          builder: (ctx) {
                            final pin = JamaatTimesService.instance.getMasjidPin(masjid.id);
                            final hasPin = pin != null && pin.isNotEmpty;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1E2D33) : const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF38BDF8).withValues(alpha: 0.3)
                                      : const Color(0xFF0284C7).withValues(alpha: 0.3),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.key_rounded, size: 12, color: Color(0xFF0284C7)),
                                  const SizedBox(width: 4),
                                  GestureDetector(
                                    onTap: hasPin
                                        ? () {
                                            Clipboard.setData(ClipboardData(text: pin));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  useUrdu ? 'پن کوڈ کاپی ہو گیا: $pin' : 'Copied PIN for ${masjid.nameKey}: $pin',
                                                  style: TextStyle(fontFamily: urduFont),
                                                ),
                                                backgroundColor: const Color(0xFF1B4332),
                                                duration: const Duration(seconds: 2),
                                              ),
                                            );
                                          }
                                        : () => _showChangeMasjidPinDialog(masjid, ''),
                                    child: Text(
                                      hasPin ? '${t('PIN', 'پن')}: $pin' : t('+ Set PIN', '+ پن درج کریں'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: hasPin ? 'monospace' : urduFont,
                                        color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
                                      ),
                                    ),
                                  ),
                                  if (hasPin) ...[
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () {
                                        Clipboard.setData(ClipboardData(text: pin));
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              useUrdu ? 'پن کوڈ کاپی ہو گیا: $pin' : 'Copied PIN for ${masjid.nameKey}: $pin',
                                              style: TextStyle(fontFamily: urduFont),
                                            ),
                                            backgroundColor: const Color(0xFF1B4332),
                                            duration: const Duration(seconds: 2),
                                          ),
                                        );
                                      },
                                      child: Icon(
                                        Icons.copy_rounded,
                                        size: 11,
                                        color: isDark ? Colors.white60 : Colors.black45,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 5),
                                  GestureDetector(
                                    onTap: () => _showChangeMasjidPinDialog(masjid, pin ?? ''),
                                    child: Icon(
                                      Icons.edit_rounded,
                                      size: 12,
                                      color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        // Imam / Muazan / Committee Contacts (Up to 3 Contacts)
                        Builder(
                          builder: (ctx) {
                            final contacts = JamaatTimesService.instance.getMasjidContacts(masjid.id);
                            if (contacts.isEmpty) {
                              return GestureDetector(
                                onTap: () => _showChangeMasjidContactsDialog(masjid, const []),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF064E3B).withValues(alpha: 0.25)
                                        : const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF34D399).withValues(alpha: 0.35)
                                          : const Color(0xFF059669).withValues(alpha: 0.35),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.person_add_alt_1_rounded,
                                        size: 12,
                                        color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        t('+ Add Contacts (3)', '+ رابطے درج کریں (3)'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: urduFont,
                                          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            return Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                for (int ci = 0; ci < contacts.length; ci++)
                                  Container(
                                    constraints: BoxConstraints(
                                      maxWidth: MediaQuery.of(context).size.width - 64,
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF064E3B).withValues(alpha: 0.35)
                                          : const Color(0xFFECFDF5),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isDark
                                            ? const Color(0xFF34D399).withValues(alpha: 0.35)
                                            : const Color(0xFF059669).withValues(alpha: 0.35),
                                        width: 0.8,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          (waSentActive && waRecord?.phone == contacts[ci].phone)
                                              ? Icons.mark_chat_read_rounded
                                              : Icons.phone_android_rounded,
                                          size: 11.5,
                                          color: (waSentActive && waRecord?.phone == contacts[ci].phone)
                                              ? const Color(0xFF16A34A)
                                              : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857)),
                                        ),
                                        const SizedBox(width: 3),
                                        Flexible(
                                          child: GestureDetector(
                                            onTap: () => _contactImam(masjid, contacts[ci].phone, personName: contacts[ci].name),
                                            child: contacts[ci].name.isNotEmpty
                                                ? Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          contacts[ci].name,
                                                          overflow: TextOverflow.ellipsis,
                                                          maxLines: 1,
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight: FontWeight.bold,
                                                            fontFamily: 'monospace',
                                                            color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                                          ),
                                                        ),
                                                      ),
                                                      Text(
                                                        ': ${contacts[ci].phone}',
                                                        style: TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.bold,
                                                          fontFamily: 'monospace',
                                                          color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                                        ),
                                                      ),
                                                    ],
                                                  )
                                                : Text(
                                                    contacts[ci].phone,
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.bold,
                                                      fontFamily: 'monospace',
                                                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                                                    ),
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () {
                                            Clipboard.setData(ClipboardData(text: contacts[ci].phone));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  useUrdu ? 'نمبر کاپی ہو گیا: ${contacts[ci].phone}' : 'Copied ${contacts[ci].name}: ${contacts[ci].phone}',
                                                  style: TextStyle(fontFamily: urduFont),
                                                ),
                                                backgroundColor: const Color(0xFF1B4332),
                                                duration: const Duration(seconds: 2),
                                              ),
                                            );
                                          },
                                          child: Icon(
                                            Icons.copy_rounded,
                                            size: 10.5,
                                            color: isDark ? Colors.white60 : Colors.black45,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                GestureDetector(
                                  onTap: () => _showChangeMasjidContactsDialog(masjid, contacts),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: isDark ? const Color(0xFF1E2838) : const Color(0xFFEFF6FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Icon(
                                      Icons.edit_rounded,
                                      size: 12,
                                      color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        // Developer Private Note Badge
                        Builder(
                          builder: (ctx) {
                            final devNote = JamaatTimesService.instance.getMasjidDevNote(masjid.id);
                            final hasNote = devNote != null && devNote.isNotEmpty;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF78350F).withValues(alpha: 0.3)
                                    : const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFFFBBF24).withValues(alpha: 0.35)
                                      : const Color(0xFFD97706).withValues(alpha: 0.35),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.sticky_note_2_rounded,
                                    size: 12,
                                    color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: GestureDetector(
                                      onTap: () => _showChangeMasjidDevNoteDialog(masjid, devNote ?? ''),
                                      child: Text(
                                        hasNote ? devNote : t('+ Note', '+ نوٹ'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: urduFont,
                                          color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  GestureDetector(
                                    onTap: () => _showChangeMasjidDevNoteDialog(masjid, devNote ?? ''),
                                    child: Icon(
                                      Icons.edit_rounded,
                                      size: 12,
                                      color: isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        // Quick Masjid Location (Google Maps Link / GPS) badge
                        Builder(
                          builder: (context) {
                            final mapUrl = JamaatTimesService.instance.getMasjidMapUrl(masjid.id);
                            final hasMap = mapUrl != null && mapUrl.isNotEmpty;
                            return Material(
                              color: Colors.transparent,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => _showChangeMasjidLocationDialog(masjid, mapUrl ?? ''),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: hasMap
                                        ? (isDark ? const Color(0xFF0284C7).withValues(alpha: 0.25) : const Color(0xFFE0F2FE))
                                        : (isDark ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.04)),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: hasMap
                                          ? const Color(0xFF0284C7).withValues(alpha: 0.45)
                                          : (isDark ? Colors.white24 : Colors.black12),
                                      width: 0.9,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.location_on_rounded,
                                        size: 13,
                                        color: hasMap
                                            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1))
                                            : (isDark ? Colors.white60 : Colors.black54),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        hasMap ? t('Map ✓', 'لوکیشن ✓') : t('+ Location', '+ لوکیشن'),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: urduFont,
                                          color: hasMap
                                              ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1))
                                              : (isDark ? Colors.white60 : Colors.black54),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.edit_rounded,
                                        size: 11.5,
                                        color: hasMap
                                            ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1))
                                            : (isDark ? Colors.white54 : Colors.black45),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        // Quick Masjid Exterior Photo badge (highlights purple ONLY when unseen Imam upload)
                        Builder(
                          builder: (context) {
                            final photoRec = MasjidPhotoService.instance.getPhoto(masjid.id);
                            final hasPhoto = photoRec != null;
                            final isUnseenImam = MasjidPhotoService.instance.isUnseenImamPhoto(masjid.id);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isUnseenImam
                                    ? (isDark ? const Color(0xFF7C3AED).withValues(alpha: 0.28) : const Color(0xFFF3E8FF))
                                    : hasPhoto
                                        ? (isDark ? const Color(0xFF10B981).withValues(alpha: 0.22) : const Color(0xFFECFDF5))
                                        : (isDark ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.04)),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: isUnseenImam
                                      ? const Color(0xFF8B5CF6).withValues(alpha: 0.55)
                                      : hasPhoto
                                          ? const Color(0xFF10B981).withValues(alpha: 0.45)
                                          : (isDark ? Colors.white24 : Colors.black12),
                                  width: 0.8,
                                ),
                              ),
                              child: GestureDetector(
                                onTap: () => _showManageMasjidPhotoDialog(masjid),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.photo_camera_rounded,
                                      size: 12,
                                      color: isUnseenImam
                                          ? (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9))
                                          : hasPhoto
                                              ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857))
                                              : (isDark ? Colors.white60 : Colors.black54),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isUnseenImam
                                          ? t('Imam Photo (New)', 'امام نئی تصویر')
                                          : hasPhoto
                                              ? t('Photo ✓', 'تصویر ✓')
                                              : t('+ Photo', '+ تصویر'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: urduFont,
                                        color: isUnseenImam
                                            ? (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9))
                                            : hasPhoto
                                                ? (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857))
                                                : (isDark ? Colors.white60 : Colors.black54),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // Edit & Sync to Gist button
                        GestureDetector(
                          onTap: () => _showEditTimingsSheet(masjid, timing),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF2E7D32).withValues(alpha: 0.25)
                                  : const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF2E7D32).withValues(alpha: 0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_calendar_rounded,
                                  size: 12,
                                  color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  t('Edit & Sync Gist', 'اوقات تبدیل کریں'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: urduFont,
                                    color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Edit Mosque Info (Name, Address, 10 Languages) button
                        GestureDetector(
                          onTap: () async {
                            final updated = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DeveloperAddMasjidScreen(initialMasjid: masjid),
                              ),
                            );
                            if (updated == true) {
                              _refreshData();
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E2838)
                                  : const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: const Color(0xFF3B82F6).withValues(alpha: 0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.edit_note_rounded,
                                  size: 13,
                                  color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  t('Edit Info (10 Langs)', '10 زبانوں میں معلومات'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: urduFont,
                                    color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Hide / Unhide toggle button
                        GestureDetector(
                          onTap: () => _confirmToggleHidden(masjid, hide: !masjid.isHidden),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: masjid.isHidden
                                  ? (isDark
                                      ? const Color(0xFF1E2D24)
                                      : const Color(0xFFDCFCE7))
                                  : (isDark
                                      ? const Color(0xFF332022)
                                      : const Color(0xFFFEE2E2)),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: masjid.isHidden
                                    ? (isDark
                                        ? const Color(0xFF4ADE80).withValues(alpha: 0.4)
                                        : const Color(0xFF16A34A).withValues(alpha: 0.4))
                                    : (isDark
                                        ? const Color(0xFFF87171).withValues(alpha: 0.4)
                                        : const Color(0xFFEF4444).withValues(alpha: 0.4)),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  masjid.isHidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                                  size: 12,
                                  color: masjid.isHidden
                                      ? (isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D))
                                      : (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626)),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  masjid.isHidden ? t('Unhide', 'ظاہر کریں') : t('Hide', 'پوشیدہ کریں'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: urduFont,
                                    color: masjid.isHidden
                                        ? (isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D))
                                        : (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Permanent Delete button
                        GestureDetector(
                          onTap: () => _confirmDeleteMasjid(masjid),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF3B1518) : const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                                    : const Color(0xFFB91C1C).withValues(alpha: 0.4),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.delete_forever_rounded,
                                  size: 12,
                                  color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  t('Delete', 'حذف کریں'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: urduFont,
                                    color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        // Auto Notice Enable/Disable toggle button
                        Builder(
                          builder: (ctx) {
                            final isNoticeOn = JamaatTimesService.instance.isAutoNoticeEnabled(masjid.id);
                            return GestureDetector(
                              onTap: () async {
                                await JamaatTimesService.instance.setAutoNoticeEnabled(masjid.id, !isNoticeOn);
                                setState(() {});
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        !isNoticeOn
                                            ? (useUrdu ? 'اس مسجد کے لیے آٹو نوٹس فعال کر دیا گیا!' : 'Auto notice enabled for ${masjid.nameKey}')
                                            : (useUrdu ? 'اس مسجد کے لیے آٹو نوٹس بند کر دیا گیا!' : 'Auto notice disabled for ${masjid.nameKey}'),
                                        style: TextStyle(fontFamily: urduFont),
                                      ),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isNoticeOn
                                      ? (isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5E9))
                                      : (isDark ? const Color(0xFF2D2F33) : const Color(0xFFF3F4F6)),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isNoticeOn
                                        ? const Color(0xFF2E7D32).withValues(alpha: 0.5)
                                        : Colors.grey.withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isNoticeOn ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
                                      size: 12,
                                      color: isNoticeOn
                                          ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                          : (isDark ? Colors.white54 : Colors.grey[600]),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isNoticeOn ? t('Notice: ON', 'آٹو نوٹس: آن') : t('Notice: OFF', 'آٹو نوٹس: آف'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: urduFont,
                                        color: isNoticeOn
                                            ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                            : (isDark ? Colors.white60 : Colors.grey[700]),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // Force Instant Notice per-masjid toggle button
                        Builder(
                          builder: (ctx) {
                            final isInstantOn = ImamNoticeService.settings.forceInstantMasjids.contains(masjid.id);
                            return GestureDetector(
                              onTap: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final s = ImamNoticeService.settings;
                                if (isInstantOn) {
                                  s.forceInstantMasjids.remove(masjid.id);
                                } else {
                                  s.forceInstantMasjids.add(masjid.id);
                                }
                                await ImamNoticeService.syncSettingsToFirestore(s);
                                if (mounted) {
                                  setState(() {});
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        !isInstantOn
                                            ? (useUrdu ? 'اس مسجد کے لیے فوری نوٹس فعال کر دیا گیا!' : 'Force instant notice enabled for ${masjid.nameKey}')
                                            : (useUrdu ? 'اس مسجد کے لیے فوری نوٹس ختم کر دیا گیا!' : 'Force instant notice disabled for ${masjid.nameKey}'),
                                        style: TextStyle(fontFamily: urduFont),
                                      ),
                                      backgroundColor: !isInstantOn ? const Color(0xFFD97706) : const Color(0xFF1B4332),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isInstantOn
                                      ? (isDark ? const Color(0xFF78350F).withValues(alpha: 0.4) : const Color(0xFFFEF3C7))
                                      : (isDark ? const Color(0xFF2D2F33) : const Color(0xFFF3F4F6)),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: isInstantOn
                                        ? const Color(0xFFD97706).withValues(alpha: 0.6)
                                        : Colors.grey.withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.bolt_rounded,
                                      size: 13,
                                      color: isInstantOn
                                          ? const Color(0xFFD97706)
                                          : (isDark ? Colors.white54 : Colors.grey[600]),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      isInstantOn ? t('Instant: ON', 'فوری: آن') : t('Instant: OFF', 'فوری: آف'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: urduFont,
                                        color: isInstantOn
                                            ? const Color(0xFFD97706)
                                            : (isDark ? Colors.white70 : Colors.black87),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                        // Custom Mosque Message button
                        Builder(
                          builder: (ctx) {
                            final hasCustomMsg = ImamNoticeService.settings.perMasjidCustomMessages.containsKey(masjid.id) &&
                                ImamNoticeService.settings.perMasjidCustomMessages[masjid.id]!.trim().isNotEmpty;
                            return GestureDetector(
                              onTap: () => _showCustomMasjidMessageDialog(masjid),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: hasCustomMsg
                                      ? (isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE))
                                      : (isDark ? const Color(0xFF2D2F33) : const Color(0xFFF3F4F6)),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: hasCustomMsg
                                        ? const Color(0xFF0284C7).withValues(alpha: 0.6)
                                        : Colors.grey.withValues(alpha: 0.4),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_note_rounded,
                                      size: 13,
                                      color: hasCustomMsg
                                          ? const Color(0xFF0284C7)
                                          : (isDark ? Colors.white54 : Colors.grey[600]),
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      hasCustomMsg ? t('Msg: Custom', 'پیغام: مخصوص') : t('Custom Msg', 'مخصوص پیغام'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: urduFont,
                                        color: hasCustomMsg
                                            ? const Color(0xFF0284C7)
                                            : (isDark ? Colors.white70 : Colors.black87),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (masjid.isHidden)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF450A0A) : const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark ? const Color(0xFFF87171) : const Color(0xFFEF4444),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.visibility_off_rounded,
                        size: 11,
                        color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        t('HIDDEN', 'پوشیدہ'),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                          fontFamily: urduFont,
                          color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: hasUpdates
                      ? (isDark
                          ? const Color(0xFF2E7D32).withValues(alpha: 0.25)
                          : const Color(0xFFE8F5E9))
                      : (isDark ? Colors.white10 : Colors.grey[200]),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hasUpdates
                        ? const Color(0xFF2E7D32).withValues(alpha: 0.5)
                        : Colors.transparent,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      hasUpdates ? Icons.verified_rounded : Icons.schedule_rounded,
                      size: 13,
                      color: hasUpdates ? const Color(0xFF2E7D32) : Colors.grey[600],
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hasUpdates
                          ? '${latestDate.day.toString().padLeft(2, '0')} ${_monthMap.keys.firstWhere((k) => _monthMap[k] == latestDate.month).toUpperCase()} ${latestDate.year}'
                          : t('Default', 'طے شدہ'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: hasUpdates
                            ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                            : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 10),

          // ── Imam Photo Change Alert Bar (Date/Time + Thumbnail + Clear Seen) ──
          Builder(
            builder: (_) {
              final photoRec = MasjidPhotoService.instance.getPhoto(masjid.id);
              final isUnseenPhoto = MasjidPhotoService.instance.isUnseenImamPhoto(masjid.id);
              final showInHistoryTab = _filter == 'imam_photos' &&
                  _imamPhotosShowHistory &&
                  photoRec != null &&
                  photoRec.uploadedBy == 'imam';
              if (!isUnseenPhoto && !showInHistoryTab) return const SizedBox.shrink();
              if (photoRec == null) return const SizedBox.shrink();

              final accent = isUnseenPhoto
                  ? (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF6D28D9))
                  : (isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857));
              final bg = isUnseenPhoto
                  ? (isDark ? const Color(0xFF2E1065).withValues(alpha: 0.45) : const Color(0xFFF5F3FF))
                  : (isDark ? const Color(0xFF064E3B).withValues(alpha: 0.3) : const Color(0xFFECFDF5));

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: accent.withValues(alpha: isDark ? 0.5 : 0.35),
                      width: 0.9,
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => MasjidPhotoService.showFullPhotoDialog(
                          context,
                          photoRec.bytes,
                          displayName,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(
                            photoRec.bytes,
                            width: 38,
                            height: 38,
                            fit: BoxFit.cover,
                            cacheWidth: 120,
                            gaplessPlayback: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => MasjidPhotoService.showFullPhotoDialog(
                            context,
                            photoRec.bytes,
                            displayName,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isUnseenPhoto
                                    ? t('📷 Imam Changed Masjid Photo (New)', '📷 امام نے مسجد کی تصویر اپلوڈ کی (نئی)')
                                    : t('📷 Imam Masjid Photo (✓ Seen)', '📷 امام کی اپلوڈ کردہ تصویر (✓ دیکھی گئی)'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: urduFont,
                                  color: accent,
                                ),
                              ),
                              const SizedBox(height: 1.5),
                              Text(
                                photoRec.formatWhenLabel(useUrdu: useUrdu),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontFamily: urduFont,
                                  color: isDark ? Colors.white70 : Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isUnseenPhoto) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () async {
                            await MasjidPhotoService.instance.markImamPhotoSeen(masjid.id);
                            if (mounted) setState(() {});
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF7C3AED),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.check_rounded, size: 12, color: Colors.white),
                                const SizedBox(width: 3),
                                Text(
                                  t('Clear Seen', 'صاف کریں'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: urduFont,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),

          // ── Developer WhatsApp Reminder Sent / Not Sent Bar ──
          if (!masjid.isHidden) ...[
            _buildWhatsAppStatusRow(
              masjid: masjid,
              waRecord: waRecord,
              waSentActive: waSentActive,
              isDark: isDark,
              useUrdu: useUrdu,
              urduFont: urduFont,
            ),
            const SizedBox(height: 8),
          ],

          // ── Imam 10-Day Reminder Response Status Banner ──────
          if (heartbeat != null || isOverdue) ...[
            _buildImamReminderStatusBanner(
              heartbeat: heartbeat,
              imamState: imamState,
              isOverdue: isOverdue,
              isDark: isDark,
              useUrdu: useUrdu,
              urduFont: urduFont,
            ),
            const SizedBox(height: 10),
          ],

          // ── Prayer Timings Grid ──────────────────────────────
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildPrayerPill(t('Fajr', 'فجر'), timing.fajr, timing.fajrUpdated, isDark, urduFont),
              _buildPrayerPill(t('Zuhar', 'ظہر'), timing.zuhar, timing.zuharUpdated, isDark, urduFont),
              _buildPrayerPill(t('Asar', 'عصر'), timing.asar, timing.asarUpdated, isDark, urduFont),
              _buildPrayerPill(t('Maghrib', 'مغرب'), timing.maghrib, timing.maghribNoteEn, isDark, urduFont),
              _buildPrayerPill(t('Isha', 'عشاء'), timing.isha, timing.ishaUpdated, isDark, urduFont),
              _buildPrayerPill(t('Jummah', 'جمعہ'), timing.jummah, timing.jummahUpdated, isDark, urduFont),
            ],
          ),

          // ── Specific Changed Prayers List (if any) ────────────
          if (updatedPrayers.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFFFFD54F).withValues(alpha: 0.12)
                    : const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFFFFD54F).withValues(alpha: 0.4),
                  width: 0.8,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1.5),
                    child: Icon(
                      Icons.history_rounded,
                      size: 14,
                      color: isDark ? const Color(0xFFFFD54F) : const Color(0xFFD97706),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${t('Updated: ', 'تبدیل شدہ: ')}${updatedPrayers.join(', ')}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        fontFamily: urduFont,
                        height: 1.35,
                        color: isDark ? const Color(0xFFFFD54F) : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWhatsAppStatusRow({
    required JamaatMasjidInfo masjid,
    required WhatsAppSentRecord? waRecord,
    required bool waSentActive,
    required bool isDark,
    required bool useUrdu,
    String? urduFont,
  }) {
    String t(String en, String ur) => useUrdu ? ur : en;
    final contacts = JamaatTimesService.instance.getMasjidContacts(masjid.id);

    if (waSentActive && waRecord != null) {
      final moment = _formatWaSentMoment(waRecord.sentAt);
      final who = waRecord.contactName.isNotEmpty
          ? (waRecord.phone.isNotEmpty && waRecord.phone != 'Manual'
              ? '${waRecord.contactName} (${waRecord.phone})'
              : waRecord.contactName)
          : (waRecord.phone.isNotEmpty && waRecord.phone != 'Manual'
              ? waRecord.phone
              : t('Manual mark', 'دستی نشان'));
      final accent = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
      final bg = isDark
          ? const Color(0xFF14532D).withValues(alpha: 0.42)
          : const Color(0xFFF0FDF4);

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: const Color(0xFF16A34A).withValues(alpha: isDark ? 0.5 : 0.38),
            width: 0.9,
          ),
        ),
        child: Row(
          children: [
            Icon(Icons.mark_chat_read_rounded, size: 15, color: accent),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('💬 WhatsApp Reminder Sent', '💬 واٹس ایپ یاد دہانی بھیج دی گئی'),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: urduFont,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    '$moment • $who',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: urduFont,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: () async {
                final sm = ScaffoldMessenger.of(context);
                await ImamNoticeService.unmarkWhatsAppSent(masjid.id);
                if (mounted) {
                  setState(() {});
                  sm.showSnackBar(
                    SnackBar(
                      content: Text(
                        useUrdu
                            ? 'واٹس ایپ نشان ہٹا دیا گیا (Not Sent)'
                            : 'Moved back to WhatsApp Not Sent',
                        style: TextStyle(fontFamily: urduFont),
                      ),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.undo_rounded,
                      size: 11.5,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      t('Unmark', 'ہٹائیں'),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? Colors.white70 : Colors.black87,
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

    // Not sent for current timing cycle
    final updatedAfterPreviousWa = waRecord != null && !waSentActive;
    final accent = isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
    final bg = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.black12,
          width: 0.8,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.chat_bubble_outline_rounded, size: 14, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('⏳ WhatsApp: Not Sent', '⏳ واٹس ایپ: ابھی نہیں بھیجا گیا'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFamily: urduFont,
                    color: accent,
                  ),
                ),
                if (updatedAfterPreviousWa) ...[
                  const SizedBox(height: 1),
                  Text(
                    t(
                      'Last WA ${_formatWaSentMoment(waRecord.sentAt)} → Timings updated afterwards',
                      'پچھلے واٹس ایپ (${_formatWaSentMoment(waRecord.sentAt)}) کے بعد اوقات اپڈیٹ ہوئے',
                    ),
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: urduFont,
                      color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (contacts.isNotEmpty) ...[
            InkWell(
              onTap: () {
                if (contacts.length == 1) {
                  _contactImam(masjid, contacts.first.phone, personName: contacts.first.name);
                } else {
                  _showPickContactForWhatsAppSheet(masjid, contacts);
                }
              },
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: const Color(0xFF16A34A).withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.send_rounded,
                      size: 11,
                      color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      t('Send WA', 'واٹس ایپ'),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          InkWell(
            onTap: () async {
              final primary = contacts.isNotEmpty ? contacts.first : null;
              await ImamNoticeService.markWhatsAppSent(
                masjidId: masjid.id,
                contactName: primary?.name ?? '',
                phone: primary?.phone ?? 'Manual',
              );
              if (mounted) setState(() {});
            },
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_rounded,
                    size: 12,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    t('Mark Sent', 'بھیجا گیا'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      fontFamily: urduFont,
                      color: isDark ? Colors.white70 : Colors.black87,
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

  void _showPickContactForWhatsAppSheet(JamaatMasjidInfo masjid, List<MasjidContact> contacts) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = useUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                useUrdu ? '$masjidName — کس کو واٹس ایپ بھیجنا ہے؟' : 'Send WhatsApp for $masjidName to:',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  fontFamily: urduFont,
                ),
              ),
              const SizedBox(height: 10),
              for (final c in contacts)
                ListTile(
                  dense: true,
                  leading: const CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(0x2216A34A),
                    child: Icon(Icons.chat_rounded, size: 16, color: Color(0xFF16A34A)),
                  ),
                  title: Text(
                    c.name.isNotEmpty ? c.name : (useUrdu ? 'رابطہ نمبر' : 'Contact'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontFamily: urduFont),
                  ),
                  subtitle: Text(c.phone, style: const TextStyle(fontFamily: 'monospace')),
                  trailing: const Icon(Icons.send_rounded, size: 18, color: Color(0xFF16A34A)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _contactImam(masjid, c.phone, personName: c.name);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImamReminderStatusBanner({
    required ImamHeartbeat? heartbeat,
    required String? imamState,
    required bool isOverdue,
    required bool isDark,
    required bool useUrdu,
    String? urduFont,
  }) {
    String t(String en, String ur) => useUrdu ? ur : en;

    IconData icon;
    Color accent;
    Color bg;
    String title;
    String subtitle = '';

    if (imamState == 'confirmed' && heartbeat != null) {
      final moment = _formatImamMoment(heartbeat, useReminderMoment: true);
      final isActive = heartbeat.isConfirmedWindowActive;
      String windowNote = '';
      if (isActive && heartbeat.reminderSnoozedUntil != null) {
        final daysLeft = math.max(1, heartbeat.reminderSnoozedUntil!.difference(DateTime.now()).inDays + 1);
        windowNote = useUrdu ? ' • ۵ دن تصدیق فعال ($daysLeft دن باقی)' : ' • 5d quiet active (${daysLeft}d left)';
      } else if (!isActive) {
        windowNote = useUrdu ? ' • ۵ دن کی مدت مکمل' : ' • 5d quiet window ended';
      }
      icon = Icons.verified_user_rounded;
      accent = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
      bg = isDark ? const Color(0xFF064E3B).withValues(alpha: 0.45) : const Color(0xFFECFDF5);
      title = t('✔️ Imam Confirmed: Timings are Okay', '✔️ امام کی تصدیق: اوقات بالکل درست ہیں');
      subtitle = '$moment$windowNote';
    } else if (imamState == 'later' && heartbeat != null) {
      final moment = _formatImamMoment(heartbeat, useReminderMoment: true);
      final stillSnoozed = heartbeat.reminderSnoozedUntil != null &&
          DateTime.now().isBefore(heartbeat.reminderSnoozedUntil!);
      final snoozeNote = stillSnoozed
          ? (useUrdu ? ' • کل دوبارہ یاد دہانی آئے گی' : ' • Snoozed until tomorrow')
          : (useUrdu ? ' • دوبارہ یاد دہانی واجب' : ' • Due for next reminder');
      icon = Icons.snooze_rounded;
      accent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      bg = isDark ? const Color(0xFF78350F).withValues(alpha: 0.45) : const Color(0xFFFFFBEB);
      title = t('🟡 Imam Selected: Remind Later', '🟡 امام کا انتخاب: بعد میں (Remind Later)');
      subtitle = '$moment$snoozeNote';
    } else if (imamState == 'notice_shown' && heartbeat != null) {
      final moment = _formatImamMoment(heartbeat);
      icon = Icons.notifications_active_rounded;
      accent = isDark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
      bg = isDark ? const Color(0xFF7C2D12).withValues(alpha: 0.45) : const Color(0xFFFFF7ED);
      title = t('🔔 10-Day Reminder Shown — No Selection Yet', '🔔 ۱۰ دن کی یاد دہانی دکھائی گئی — انتخاب باقی');
      subtitle = moment;
    } else if (imamState == 'editing' && heartbeat != null) {
      final moment = _formatImamMoment(heartbeat);
      icon = Icons.edit_calendar_rounded;
      accent = isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
      bg = isDark ? const Color(0xFF1E3A8A).withValues(alpha: 0.4) : const Color(0xFFEFF6FF);
      title = t('✏️ Imam Opened Timing Editor', '✏️ امام اوقات تبدیل کر رہے ہیں');
      subtitle = moment;
    } else if (imamState == 'updated' && heartbeat != null && !isOverdue) {
      final moment = _formatImamMoment(heartbeat, useReminderMoment: true);
      icon = Icons.check_circle_outline_rounded;
      accent = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF065F46);
      bg = isDark ? const Color(0xFF064E3B).withValues(alpha: 0.25) : const Color(0xFFF0FDF4);
      title = t('⏱️ Imam Updated Timings in App', '⏱️ امام نے ایپ میں اوقات اپڈیٹ کیے');
      subtitle = moment;
    } else if (heartbeat != null) {
      final moment = _formatImamMoment(heartbeat);
      icon = isOverdue ? Icons.pending_actions_rounded : Icons.phone_iphone_rounded;
      accent = isOverdue
          ? (isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C))
          : (isDark ? Colors.white60 : Colors.black54);
      bg = isOverdue
          ? (isDark ? const Color(0xFF450A0A).withValues(alpha: 0.4) : const Color(0xFFFEF2F2))
          : (isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC));
      title = isOverdue
          ? t('⚠️ Overdue — No Reminder Response Yet', '⚠️ ۱۰ دن سے زائد — امام کا جواب ابھی موصول نہیں ہوا')
          : t('📱 Imam Device Linked', '📱 امام کا فون منسلک ہے');
      subtitle = '${t("Last app open: ", "آخری بار ایپ کھولی: ")}$moment';
    } else {
      icon = Icons.link_off_rounded;
      accent = isDark ? Colors.white54 : Colors.grey.shade700;
      bg = isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC);
      title = t('ℹ️ Overdue — No Imam Device Linked Yet', 'ℹ️ ۱۰ دن سے زائد — اس مسجد کے امام کا فون ابھی منسلک نہیں');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.45 : 0.35),
          width: 0.9,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    fontFamily: urduFont,
                    color: accent,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: urduFont,
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerPill(String name, String time, String updatedDate, bool isDark, [String? urduFont]) {
    final isUpdated = updatedDate.isNotEmpty;
    return Expanded(
      child: Column(
        children: [
          Text(
            name,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              fontFamily: urduFont,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: isUpdated
                  ? (isDark
                      ? const Color(0xFF2E7D32).withValues(alpha: 0.3)
                      : const Color(0xFFE8F5E9))
                  : (isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF5F5F5)),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isUpdated
                    ? const Color(0xFF2E7D32).withValues(alpha: 0.4)
                    : Colors.transparent,
                width: 0.6,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              time,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isUpdated ? FontWeight.bold : FontWeight.w500,
                color: isUpdated
                    ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                    : (isDark ? Colors.white : Colors.black87),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  TimeOfDay _parseTimeOfDay(String timeStr, {required TimeOfDay fallback}) {
    try {
      final clean = timeStr.trim().toUpperCase();
      if (clean == 'SUNSET' || clean.isEmpty) return fallback;
      final parts = clean.split(' ');
      final timeParts = parts[0].split(':');
      int h = int.parse(timeParts[0]);
      int m = int.parse(timeParts[1]);
      if (parts.length > 1) {
        if (parts[1] == 'PM' && h < 12) h += 12;
        if (parts[1] == 'AM' && h == 12) h = 0;
      }
      return TimeOfDay(hour: h, minute: m);
    } catch (_) {
      return fallback;
    }
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final hour = tod.hourOfPeriod == 0 ? 12 : tod.hourOfPeriod;
    final minute = tod.minute.toString().padLeft(2, '0');
    final period = tod.period == DayPeriod.am ? 'AM' : 'PM';
    return '${hour.toString().padLeft(2, '0')}:$minute $period';
  }

  /// Confirmation dialog and execution to Hide or Unhide a mosque in the app
  Future<void> _confirmToggleHidden(JamaatMasjidInfo masjid, {required bool hide}) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (hide ? Colors.red : const Color(0xFF1B4332)).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  hide ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                  color: hide ? Colors.red : const Color(0xFF1B4332),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  hide ? _t('Hide Mosque?', 'مسجد پوشیدہ کریں؟') : _t('Unhide Mosque?', 'مسجد ظاہر کریں؟'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                ),
              ),
            ],
          ),
          content: Text(
            hide
                ? (isUrdu
                    ? 'کیا آپ واقعی "$masjidName" کو عام صارفین سے پوشیدہ کرنا چاہتے ہیں؟\n\nیہ مسجد ایپ کی نمازوں کی فہرست اور گسٹ سے چھپ جائے گی، لیکن اس ڈویلپر اسکرین میں موجود رہے گی تاکہ آپ جب چاہیں دوبارہ ظاہر کر سکیں۔'
                    : 'Are you sure you want to hide "${masjid.nameKey}" from regular users?\n\nIt will be hidden from the app prayer list and Gist, but will remain visible in this Developer screen so you can unhide it at any time.')
                : (isUrdu
                    ? 'کیا "$masjidName" کو دوبارہ تمام صارفین کے لیے ظاہر اور گسٹ پر سنک کرنا چاہتے ہیں؟'
                    : 'Make "${masjid.nameKey}" visible again to all users in the app and sync to Gist?'),
            style: TextStyle(fontSize: 13, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: hide ? const Color(0xFFC62828) : const Color(0xFF1B4332),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                hide ? _t('Hide Mosque', 'پوشیدہ کریں') : _t('Unhide Mosque', 'ظاہر کریں'),
                style: TextStyle(fontFamily: urduFont),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hide
                ? _t('Hiding mosque and syncing to Gist...', 'مسجد پوشیدہ کی جا رہی ہے اور گسٹ سنک ہو رہا ہے...')
                : _t('Unhiding mosque and syncing to Gist...', 'مسجد ظاہر کی جا رہی ہے اور گسٹ سنک ہو رہا ہے...'),
            style: TextStyle(fontFamily: urduFont),
          ),
          duration: const Duration(seconds: 2),
        ),
      );

      final res = await JamaatTimesService.instance.toggleMasjidHidden(
        masjidId: masjid.id,
        hide: hide,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.success
                  ? (hide ? _t('Mosque hidden & synced to Gist!', 'مسجد پوشیدہ اور گسٹ پر سنک ہو گئی!') : _t('Mosque unhidden & synced to Gist!', 'مسجد ظاہر اور گسٹ پر سنک ہو گئی!'))
                  : (isUrdu ? 'مقامی اسٹیٹس اپڈیٹ ہو گیا۔ گسٹ سنک: ${res.message}' : 'Local status updated. Gist sync: ${res.message}'),
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: res.success ? const Color(0xFF1B4332) : const Color(0xFFE65100),
            duration: const Duration(seconds: 3),
          ),
        );
        setState(() {});
      }
    }
  }

  /// Confirmation dialog before permanently deleting a masjid from the app, Gist, and Firestore
  Future<void> _confirmDeleteMasjid(JamaatMasjidInfo masjid) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.delete_forever_rounded, color: Colors.red, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _t('Delete Mosque Permanently?', 'مسجد مکمل طور پر حذف کریں؟'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                ),
              ),
            ],
          ),
          content: Text(
            isUrdu
                ? 'کیا آپ واقعی "$masjidName" کو مکمل طور پر حذف کرنا چاہتے ہیں؟\n\nیہ مسجد ایپ، ڈویلپر لسٹ، گسٹ اور فائر اسٹور سے ہمیشہ کے لیے ہٹ جائے گی۔'
                : 'Are you sure you want to permanently delete "${masjid.nameKey}"?\n\nThis will remove it from the app, Developer list, Gist, and Firestore.',
            style: TextStyle(fontSize: 13, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFB91C1C),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                _t('Delete', 'حذف کریں'),
                style: TextStyle(fontFamily: urduFont),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t('Deleting mosque from Gist & Firestore...', 'مسجد گسٹ اور فائر اسٹور سے حذف کی جا رہی ہے...'),
            style: TextStyle(fontFamily: urduFont),
          ),
          duration: const Duration(seconds: 2),
        ),
      );

      final res = await JamaatTimesService.instance.deleteMasjidPermanently(masjid.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.success
                  ? _t('Mosque permanently deleted!', 'مسجد مکمل طور پر حذف ہو گئی!')
                  : (isUrdu ? 'مقامی طور پر حذف ہو گئی۔ سنک: ${res.message}' : 'Deleted locally. Sync: ${res.message}'),
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: res.success ? const Color(0xFF1B4332) : const Color(0xFFE65100),
            duration: const Duration(seconds: 3),
          ),
        );
        setState(() {});
      }
    }
  }

  /// Dialog to view, change, or assign a committee PIN for a specific Mosque
  Future<void> _showChangeMasjidPinDialog(JamaatMasjidInfo masjid, String currentPin) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    final pinController = TextEditingController(text: currentPin);
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.pin_rounded, color: Color(0xFF0284C7), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Masjid Committee PIN', 'مسجد کمیٹی پن کوڈ'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        Text(
                          masjidName,
                          style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white60 : Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(
                      'This committee PIN allows the mosque imam / committee to update prayer times from their phone.',
                      'یہ کمیٹی پن مسجد کے امام / کمیٹی کو اپنے فون سے اوقاتِ باجماعت تبدیل کرنے کی اجازت دیتا ہے۔',
                    ),
                    style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: pinController,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      letterSpacing: 2,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      labelText: _t('Committee PIN', 'کمیٹی پن کوڈ'),
                      hintText: _t('e.g. 1234 or 2026', 'مثلاً 1234 یا 2026'),
                      prefixIcon: const Icon(Icons.key_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  if (currentPin.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${_t('Current PIN: ', 'موجودہ پن: ')}$currentPin',
                      style: TextStyle(fontSize: 11, fontFamily: urduFont, color: isDark ? Colors.white38 : Colors.black45),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    isSaving
                        ? _t('Saving to Gist...', 'محفوظ ہو رہا ہے...')
                        : _t('Save & Sync Gist', 'محفوظ اور سنک کریں'),
                    style: TextStyle(fontFamily: urduFont),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final newPin = pinController.text.trim();
                          if (newPin.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_t('PIN cannot be empty.', 'پن خالی نہیں ہو سکتا۔'), style: TextStyle(fontFamily: urduFont)),
                              ),
                            );
                            return;
                          }
                          if (newPin.length < 4) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_t('PIN must be at least 4 digits.', 'پن کم از کم 4 ہندسوں کا ہونا چاہیے۔'), style: TextStyle(fontFamily: urduFont)),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          final result = await JamaatTimesService.instance.updateMasjidPin(
                            masjidId: masjid.id,
                            newPin: newPin,
                          );

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  result.success
                                      ? (isUrdu ? '$masjidName کا پن تبدیل اور گسٹ پر سنک ہو گیا: $newPin' : 'PIN updated & synced to Gist for ${masjid.nameKey}: $newPin')
                                      : (isUrdu ? 'مقامی طور پر محفوظ ہو گیا۔ گسٹ: ${result.message}' : 'Saved locally. Gist update: ${result.message}'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                                backgroundColor: result.success
                                    ? const Color(0xFF1B4332)
                                    : const Color(0xFFE65100),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                            setState(() {});
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Direct contact to Imam/Muazan: opens WhatsApp, and if WhatsApp is not present, falls back to SMS.
  Future<void> _contactImam(JamaatMasjidInfo masjid, String phoneNumber, {String? personName}) async {
    final cleanPhone = phoneNumber.trim();
    if (cleanPhone.isEmpty) return;

    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = masjid.getNameFor('urdu');
    final masjidAddress = masjid.getAddressFor('urdu');

    final timing = JamaatTimesService.instance.getTimingFor(masjid);
    final latestDate = _getLatestUpdateDate(timing);
    final overdueDays = ImamNoticeService.settings.overdueDays;
    final days = latestDate != null
        ? DateTime.now().difference(latestDate).inDays
        : overdueDays;
    final lastUpdatedStr = latestDate != null
        ? '${latestDate.day}-${latestDate.month}-${latestDate.year}'
        : (isUrdu ? 'طے شدہ (بنیادی)' : 'Default (Base)');

    String formatTime(String time) {
      final t = time.trim();
      if (t.isEmpty) return '—';
      return '\u200E$t\u200E';
    }

    final timingsBlock = [
      '• فجر: ${formatTime(timing.fajr)}',
      '• ظہر: ${formatTime(timing.zuhar)}',
      '• عصر: ${formatTime(timing.asar)}',
      '• مغرب: ${formatTime(timing.maghrib)}',
      '• عشاء: ${formatTime(timing.isha)}',
      '• جمعہ: ${formatTime(timing.jummah)}',
    ].join('\n');

    final message = ImamNoticeService.settings.formatWhatsApp(
      masjidName,
      masjidAddress,
      days > 0 ? days : overdueDays,
      lastUpdatedStr,
      timings: timingsBlock,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.send_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isUrdu
                    ? '$masjidName ($cleanPhone) کے لیے رابطہ کیا جا رہا ہے...'
                    : 'Opening WhatsApp (or SMS) for $masjidName ($cleanPhone)...',
                style: TextStyle(fontFamily: urduFont),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1B4332),
        duration: const Duration(seconds: 2),
      ),
    );

    final target = (
      masjid: masjid,
      phone: cleanPhone,
      personName: personName?.trim() ?? '',
    );
    _pendingWhatsAppTarget = target;
    _hasLeftAppForWhatsApp = false;

    final ok = await UrlHelper.safeLaunchWhatsAppOrSms(
      phoneNumber: cleanPhone,
      message: message,
    );

    if (!ok) {
      _pendingWhatsAppTarget = null;
      _hasLeftAppForWhatsApp = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isUrdu
                  ? 'واٹس ایپ یا ایس ایم ایس کھولنے میں ناکامی۔'
                  : 'Could not open WhatsApp or SMS on this device.',
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFFB00020),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      return;
    }

    // Fallback for split-screen / desktop where OS window never transitioned to paused/inactive
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted &&
          _pendingWhatsAppTarget == target &&
          !_hasLeftAppForWhatsApp &&
          !_isWhatsAppConfirmDialogOpen &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _pendingWhatsAppTarget = null;
        _showWhatsAppReturnConfirmDialog(target);
      }
    });
  }

  /// Dialog to view, assign, or edit up to 3 Contacts (Name + Mobile) for a specific Mosque
  Future<void> _showChangeMasjidContactsDialog(JamaatMasjidInfo masjid, List<MasjidContact> currentContacts) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;

    final name1Controller = TextEditingController(text: currentContacts.isNotEmpty ? currentContacts[0].name : '');
    final phone1Controller = TextEditingController(text: currentContacts.isNotEmpty ? currentContacts[0].phone : '');
    final name2Controller = TextEditingController(text: currentContacts.length > 1 ? currentContacts[1].name : '');
    final phone2Controller = TextEditingController(text: currentContacts.length > 1 ? currentContacts[1].phone : '');
    final name3Controller = TextEditingController(text: currentContacts.length > 2 ? currentContacts[2].name : '');
    final phone3Controller = TextEditingController(text: currentContacts.length > 2 ? currentContacts[2].phone : '');

    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final cardBg = isDark ? const Color(0xFF151E20) : const Color(0xFFF8FAFC);
            final borderColor = isDark ? Colors.white12 : Colors.black12;

            Widget buildSlotCard({
              required int slotNum,
              required String defaultLabel,
              required String defaultUrduLabel,
              required TextEditingController nameCtrl,
              required TextEditingController phoneCtrl,
              required IconData icon,
            }) {
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 16, color: const Color(0xFF10B981)),
                        const SizedBox(width: 6),
                        Text(
                          _t('Contact $slotNum ($defaultLabel)', 'رابطہ $slotNum ($defaultUrduLabel)'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            fontFamily: urduFont,
                            color: const Color(0xFF10B981),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameCtrl,
                      style: TextStyle(fontSize: 13, fontFamily: urduFont, color: isDark ? Colors.white : Colors.black87),
                      decoration: InputDecoration(
                        labelText: _t('Name / Designation', 'نام / عہدہ'),
                        hintText: defaultLabel,
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        fontFamily: 'monospace',
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: InputDecoration(
                        labelText: _t('Mobile Number', 'موبائل نمبر'),
                        hintText: '03001234567',
                        prefixIcon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF10B981)),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                        suffixIcon: phoneCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                onPressed: () => setDialogState(() => phoneCtrl.clear()),
                              )
                            : null,
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              );
            }

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.contacts_rounded, color: Color(0xFF10B981), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Masjid Contacts (Up to 3)', 'مسجد کے رابطے (تین تک)'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        Text(
                          masjidName,
                          style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white60 : Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _t(
                          'Add up to 3 contacts who have the masjid PIN (Imam, Muazan, Committee). Tapping a number opens WhatsApp (or SMS). Saved numbers can be changed anytime and are strictly private to Developer Mode.',
                          'مسجد کے 3 افراد تک کے رابطے محفوظ کریں جن کے پاس پن کوڈ ہے (امام، موذن، متولی)۔ نمبر دبانے سے واٹس ایپ یا ایس ایم ایس کھلے گا۔ یہ معلومات صرف ڈویلپر موڈ کے لیے محفوظ رہتی ہیں اور کسی بھی وقت تبدیل کی جا سکتی ہیں۔',
                        ),
                        style: TextStyle(fontSize: 11.5, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                      ),
                      const SizedBox(height: 14),
                      buildSlotCard(
                        slotNum: 1,
                        defaultLabel: 'Imam Sahib',
                        defaultUrduLabel: 'امام صاحب',
                        nameCtrl: name1Controller,
                        phoneCtrl: phone1Controller,
                        icon: Icons.person_rounded,
                      ),
                      buildSlotCard(
                        slotNum: 2,
                        defaultLabel: 'Muazan Sahib',
                        defaultUrduLabel: 'موذن صاحب',
                        nameCtrl: name2Controller,
                        phoneCtrl: phone2Controller,
                        icon: Icons.person_outline_rounded,
                      ),
                      buildSlotCard(
                        slotNum: 3,
                        defaultLabel: 'Admin / Committee',
                        defaultUrduLabel: 'منتظم / کمیٹی',
                        nameCtrl: name3Controller,
                        phoneCtrl: phone3Controller,
                        icon: Icons.group_rounded,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    isSaving
                        ? _t('Saving...', 'محفوظ ہو رہا ہے...')
                        : _t('Save & Sync Gist', 'محفوظ اور سنک کریں'),
                    style: TextStyle(fontFamily: urduFont),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final updatedList = <MasjidContact>[];

                          void addSlot(TextEditingController nCtrl, TextEditingController pCtrl, String fallbackName) {
                            final p = pCtrl.text.trim();
                            if (p.isNotEmpty) {
                              final n = nCtrl.text.trim().isNotEmpty ? nCtrl.text.trim() : fallbackName;
                              updatedList.add(MasjidContact(name: n, phone: p));
                            }
                          }

                          addSlot(name1Controller, phone1Controller, 'Imam');
                          addSlot(name2Controller, phone2Controller, 'Muazan');
                          addSlot(name3Controller, phone3Controller, 'Admin');

                          setDialogState(() => isSaving = true);

                          final result = await JamaatTimesService.instance.updateMasjidContacts(
                            masjidId: masjid.id,
                            contacts: updatedList,
                          );

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  result.success
                                      ? (isUrdu
                                          ? '$masjidName کے ${updatedList.length} رابطے محفوظ اور سنک ہو گئے۔'
                                          : 'Saved & synced ${updatedList.length} contacts for ${masjid.nameKey}.')
                                      : (isUrdu
                                          ? 'مقامی طور پر محفوظ ہو گیا۔ گسٹ سنک: ${result.message}'
                                          : 'Saved locally. Gist update: ${result.message}'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                                backgroundColor: result.success
                                    ? const Color(0xFF1B4332)
                                    : const Color(0xFFE65100),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                            setState(() {});
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );

    name1Controller.dispose();
    phone1Controller.dispose();
    name2Controller.dispose();
    phone2Controller.dispose();
    name3Controller.dispose();
    phone3Controller.dispose();
  }

  /// Dialog for Developer to preview, upload, replace, or remove any Masjid's photo
  Future<void> _showManageMasjidPhotoDialog(JamaatMasjidInfo masjid) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final masjidName = _isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(ctx).brightness == Brightness.dark ? const Color(0xFF1E282A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        contentPadding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: MasjidPhotoManagerBox(
              masjidId: masjid.id,
              masjidName: masjidName,
              language: settings.language,
              isDeveloper: true,
              onChanged: () {
                if (mounted) setState(() {});
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(_t('Close', 'بند کریں')),
          ),
        ],
      ),
    );
  }

  /// Dialog to add, edit, or clear Google Maps Location for a specific Mosque
  Future<void> _showChangeMasjidLocationDialog(JamaatMasjidInfo masjid, String currentMapUrl) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    final urlController = TextEditingController(text: currentMapUrl);
    bool isSaving = false;
    bool isFetchingGps = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.location_on_rounded, color: Color(0xFF0EA5E9), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Masjid Location (Maps)', 'مسجد لوکیشن (گوگل میپس)'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        Text(
                          masjidName,
                          style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white60 : Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(
                      'Paste a Google Maps link or coordinates (lat, lng). Leave empty to hide the Map button.',
                      'گوگل میپس لنک یا GPS کوآرڈینیٹس پیسٹ کریں۔ خالی چھوڑنے پر میپ بٹن غائب ہو جائے گا۔',
                    ),
                    style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: urlController,
                    maxLines: 2,
                    autofocus: true,
                    keyboardType: TextInputType.url,
                    style: TextStyle(fontSize: 13, color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      labelText: _t('Google Maps Link / GPS', 'گوگل میپس لنک / GPS'),
                      hintText: 'https://maps.app.goo.gl/...',
                      prefixIcon: const Icon(Icons.map_rounded, size: 20, color: Color(0xFF0EA5E9)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      suffixIcon: urlController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () => setDialogState(() => urlController.clear()),
                            )
                          : null,
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final data = await Clipboard.getData(Clipboard.kTextPlain);
                          final pasted = data?.text?.trim() ?? '';
                          if (pasted.isNotEmpty) {
                            setDialogState(() => urlController.text = pasted);
                          }
                        },
                        icon: const Icon(Icons.content_paste_rounded, size: 15),
                        label: Text(_t('Paste', 'پیسٹ'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                      ),
                      OutlinedButton.icon(
                        onPressed: isFetchingGps ? null : () async {
                          setDialogState(() => isFetchingGps = true);
                          try {
                            LocationPermission perm = await Geolocator.checkPermission();
                            if (perm == LocationPermission.denied) {
                              perm = await Geolocator.requestPermission();
                            }
                            if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
                              return;
                            }
                            final pos = await Geolocator.getCurrentPosition(
                              locationSettings: const LocationSettings(
                                accuracy: LocationAccuracy.high,
                                timeLimit: Duration(seconds: 15),
                              ),
                            );
                            final url = 'https://www.google.com/maps/search/?api=1&query=${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}';
                            if (ctx.mounted) {
                              setDialogState(() => urlController.text = url);
                            }
                          } catch (_) {
                          } finally {
                            if (ctx.mounted) {
                              setDialogState(() => isFetchingGps = false);
                            }
                          }
                        },
                        icon: isFetchingGps
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.my_location_rounded, size: 15),
                        label: Text(_t('Current GPS', 'موجودہ GPS'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                      ),
                      if (urlController.text.trim().isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: () async {
                            final normalized = JamaatTimesService.normalizeMapUrl(urlController.text);
                            final uri = Uri.tryParse(normalized);
                            if (uri != null) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: Text(_t('Test Map', 'چیک کریں'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                        ),
                    ],
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(_t('Cancel', 'منسوخ')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          setDialogState(() => isSaving = true);
                          final res = await JamaatTimesService.instance.updateMasjidLocation(
                            masjidId: masjid.id,
                            newMapUrl: urlController.text.trim(),
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(this.context).showSnackBar(
                              SnackBar(
                                content: Text(res.message),
                                backgroundColor: res.success ? const Color(0xFF1B4332) : Colors.red.shade700,
                              ),
                            );
                            setState(() {});
                          }
                        },
                  child: isSaving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(_t('Save & Sync', 'محفوظ کریں')),
                ),
              ],
            );
          },
        );
      },
    );
    urlController.dispose();
  }

  /// Dialog to view, assign, or edit Developer Private Note for a specific Mosque
  Future<void> _showChangeMasjidDevNoteDialog(JamaatMasjidInfo masjid, String currentNote) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    final noteController = TextEditingController(text: currentNote);
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.sticky_note_2_rounded, color: Color(0xFFF59E0B), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _t('Developer Private Note', 'ڈویلپر پرائیویٹ نوٹ'),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        Text(
                          masjidName,
                          style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white60 : Colors.black54),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t(
                      'Private admin note for this mosque (committee contacts, prayer shift notes, etc.). Visible ONLY in Developer Mode.',
                      'اس مسجد کے لیے نجی نوٹ (کمیٹی کے رابطہ کار، اوقات کی تفصیل وغیرہ)۔ یہ صرف ڈویلپر موڈ میں نظر آئے گا۔',
                    ),
                    style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: noteController,
                    maxLines: 3,
                    autofocus: true,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      labelText: _t('Private Note', 'نجی نوٹ'),
                      hintText: _t('e.g. Imam available after Asr, President Mr. XYZ', 'مثلاً امام صاحب عصر کے بعد ملیں گے، صدر صاحب فلاں'),
                      prefixIcon: const Icon(Icons.edit_note_rounded, size: 20, color: Color(0xFFF59E0B)),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      suffixIcon: noteController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded),
                              onPressed: () => setDialogState(() => noteController.clear()),
                            )
                          : null,
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    isSaving
                        ? _t('Saving...', 'محفوظ ہو رہا ہے...')
                        : _t('Save & Sync Gist', 'محفوظ اور سنک کریں'),
                    style: TextStyle(fontFamily: urduFont),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final newNote = noteController.text.trim();
                          setDialogState(() => isSaving = true);
                          final result = await JamaatTimesService.instance.updateMasjidDevNote(
                            masjidId: masjid.id,
                            newNote: newNote,
                          );

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  result.success
                                      ? (isUrdu
                                          ? (newNote.isNotEmpty ? '$masjidName کا نجی نوٹ محفوظ اور سنک ہو گیا' : '$masjidName کا نجی نوٹ صاف کر دیا گیا')
                                          : (newNote.isNotEmpty ? 'Private note updated & synced to Gist for ${masjid.nameKey}' : 'Private note cleared for ${masjid.nameKey}'))
                                      : (isUrdu ? 'مقامی طور پر محفوظ ہو گیا۔ گسٹ: ${result.message}' : 'Saved locally. Gist update: ${result.message}'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                                backgroundColor: result.success
                                    ? const Color(0xFF1B4332)
                                    : const Color(0xFFE65100),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                            setState(() {});
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Dialog to view, change, and sync Master Admin PIN across the entire app
  Future<void> _showChangeMasterPinDialog() async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final currentMaster = JamaatTimesService.instance.masterAdminPin;
    final pinController = TextEditingController(text: currentMaster);
    final confirmController = TextEditingController();
    bool isSaving = false;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.admin_panel_settings_rounded, color: Color(0xFFD97706), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _t('Change Master PIN', 'ماسٹر پن تبدیل کریں'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t(
                        'The Master PIN grants developer/admin access to all masajid, logs, settings, and Gist management across the entire app.',
                        'ماسٹر پن ڈویلپر سیٹنگز، تمام مساجد، لاگز اور گسٹ کے انتظام تک رسائی فراہم کرتا ہے۔',
                      ),
                      style: TextStyle(fontSize: 12, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF12181A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Text(
                            _t('Current Master PIN: ', 'موجودہ ماسٹر پن: '),
                            style: TextStyle(fontSize: 11, fontFamily: urduFont, color: isDark ? Colors.white54 : Colors.black54),
                          ),
                          Text(
                            currentMaster,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: pinController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: InputDecoration(
                        labelText: _t('New Master PIN', 'نیا ماسٹر پن'),
                        prefixIcon: const Icon(Icons.password_rounded, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: InputDecoration(
                        labelText: _t('Confirm New Master PIN', 'نئے ماسٹر پن کی تصدیق'),
                        prefixIcon: const Icon(Icons.check_circle_outline_rounded, size: 20),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    isSaving ? _t('Updating...', 'اپڈیٹ ہو رہا ہے...') : _t('Update & Sync Gist', 'اپڈیٹ اور سنک کریں'),
                    style: TextStyle(fontFamily: urduFont),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final newPin = pinController.text.trim();
                          final confirmPin = confirmController.text.trim();

                          if (newPin.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_t('Master PIN cannot be empty.', 'ماسٹر پن خالی نہیں ہو سکتا۔'), style: TextStyle(fontFamily: urduFont)),
                              ),
                            );
                            return;
                          }
                          if (newPin.length < 4) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_t('Master PIN must be at least 4 digits.', 'ماسٹر پن کم از کم 4 ہندسوں کا ہونا چاہیے۔'), style: TextStyle(fontFamily: urduFont)),
                              ),
                            );
                            return;
                          }
                          if (newPin != confirmPin) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_t('PINs do not match. Please re-enter.', 'دونوں پن مماثل نہیں ہیں۔ براہ کرم دوبارہ درج کریں۔'), style: TextStyle(fontFamily: urduFont)),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          final result = await JamaatTimesService.instance.updateMasterPin(newPin);

                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  result.success
                                      ? (isUrdu ? 'ماسٹر پن کامیابی سے $newPin پر اپڈیٹ اور گسٹ پر سنک ہو گیا!' : 'Master PIN successfully updated to: $newPin & synced to Gist!')
                                      : (isUrdu ? 'مقامی طور پر محفوظ ہو گیا۔ گسٹ: ${result.message}' : 'Saved locally. Gist sync: ${result.message}'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                                backgroundColor: result.success
                                    ? const Color(0xFF1B4332)
                                    : const Color(0xFFE65100),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                            setState(() {});
                          }
                        },
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showEditTimingsSheet(
    JamaatMasjidInfo masjid,
    JamaatTiming currentTiming,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final masjidName = isUrdu ? masjid.getNameFor('urdu') : masjid.nameKey;
    final masjidAddress = isUrdu ? masjid.getAddressFor('urdu') : masjid.addressKey;

    final token = await DeveloperGistService.instance.getGistToken();
    final hasToken = token != null && token.isNotEmpty;

    String fajr = currentTiming.fajr;
    String zuhar = currentTiming.zuhar;
    String asar = currentTiming.asar;
    String maghrib = currentTiming.maghrib.isNotEmpty ? currentTiming.maghrib : 'Sunset';
    String isha = currentTiming.isha;
    String jummah = currentTiming.jummah;
    final Set<String> modifiedPrayers = {};
    bool isSaving = false;

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (sCtx, setSheetState) {
            Future<void> pickTimeFor(String currentVal, Function(String) onPicked, {TimeOfDay? fallback}) async {
              final initial = _parseTimeOfDay(currentVal, fallback: fallback ?? const TimeOfDay(hour: 12, minute: 0));
              final picked = await showTimePicker(
                context: sCtx,
                initialTime: initial,
                builder: (pickerCtx, child) {
                  return Theme(
                    data: Theme.of(pickerCtx).copyWith(
                      colorScheme: ColorScheme.light(
                        primary: const Color(0xFF1B4332),
                        onPrimary: Colors.white,
                        onSurface: isDark ? Colors.white : Colors.black87,
                        surface: isDark ? const Color(0xFF222C2E) : Colors.white,
                      ),
                    ),
                    child: child!,
                  );
                },
              );
              if (picked != null) {
                setSheetState(() {
                  onPicked(_formatTimeOfDay(picked));
                });
              }
            }

            return Container(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(sCtx).viewInsets.bottom + 20,
                top: 16,
                left: 18,
                right: 18,
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1D2628) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black26,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Title Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B4332).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.edit_calendar_rounded,
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _t('Edit Jama\'at Timings', 'اوقاتِ باجماعت میں ترمیم'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: urduFont,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$masjidName • $masjidAddress',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontFamily: urduFont,
                                  color: isDark ? Colors.white60 : Colors.black54,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Gist & Cloud Sync Info Banner
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: hasToken
                            ? (isDark
                                ? const Color(0xFF1B4332).withValues(alpha: 0.3)
                                : const Color(0xFFE8F5E9))
                            : (isDark
                                ? const Color(0xFFD97706).withValues(alpha: 0.15)
                                : const Color(0xFFFFF8E1)),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: hasToken
                              ? const Color(0xFF2E7D32).withValues(alpha: 0.4)
                              : const Color(0xFFD97706).withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            hasToken ? Icons.cloud_done_rounded : Icons.warning_amber_rounded,
                            size: 16,
                            color: hasToken
                                ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32))
                                : (isDark ? const Color(0xFFFFD54F) : const Color(0xFFD97706)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: hasToken
                                ? Text(
                                    _t(
                                      'Live Gist Sync Enabled: Saving here updates Firestore and pushes directly to GitHub Gist (jamaat_times.json).',
                                      'لائیو گسٹ سنک فعال: یہاں محفوظ کرنے سے فائر اسٹور اپڈیٹ ہوگا اور براہ راست گٹ ہب گسٹ پر بھیجا جائے گا۔',
                                    ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontFamily: urduFont,
                                      color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B4332),
                                      height: 1.35,
                                    ),
                                  )
                                : GestureDetector(
                                    onTap: () {
                                      Navigator.of(sCtx).pop();
                                      Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => const DeveloperGistManagerScreen(),
                                        ),
                                      );
                                    },
                                    child: Text(
                                      _t(
                                        'GitHub Token not set: Updates will sync to Firestore only. Tap here to set Gist Token in Developer settings.',
                                        'گٹ ہب ٹوکن درج نہیں: تبدیلیاں صرف فائر اسٹور پر محفوظ ہوں گی۔ ٹوکن شامل کرنے کے لیے یہاں کلک کریں۔',
                                      ),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        fontFamily: urduFont,
                                        color: isDark ? const Color(0xFFFFD54F) : const Color(0xFFB45309),
                                        decoration: TextDecoration.underline,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Fajr
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Fajr', 'فجر'),
                      time: fajr,
                      subtitle: currentTiming.fajrUpdated.trim().isEmpty ? _t('Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)') : null,
                      urduFont: urduFont,
                      icon: Icons.wb_twilight_rounded,
                      onTap: () => pickTimeFor(fajr, (v) {
                        fajr = v;
                        modifiedPrayers.add('fajr');
                      }, fallback: const TimeOfDay(hour: 5, minute: 30)),
                      onClear: () => setSheetState(() {
                        fajr = '';
                        modifiedPrayers.add('fajr');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Zuhar
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Zuhar', 'ظہر'),
                      time: zuhar,
                      subtitle: currentTiming.zuharUpdated.trim().isEmpty ? _t('Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)') : null,
                      urduFont: urduFont,
                      icon: Icons.wb_sunny_rounded,
                      onTap: () => pickTimeFor(zuhar, (v) {
                        zuhar = v;
                        modifiedPrayers.add('zuhar');
                      }, fallback: const TimeOfDay(hour: 13, minute: 30)),
                      onClear: () => setSheetState(() {
                        zuhar = '';
                        modifiedPrayers.add('zuhar');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Asar
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Asar', 'عصر'),
                      time: asar,
                      subtitle: currentTiming.asarUpdated.trim().isEmpty ? _t('Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)') : null,
                      urduFont: urduFont,
                      icon: Icons.wb_sunny_outlined,
                      onTap: () => pickTimeFor(asar, (v) {
                        asar = v;
                        modifiedPrayers.add('asar');
                      }, fallback: const TimeOfDay(hour: 17, minute: 0)),
                      onClear: () => setSheetState(() {
                        asar = '';
                        modifiedPrayers.add('asar');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Maghrib (Sunset fixed note)
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Maghrib', 'مغرب'),
                      time: maghrib,
                      urduFont: urduFont,
                      icon: Icons.nights_stay_outlined,
                      subtitle: _t('Auto Sunset (Sukkur Jantri)', 'غروبِ آفتاب (سکھر جنتری)'),
                      isLocked: true,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _t(
                                'Maghrib time is calculated daily based on Sukkur Jantri Sunset time.',
                                'مغرب کا وقت روزانہ سکھر جنتری کے غروبِ آفتاب کے مطابق خودکار مقرر ہوتا ہے۔',
                              ),
                              style: TextStyle(fontFamily: urduFont),
                            ),
                            backgroundColor: const Color(0xFF1B4332),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),

                    // Isha
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Isha', 'عشاء'),
                      time: isha,
                      subtitle: currentTiming.ishaUpdated.trim().isEmpty ? _t('Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)') : null,
                      urduFont: urduFont,
                      icon: Icons.bedtime_rounded,
                      onTap: () => pickTimeFor(isha, (v) {
                        isha = v;
                        modifiedPrayers.add('isha');
                      }, fallback: const TimeOfDay(hour: 20, minute: 0)),
                      onClear: () => setSheetState(() {
                        isha = '';
                        modifiedPrayers.add('isha');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Jummah
                    _buildEditPrayerTile(
                      isDark: isDark,
                      name: _t('Jummah', 'جمعہ'),
                      time: jummah,
                      subtitle: currentTiming.jummahUpdated.trim().isEmpty ? _t('Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)') : null,
                      urduFont: urduFont,
                      icon: Icons.star_rounded,
                      onTap: () => pickTimeFor(jummah, (v) {
                        jummah = v;
                        modifiedPrayers.add('jummah');
                      }, fallback: const TimeOfDay(hour: 13, minute: 15)),
                      onClear: () => setSheetState(() {
                        jummah = '';
                        modifiedPrayers.add('jummah');
                      }),
                    ),

                    const SizedBox(height: 20),

                    // Action buttons
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(
                                color: isDark ? Colors.white24 : Colors.black12,
                              ),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: isSaving ? null : () => Navigator.of(sCtx).pop(),
                            child: Text(
                              _t('Cancel', 'منسوخ'),
                              style: TextStyle(
                                fontFamily: urduFont,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              backgroundColor: const Color(0xFF1B4332),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.cloud_upload_rounded, size: 20),
                            label: Text(
                              isSaving ? _t('Saving...', 'محفوظ ہو رہا ہے...') : _t('Save & Sync Gist', 'محفوظ اور سنک کریں'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                fontFamily: urduFont,
                              ),
                            ),
                            onPressed: isSaving
                                ? null
                                : () async {
                                    setSheetState(() => isSaving = true);
                                    const months = [
                                      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                                      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
                                    ];
                                    final now = DateTime.now();
                                    final todayStr = '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]} ${now.year}';

                                    String resolveSheetUpdated(
                                      String prayerKey,
                                      String newTime,
                                      String currentTime,
                                      String currentUpdated,
                                    ) {
                                      final wasFixed = currentUpdated.trim().isEmpty;
                                      final timeChanged = (newTime.trim() != currentTime.trim()) ||
                                          modifiedPrayers.contains(prayerKey);
                                      if (wasFixed && !timeChanged) {
                                        return '';
                                      }
                                      if (timeChanged) {
                                        return todayStr;
                                      }
                                      return currentUpdated;
                                    }

                                    final updatedTiming = JamaatTiming(
                                      fajr: fajr,
                                      fajrUpdated: resolveSheetUpdated('fajr', fajr, currentTiming.fajr, currentTiming.fajrUpdated),
                                      fajrNoteUr: currentTiming.fajrNoteUr,
                                      fajrNoteEn: currentTiming.fajrNoteEn,
                                      zuhar: zuhar,
                                      zuharUpdated: resolveSheetUpdated('zuhar', zuhar, currentTiming.zuhar, currentTiming.zuharUpdated),
                                      zuharNoteUr: currentTiming.zuharNoteUr,
                                      zuharNoteEn: currentTiming.zuharNoteEn,
                                      asar: asar,
                                      asarUpdated: resolveSheetUpdated('asar', asar, currentTiming.asar, currentTiming.asarUpdated),
                                      asarNoteUr: currentTiming.asarNoteUr,
                                      asarNoteEn: currentTiming.asarNoteEn,
                                      maghrib: 'Sunset',
                                      maghribNoteUr: currentTiming.maghribNoteUr,
                                      maghribNoteEn: currentTiming.maghribNoteEn,
                                      isha: isha,
                                      ishaUpdated: resolveSheetUpdated('isha', isha, currentTiming.isha, currentTiming.ishaUpdated),
                                      ishaNoteUr: currentTiming.ishaNoteUr,
                                      ishaNoteEn: currentTiming.ishaNoteEn,
                                      jummah: jummah,
                                      jummahUpdated: resolveSheetUpdated('jummah', jummah, currentTiming.jummah, currentTiming.jummahUpdated),
                                      jummahNoteUr: currentTiming.jummahNoteUr,
                                      jummahNoteEn: currentTiming.jummahNoteEn,
                                    );

                                    // 1. Update local cache and Firestore
                                    await JamaatTimesService.instance.updateTimingForMasjid(
                                      masjidId: masjid.id,
                                      newTiming: updatedTiming,
                                    );

                                    // 2. Sync to GitHub Gist
                                    final gistRes = await JamaatTimesService.instance.syncMasjidTimingToGist(
                                      masjid.id,
                                      updatedTiming,
                                    );

                                    if (sCtx.mounted) {
                                      Navigator.of(sCtx).pop();
                                    }

                                    if (mounted) {
                                      setState(() {});
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Row(
                                            children: [
                                              Icon(
                                                gistRes.success ? Icons.cloud_done_rounded : Icons.info_outline_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  gistRes.success
                                                      ? (isUrdu ? '$masjidName کے اوقات اپڈیٹ اور گسٹ پر سنک ہو گئے!' : 'Updated ${masjid.nameKey} timings & successfully pushed to GitHub Gist!')
                                                      : (isUrdu ? 'مقامی اور فائر اسٹور پر محفوظ ہو گیا (${gistRes.message})' : 'Saved locally & Firestore. (${gistRes.message})'),
                                                  style: TextStyle(fontFamily: urduFont),
                                                ),
                                              ),
                                            ],
                                          ),
                                          backgroundColor: gistRes.success
                                              ? const Color(0xFF1B4332)
                                              : const Color(0xFFD97706),
                                          behavior: SnackBarBehavior.floating,
                                          duration: const Duration(seconds: 3),
                                        ),
                                      );
                                    }
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildEditPrayerTile({
    required bool isDark,
    required String name,
    required String time,
    required IconData icon,
    String? subtitle,
    String? urduFont,
    bool isLocked = false,
    VoidCallback? onTap,
    VoidCallback? onClear,
  }) {
    final hasValidTime = time.isNotEmpty;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF222C2E) : const Color(0xFFF7F9FA),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF2D6A4F)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      fontFamily: urduFont,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: urduFont,
                        color: isDark ? Colors.white54 : Colors.grey[600],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isLocked
                    ? (isDark ? Colors.white10 : Colors.grey[200])
                    : (hasValidTime
                        ? (isDark ? const Color(0xFF1B4332).withValues(alpha: 0.3) : const Color(0xFFE8F5E9))
                        : (isDark ? Colors.white.withValues(alpha: 0.05) : Colors.grey[100])),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isLocked
                      ? Colors.transparent
                      : (hasValidTime
                          ? const Color(0xFF2D6A4F).withValues(alpha: 0.3)
                          : (isDark ? Colors.white12 : Colors.black12)),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    hasValidTime ? time : '--:--',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isLocked
                          ? (isDark ? Colors.white70 : Colors.black87)
                          : (hasValidTime
                              ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                              : (isDark ? Colors.white38 : Colors.black45)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isLocked ? Icons.lock_outline_rounded : Icons.edit_rounded,
                    size: 14,
                    color: isLocked
                        ? (isDark ? Colors.white60 : Colors.black54)
                        : (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332)),
                  ),
                ],
              ),
            ),
            if (!isLocked && onClear != null && hasValidTime) ...[
              const SizedBox(width: 8),
              InkWell(
                onTap: onClear,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.red.withValues(alpha: 0.25) : const Color(0xFFFFEBEE),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: isDark ? Colors.redAccent[100] : const Color(0xFFC62828),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showNoticeSettingsDialog() async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = ImamNoticeService.settings;

    int currentDays = settings.overdueDays;
    bool currentForceAll = settings.forceInstantNoticeAll;
    final titleController = TextEditingController(text: settings.globalTitle);
    final bodyController = TextEditingController(text: settings.globalUrduBody);
    final whatsappController = TextEditingController(text: settings.whatsappTemplate);
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 18,
                right: 18,
                top: 18,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD97706).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.tune_rounded, color: Color(0xFFD97706), size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            isUrdu ? 'آٹو نوٹس و واٹس ایپ ترتیبات (Developer)' : 'Imam Notice & WhatsApp Settings',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              fontFamily: urduFont,
                              color: isDark ? Colors.white : const Color(0xFF1B4332),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Section 1: Overdue Days Threshold
                    Text(
                      isUrdu ? '۱. اوور ڈیو دنوں کی میعاد (Days Threshold):' : '1. Overdue Threshold Days:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                      ),
                    ),
                    const SizedBox(height: 6),
                    // Stepper: [-] [ X Days ] [+]
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          onPressed: currentDays > 1
                              ? () => setModalState(() => currentDays--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline_rounded, size: 28),
                          color: const Color(0xFFD97706),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF141C1E) : const Color(0xFFF4F6F6),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFD97706), width: 1.5),
                          ),
                          child: Text(
                            isUrdu ? '$currentDays دن بعد' : '$currentDays Days',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              fontFamily: urduFont,
                              color: const Color(0xFFD97706),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: currentDays < 90
                              ? () => setModalState(() => currentDays++)
                              : null,
                          icon: const Icon(Icons.add_circle_outline_rounded, size: 28),
                          color: const Color(0xFFD97706),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Quick Chips row: [ 7 ] [ 10 ] [ 15 ] [ 20 ] [ 30 ]
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final chip in [7, 10, 15, 20, 30])
                          ChoiceChip(
                            label: Text(
                              isUrdu ? '$chip دن' : '$chip Days',
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                            ),
                            selected: currentDays == chip,
                            selectedColor: const Color(0xFFD97706),
                            onSelected: (val) {
                              if (val) setModalState(() => currentDays = chip);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Section 2: Force Instant Notice (All)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: currentForceAll,
                      activeThumbColor: const Color(0xFFD97706),
                      title: Text(
                        isUrdu ? '⚡ تمام مساجد کے لیے فوری نوٹس (Force Instant)' : '⚡ Force Instant Notice (All Masajid)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          fontFamily: urduFont,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        isUrdu
                            ? 'آن ہونے پر تمام امام حضرات کو ایپ کھولنے پر فوراً پاپ اپ آئے گا، دنوں کا انتظار نہیں ہوگا'
                            : 'When ON, all linked Imams receive notice immediately upon launch regardless of days passed',
                        style: TextStyle(
                          fontSize: 11,
                          fontFamily: urduFont,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                      onChanged: (v) => setModalState(() => currentForceAll = v),
                    ),
                    const Divider(height: 20),

                    // Section 3: In-App Notice Title & Body
                    Text(
                      isUrdu ? '۲. ایپ کے اندر پاپ اپ نوٹس (تمام مساجد):' : '2. In-App Notice Popup (All Masajid):',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'پاپ اپ کا عنوان (Title)' : 'Popup Title',
                        labelStyle: TextStyle(fontFamily: urduFont, fontSize: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      style: TextStyle(fontFamily: urduFont, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: bodyController,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'پاپ اپ کی تحریر (Body Text)' : 'Popup Body Text',
                        helperText: isUrdu
                            ? 'ٹیگز استعمال کر سکتے ہیں: {masjid_name} , {days}'
                            : 'Available tags: {masjid_name} , {days}',
                        helperStyle: TextStyle(fontFamily: urduFont, fontSize: 11),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      style: TextStyle(fontFamily: urduFont, fontSize: 12.5),
                    ),
                    const Divider(height: 20),

                    // Section 4: WhatsApp Reminder Message Template
                    Text(
                      isUrdu ? '۳. واٹس ایپ میسج ٹیمپلیٹ (WhatsApp Template):' : '3. WhatsApp Message Template:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        fontFamily: urduFont,
                        color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: whatsappController,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: isUrdu ? 'واٹس ایپ پیغام کی تحریر' : 'WhatsApp Message Text',
                        helperText: isUrdu
                            ? 'ٹیگز: {masjid_name} , {masjid_address} , {days} , {timings} , {last_updated}'
                            : 'Tags: {masjid_name} , {masjid_address} , {days} , {timings} , {last_updated}',
                        helperStyle: TextStyle(fontFamily: urduFont, fontSize: 11),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      style: TextStyle(fontFamily: urduFont, fontSize: 12),
                    ),
                    const SizedBox(height: 14),

                    // Section 5: Imam Mode Status & Unlink (Developer Test Mode)
                    Builder(
                      builder: (ctx) {
                        final linkedId = JamaatTimesService.instance.linkedImamMasjidId;
                        final linkedMasjid = linkedId != null ? JamaatTimesService.instance.findMasjidById(linkedId) : null;
                        if (linkedMasjid == null) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF141C1E) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.check_circle_outline_rounded, size: 16, color: Color(0xFF10B981)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    isUrdu
                                        ? 'فون کسی امام موڈ سے منسلک نہیں ہے (عام موڈ)'
                                        : 'Not linked in Imam mode (Normal Developer Mode)',
                                    style: TextStyle(fontSize: 11.5, fontFamily: urduFont, color: isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }
                        final mName = isUrdu ? linkedMasjid.getNameFor('urdu') : linkedMasjid.nameKey;
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEA580C).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: const Color(0xFFEA580C), width: 1.2),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.link_rounded, size: 18, color: Color(0xFFEA580C)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      isUrdu ? 'امام موڈ ٹیسٹنگ فعال: $mName' : 'Active Imam Mode: $mName',
                                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, fontFamily: urduFont, color: const Color(0xFFEA580C)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFEA580C),
                                        side: const BorderSide(color: Color(0xFFEA580C)),
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                      ),
                                      icon: const Icon(Icons.visibility_rounded, size: 15),
                                      label: Text(
                                        isUrdu ? 'پاپ اپ دیکھیں' : 'Preview Popup',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                      ),
                                      onPressed: () {
                                        ImamNoticeService.showNoticeDialog(context, linkedMasjid, isPreview: true);
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFFB00020),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 8),
                                      ),
                                      icon: const Icon(Icons.link_off_rounded, size: 15),
                                      label: Text(
                                        isUrdu ? 'امام موڈ ختم کریں' : 'Unlink Imam Mode',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                      ),
                                      onPressed: () async {
                                        await JamaatTimesService.instance.unlinkImamMasjid();
                                        setModalState(() {});
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 18),

                    // Save & Sync Button
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B4332),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.cloud_upload_rounded, size: 20),
                      label: Text(
                        isSaving
                            ? (isUrdu ? 'کلاؤڈ پر محفوظ ہو رہا ہے...' : 'Syncing to Cloud...')
                            : (isUrdu ? 'محفوظ کریں اور کلاؤڈ سنک کریں' : 'Save & Sync to Cloud Firestore'),
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                      ),
                      onPressed: isSaving
                          ? null
                          : () async {
                              setModalState(() => isSaving = true);
                              final newSettings = NoticeSettings(
                                overdueDays: currentDays,
                                allAutoNoticeEnabled: settings.allAutoNoticeEnabled,
                                forceInstantNoticeAll: currentForceAll,
                                globalTitle: titleController.text.trim(),
                                globalUrduBody: bodyController.text.trim(),
                                whatsappTemplate: whatsappController.text.trim(),
                                perMasjidCustomMessages: settings.perMasjidCustomMessages,
                                forceInstantMasjids: settings.forceInstantMasjids,
                                disabledMasjids: settings.disabledMasjids,
                                enabledMasjids: settings.enabledMasjids,
                              );
                              final ok = await ImamNoticeService.syncSettingsToFirestore(newSettings);
                              if (ctx.mounted) {
                                setModalState(() => isSaving = false);
                                Navigator.pop(ctx);
                              }
                              if (mounted) {
                                setState(() {});
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? (isUrdu ? 'ترتیبات کلاؤڈ پر سنک ہو گئیں!' : 'Settings synced to Cloud Firestore!')
                                          : (isUrdu ? 'مقامی طور پر محفوظ ہو گئیں (کلاؤڈ سنک کا انتظار ہے)' : 'Saved locally (pending cloud sync)'),
                                      style: TextStyle(fontFamily: urduFont),
                                    ),
                                    backgroundColor: ok ? const Color(0xFF1B4332) : const Color(0xFFD97706),
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCustomMasjidMessageDialog(JamaatMasjidInfo masjid) async {
    final isUrdu = _isUrdu;
    final urduFont = _urduFont;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final masjidName = masjid.getNameFor('urdu');
    final currentCustom = ImamNoticeService.settings.getCustomMessage(masjid.id);
    final controller = TextEditingController(text: currentCustom);

    await showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.edit_note_rounded, color: Color(0xFF0284C7)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isUrdu ? 'مخصوص پیغام: $masjidName' : 'Custom Note: ${masjid.nameKey}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, fontFamily: urduFont),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isUrdu
                    ? 'یہ خصوصی پیغام صرف اس مسجد کے امام کو نظر آئے گا۔ اگر خالی چھوڑیں گے تو عام پیغام نظر آئے گا۔'
                    : 'This message will only show for this mosque. Leave empty to use the global default.',
                style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : Colors.black54, fontFamily: urduFont),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: isUrdu ? 'مخصوص تحریر' : 'Custom Body Text',
                  hintText: isUrdu ? 'مثلاً: محترم امام صاحب، رمضان المبارک کے اوقات اپ ڈیٹ فرما دیں...' : 'e.g. Please update timings for Ramadan...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                style: TextStyle(fontFamily: urduFont, fontSize: 12.5),
              ),
            ],
          ),
          actions: [
            if (currentCustom.isNotEmpty)
              TextButton(
                onPressed: () async {
                  final s = ImamNoticeService.settings;
                  s.perMasjidCustomMessages.remove(masjid.id);
                  await ImamNoticeService.syncSettingsToFirestore(s);
                  if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                  if (mounted) setState(() {});
                },
                child: Text(
                  isUrdu ? 'عام پر ری سیٹ کریں' : 'Reset to Default',
                  style: const TextStyle(color: Color(0xFFB00020)),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(isUrdu ? 'منسوخ' : 'Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B4332),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final txt = controller.text.trim();
                final s = ImamNoticeService.settings;
                if (txt.isEmpty) {
                  s.perMasjidCustomMessages.remove(masjid.id);
                } else {
                  s.perMasjidCustomMessages[masjid.id] = txt;
                }
                await ImamNoticeService.syncSettingsToFirestore(s);
                if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                if (mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isUrdu ? 'مخصوص پیغام محفوظ ہو گیا!' : 'Custom message saved for ${masjid.nameKey}!',
                        style: TextStyle(fontFamily: urduFont),
                      ),
                      backgroundColor: const Color(0xFF1B4332),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                }
              },
              child: Text(isUrdu ? 'محفوظ کریں' : 'Save'),
            ),
          ],
        );
      },
    );
  }
}
