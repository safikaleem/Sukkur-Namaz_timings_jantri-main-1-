import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/namaz_timing.dart';
import '../utils/app_theme.dart';
import '../widgets/dr_slogan_footer.dart';
import '../widgets/dr_slogan_header.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/notification_service.dart';
import '../services/jamaat_times_service.dart';
import '../l10n/world_translations.dart';

// ── Data model for a custom reminder ─────────────────────────
class Reminder {
  final String id;
  final String prayerName;      // Fajr, Dhuhr, Asr, Maghrib, Isha
  final int offsetMinutes;      // negative = before, positive = after
  final String label;
  bool enabled;

  Reminder({
    required this.id,
    required this.prayerName,
    required this.offsetMinutes,
    required this.label,
    this.enabled = true,
  });

  String description(String language, {bool isCalculated = false}) {
    final prayerKey = displayKeyFor(this.prayerName, isCalculated: isCalculated);
    final urduNames = {
      'Intiha e Sehar': 'انتہائے سحر', 'Fajar': 'فجر',
      'Tulu Aftab': 'طلوع آفتاب', 'Ishraq': 'اشراق',
      'Zawal': 'زوال آفتاب', 'Zuhar': 'ظہر', 'Misl Awwal': 'مثل اول',
      'Asr Hanafi': 'عصر حنفی', 'Maghrib': 'مغرب', 'Isha': 'عشاء',
      'Fajr': 'فجر', 'Dhuhr': 'ظہر', 'Asr': 'عصر',
    };
    final sindhiNames = {
      'Intiha e Sehar': 'انتهاءِ سحر', 'Fajar': 'فجر',
      'Tulu Aftab': 'سج اڀرڻ', 'Ishraq': 'اشراق',
      'Zawal': 'زوالِ آفتاب', 'Zuhar': 'ظھر', 'Misl Awwal': 'مثل اول',
      'Asr Hanafi': 'عصر', 'Maghrib': 'مغرب', 'Isha': 'عشاء',
      'Fajr': 'فجر', 'Dhuhr': 'ظھر', 'Asr': 'عصر',
    };
    final arabicNames = {
      'Intiha e Sehar': 'نهاية السحر', 'Fajar': 'الفجر',
      'Tulu Aftab': 'الشروق', 'Ishraq': 'الإشراق',
      'Zawal': 'الزوال', 'Zuhar': 'الظهر', 'Zuhr': 'الظهر',
      'Misl Awwal': 'المثل الأول',
      'Asr Hanafi': 'العصر', 'Asr': 'العصر',
      'Maghrib': 'المغرب', 'Isha': 'العشاء',
      'Fajr': 'الفجر', 'Dhuhr': 'الظهر',
    };

    final ur = urduNames[prayerKey] ?? prayerKey;
    final sd = sindhiNames[prayerKey] ?? prayerKey;
    final ar = arabicNames[prayerKey] ?? prayerKey;

    final pName = translateFor(language, prayerKey, ur, sd, ar);

    if (language == 'sindhi') {
      if (offsetMinutes == 0) return '$pName جَ وقت تي';
      final abs = offsetMinutes.abs();
      final dir = offsetMinutes < 0 ? 'اڳيان' : 'پوء';
      return '$pName کان $abs منٽ $dir';
    }
    if (language == 'urdu') {
      if (offsetMinutes == 0) return '$pName کے وقت';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'پہلے' : 'بعد';
      return '$pName سے $abs منٹ $direction';
    }
    if (language == 'arabic') {
      if (offsetMinutes == 0) return 'عند $pName';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'قبل' : 'بعد';
      return '$abs دقيقة $direction $pName';
    }
    if (language == 'bengali') {
      if (offsetMinutes == 0) return '$pName-এর সময়';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'আগে' : 'পরে';
      return '$pName-এর $abs মিনিট $direction';
    }
    if (language == 'hindi') {
      if (offsetMinutes == 0) return '$pName के समय';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'पहले' : 'बाद';
      return '$pName से $abs मिनट $direction';
    }
    if (language == 'indonesian') {
      if (offsetMinutes == 0) return 'Saat waktu $pName';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'sebelum' : 'sesudah';
      return '$abs menit $direction $pName';
    }
    if (language == 'turkish') {
      if (offsetMinutes == 0) return '$pName vaktinde';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'önce' : 'sonra';
      return '$pName vaktinden $abs dakika $direction';
    }
    if (language == 'french') {
      if (offsetMinutes == 0) return "À l'heure de $pName";
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'avant' : 'après';
      return '$abs min $direction $pName';
    }
    if (language == 'persian') {
      if (offsetMinutes == 0) return 'هنگام $pName';
      final abs = offsetMinutes.abs();
      final direction = offsetMinutes < 0 ? 'قبل از' : 'بعد از';
      return '$abs دقیقه $direction $pName';
    }
    if (offsetMinutes == 0) return 'At $pName time';
    final abs = offsetMinutes.abs();
    final direction = offsetMinutes < 0 ? 'before' : 'after';
    return '$abs min $direction $pName';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'prayerName': prayerName,
    'offsetMinutes': offsetMinutes,
    'label': label,
    'enabled': enabled,
  };

  factory Reminder.fromJson(Map<String, dynamic> json) => Reminder(
    id: json['id'] as String,
    prayerName: json['prayerName'] as String,
    offsetMinutes: json['offsetMinutes'] as int,
    label: json['label'] as String,
    enabled: json['enabled'] as bool? ?? true,
  );
}

// ── Reminders Screen ─────────────────────────────────────────
class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  List<Reminder> _reminders = [];
  bool _loaded = false;

  static const _storageKey = 'custom_reminders';

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    try {
      await JamaatTimesService.instance.loadLocalCache();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final loaded = <Reminder>[];
          for (final e in decoded) {
            if (e is Map<String, dynamic>) {
              try {
                loaded.add(Reminder.fromJson(e));
              } catch (_) {}
            } else if (e is Map) {
              try {
                loaded.add(Reminder.fromJson(Map<String, dynamic>.from(e)));
              } catch (_) {}
            }
          }
          _reminders = loaded;
        }
      }
    } catch (e) {
      debugPrint('Failed to load reminders: $e');
    } finally {
      if (mounted) {
        setState(() => _loaded = true);
      }
    }
  }

  Future<void> _saveReminders() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(_reminders.map((r) => r.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
    // Re-schedule so the saved reminders actually fire as notifications.
    Future.delayed(const Duration(milliseconds: 150), () async {
      await NotificationService.instance.scheduleWeeklyNotifications();
    });
  }

  void _addReminder(Reminder r) {
    setState(() => _reminders.add(r));
    _saveReminders();
  }

  void _toggleReminder(String id, bool value) {
    final idx = _reminders.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    setState(() => _reminders[idx].enabled = value);
    _saveReminders();
  }

  void _deleteReminder(String id) {
    // Delete by id, not by the captured build index — two quick swipes before a
    // rebuild could otherwise remove the wrong reminder.
    setState(() => _reminders.removeWhere((r) => r.id == id));
    _saveReminders();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();
    final isRtl = settings.isRtl;

    return Scaffold(
      backgroundColor: settings.displayThemeBg(isDark),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: SizedBox(
                height: 36,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const SizedBox(width: 42),
                    Text(
                      settings.translate('Reminders', 'اطلاعات', 'ياد دهانيون', 'تذكيرات'),
                      style: TextStyle(
                        fontSize: isRtl ? 26 : 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _showAddReminderSheet(context),
                      child: Container(
                        width: 36, height: 36,
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Icon(Icons.add_rounded, color: AppTheme.accent, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Center(child: DrSloganHeader()),
            const SizedBox(height: 10),
            if (settings.hasJamaatModule) ...[
              _buildJamaatSection(context, settings),
              const SizedBox(height: 8),
            ],
            Expanded(
              child: !_loaded
                  ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
                  : _reminders.isEmpty
                      ? _buildEmptyState(context, settings)
                      : _buildReminderList(context, settings),
            ),
            const DrSloganFooter(),
          ],
        ),
      ),
    );
  }

  // ── Empty state ────────────────────────────────────────────
  Widget _buildEmptyState(BuildContext context, SettingsProvider settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = settings.isRtl;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.alarm_add_rounded, size: 64,
                color: AppTheme.accent.withOpacity(0.25)),
            const SizedBox(height: 20),
            Text(
              settings.translate(
                'No reminders yet',
                'ابھی تک کوئی اطلاع نہیں',
                'اڳی وقت ڊڪ ياد ناهين',
                'لا توجد تذكيرات حتى الآن',
              ),
              style: TextStyle(
                fontSize: isRtl ? 21 : 17,
                color: isDark ? Colors.white54 : Colors.black54,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              settings.translate(
                'Tap + to add a custom reminder before or after any prayer.',
                'کسی بھی نماز سے پہلے یا بعد میں حسب ضرورت اطلاع شامل کرنے کے لیے + کو تھپتھپائیں۔',
                '+ دٻايو ته ڪنهن به نماز کان اڳيان يا پوءِ ڪسٽمائيزڊ ياد شامل ڪريو۔',
                'اضغط على + لإضافة تذكير مخصص قبل أو بعد أي صلاة.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: isRtl ? 16 : 13,
                color: isDark ? Colors.white30 : Colors.black45,
                height: 1.6,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJamaatSection(BuildContext context, SettingsProvider settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = settings.isRtl;

    final bool hasFavorite = settings.favoriteMasjidId.isNotEmpty;
    final favMasjid = hasFavorite
        ? JamaatTimesService.instance.findMasjidById(settings.favoriteMasjidId)
        : null;

    final String selectedMasjidLabel = favMasjid != null
        ? settings.translate(
            favMasjid.nameKey,
            favMasjid.getNameFor('urdu'),
            favMasjid.getNameFor('sindhi'),
            favMasjid.getNameFor('arabic'),
          )
        : settings.translate(
            'Select Masjid for Reminder',
            'یاد دہانی کے لیے مسجد منتخب کریں',
            'ياد دهاني لاءِ مسجد چونڊيو',
            'اختر المسجد للتذكير',
          );

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E282A) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF1B4332).withValues(alpha: isDark ? 0.3 : 0.15),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1B4332).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.mosque_rounded,
                  color: Color(0xFF2D6A4F),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  settings.translate(
                    'Jama\'at Prayer Alarms',
                    'باجماعت نماز الارم',
                    'باجماعت نماز جا الارم',
                    'منبهات صلاة الجماعة',
                  ),
                  style: TextStyle(
                    fontSize: isRtl ? 16 : 14.5,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              Switch(
                value: settings.jamaatRemindersEnabled,
                activeColor: const Color(0xFF2D6A4F),
                onChanged: (val) async {
                  await settings.setJamaatRemindersEnabled(val);
                  if (val && favMasjid == null && context.mounted) {
                    _showMasjidPickerSheet(context, settings);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Material(
            color: isDark
                ? const Color(0xFF1B4332).withValues(alpha: 0.28)
                : const Color(0xFFF0F7F4),
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _showMasjidPickerSheet(context, settings),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF2D6A4F).withValues(alpha: isDark ? 0.5 : 0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      favMasjid != null ? Icons.star_rounded : Icons.mosque_outlined,
                      color: favMasjid != null
                          ? const Color(0xFFF5B700)
                          : (isDark ? const Color(0xFF81C784) : const Color(0xFF2D6A4F)),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        selectedMasjidLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isRtl ? 14 : 12.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B4332),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      favMasjid != null
                          ? settings.translate('Change', 'تبدیل کریں', 'تبديل ڪريو', 'تغيير')
                          : settings.translate('Select', 'منتخب کریں', 'چونڊيو', 'اختر'),
                      style: TextStyle(
                        fontSize: isRtl ? 13 : 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? const Color(0xFF81C784) : const Color(0xFF2D6A4F),
                      ),
                    ),
                    Icon(
                      Icons.arrow_drop_down_rounded,
                      color: isDark ? const Color(0xFF81C784) : const Color(0xFF2D6A4F),
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (settings.jamaatRemindersEnabled) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  settings.translate(
                    'Notify Before:',
                    'پہلے اطلاع دیں:',
                    'اڳ ۾ اطلاع ڏيو:',
                    'تنبيه قبل:',
                  ),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                ),
                const Spacer(),
                Wrap(
                  spacing: 6,
                  children: [5, 10, 15].map((mins) {
                    final bool isSel = settings.jamaatReminderOffsetMins == mins;
                    return ChoiceChip(
                      label: Text('${mins}m'),
                      selected: isSel,
                      selectedColor: const Color(0xFF1B4332),
                      backgroundColor: isDark ? Colors.white10 : Colors.grey[200],
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        color: isSel ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                        fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) => settings.setJamaatReminderOffsetMins(mins),
                    );
                  }).toList(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showMasjidPickerSheet(
    BuildContext context,
    SettingsProvider settings,
  ) async {
    await JamaatTimesService.instance.loadLocalCache();
    if (!context.mounted) return;

    final allMasjids = JamaatTimesService.instance.getMasjidList(
      city: settings.isKarachi ? 'karachi' : 'sukkur',
    );

    final selectedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MasjidPickerSheet(
        masjids: allMasjids,
        selectedMasjidId: settings.favoriteMasjidId,
        settings: settings,
      ),
    );

    if (selectedId != null && selectedId.isNotEmpty) {
      await settings.selectFavoriteMasjid(selectedId, enableReminders: true);
    }
  }

  // ── Reminder list ──────────────────────────────────────────
  Widget _buildReminderList(BuildContext context, SettingsProvider settings) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = settings.isRtl;
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _reminders.length,
      itemBuilder: (ctx, i) {
        final r = _reminders[i];
        return Dismissible(
          key: Key(r.id),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 20),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.redAccent.withOpacity(0.2),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 24),
          ),
          onDismissed: (_) => _deleteReminder(r.id),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: r.enabled
                    ? AppTheme.accent.withOpacity(0.2)
                    : (isDark ? Colors.transparent : Colors.black.withOpacity(0.05)),
              ),
              boxShadow: isDark ? null : [
                BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 4, offset: const Offset(0, 2))
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: r.enabled ? AppTheme.accent.withOpacity(0.1) : (isDark ? Colors.white12 : Colors.black.withOpacity(0.05)),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(Icons.alarm_rounded,
                      color: r.enabled ? AppTheme.accent : (isDark ? Colors.white24 : Colors.black26), size: 20),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.label,
                        style: TextStyle(
                          fontSize: isRtl ? 17 : 14,
                          fontWeight: FontWeight.w600,
                          color: r.enabled ? (isDark ? Colors.white : Colors.black87) : (isDark ? Colors.white38 : Colors.black45),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.description(
                          settings.language,
                          isCalculated:
                              settings.locationMode != LocationMode.sukkur,
                        ),
                        style: TextStyle(
                          fontSize: isRtl ? 15 : 12,
                          color: r.enabled ? (isDark ? Colors.white54 : Colors.black54) : (isDark ? Colors.white24 : Colors.black38),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: r.enabled,
                  onChanged: (v) => _toggleReminder(r.id, v),
                  activeColor: AppTheme.accent,
                  activeTrackColor: AppTheme.accent.withOpacity(0.3),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ── Add Reminder Sheet ─────────────────────────────────────
  void _showAddReminderSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.read<SettingsProvider>();
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppTheme.surfaceDark : Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AddReminderForm(onSave: _addReminder, settings: settings),
    );
  }
}

// ── Add Reminder Form ────────────────────────────────────────
class _AddReminderForm extends StatefulWidget {
  final void Function(Reminder) onSave;
  final SettingsProvider settings;
  const _AddReminderForm({required this.onSave, required this.settings});

  @override
  State<_AddReminderForm> createState() => _AddReminderFormState();
}

class _AddReminderFormState extends State<_AddReminderForm> {
  String _selectedPrayer = 'Fajar';
  String _direction = 'before';   // before | after | at
  int _minutes = 15;
  final _labelController = TextEditingController();

  static const _jantriPrayers = [
    'Intiha e Sehar',
    'Fajar',
    'Tulu Aftab',
    'Ishraq',
    'Zawal',
    'Zuhar',
    'Misl Awwal',
    'Asr Hanafi',
    'Maghrib',
    'Isha'
  ];

  // A calculated world city only has these six.
  static const _worldPrayers = [
    'Fajar',
    'Tulu Aftab',
    'Zuhar',
    'Asr Hanafi',
    'Maghrib',
    'Isha'
  ];

  List<String> get _prayers =>
      context.read<SettingsProvider>().locationMode == LocationMode.sukkur
          ? _jantriPrayers
          : _worldPrayers;
  static const _minuteOptions = [5, 10, 15, 20, 30, 45, 60];

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  String _getPrayerDisplayName(String prayerName, SettingsProvider settings) {
    final urduNames = {
      'Intiha e Sehar': 'انتہائے سحر', 'Fajar': 'فجر', 'Tulu Aftab': 'طلوع آفتاب',
      'Ishraq': 'اشراق', 'Zawal': 'زوال آفتاب', 'Zuhar': 'ظہر',
      'Misl Awwal': 'مثل اول', 'Asr Hanafi': 'عصر حنفی', 'Asr': 'عصر', 'Maghrib': 'مغرب', 'Isha': 'عشاء',
    };
    final sindhiNames = {
      'Intiha e Sehar': 'انتهاءِ سحر', 'Fajar': 'فجر', 'Tulu Aftab': 'سج اڀرڻ',
      'Ishraq': 'اشراق', 'Zawal': 'زوالِ آفتاب', 'Zuhar': 'ظھر',
      'Misl Awwal': 'مثل اول', 'Asr Hanafi': 'عصر', 'Asr': 'عصر', 'Maghrib': 'مغرب', 'Isha': 'عشاء',
    };
    final arabicNames = {
      'Intiha e Sehar': 'نهاية السحر', 'Fajar': 'الفجر', 'Tulu Aftab': 'الشروق',
      'Ishraq': 'الإشراق', 'Zawal': 'الزوال', 'Zuhar': 'الظهر', 'Zuhr': 'الظهر',
      'Misl Awwal': 'المثل الأول', 'Asr Hanafi': 'العصر', 'Asr': 'العصر', 'Maghrib': 'المغرب', 'Isha': 'العشاء',
    };

    final ur = urduNames[prayerName] ?? prayerName;
    final sd = sindhiNames[prayerName] ?? prayerName;
    final ar = arabicNames[prayerName] ?? prayerName;

    return settings.translate(prayerName, ur, sd, ar);
  }

  void _save() {
    final settings = widget.settings;
    final language = settings.language;
    final offset = _direction == 'at' ? 0 : _direction == 'before' ? -_minutes : _minutes;

    final pName = _getPrayerDisplayName(_selectedPrayer, settings);

    String defaultLabel;
    if (language == 'sindhi') {
      defaultLabel = _direction == 'at' ? '$pName جَ وقت تي' : '$pName کان $_minutes منٽ ${_direction == 'before' ? 'اڳيان' : 'پوء'}';
    } else if (language == 'urdu') {
      defaultLabel = _direction == 'at' ? '$pName کے وقت' : '$pName سے $_minutes منٹ ${_direction == 'before' ? 'پہلے' : 'بعد'}';
    } else if (language == 'arabic') {
      defaultLabel = _direction == 'at' ? 'عند $pName' : '$_minutes دقيقة ${_direction == 'before' ? 'قبل' : 'بعد'} $pName';
    } else if (language == 'bengali') {
      defaultLabel = _direction == 'at' ? '$pName-এর সময়' : '$pName-এর $_minutes মিনিট ${_direction == 'before' ? 'আগে' : 'পরে'}';
    } else if (language == 'hindi') {
      defaultLabel = _direction == 'at' ? '$pName के समय' : '$pName से $_minutes मिनट ${_direction == 'before' ? 'पहले' : 'बाद'}';
    } else if (language == 'indonesian') {
      defaultLabel = _direction == 'at' ? 'Saat waktu $pName' : '$_minutes menit ${_direction == 'before' ? 'sebelum' : 'sesudah'} $pName';
    } else if (language == 'turkish') {
      defaultLabel = _direction == 'at' ? '$pName vaktinde' : '$pName vaktinden $_minutes dakika ${_direction == 'before' ? 'önce' : 'sonra'}';
    } else if (language == 'french') {
      defaultLabel = _direction == 'at' ? "À l'heure de $pName" : '$_minutes min ${_direction == 'before' ? 'avant' : 'après'} $pName';
    } else if (language == 'persian') {
      defaultLabel = _direction == 'at' ? 'هنگام $pName' : '$_minutes دقیقه ${_direction == 'before' ? 'قبل از' : 'بعد از'} $pName';
    } else {
      defaultLabel = '${_direction == 'at' ? 'At' : '$_minutes min $_direction'} $pName';
    }

    final label = _labelController.text.trim().isEmpty ? defaultLabel : _labelController.text.trim();
    widget.onSave(Reminder(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      prayerName: _selectedPrayer,
      offsetMinutes: offset,
      label: label,
    ));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = widget.settings;
    final isRtl = settings.isRtl;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              settings.translate('New Reminder', 'نئی اطلاع', 'نئين ياد', 'تذكير جديد'),
              style: TextStyle(fontSize: isRtl ? 24 : 20, fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87),
            ),
            const SizedBox(height: 20),

            _sectionLabel(settings.translate('Prayer', 'نماز', 'نماز', 'الصلاة'), isDark),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8, runSpacing: 8,
              children: _prayers.map((p) {
                final isSelected = p == _selectedPrayer;
                final displayName = _getPrayerDisplayName(p, settings);
                return GestureDetector(
                  onTap: () => setState(() => _selectedPrayer = p),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.accent.withOpacity(0.2)
                          : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isSelected ? AppTheme.accent : (isDark ? Colors.white12 : Colors.black12),
                      ),
                    ),
                    child: Text(displayName, style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600,
                      color: isSelected ? AppTheme.accent : (isDark ? Colors.white54 : Colors.black54),
                    )),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 20),
            _sectionLabel(settings.translate('When', 'کب', 'ڪدھن', 'متى'), isDark),
            const SizedBox(height: 8),
            Row(
              children: ['before', 'at', 'after'].map((d) {
                final isSelected = d == _direction;
                final lbl = d == 'at'
                    ? settings.translate('At prayer time', 'وقت پر', 'وقت تي', 'في وقت الصلاة')
                    : (d == 'before'
                        ? settings.translate('Before', 'پہلے', 'اڳيان', 'قبل')
                        : settings.translate('After', 'بعد میں', 'پوء', 'بعد'));
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _direction = d),
                    child: Container(
                      margin: EdgeInsets.only(right: d != 'after' ? 8 : 0),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.accent.withOpacity(0.2)
                            : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isSelected ? AppTheme.accent : (isDark ? Colors.white12 : Colors.black12),
                        ),
                      ),
                      child: Text(lbl, style: TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600,
                        color: isSelected ? AppTheme.accent : (isDark ? Colors.white54 : Colors.black54),
                      )),
                    ),
                  ),
                );
              }).toList(),
            ),

            if (_direction != 'at') ...[
              const SizedBox(height: 20),
              _sectionLabel(settings.translate('Minutes', 'منٹس', 'منٽ', 'دقائق'), isDark),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: _minuteOptions.map((m) {
                  final isSelected = m == _minutes;
                  return GestureDetector(
                    onTap: () => setState(() => _minutes = m),
                    child: Container(
                      width: 52,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? AppTheme.accent.withOpacity(0.2)
                            : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isSelected ? AppTheme.accent : (isDark ? Colors.white12 : Colors.black12),
                        ),
                      ),
                      child: Text('$m', style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600,
                        color: isSelected ? AppTheme.accent : (isDark ? Colors.white54 : Colors.black54),
                      )),
                    ),
                  );
                }).toList(),
              ),
            ],

            const SizedBox(height: 20),
            _sectionLabel(settings.translate('Label (optional)', 'لیبل (اختیاری)', 'ليبل (اختياري)', 'العنوان (اختياري)'), isDark),
            const SizedBox(height: 8),
            TextField(
              controller: _labelController,
              style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 14),
              decoration: InputDecoration(
                hintText: settings.translate(
                  'e.g. Prepare for Fajr',
                  'مثال کے طور پر: فجر کی تیاری کریں',
                  'مثلاڹ: فجر لاءِ تياري ڪريو',
                  'على سبيل المثال: استعد للفجر',
                ),
                hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black38, fontSize: 14),
                filled: true,
                fillColor: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide(color: AppTheme.accent)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity, height: 48,
              child: ElevatedButton(
                onPressed: _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  elevation: 0,
                ),
                child: Text(
                  settings.translate('Save Reminder', 'اطلاع محفوظ کریں', 'ياد محفوظ ڪريو', 'حفظ التذكير'),
                  style: TextStyle(fontSize: isRtl ? 18 : 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, bool isDark) {
    final isRtl = widget.settings.isRtl;
    return Text(
      text,
      style: TextStyle(
        fontSize: isRtl ? 14 : 12,
        fontWeight: FontWeight.w600,
        color: isDark ? Colors.white38 : Colors.black45,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _MasjidPickerSheet extends StatefulWidget {
  final List<JamaatMasjidInfo> masjids;
  final String selectedMasjidId;
  final SettingsProvider settings;

  const _MasjidPickerSheet({
    required this.masjids,
    required this.selectedMasjidId,
    required this.settings,
  });

  @override
  State<_MasjidPickerSheet> createState() => _MasjidPickerSheetState();
}

class _MasjidPickerSheetState extends State<_MasjidPickerSheet> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = widget.settings;
    final isRtl = settings.isRtl;
    final query = _searchController.text.trim().toLowerCase();

    final filtered = query.isEmpty
        ? widget.masjids
        : widget.masjids.where((m) {
            final enName = m.nameKey.toLowerCase();
            final urName = m.getNameFor('urdu').toLowerCase();
            final sdName = m.getNameFor('sindhi').toLowerCase();
            final arName = m.getNameFor('arabic').toLowerCase();
            final addr = m.addressKey.toLowerCase();
            final locAddr = m.getAddressFor(settings.language).toLowerCase();
            return enName.contains(query) ||
                urName.contains(query) ||
                sdName.contains(query) ||
                arName.contains(query) ||
                addr.contains(query) ||
                locAddr.contains(query);
          }).toList();

    final maxHeight = MediaQuery.of(context).size.height * 0.72;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: maxHeight,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A2326) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.black26,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    settings.translate(
                      'Select Masjid for Reminder',
                      'یاد دہانی کے لیے مسجد منتخب کریں',
                      'ياد دهاني لاءِ مسجد چونڊيو',
                      'اختر المسجد للتذكير',
                    ),
                    style: TextStyle(
                      fontSize: isRtl ? 18 : 16.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.white : Colors.black87,
              ),
              decoration: InputDecoration(
                hintText: settings.translate(
                  'Search masjid...',
                  'مسجد تلاش کریں...',
                  'مسجد ڳوليو...',
                  'ابحث عن مسجد...',
                ),
                hintStyle: TextStyle(
                  color: isDark ? Colors.white38 : Colors.black38,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: isDark ? Colors.white54 : Colors.black45,
                ),
                suffixIcon: query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : const Color(0xFFF4F6F6),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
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
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF2D6A4F),
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      settings.translate(
                        'No masjid found',
                        'کوئی مسجد نہیں ملی',
                        'ڪا به مسجد نه ملي',
                        'لم يتم العثور على مسجد',
                      ),
                      style: TextStyle(
                        color: isDark ? Colors.white54 : Colors.black45,
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => Divider(
                      height: 1,
                      color: isDark ? Colors.white10 : Colors.black12,
                    ),
                    itemBuilder: (_, index) {
                      final masjid = filtered[index];
                      final isSelected = masjid.id == widget.selectedMasjidId;
                      final displayName = settings.translate(
                        masjid.nameKey,
                        masjid.getNameFor('urdu'),
                        masjid.getNameFor('sindhi'),
                        masjid.getNameFor('arabic'),
                      );
                      final displayAddress = settings.translate(
                        masjid.addressKey,
                        masjid.getAddressFor('urdu'),
                        masjid.getAddressFor('sindhi'),
                        masjid.getAddressFor('arabic'),
                      );

                      return InkWell(
                        onTap: () => Navigator.of(context).pop(masjid.id),
                        child: Container(
                          color: isSelected
                              ? (isDark
                                  ? const Color(0xFF1B4332)
                                      .withValues(alpha: 0.35)
                                  : const Color(0xFFEEF7F2))
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1B4332)
                                      .withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.mosque_rounded,
                                  color: Color(0xFF2D6A4F),
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      style: TextStyle(
                                        fontSize: isRtl ? 15 : 14,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                      ),
                                    ),
                                    if (displayAddress.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        displayAddress,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: isRtl ? 13 : 12,
                                          color: isDark
                                              ? Colors.white60
                                              : Colors.black54,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (isSelected) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.star_rounded,
                                  color: Color(0xFFF5B700),
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: Color(0xFF2D6A4F),
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
