import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_qiblah/flutter_qiblah.dart';
import 'package:geolocator/geolocator.dart';

import '../data/timings_data.dart';
import '../providers/settings_provider.dart';
import '../services/developer_gist_service.dart';
import '../services/firebase_owner_auth_service.dart';
import '../services/jamaat_times_service.dart';
import '../services/masjid_photo_service.dart';
import '../services/notification_health.dart';
import '../services/notification_service.dart';
import '../utils/app_theme.dart';
import 'developer_add_masjid_screen.dart';
import 'developer_gist_manager_screen.dart';
import 'developer_timings_log_screen.dart';
import 'developer_logs_screen.dart';
import 'developer_simulator_screen.dart';
import 'developer_validator_screen.dart';
import 'developer_notification_preview_screen.dart';
import 'cloud_health_screen.dart';
import '../services/developer_log_service.dart';
import '../services/imam_notice_service.dart';
import '../services/app_activity_service.dart';

/// Unified Developer & Master Admin Dashboard (Control Center)
/// Accessible exclusively with the Master PIN.
class DeveloperDashboardScreen extends StatefulWidget {
  const DeveloperDashboardScreen({super.key});

  @override
  State<DeveloperDashboardScreen> createState() => _DeveloperDashboardScreenState();
}

class _DeveloperDashboardScreenState extends State<DeveloperDashboardScreen> {
  bool _isSyncing = false;
  String? _gistToken;
  String? _ownerEmail;
  bool _ownerSignedIn = false;
  bool _obscureMasterPin = true;

  // Diagnostics & Health State
  NotificationHealth? _healthStatus;
  bool _isLoadingHealth = false;
  bool? _hasCompassSensor;
  bool? _isGpsEnabled;
  LocationPermission? _locationPermission;
  List<ImamHeartbeat> _imamHeartbeats = [];
  bool _isLoadingImamResponses = false;

  final Map<String, int> _monthMap = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  @override
  void initState() {
    super.initState();
    MasjidPhotoService.instance.addListener(_onPhotosChanged);
    MasjidPhotoService.instance.fetchAllRemote();
    _loadDeveloperStatus();
    _loadDiagnostics();
    _loadImamReminderResponses();
  }

  void _onPhotosChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    MasjidPhotoService.instance.removeListener(_onPhotosChanged);
    super.dispose();
  }

  Future<void> _loadImamReminderResponses() async {
    if (_isLoadingImamResponses) return;
    setState(() => _isLoadingImamResponses = true);
    final results = await Future.wait([
      AppActivityService.fetchImamHeartbeats(),
      ImamNoticeService.loadWhatsAppLogs(),
    ]);
    final list = results[0] as List<ImamHeartbeat>;
    if (mounted) {
      setState(() {
        _imamHeartbeats = list;
        _isLoadingImamResponses = false;
      });
    }
  }

  Future<void> _loadDeveloperStatus() async {
    final token = await DeveloperGistService.instance.getGistToken();
    final ownerSignedIn = await FirebaseOwnerAuthService.instance.isSignedIn();
    final ownerEmail = await FirebaseOwnerAuthService.instance.getSignedInEmail();
    if (mounted) {
      setState(() {
        _gistToken = token;
        _ownerSignedIn = ownerSignedIn;
        _ownerEmail = ownerEmail;
      });
    }
  }

  Future<void> _loadDiagnostics() async {
    setState(() => _isLoadingHealth = true);
    try {
      final health = await NotificationHealth.check();
      bool? hasSensor;
      try {
        hasSensor = await FlutterQiblah.androidDeviceSensorSupport();
      } catch (e) {
        DeveloperLogService.instance.warn('Compass sensor check failed: $e', tag: 'Diagnostics');
      }

      bool? gpsEnabled;
      LocationPermission? locPerm;
      try {
        gpsEnabled = await Geolocator.isLocationServiceEnabled();
        locPerm = await Geolocator.checkPermission();
      } catch (e) {
        DeveloperLogService.instance.warn('Location/GPS check failed: $e', tag: 'Diagnostics');
      }

      if (mounted) {
        setState(() {
          _healthStatus = health;
          _hasCompassSensor = hasSensor;
          _isGpsEnabled = gpsEnabled;
          _locationPermission = locPerm;
          _isLoadingHealth = false;
        });
      }
    } catch (e) {
      DeveloperLogService.instance.warn('Diagnostics load failed: $e', tag: 'Diagnostics');
      if (mounted) setState(() => _isLoadingHealth = false);
    }
  }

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

  Future<void> _triggerCloudSync() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    setState(() => _isSyncing = true);
    final success = await JamaatTimesService.instance.fetchRemoteGistTimings(force: true);
    if (success) {
      DeveloperLogService.instance.info('Cloud Firestore & GitHub Gist synced successfully', tag: 'Sync');
    } else {
      DeveloperLogService.instance.warn('Cloud sync could not reach server; using local database cache', tag: 'Sync');
    }
    await _loadDeveloperStatus();
    await _loadImamReminderResponses();
    if (mounted) {
      setState(() => _isSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            success
                ? t('Cloud Firestore & GitHub Gist synced successfully!', 'کلاؤڈ فائر اسٹور اور گٹ ہب گسٹ کامیابی سے سنک ہو گئے!')
                : t('Could not reach server. Showing local database cache.', 'سرور سے رابطہ نہ ہو سکا۔ مقامی ڈیٹا دکھایا جا رہا ہے۔'),
            style: TextStyle(fontFamily: urduFont),
          ),
          backgroundColor: success ? const Color(0xFF1B4332) : const Color(0xFFB00020),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _showGistTokenDialog() {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    final controller = TextEditingController(text: _gistToken ?? '');
    bool obscure = true;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              const Icon(Icons.key_rounded, color: Color(0xFF1B4332)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t('GitHub PAT Token', 'گٹ ہب پرسنل ایکسس ٹوکن'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  'Personal Access Token (classic) with "gist" scope to authorize remote sync:',
                  'ریموٹ سنک کی اجازت کے لیے "gist" اسکوپ والا پرسنل ایکسس ٹوکن درج کریں:',
                ),
                style: TextStyle(fontSize: 12, fontFamily: urduFont),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                obscureText: obscure,
                decoration: InputDecoration(
                  hintText: 'ghp_xxxxxxxxxxxx',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                  suffixIcon: IconButton(
                    icon: Icon(obscure ? Icons.visibility_off : Icons.visibility, size: 20),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B4332),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final val = controller.text.trim();
                await DeveloperGistService.instance.saveGistToken(val);
                if (!dialogCtx.mounted) return;
                Navigator.pop(dialogCtx);
                if (!mounted) return;
                setState(() => _gistToken = val.isEmpty ? null : val);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      t('GitHub token saved successfully!', 'گٹ ہب ٹوکن کامیابی سے محفوظ ہو گیا!'),
                      style: TextStyle(fontFamily: urduFont),
                    ),
                    backgroundColor: const Color(0xFF1B4332),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              child: Text(t('Save Token', 'ٹوکن محفوظ کریں'), style: TextStyle(fontFamily: urduFont)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showChangeMasterPinDialog() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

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
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.password_rounded, color: Color(0xFFD97706), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t('Change Master PIN', 'ماسٹر پن تبدیل کریں'),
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
                      t(
                        'Set a new master PIN to protect developer settings and unlock any masjid:',
                        'ڈویلپر سیٹنگز کے تحفظ اور تمام مساجد تک رسائی کے لیے نیا ماسٹر پن مقرر کریں:',
                      ),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                        fontFamily: urduFont,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: pinController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: t('New Master PIN', 'نیا ماسٹر پن'),
                        hintText: t('Enter new numeric PIN', 'نیا عددی پن درج کریں'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: t('Confirm New Master PIN', 'نئے ماسٹر پن کی تصدیق'),
                        hintText: t('Re-enter PIN', 'پن دوبارہ درج کریں'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: Text(t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final newPin = pinController.text.trim();
                          final confirmPin = confirmController.text.trim();

                          if (newPin.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  t('PIN cannot be empty.', 'پن خالی نہیں ہو سکتا۔'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                              ),
                            );
                            return;
                          }
                          if (newPin != confirmPin) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  t('PINs do not match.', 'دونوں پن مماثل نہیں ہیں۔'),
                                  style: TextStyle(fontFamily: urduFont),
                                ),
                              ),
                            );
                            return;
                          }

                          setDialogState(() => isSaving = true);
                          final res = await JamaatTimesService.instance.updateMasterPin(newPin);

                          if (!ctx.mounted) return;
                          setDialogState(() => isSaving = false);
                          Navigator.pop(ctx);

                          if (!mounted) return;
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.message, style: TextStyle(fontFamily: urduFont)),
                              backgroundColor: res.success ? const Color(0xFF1B4332) : const Color(0xFFB00020),
                              duration: const Duration(seconds: 3),
                            ),
                          );
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(t('Save PIN', 'پن محفوظ کریں'), style: TextStyle(fontFamily: urduFont)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _exportNetworkReport() async {
    final allMasajid = JamaatTimesService.instance.getMasjidList(includeHidden: true, city: 'all');
    final now = DateTime.now();
    final dayStr = now.day.toString().padLeft(2, '0');
    final monthKeys = _monthMap.keys.toList();
    final monthStr = monthKeys.firstWhere((k) => _monthMap[k] == now.month).toUpperCase();
    final dateFormatted = '$dayStr $monthStr ${now.year}';

    final buffer = StringBuffer();
    buffer.writeln('🕌 *Sukkur Salah - Complete Masajid Timings Report*');
    buffer.writeln('📅 Generated: $dateFormatted');
    buffer.writeln('📊 Total Network Mosques: ${allMasajid.length}');
    buffer.writeln('━━━━━━━━━━━━━━━━━━━━━━━━━━');

    int counter = 1;
    for (final m in allMasajid) {
      final timing = JamaatTimesService.instance.getTimingFor(m);
      buffer.writeln('$counter. *${m.nameKey}* (${m.addressKey})');
      buffer.writeln('   • Fajr: ${timing.fajr}');
      buffer.writeln('   • Zuhar: ${timing.zuhar}');
      buffer.writeln('   • Asar: ${timing.asar}');
      buffer.writeln('   • Isha: ${timing.isha}');
      buffer.writeln('   • Jummah: ${timing.jummah}');
      if (m.isHidden) {
        buffer.writeln('   ⚠️ Status: Hidden in User App');
      }
      buffer.writeln();
      counter++;
    }

    buffer.writeln('━━━━━━━━━━━━━━━━━━━━━━━━━━');
    buffer.writeln('Generated via Sukkur Salah Developer Control Center');

    final text = buffer.toString();
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: 'Sukkur Salah - Masajid Timings Report ($dateFormatted)',
        ),
      );
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) {
        final settings = Provider.of<SettingsProvider>(context, listen: false);
        final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
        final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              useUrdu ? 'مکمل نیٹ ورک رپورٹ کلپ بورڈ پر کاپی ہو گئی!' : 'Full network report copied to clipboard!',
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFF1B4332),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  Future<void> _copyRawJson() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    final jsonStr = JamaatTimesService.instance.exportRawGistJson();
    await Clipboard.setData(ClipboardData(text: jsonStr));

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            useUrdu
                ? 'مکمل Gist JSON کلپ بورڈ پر کاپی ہو گیا! گٹ ہب پر پیسٹ کریں۔'
                : 'Complete Gist JSON copied to clipboard! Ready to paste into GitHub.',
            style: TextStyle(fontFamily: urduFont),
          ),
          backgroundColor: const Color(0xFF1B4332),
          action: SnackBarAction(
            label: useUrdu ? 'شیئر' : 'Share',
            textColor: Colors.white,
            onPressed: () {
              SharePlus.instance.share(
                ShareParams(text: jsonStr, subject: 'masajid_timings.json'),
              );
            },
          ),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _exportDiagnosticsReport() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final prefs = await SharedPreferences.getInstance();
    String ver = '1.6.4';
    try {
      final info = await PackageInfo.fromPlatform();
      ver = '${info.version}+${info.buildNumber}';
    } catch (_) {}

    final nowPhone = DateTime.now();
    final nowCity = TimingsData.instance.nowForTimings();
    final queued = await NotificationService.instance.pendingNotifications();
    final errors = DeveloperLogService.instance.errorCount;
    final totalEvents = DeveloperLogService.instance.totalCount;
    final imamPhotos = MasjidPhotoService.instance.imamUploadedPhotos;

    final report = StringBuffer()
      ..writeln('══ SUKKUR SALAH DIAGNOSTICS ══')
      ..writeln('App Version : $ver')
      ..writeln('Location    : ${settings.locationMode.name} (${settings.cityName ?? "Sukkur"})')
      ..writeln('Timezone    : ${settings.cityTimezone ?? "Device Local"}')
      ..writeln('Alert Clock : ${TimingsData.instance.followsDeviceClock ? "device" : "city"}')
      ..writeln('Cache Year  : ${prefs.getInt("world_timings_cache_year") ?? "N/A"}')
      ..writeln('Phone Time  : $nowPhone')
      ..writeln('City Time   : $nowCity')
      ..writeln('Language    : ${settings.language}')
      ..writeln('Exact Alarm : ${_healthStatus?.exactAlarmsAllowed}')
      ..writeln('Battery Unr : ${_healthStatus?.batteryUnrestricted}')
      ..writeln('Notifs OK   : ${_healthStatus?.notificationsAllowed}')
      ..writeln('Compass     : $_hasCompassSensor | GPS: $_isGpsEnabled | Perm: $_locationPermission')
      ..writeln('Pending Notifs: ${queued.length}')
      ..writeln('Imam Photos : ${imamPhotos.length}')
      ..writeln('Logs        : $errors errors / $totalEvents total')
      ..writeln('══════════════════════════════');

    final text = report.toString();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(t('Diagnostics copied to clipboard!', 'تشخیصی رپورٹ کلپ بورڈ پر کاپی ہو گئی!')),
        backgroundColor: const Color(0xFF00796B),
        action: SnackBarAction(
          label: t('Share', 'شیئر'),
          textColor: Colors.white,
          onPressed: () {
            SharePlus.instance.share(ShareParams(text: text, subject: 'Sukkur Salah Diagnostics'));
          },
        ),
      ),
    );
  }

  Future<void> _showImamPhotosSheet() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;
    String t(String en, String ur) => useUrdu ? ur : en;

    await MasjidPhotoService.instance.fetchAllRemote(force: true);
    if (!mounted) return;

    bool showAllHistory = MasjidPhotoService.instance.unseenImamPhotos.isEmpty &&
        MasjidPhotoService.instance.imamUploadedPhotos.isNotEmpty;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final isDark = Theme.of(sheetCtx).brightness == Brightness.dark;
          final allPhotos = MasjidPhotoService.instance.imamUploadedPhotos;
          final unseenPhotos = MasjidPhotoService.instance.unseenImamPhotos;
          final list = showAllHistory ? allPhotos : unseenPhotos;

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.photo_library_rounded, color: Color(0xFF7C3AED), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t('Imam Masjid Photos', 'امام کی اپلوڈ کردہ تصاویر'),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFamily: urduFont,
                          ),
                        ),
                      ),
                      if (unseenPhotos.isNotEmpty)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF7C3AED),
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(Icons.done_all_rounded, size: 15),
                          label: Text(
                            t('Clear Seen (${unseenPhotos.length})', 'صاف کریں (${unseenPhotos.length})'),
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                          ),
                          onPressed: () async {
                            await MasjidPhotoService.instance.markAllImamPhotosSeen();
                            setSheetState(() {});
                            if (mounted) setState(() {});
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Toggle: [ 🟣 New / Unseen ]  [ 📅 Daily History ]
                  Row(
                    children: [
                      ChoiceChip(
                        label: Text(
                          t('🟣 New (${unseenPhotos.length})', '🟣 نئی (${unseenPhotos.length})'),
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        selected: !showAllHistory,
                        selectedColor: const Color(0xFF7C3AED).withValues(alpha: 0.22),
                        onSelected: (_) => setSheetState(() => showAllHistory = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: Text(
                          t('📅 Daily History (${allPhotos.length})', '📅 یومیہ ریکارڈ (${allPhotos.length})'),
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        selected: showAllHistory,
                        selectedColor: const Color(0xFF10B981).withValues(alpha: 0.22),
                        onSelected: (_) => setSheetState(() => showAllHistory = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          allPhotos.isEmpty
                              ? t('No imam-uploaded photos yet.', 'ابھی کوئی امام تصویر موجود نہیں ہے۔')
                              : t('All Imam photo changes cleared ✓ (0 New)', 'تمام نئی تصاویر چیک ہو چکی ہیں ✓'),
                          style: TextStyle(
                            fontFamily: urduFont,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 400),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final p = list[i];
                          final isUnseen = MasjidPhotoService.instance.isUnseenImamPhoto(p.masjidId);
                          final masjid = JamaatTimesService.instance.findMasjidById(p.masjidId);
                          final titleStr = p.masjidName.isNotEmpty
                              ? p.masjidName
                              : (masjid != null
                                  ? (useUrdu ? masjid.getNameFor('urdu') : masjid.nameKey)
                                  : p.masjidId);

                          final curGroup = p.dayGroupKey;
                          final prevGroup = i > 0 ? list[i - 1].dayGroupKey : null;
                          final showHeader = curGroup != prevGroup;
                          final groupTitle = switch (curGroup) {
                            'today' => t('⚡ Today', '⚡ آج'),
                            'yesterday' => t('📅 Yesterday', '📅 کل'),
                            'week' => t('🗓️ This Week', '🗓️ اس ہفتے'),
                            _ => t('🗂️ Earlier Dates', '🗂️ سابقہ تاریخیں'),
                          };

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (showHeader)
                                Padding(
                                  padding: EdgeInsets.only(top: i == 0 ? 2 : 10, bottom: 4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF7C3AED).withValues(alpha: isDark ? 0.22 : 0.1),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      groupTitle,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: urduFont,
                                        color: isDark ? const Color(0xFFD8B4FE) : const Color(0xFF6D28D9),
                                      ),
                                    ),
                                  ),
                                ),
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                leading: GestureDetector(
                                  onTap: () => MasjidPhotoService.showFullPhotoDialog(sheetCtx, p.bytes, titleStr),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(
                                      p.bytes,
                                      width: 46,
                                      height: 46,
                                      fit: BoxFit.cover,
                                      cacheWidth: 140,
                                    ),
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        titleStr,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: urduFont,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                      decoration: BoxDecoration(
                                        color: isUnseen
                                            ? const Color(0xFF7C3AED).withValues(alpha: 0.16)
                                            : const Color(0xFF10B981).withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        isUnseen ? t('NEW', 'نئی') : t('✓ Seen', '✓ دیکھی گئی'),
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.bold,
                                          fontFamily: urduFont,
                                          color: isUnseen ? const Color(0xFF7C3AED) : const Color(0xFF059669),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Text(
                                  p.formatWhenLabel(useUrdu: useUrdu),
                                  style: TextStyle(fontSize: 11, fontFamily: urduFont),
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isUnseen)
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          foregroundColor: const Color(0xFF7C3AED),
                                          padding: const EdgeInsets.symmetric(horizontal: 8),
                                        ),
                                        onPressed: () async {
                                          await MasjidPhotoService.instance.markImamPhotoSeen(p.masjidId);
                                          setSheetState(() {});
                                          if (mounted) setState(() {});
                                        },
                                        child: Text(
                                          t('✓ Clear', '✓ صاف'),
                                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                        ),
                                      ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: t('Delete Photo', 'تصویر حذف کریں'),
                                      icon: Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red.shade500),
                                      onPressed: () async {
                                        final ok = await showDialog<bool>(
                                          context: sheetCtx,
                                          builder: (dCtx) => AlertDialog(
                                            title: Text(t('Delete Masjid Photo?', 'مسجد کی تصویر حذف کریں؟'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, fontFamily: urduFont)),
                                            content: Text(
                                              t('This permanently removes the photo for $titleStr from the app.', 'یہ $titleStr کی تصویر تمام صارفین کے لیے ایپ سے حذف کر دے گا۔'),
                                              style: TextStyle(fontSize: 13, fontFamily: urduFont),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () => Navigator.pop(dCtx, false),
                                                child: Text(t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
                                              ),
                                              ElevatedButton(
                                                style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
                                                onPressed: () => Navigator.pop(dCtx, true),
                                                child: Text(t('Delete', 'حذف کریں'), style: TextStyle(fontFamily: urduFont)),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (ok == true) {
                                          await MasjidPhotoService.instance.removePhoto(
                                            masjidId: p.masjidId,
                                            masjidName: titleStr,
                                            isDeveloper: true,
                                          );
                                          setSheetState(() {});
                                          if (mounted) setState(() {});
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                onTap: () => MasjidPhotoService.showFullPhotoDialog(sheetCtx, p.bytes, titleStr),
                              ),
                              const Divider(height: 1),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmClearCache() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.cleaning_services_rounded, color: Color(0xFFE53935)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t('Clear Cache & Re-Sync?', 'کیشے صاف کریں اور دوبارہ سنک کریں؟'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
              ),
            ),
          ],
        ),
        content: Text(
          t(
            'This will wipe locally stored mosque timings and re-download fresh data from Firestore & GitHub Gist.',
            'یہ مقامی طور پر محفوظ شدہ اوقات کو صاف کر کے فائر اسٹور اور گٹ ہب سے تازہ ڈیٹا ڈاؤن لوڈ کرے گا۔',
          ),
          style: TextStyle(fontSize: 13, fontFamily: urduFont),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: urduFont)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('Clear & Re-Sync', 'صاف کریں اور سنک کریں'), style: TextStyle(fontFamily: urduFont)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _isSyncing = true);
      await JamaatTimesService.instance.clearCacheAndReload();
      await _loadDiagnostics();
      if (mounted) {
        setState(() => _isSyncing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t('Local cache cleared and fresh timings loaded!', 'مقامی کیشے صاف ہو گیا اور تازہ اوقات لوڈ ہو گئے!'),
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFF1B4332),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _testAdhanNotification() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    try {
      await NotificationService.instance.showTestNotification();
      DeveloperLogService.instance.info('Test Adhan notification triggered successfully', tag: 'Adhan');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              useUrdu
                  ? 'ٹیسٹ اذان اور نوٹیفکیشن بھیج دیا گیا! نوٹیفکیشن ٹرے اور آواز چیک کریں۔'
                  : 'Test Adhan notification triggered! Check your notification tray and sound.',
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFF1B4332),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              useUrdu ? 'خرابی: $e' : 'Error triggering test: $e',
              style: TextStyle(fontFamily: urduFont),
            ),
            backgroundColor: const Color(0xFFB00020),
          ),
        );
      }
    }
  }

  Future<void> _showScheduledAlarmsDialog() async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    final list = await NotificationService.instance.pendingNotifications();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF182325) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.alarm_on_rounded, color: Color(0xFF2E7D32)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      t('Scheduled Prayer Alarms (${list.length})', 'شیڈول شدہ نماز الارمز (${list.length})'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: urduFont),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const Divider(),
              if (list.isEmpty)
                Expanded(
                  child: Center(
                    child: Text(
                      t(
                        'No pending alarms in system queue.\nOpen Settings to verify alerts or wait for schedule.',
                        'سسٹم قطار میں کوئی زیر التواء الارم نہیں ہے۔\nسیٹنگز کھولیں یا شیڈول کا انتظار کریں۔',
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: isDark ? Colors.white54 : Colors.black54, fontFamily: urduFont),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final item = list[i];
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 14,
                          backgroundColor: const Color(0xFF1B4332).withValues(alpha: 0.15),
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF1B4332))),
                        ),
                        title: Text(item.title ?? 'Prayer Notification', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        subtitle: Text(item.body ?? 'ID: ${item.id}', style: const TextStyle(fontSize: 11.5)),
                        trailing: Text('#${item.id}', style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.grey)),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allMasajid = JamaatTimesService.instance.getMasjidList(includeHidden: true, city: 'all');
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language);
    String t(String en, String ur) => useUrdu ? ur : en;
    final urduFont = useUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

    // Compute live stats
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sevenDaysAgo = today.subtract(const Duration(days: 7));
    final thirtyDaysAgo = today.subtract(const Duration(days: 30));
    final overdueDays = ImamNoticeService.settings.overdueDays;
    final overdueCutoff = today.subtract(Duration(days: overdueDays));

    int updatedToday = 0;
    int updatedThisWeek = 0;
    int updatedThisMonth = 0;
    int totalDefault = 0;
    int totalHidden = 0;
    int totalOverdue = 0;

    final hbByMasjid = <String, ImamHeartbeat>{
      for (final hb in _imamHeartbeats)
        if (hb.masjidId.isNotEmpty) hb.masjidId: hb,
    };

    int imamConfirmedCount = 0;
    int imamRemindLaterCount = 0;
    int imamNoticeShownCount = 0;
    int waSentCount = 0;
    int waNotSentCount = 0;
    int overdueWaNotSentCount = 0;
    final recentReminderEvents = <({JamaatMasjidInfo masjid, ImamHeartbeat hb, String state})>[];

    for (final m in allMasajid) {
      if (m.isHidden) totalHidden++;
      final timing = JamaatTimesService.instance.getTimingFor(m);
      final latest = _getLatestUpdateDate(timing);
      if (latest == null) {
        totalDefault++;
      } else {
        if (!latest.isBefore(today)) updatedToday++;
        if (!latest.isBefore(sevenDaysAgo)) updatedThisWeek++;
        if (!latest.isBefore(thirtyDaysAgo)) updatedThisMonth++;
      }
      final isMasjidOverdue = !m.isHidden && (latest == null || latest.isBefore(overdueCutoff));
      if (isMasjidOverdue) {
        totalOverdue++;
      }

      final waSent = ImamNoticeService.isWhatsAppSentForCycle(m.id, latest);
      if (!m.isHidden) {
        if (waSent) {
          waSentCount++;
        } else {
          waNotSentCount++;
        }
      }

      final hb = hbByMasjid[m.id];
      String? state;
      if (hb != null) {
        if (hb.reminderStatus == 'confirmed' || hb.reminderStatus == 'later') {
          bool supersededByUpdate = false;
          if (latest != null && hb.reminderActionAt != null) {
            final actionDay = DateTime(
              hb.reminderActionAt!.year,
              hb.reminderActionAt!.month,
              hb.reminderActionAt!.day,
            );
            if (latest.isAfter(actionDay)) {
              supersededByUpdate = true;
            }
          }
          if (!supersededByUpdate) {
            state = hb.reminderStatus;
          }
        } else if (hb.noticeShown &&
            hb.lastAction != 'updated' &&
            (isMasjidOverdue || ImamNoticeService.settings.isForceInstant(m.id))) {
          state = 'notice_shown';
        }

        if (state == 'confirmed') {
          imamConfirmedCount++;
          recentReminderEvents.add((masjid: m, hb: hb, state: 'confirmed'));
        } else if (state == 'later') {
          imamRemindLaterCount++;
          recentReminderEvents.add((masjid: m, hb: hb, state: 'later'));
        } else if (state == 'notice_shown') {
          imamNoticeShownCount++;
          recentReminderEvents.add((masjid: m, hb: hb, state: 'notice_shown'));
        }
      }

      if (isMasjidOverdue && state != 'confirmed' && !waSent) {
        overdueWaNotSentCount++;
      }
    }

    recentReminderEvents.sort((a, b) {
      final ta = a.hb.reminderActionAt ?? a.hb.lastActiveTimestamp ?? DateTime(2000);
      final tb = b.hb.reminderActionAt ?? b.hb.lastActiveTimestamp ?? DateTime(2000);
      return tb.compareTo(ta);
    });

    final currentMasterPin = JamaatTimesService.instance.masterAdminPin;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF101719) : const Color(0xFFF4F6F6),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF182325) : const Color(0xFF1B4332),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Row(
          children: [
            const Icon(Icons.terminal_rounded, size: 20, color: Color(0xFF81C784)),
            const SizedBox(width: 8),
            Text(
              t('Developer Hub', 'ڈویلپر ہب'),
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, fontFamily: urduFont),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: t('Sync Cloud & Gist', 'کلاؤڈ اور گسٹ سنک کریں'),
            icon: _isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : const Icon(Icons.sync_rounded),
            onPressed: _isSyncing ? null : _triggerCloudSync,
          ),
          IconButton(
            tooltip: t('Lock & Exit Developer Mode', 'ڈویلپر موڈ بند کریں'),
            icon: const Icon(Icons.lock_outline_rounded),
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    t('Developer session locked.', 'ڈویلپر سیشن بند کر دیا گیا۔'),
                    style: TextStyle(fontFamily: urduFont),
                  ),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _triggerCloudSync();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // ── Top Executive Banner ──────────────────────────────
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? [const Color(0xFF1C2B2A), const Color(0xFF131D1E)]
                      : [const Color(0xFF1B4332), const Color(0xFF0F291E)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.15),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF81C784).withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFF81C784).withValues(alpha: 0.4)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.circle, size: 7, color: Color(0xFF81C784)),
                            const SizedBox(width: 5),
                            Text(
                              t('DEVELOPER ACTIVE', 'ڈویلپر موڈ فعال'),
                              style: TextStyle(
                                color: const Color(0xFF81C784),
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.6,
                                fontFamily: urduFont,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Text(
                        t('v1.6.4 • Production', 'v1.6.4 • پروڈکشن'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t('Sukkur Salah Control Center', 'سکھر صلاۃ کنٹرول سینٹر'),
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                      fontFamily: urduFont,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t(
                      'Unified management for Live Timings, Remote GitHub Gist, Hijri Offsets & App Security.',
                      'اوقاتِ باجماعت، ریموٹ گٹ ہب گسٹ، ہجری تاریخ اور ایپ سیکیورٹی کا مربوط نظام۔',
                    ),
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      height: 1.35,
                      fontFamily: urduFont,
                    ),
                  ),
                  const SizedBox(height: 14),
                  // Connectivity Pills
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildPill(
                        icon: Icons.cloud_done_rounded,
                        label: t('Firestore: Live', 'فائر اسٹور: فعال'),
                        color: const Color(0xFF81C784),
                        isDark: isDark,
                        fontFamily: urduFont,
                      ),
                      _buildPill(
                        icon: _gistToken != null ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                        label: _gistToken != null
                            ? t('Gist: Configured', 'گسٹ: منسلک')
                            : t('Gist: Token Missing', 'گسٹ: ٹوکن غیر موجود'),
                        color: _gistToken != null ? const Color(0xFF81C784) : const Color(0xFFFFB74D),
                        isDark: isDark,
                        onTap: _showGistTokenDialog,
                        fontFamily: urduFont,
                      ),
                      _buildPill(
                        icon: Icons.mosque_rounded,
                        label: t('${allMasajid.length} Masajid Registered', 'کل رجسٹرڈ مساجد: ${allMasajid.length}'),
                        color: const Color(0xFF64B5F6),
                        isDark: isDark,
                        fontFamily: urduFont,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Quick-Action Toolbar ──────────────────────────────
            Row(
              children: [
                _buildQuickActionChip(
                  icon: Icons.sync_rounded,
                  label: t('Sync', 'سنک'),
                  color: const Color(0xFF00796B),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: _isSyncing ? null : _triggerCloudSync,
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.widgets_rounded,
                  label: t('Widgets', 'وجیٹس'),
                  color: const Color(0xFF0288D1),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperSimulatorScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.receipt_long_rounded,
                  label: t('Logs', 'لاگز'),
                  color: const Color(0xFFE65100),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperLogsScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                const SizedBox(width: 8),
                _buildQuickActionChip(
                  icon: Icons.assignment_turned_in_rounded,
                  label: t('Report', 'رپورٹ'),
                  color: const Color(0xFF6A1B9A),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: _exportDiagnosticsReport,
                ),
              ],
            ),

            const SizedBox(height: 18),

            // ── Live Network Overview Grid ────────────────────────
            Row(
              children: [
                _buildMetricCard(
                  title: t('Total', 'کل مساجد'),
                  value: '${allMasajid.length}',
                  icon: Icons.mosque_rounded,
                  color: const Color(0xFF81C784),
                  isDark: isDark,
                  fontFamily: urduFont,
                ),
                const SizedBox(width: 6),
                _buildMetricCard(
                  title: t('Today', 'آج'),
                  value: '$updatedToday',
                  icon: Icons.today_rounded,
                  color: const Color(0xFF4DD0E1),
                  isDark: isDark,
                  fontFamily: urduFont,
                ),
                const SizedBox(width: 6),
                _buildMetricCard(
                  title: t('This Week', 'اس ہفتے'),
                  value: '$updatedThisWeek',
                  icon: Icons.flash_on_rounded,
                  color: const Color(0xFFFFD54F),
                  isDark: isDark,
                  fontFamily: urduFont,
                ),
                const SizedBox(width: 6),
                _buildMetricCard(
                  title: t('This Month', 'اس ماہ'),
                  value: '$updatedThisMonth',
                  icon: Icons.trending_up_rounded,
                  color: const Color(0xFF64B5F6),
                  isDark: isDark,
                  fontFamily: urduFont,
                ),
                const SizedBox(width: 6),
                _buildMetricCard(
                  title: totalHidden > 0
                      ? t('Hidden', 'پوشیدہ')
                      : t('Default', 'بنیادی'),
                  value: totalHidden > 0 ? '$totalHidden' : '$totalDefault',
                  icon: totalHidden > 0 ? Icons.visibility_off_rounded : Icons.history_rounded,
                  color: totalHidden > 0 ? const Color(0xFFE57373) : const Color(0xFFE0E0E0),
                  isDark: isDark,
                  fontFamily: urduFont,
                ),
              ],
            ),

            const SizedBox(height: 10),

            // ── Imam 10-Day Reminder Responses Card ───────────────
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF182325) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF10B981).withValues(alpha: 0.3)
                      : const Color(0xFF10B981).withValues(alpha: 0.25),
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: const Icon(
                          Icons.fact_check_rounded,
                          size: 18,
                          color: Color(0xFF10B981),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Imam $overdueDays-Day Reminder Responses', 'امام $overdueDays روزہ یاد دہانی کے جوابات'),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                fontFamily: urduFont,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              t('Tap any status to view masajid in Admin Log', 'کسی بھی خانے پر ٹیپ کر کے مساجد کی فہرست دیکھیں'),
                              style: TextStyle(
                                fontSize: 11,
                                fontFamily: urduFont,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: t('Refresh Imam Responses', 'تازہ کریں'),
                        icon: _isLoadingImamResponses
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: _isLoadingImamResponses ? null : _loadImamReminderResponses,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildReminderStatTile(
                        label: t('Timings OK', 'اوقات درست'),
                        count: imamConfirmedCount,
                        icon: Icons.verified_user_rounded,
                        color: const Color(0xFF059669),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeveloperTimingsLogScreen(initialFilter: 'imam_confirmed'),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildReminderStatTile(
                        label: t('Remind Later', 'بعد میں'),
                        count: imamRemindLaterCount,
                        icon: Icons.snooze_rounded,
                        color: const Color(0xFFD97706),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeveloperTimingsLogScreen(initialFilter: 'imam_later'),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildReminderStatTile(
                        label: imamNoticeShownCount > 0
                            ? t('Notice Shown', 'نوٹس دکھایا')
                            : t('> $overdueDays Days', '> $overdueDays دن'),
                        count: imamNoticeShownCount > 0 ? imamNoticeShownCount : totalOverdue,
                        icon: imamNoticeShownCount > 0
                            ? Icons.notifications_active_rounded
                            : Icons.warning_amber_rounded,
                        color: const Color(0xFFEA580C),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DeveloperTimingsLogScreen(
                                initialFilter: imamNoticeShownCount > 0 ? 'imam_shown' : 'stale',
                              ),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildReminderStatTile(
                        label: t('WA Sent', 'واٹس ایپ بھیجا'),
                        count: waSentCount,
                        icon: Icons.mark_chat_read_rounded,
                        color: const Color(0xFF16A34A),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeveloperTimingsLogScreen(initialFilter: 'wa_sent'),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildReminderStatTile(
                        label: t('WA Not Sent', 'واٹس ایپ باقی'),
                        count: waNotSentCount,
                        icon: Icons.chat_bubble_outline_rounded,
                        color: const Color(0xFF0284C7),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeveloperTimingsLogScreen(initialFilter: 'wa_not_sent'),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                      const SizedBox(width: 8),
                      _buildReminderStatTile(
                        label: t('Overdue No WA', 'زائد و باقی'),
                        count: overdueWaNotSentCount,
                        icon: Icons.notification_important_rounded,
                        color: const Color(0xFFDC2626),
                        isDark: isDark,
                        urduFont: urduFont,
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeveloperTimingsLogScreen(initialFilter: 'stale_wa_not_sent'),
                            ),
                          );
                          if (mounted) _loadImamReminderResponses();
                        },
                      ),
                    ],
                  ),
                  if (recentReminderEvents.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    for (final ev in recentReminderEvents.take(4))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            Icon(
                              ev.state == 'confirmed'
                                  ? Icons.check_circle_rounded
                                  : ev.state == 'later'
                                      ? Icons.snooze_rounded
                                      : Icons.notifications_active_rounded,
                              size: 13,
                              color: ev.state == 'confirmed'
                                  ? const Color(0xFF10B981)
                                  : ev.state == 'later'
                                      ? const Color(0xFFD97706)
                                      : const Color(0xFFEA580C),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                useUrdu ? ev.masjid.getNameFor('urdu') : ev.masjid.nameKey,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: urduFont,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: (ev.state == 'confirmed'
                                        ? const Color(0xFF10B981)
                                        : ev.state == 'later'
                                            ? const Color(0xFFD97706)
                                            : const Color(0xFFEA580C))
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                ev.state == 'confirmed'
                                    ? t('✔️ Timings OK', '✔️ اوقات درست')
                                    : ev.state == 'later'
                                        ? t('🟡 Remind Later', '🟡 بعد میں')
                                        : t('🔔 Shown', '🔔 دکھایا گیا'),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: urduFont,
                                  color: ev.state == 'confirmed'
                                      ? const Color(0xFF10B981)
                                      : ev.state == 'later'
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFFEA580C),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Module 9: Imam Masjid Photos Audit
            _buildActionCard(
              context: context,
              icon: Icons.photo_library_rounded,
              iconBgColor: const Color(0xFF6A1B9A),
              title: t('Imam Masjid Photos Audit', 'امام مساجد تصاویر کا معائنہ'),
              subtitle: t(
                'View & sync exterior masjid photos uploaded by Imams and Muazzins',
                'امام اور مؤذن صاحبان کی اپلوڈ کردہ مساجد کی تصاویر دیکھیں اور سنک کریں',
              ),
              badgeText: MasjidPhotoService.instance.unseenImamPhotos.isNotEmpty
                  ? t('${MasjidPhotoService.instance.unseenImamPhotos.length} New', '${MasjidPhotoService.instance.unseenImamPhotos.length} نئی')
                  : t('0 New (${MasjidPhotoService.instance.imamUploadedPhotos.length})', '0 نئی (${MasjidPhotoService.instance.imamUploadedPhotos.length})'),
              badgeColor: const Color(0xFF6A1B9A),
              isDark: isDark,
              fontFamily: urduFont,
              onTap: _showImamPhotosSheet,
            ),

            const SizedBox(height: 20),

            // ── SECTION 1: CORE MODULES ────────────────────────────
            _buildSectionHeader(t('CORE MODULES', 'بنیادی ماڈیولز'), isDark, urduFont),
            const SizedBox(height: 10),

            if (JamaatTimesService.instance.linkedImamMasjidId != null) ...[
              Builder(
                builder: (ctx) {
                  final linkedId = JamaatTimesService.instance.linkedImamMasjidId!;
                  final linkedMasjid = JamaatTimesService.instance.findMasjidById(linkedId);
                  final mName = linkedMasjid?.getNameFor('urdu') ?? linkedId;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2A1F14) : const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFF97316).withValues(alpha: 0.5),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.security_rounded, size: 18, color: Color(0xFFEA580C)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                t('Active Imam Mode Testing: $mName', 'امام موڈ ٹیسٹنگ فعال: $mName'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: urduFont,
                                  color: isDark ? const Color(0xFFFFB74D) : const Color(0xFFC2410C),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          t(
                            'Your device is linked to this mosque for testing. You can preview the Imam notice popup or unlink.',
                            'آپ کا فون اس مسجد کے امام موڈ سے منسلک ہے۔ آپ پاپ اپ ٹیسٹ کر سکتے ہیں یا ختم کر سکتے ہیں۔',
                          ),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: urduFont,
                            color: isDark ? Colors.white70 : Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFEA580C),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.visibility_rounded, size: 15),
                                label: Text(
                                  t('Preview Popup', 'پاپ اپ دیکھیں'),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                ),
                                onPressed: () {
                                  if (linkedMasjid != null) {
                                    ImamNoticeService.showNoticeDialog(context, linkedMasjid, isPreview: true);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: isDark ? Colors.white70 : Colors.black87,
                                  side: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                icon: const Icon(Icons.link_off_rounded, size: 15),
                                label: Text(
                                  t('Unlink Imam', 'امام موڈ ختم'),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                ),
                                onPressed: () async {
                                  await JamaatTimesService.instance.unlinkImamMasjid();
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
            ],

            // ── Modules 2-Column Grid ─────────────────────────────
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 1.12,
              children: [
                _buildModuleGridCard(
                  icon: Icons.calendar_month_rounded,
                  color: const Color(0xFF2E7D32),
                  title: t('Masjid Timings', 'مساجد اوقات'),
                  subtitle: t('Edit times, map links & PINs', 'اوقات، لوکیشن اور پن'),
                  badgeText: t('$updatedThisWeek recent', '$updatedThisWeek حالیہ'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperTimingsLogScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.add_business_rounded,
                  color: const Color(0xFF00796B),
                  title: t('Add Masjid', 'نئی مسجد'),
                  subtitle: t('Register mosque in 10 langs', '10 زبانوں میں نئی مسجد'),
                  badgeText: t('10 Langs', '10 زبانیں'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    final added = await Navigator.push<bool>(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperAddMasjidScreen()),
                    );
                    if (added == true && mounted) {
                      _triggerCloudSync();
                    }
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.nightlight_round,
                  color: const Color(0xFF3949AB),
                  title: t('Hijri & Moon', 'ہجری اور چاند'),
                  subtitle: t('Month start dates via Gist', 'گسٹ سے ہجری تاریخیں'),
                  badgeText: t('Live Gist', 'لائیو'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DeveloperGistManagerScreen(initialTabIndex: 0),
                      ),
                    );
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.campaign_rounded,
                  color: const Color(0xFFD81B60),
                  title: t('Announcements', 'اعلانات'),
                  subtitle: t('Popups & banners for users', 'پاپ اپ اور اہم الرٹس'),
                  badgeText: t('Alerts', 'الرٹس'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DeveloperGistManagerScreen(initialTabIndex: 1),
                      ),
                    );
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.system_update_rounded,
                  color: const Color(0xFFE53935),
                  title: t('App Update Popup', 'اپڈیٹ پاپ اپ'),
                  subtitle: t('0s live Play Store update alert', 'فوری اپڈیٹ الرٹ جاری کریں'),
                  badgeText: t('0s Live', 'فوری'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DeveloperGistManagerScreen(initialTabIndex: 2),
                      ),
                    );
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.receipt_long_rounded,
                  color: DeveloperLogService.instance.errorCount > 0
                      ? const Color(0xFFE53935)
                      : const Color(0xFF455A64),
                  title: t('System Logs', 'سسٹم لاگز'),
                  subtitle: t('Alarms, sync & exceptions', 'الارمز اور ایرر لاگز'),
                  badgeText: DeveloperLogService.instance.errorCount > 0
                      ? t('${DeveloperLogService.instance.errorCount} Errors', '${DeveloperLogService.instance.errorCount} ایررز')
                      : t('${DeveloperLogService.instance.totalCount} Events', '${DeveloperLogService.instance.totalCount} ایونٹس'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperLogsScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.widgets_rounded,
                  color: const Color(0xFF00796B),
                  title: t('Widgets Lab', 'وجیٹس لیب'),
                  subtitle: t('Timezones, simulator & refresh', 'ٹائم زون اور سمیولیٹر'),
                  badgeText: t('11 Widgets', '11 وجیٹس'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperSimulatorScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.fact_check_rounded,
                  color: const Color(0xFF2E7D32),
                  title: t('Data Validator', 'ڈیٹا جانچ'),
                  subtitle: t('Scan 365 days & masajid', '365 دن اور مساجد چیک'),
                  badgeText: t('365 Days', '365 دن'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const DeveloperValidatorScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.cloud_sync_rounded,
                  color: const Color(0xFF0288D1),
                  title: t('Cloud Health', 'کلاؤڈ ہیلتھ'),
                  subtitle: t('Gist, Firebase & CDN ping', 'گسٹ اور فائر بیس پنگ'),
                  badgeText: t('Live Ping', 'لائیو'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CloudHealthScreen()),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _buildModuleGridCard(
                  icon: Icons.photo_library_rounded,
                  color: const Color(0xFF6A1B9A),
                  title: t('Imam Photos', 'امام تصاویر'),
                  subtitle: t('View & sync masjid photos', 'مساجد کی تصاویر دیکھیں'),
                  badgeText: MasjidPhotoService.instance.unseenImamPhotos.isNotEmpty
                  ? t('${MasjidPhotoService.instance.unseenImamPhotos.length} New', '${MasjidPhotoService.instance.unseenImamPhotos.length} نئی')
                  : t('0 New (${MasjidPhotoService.instance.imamUploadedPhotos.length})', '0 نئی (${MasjidPhotoService.instance.imamUploadedPhotos.length})'),
                  isDark: isDark,
                  fontFamily: urduFont,
                  onTap: _showImamPhotosSheet,
                ),
              ],
            ),

            const SizedBox(height: 20),

            // ── SECTION 2: NOTIFICATION & ADHAN LAB ──────────────
            _buildSectionHeader(t('NOTIFICATION & ADHAN LAB', 'نوٹیفکیشن اور اذان لیب'), isDark, urduFont),
            const SizedBox(height: 10),

            _buildActionCard(
              context: context,
              icon: Icons.preview_rounded,
              iconBgColor: const Color(0xFF00897B),
              title: t('Notification Previewer (10 Timings & Cities)', 'نوٹیفکیشن پری ویو (۱۰ اوقات اور دیگر شہر)'),
              subtitle: t(
                'See exact mobile notification text for all 10 timings & world cities in 10 languages',
                'تمام ۱۰ اوقات اور دیگر شہروں کے نوٹیفکیشن موبائل پر کیسے نظر آئیں گے، ۱۰ زبانوں میں دیکھیں',
              ),
              badgeText: t('10 Langs', '۱۰ زبانیں'),
              badgeColor: const Color(0xFF00897B),
              isDark: isDark,
              fontFamily: urduFont,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const DeveloperNotificationPreviewScreen()),
                );
              },
            ),

            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF182325) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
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
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE65100).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.notifications_active_rounded, color: Color(0xFFE65100), size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Adhan Engine & System Health', 'اذان انجن اور سسٹم صحت'),
                              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, fontFamily: urduFont),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t('Live background wake-lock and alarm permissions check', 'پس منظر اور الارم کی اجازتوں کی لائیو جانچ'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                                fontFamily: urduFont,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: t('Re-check permissions', 'دوبارہ جانچیں'),
                        icon: _isLoadingHealth
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.refresh_rounded, size: 18),
                        onPressed: _isLoadingHealth ? null : _loadDiagnostics,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildStatusPill(
                        label: t('Exact Alarms', 'درست الارمز'),
                        isOk: _healthStatus?.exactAlarmsAllowed == true,
                        isDark: isDark,
                        onFix: () => NotificationHealth.fix(NotificationBlocker.exactAlarmsBlocked),
                      ),
                      _buildStatusPill(
                        label: t('Battery Unrestricted', 'بیٹری بلا روک ٹوک'),
                        isOk: _healthStatus?.batteryUnrestricted == true,
                        isDark: isDark,
                        onFix: () => NotificationHealth.fix(NotificationBlocker.batteryRestricted),
                      ),
                      _buildStatusPill(
                        label: t('Notifications', 'نوٹیفکیشنز'),
                        isOk: _healthStatus?.notificationsAllowed == true,
                        isDark: isDark,
                        onFix: () => NotificationHealth.fix(NotificationBlocker.notificationsBlocked),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFE65100),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.volume_up_rounded, size: 16),
                          label: Text(t('Test Adhan Now', 'فوری اذان ٹیسٹ'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _testAdhanNotification,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.alarm_rounded, size: 16),
                          label: Text(t('Scheduled Queue', 'شیڈول قطار'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _showScheduledAlarmsDialog,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      icon: const Icon(Icons.assignment_turned_in_rounded, size: 16),
                      label: Text(t('Copy / Share Diagnostics Report', 'تشخیصی رپورٹ کاپی / شیئر کریں'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                      onPressed: _exportDiagnosticsReport,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Module 9: Imam Masjid Photos Audit
            _buildActionCard(
              context: context,
              icon: Icons.photo_library_rounded,
              iconBgColor: const Color(0xFF6A1B9A),
              title: t('Imam Masjid Photos Audit', 'امام مساجد تصاویر کا معائنہ'),
              subtitle: t(
                'View & sync exterior masjid photos uploaded by Imams and Muazzins',
                'امام اور مؤذن صاحبان کی اپلوڈ کردہ مساجد کی تصاویر دیکھیں اور سنک کریں',
              ),
              badgeText: MasjidPhotoService.instance.unseenImamPhotos.isNotEmpty
                  ? t('${MasjidPhotoService.instance.unseenImamPhotos.length} New', '${MasjidPhotoService.instance.unseenImamPhotos.length} نئی')
                  : t('0 New (${MasjidPhotoService.instance.imamUploadedPhotos.length})', '0 نئی (${MasjidPhotoService.instance.imamUploadedPhotos.length})'),
              badgeColor: const Color(0xFF6A1B9A),
              isDark: isDark,
              fontFamily: urduFont,
              onTap: _showImamPhotosSheet,
            ),

            const SizedBox(height: 20),

            // ── SECTION 3: SECURITY & CLOUD ENGINE ────────────────
            _buildSectionHeader(t('SECURITY & CLOUD ENGINE', 'سیکیورٹی اور کلاؤڈ انجن'), isDark, urduFont),
            const SizedBox(height: 10),

            // Master PIN Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF182325) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? const Color(0xFFD97706).withValues(alpha: 0.3) : const Color(0xFFD97706).withValues(alpha: 0.25),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD97706).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.security_rounded, color: Color(0xFFD97706), size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Master Developer PIN', 'ماسٹر ڈویلپر پن کوڈ'),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, fontFamily: urduFont),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text(
                              _obscureMasterPin ? '••••••••' : currentMasterPin,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'monospace',
                                letterSpacing: 1.5,
                                color: Color(0xFFD97706),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () => setState(() => _obscureMasterPin = !_obscureMasterPin),
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: Icon(
                                  _obscureMasterPin ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                                  size: 16,
                                  color: isDark ? Colors.white54 : Colors.black54,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1B4332),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 14),
                    label: Text(t('Change', 'تبدیل کریں'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                    onPressed: _showChangeMasterPinDialog,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Cloud Sync & Token Engine
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF182325) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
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
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1976D2).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.cloud_sync_rounded, color: Color(0xFF1976D2), size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('GitHub Personal Access Token', 'گٹ ہب پرسنل ایکسس ٹوکن'),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, fontFamily: urduFont),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _gistToken != null
                                  ? t(
                                      'Token: ${_gistToken!.length >= 6 ? _gistToken!.substring(0, 6) : _gistToken!}••••••••',
                                      'ٹوکن: ${_gistToken!.length >= 6 ? _gistToken!.substring(0, 6) : _gistToken!}••••••••',
                                    )
                                  : t('Not set (Required to write changes to Gist)', 'درج نہیں (گسٹ پر اپڈیٹ کے لیے ضروری)'),
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: urduFont,
                                color: _gistToken != null
                                    ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32))
                                    : const Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: _showGistTokenDialog,
                        child: Text(
                          _gistToken != null ? t('Edit Token', 'ٹوکن بدلیں') : t('Set Token', 'ٹوکن درج کریں'),
                          style: TextStyle(fontSize: 11.5, fontFamily: urduFont),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  // Owner Firebase Cloud Login (authorizes locked app_config Firestore rules)
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (_ownerSignedIn
                                  ? const Color(0xFF2E7D32)
                                  : const Color(0xFFD97706))
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _ownerSignedIn
                              ? Icons.verified_user_rounded
                              : Icons.lock_person_rounded,
                          color: _ownerSignedIn
                              ? const Color(0xFF2E7D32)
                              : const Color(0xFFD97706),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Owner Cloud Login (Firebase)', 'مالک کلاؤڈ لاگ ان (فائربیس)'),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                fontFamily: urduFont,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _ownerSignedIn
                                  ? t(
                                      'Signed in: ${_ownerEmail ?? "Owner"}',
                                      'لاگ ان: ${_ownerEmail ?? "Owner"}',
                                    )
                                  : t(
                                      'Sign in to publish Announcements, Updates & Hijri',
                                      'اعلانات، اپڈیٹ اور ہجری کے لیے لاگ ان کریں',
                                    ),
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: urduFont,
                                color: _ownerSignedIn
                                    ? (isDark
                                        ? const Color(0xFF81C784)
                                        : const Color(0xFF2E7D32))
                                    : const Color(0xFFD97706),
                              ),
                            ),
                          ],
                        ),
                      ),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                        ),
                        onPressed: () async {
                          final changed = await FirebaseOwnerAuthService
                              .showOwnerLoginDialog(context);
                          if (changed && mounted) {
                            await _loadDeveloperStatus();
    await _loadImamReminderResponses();
                          }
                        },
                        child: Text(
                          _ownerSignedIn
                              ? t('Account', 'اکاؤنٹ')
                              : t('Sign In', 'لاگ ان'),
                          style:
                              TextStyle(fontSize: 11.5, fontFamily: urduFont),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  // Row 1: Force Sync & Export Report
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: _isSyncing
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(t('Force Cloud Sync', 'کلاؤڈ سنک کریں'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _isSyncing ? null : _triggerCloudSync,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1B4332),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.share_rounded, size: 16),
                          label: Text(t('Export Report', 'رپورٹ ایکسپورٹ'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _exportNetworkReport,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Row 2: Raw JSON & Clear Cache
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.data_object_rounded, size: 16),
                          label: Text(t('Copy Raw JSON', 'را Gist JSON'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _copyRawJson,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFE53935),
                            side: BorderSide(color: const Color(0xFFE53935).withValues(alpha: 0.4)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.cleaning_services_rounded, size: 16),
                          label: Text(t('Reset Cache', 'کیشے ری سیٹ'), style: TextStyle(fontSize: 12, fontFamily: urduFont)),
                          onPressed: _confirmClearCache,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Module 9: Imam Masjid Photos Audit
            _buildActionCard(
              context: context,
              icon: Icons.photo_library_rounded,
              iconBgColor: const Color(0xFF6A1B9A),
              title: t('Imam Masjid Photos Audit', 'امام مساجد تصاویر کا معائنہ'),
              subtitle: t(
                'View & sync exterior masjid photos uploaded by Imams and Muazzins',
                'امام اور مؤذن صاحبان کی اپلوڈ کردہ مساجد کی تصاویر دیکھیں اور سنک کریں',
              ),
              badgeText: MasjidPhotoService.instance.unseenImamPhotos.isNotEmpty
                  ? t('${MasjidPhotoService.instance.unseenImamPhotos.length} New', '${MasjidPhotoService.instance.unseenImamPhotos.length} نئی')
                  : t('0 New (${MasjidPhotoService.instance.imamUploadedPhotos.length})', '0 نئی (${MasjidPhotoService.instance.imamUploadedPhotos.length})'),
              badgeColor: const Color(0xFF6A1B9A),
              isDark: isDark,
              fontFamily: urduFont,
              onTap: _showImamPhotosSheet,
            ),

            const SizedBox(height: 20),

            // ── SECTION 4: HARDWARE & SENSOR DIAGNOSTICS ──────────
            _buildSectionHeader(t('HARDWARE & SENSOR DIAGNOSTICS', 'ہارڈویئر اور سینسرز'), isDark, urduFont),
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF182325) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black12,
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
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF673AB7).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.explore_rounded, color: Color(0xFF673AB7), size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t('Qibla Compass & Location Sensors', 'قبلہ کمپاس اور لوکیشن سینسرز'),
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, fontFamily: urduFont),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t('Verifies hardware magnetometer & GPS chip accuracy', 'مقناطیسی اور جی پی ایس سینسر کی حالت'),
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                                fontFamily: urduFont,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (_hasCompassSensor == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706)).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: (_hasCompassSensor == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706)).withValues(alpha: 0.25)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _hasCompassSensor == true ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                                    size: 13,
                                    color: _hasCompassSensor == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      t('Compass Sensor', 'کمپاس سینسر'),
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _hasCompassSensor == true
                                    ? t('Detected (Ready)', 'موجود ہے (فعال)')
                                    : t('Not detected / Inactive', 'غیر دستیاب'),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _hasCompassSensor == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
                                  fontWeight: FontWeight.w600,
                                  fontFamily: urduFont,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: (_isGpsEnabled == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706)).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: (_isGpsEnabled == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706)).withValues(alpha: 0.25)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _isGpsEnabled == true ? Icons.location_on_rounded : Icons.location_off_rounded,
                                    size: 13,
                                    color: _isGpsEnabled == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      t('GPS Service', 'جی پی ایس سروس'),
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, fontFamily: urduFont),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _isGpsEnabled == true
                                    ? (_locationPermission != null
                                        ? t('Active (${_locationPermission!.name})', 'فعال (${_locationPermission!.name})')
                                        : t('Active & Enabled', 'فعال ہے'))
                                    : t('Location disabled', 'بند ہے'),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: _isGpsEnabled == true ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
                                  fontWeight: FontWeight.w600,
                                  fontFamily: urduFont,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusPill({
    required String label,
    required bool isOk,
    required bool isDark,
    VoidCallback? onFix,
  }) {
    final color = isOk ? const Color(0xFF2E7D32) : const Color(0xFFD32F2F);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isOk ? Icons.check_circle_rounded : Icons.cancel_rounded, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? (isOk ? const Color(0xFF81C784) : const Color(0xFFEF5350)) : color,
            ),
          ),
          if (!isOk && onFix != null) ...[
            const SizedBox(width: 6),
            InkWell(
              onTap: onFix,
              child: const Text(
                'Fix',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, decoration: TextDecoration.underline, color: Color(0xFFD32F2F)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, bool isDark, [String? urduFont]) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          fontFamily: urduFont,
          color: isDark ? Colors.white38 : Colors.black45,
        ),
      ),
    );
  }

  Widget _buildPill({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    VoidCallback? onTap,
    String? fontFamily,
  }) {
    final content = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              fontFamily: fontFamily,
              color: isDark ? Colors.white : Colors.white,
            ),
          ),
        ],
      ),
    );

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: content,
      );
    }
    return content;
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
    String? fontFamily,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF182325) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: color),
                const Spacer(),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 9.5,
                color: isDark ? Colors.white60 : Colors.black54,
                fontWeight: FontWeight.w500,
                fontFamily: fontFamily,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActionChip({
    required IconData icon,
    required String label,
    required Color color,
    required bool isDark,
    required VoidCallback? onTap,
    String? fontFamily,
  }) {
    return Expanded(
      child: Material(
        color: isDark ? const Color(0xFF182325) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: color.withValues(alpha: 0.3)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    fontFamily: fontFamily,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildModuleGridCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required String badgeText,
    required bool isDark,
    required VoidCallback onTap,
    String? fontFamily,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF182325) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.28 : 0.16)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0.08)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: color, size: 20),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          fontFamily: fontFamily,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    fontFamily: fontFamily,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.25,
                    fontFamily: fontFamily,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionCard({
    required BuildContext context,
    required IconData icon,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    required String badgeText,
    required Color badgeColor,
    required bool isDark,
    required VoidCallback onTap,
    String? fontFamily,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF182325) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black12,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: iconBgColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: iconBgColor, size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                fontFamily: fontFamily,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                fontFamily: fontFamily,
                                color: badgeColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white60 : Colors.black54,
                          height: 1.3,
                          fontFamily: fontFamily,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: isDark ? Colors.white30 : Colors.black26,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReminderStatTile({
    required String label,
    required int count,
    required IconData icon,
    required Color color,
    required bool isDark,
    String? urduFont,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: color.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: color.withValues(alpha: isDark ? 0.45 : 0.3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 15, color: color),
                    const Spacer(),
                    Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    fontFamily: urduFont,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
