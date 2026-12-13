import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import 'app_activity_service.dart';
import 'firebase_owner_auth_service.dart';
import 'jamaat_times_service.dart';
import 'notification_service.dart';

/// Model representing all customizable settings for Imam/Committee Overdue Notices
class NoticeSettings {
  int overdueDays;
  bool allAutoNoticeEnabled;
  bool forceInstantNoticeAll;
  String globalTitle;
  String globalUrduBody;
  String globalEnglishBody;
  String whatsappTemplate;
  Map<String, String> perMasjidCustomMessages;
  Set<String> forceInstantMasjids;
  Set<String> disabledMasjids;
  Set<String> enabledMasjids;
  DateTime? updatedAt;

  static const String _legacyDefaultWhatsappTemplate = '''السلام علیکم ورحمۃ اللہ وبرکاتہ!
محترم امام صاحب / مؤذن صاحب / کمیٹی ممبر و انتظامیہ!

مسجد: {masjid_name}
پتہ: {masjid_address}

گزشتہ کئی دنوں ({days} دن سے زائد) سے سکھر صلاۃ ایپلیکیشن میں آپ کی مسجد کے جماعت کے اوقات اپڈیٹ نہیں ہوئے ہیں۔

آپ سے گزارش ہے کہ اگر جماعت کے اوقات میں کوئی فرق یا تبدیلی ہوئی ہے، تو براہِ کرم ایپلیکیشن میں بھی درستگی فرما دیں۔ آئندہ جب بھی جماعت کے اوقات میں تبدیلی ہو، تو ایپلیکیشن میں بھی بروقت اپڈیٹ کردیا کیجئے، تاکہ تمام نمازی حضرات کو درست اور تازہ ترین اوقات کی معلومات میسر رہیں۔

آپ کے تعاون کا بہت شکریہ۔

جزاکم اللہ خیراً کثیراً''';

  static const String defaultWhatsappTemplate = '''السلام علیکم ورحمۃ اللہ وبرکاتہ!
محترم امام صاحب / مؤذن صاحب / کمیٹی ممبر و انتظامیہ!

مسجد: {masjid_name}
پتہ: {masjid_address}

گزشتہ کئی دنوں ({days} دن سے زائد) سے سکھر صلاۃ ایپلیکیشن میں آپ کی مسجد کے جماعت کے اوقات اپڈیٹ نہیں ہوئے ہیں۔

آپ کی مسجد کے موجودہ اوقات یہ ہیں:
{timings}

آپ سے گزارش ہے کہ اگر جماعت کے اوقات میں کوئی فرق یا تبدیلی ہوئی ہے، تو براہِ کرم ایپلیکیشن میں بھی درستگی فرما دیں۔ آئندہ جب بھی جماعت کے اوقات میں تبدیلی ہو، تو ایپلیکیشن میں بھی بروقت اپڈیٹ کردیا کیجئے، تاکہ تمام نمازی حضرات کو درست اور تازہ ترین اوقات کی معلومات میسر رہیں۔

آپ کے تعاون کا بہت شکریہ۔

جزاکم اللہ خیراً کثیراً

ایڈمن سکھر صلاۃ ایپلیکیشن
https://play.google.com/store/apps/details?id=pk.sukkur.salah''';

  NoticeSettings({
    this.overdueDays = 10,
    this.allAutoNoticeEnabled = true,
    this.forceInstantNoticeAll = false,
    this.globalTitle = 'محترم امام صاحب / مؤذن صاحب / کمیٹی ممبر و انتظامیہ!',
    this.globalUrduBody =
        'گزشتہ {days} دن سے آپ کی مسجد کے جماعت کے اوقات تبدیل یا اپڈیٹ نہیں ہوئے ہیں۔\nاگر جماعت کے اوقات میں کوئی فرق یا تبدیلی ہوئی ہے، تو براہِ کرم اوقات درست کر لیں۔ اگر اوقات میں کوئی تبدیلی نہیں ہوئی تو تصدیق فرما دیں۔ تاکہ نمازیوں کو تازہ ترین معلومات میسر رہیں۔',
    this.globalEnglishBody =
        'Prayer timings for {masjid_name} have not been updated for {days} days. Please verify or update timings so worshippers have accurate info.',
    this.whatsappTemplate = defaultWhatsappTemplate,
    Map<String, String>? perMasjidCustomMessages,
    Set<String>? forceInstantMasjids,
    Set<String>? disabledMasjids,
    Set<String>? enabledMasjids,
    this.updatedAt,
  })  : perMasjidCustomMessages = perMasjidCustomMessages ?? {},
        forceInstantMasjids = forceInstantMasjids ?? {},
        disabledMasjids = disabledMasjids ?? {},
        enabledMasjids = enabledMasjids ?? {};

  bool isAutoNoticeEnabled(String masjidId) {
    if (disabledMasjids.contains(masjidId)) return false;
    if (enabledMasjids.contains(masjidId)) return true;
    return allAutoNoticeEnabled;
  }

  bool isForceInstant(String masjidId) {
    if (forceInstantNoticeAll) return true;
    return forceInstantMasjids.contains(masjidId);
  }

  String getCustomMessage(String masjidId) {
    return perMasjidCustomMessages[masjidId] ?? '';
  }

  String formatNoticeBody(String masjidId, String masjidName, int days) {
    final custom = getCustomMessage(masjidId).trim();
    final template = custom.isNotEmpty ? custom : globalUrduBody;
    return template
        .replaceAll('{masjid_name}', masjidName)
        .replaceAll('{days}', days.toString());
  }

  String formatWhatsApp(
    String masjidName,
    String masjidAddress,
    int days,
    String lastUpdated, {
    String timings = '',
  }) {
    return whatsappTemplate
        .replaceAll('{masjid_name}', masjidName)
        .replaceAll('{masjid_address}', masjidAddress)
        .replaceAll('{days}', days.toString())
        .replaceAll('{last_updated}', lastUpdated)
        .replaceAll('{timings}', timings);
  }

  Map<String, dynamic> toJson() => {
        'overdueDays': overdueDays,
        'allAutoNoticeEnabled': allAutoNoticeEnabled,
        'forceInstantNoticeAll': forceInstantNoticeAll,
        'globalTitle': globalTitle,
        'globalUrduBody': globalUrduBody,
        'globalEnglishBody': globalEnglishBody,
        'whatsappTemplate': whatsappTemplate,
        'perMasjidCustomMessages': perMasjidCustomMessages,
        'forceInstantMasjids': forceInstantMasjids.toList(),
        'disabledMasjids': disabledMasjids.toList(),
        'enabledMasjids': enabledMasjids.toList(),
        'updatedAt': (updatedAt ?? DateTime.now()).toIso8601String(),
      };

  factory NoticeSettings.fromJson(Map<String, dynamic> json) {
    return NoticeSettings(
      overdueDays: json['overdueDays'] as int? ?? 10,
      allAutoNoticeEnabled: json['allAutoNoticeEnabled'] as bool? ?? true,
      forceInstantNoticeAll: json['forceInstantNoticeAll'] as bool? ?? false,
      globalTitle: json['globalTitle'] as String? ?? 'محترم امام صاحب / مؤذن صاحب / کمیٹی ممبر و انتظامیہ!',
      globalUrduBody: json['globalUrduBody'] as String? ??
          'گزشتہ {days} دن سے آپ کی مسجد کے جماعت کے اوقات تبدیل یا اپڈیٹ نہیں ہوئے ہیں۔\nاگر جماعت کے اوقات میں کوئی فرق یا تبدیلی ہوئی ہے، تو براہِ کرم اوقات درست کر لیں۔ اگر اوقات میں کوئی تبدیلی نہیں ہوئی تو تصدیق فرما دیں۔ تاکہ نمازیوں کو تازہ ترین معلومات میسر رہیں۔',
      globalEnglishBody: json['globalEnglishBody'] as String? ??
          'Prayer timings for {masjid_name} have not been updated for {days} days.',
      whatsappTemplate: () {
        final raw = json['whatsappTemplate'] as String?;
        if (raw == null || raw.trim().isEmpty || raw.trim() == _legacyDefaultWhatsappTemplate.trim()) {
          return defaultWhatsappTemplate;
        }
        return raw;
      }(),
      perMasjidCustomMessages: (json['perMasjidCustomMessages'] as Map?)
              ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
          {},
      forceInstantMasjids: (json['forceInstantMasjids'] as List?)
              ?.map((e) => e.toString())
              .toSet() ??
          {},
      disabledMasjids:
          (json['disabledMasjids'] as List?)?.map((e) => e.toString()).toSet() ?? {},
      enabledMasjids:
          (json['enabledMasjids'] as List?)?.map((e) => e.toString()).toSet() ?? {},
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }
}

/// Service managing the automated overdue notices for Imams, Muazans, and Committee members,
/// including Cloud Firestore synchronization and developer template controls.
class ImamNoticeService {
  static const String _prefKeyCachedSettings = 'cached_imam_notice_settings_json';
  static const String _firestoreProjectId = 'sukkur-salah';
  static const String _firestoreDocUrl =
      'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/app_config/imam_notice_settings';

  static NoticeSettings _settings = NoticeSettings();
  static bool _hasLoaded = false;
  static bool _isDialogShowing = false;

  /// Current in-memory notice settings
  static NoticeSettings get settings => _settings;

  /// Ensures settings are loaded from local cache and fetched from Firestore
  static Future<void> init() async {
    if (_hasLoaded) return;
    _hasLoaded = true;
    await _loadFromLocal();
    _fetchFromFirestoreAsync();
  }

  static Future<void> _loadFromLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(_prefKeyCachedSettings);
      if (str != null && str.isNotEmpty) {
        final decoded = json.decode(str);
        if (decoded is Map<String, dynamic>) {
          _settings = NoticeSettings.fromJson(decoded);
        }
      }
    } catch (_) {}
  }

  static Future<void> _saveToLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKeyCachedSettings, json.encode(_settings.toJson()));
    } catch (_) {}
  }

  /// Fetches authoritative notice settings from Cloud Firestore (zero-delay)
  static Future<bool> fetchFromFirestore() async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final res = await http.get(
        Uri.parse('$_firestoreDocUrl?t=$timestamp'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 6));

      if (res.statusCode == 200) {
        final fsData = json.decode(res.body);
        if (fsData is Map<String, dynamic> &&
            fsData['fields'] is Map &&
            fsData['fields']['data'] is Map &&
            fsData['fields']['data']['stringValue'] != null) {
          final rawStr = fsData['fields']['data']['stringValue'].toString();
          final decoded = json.decode(rawStr);
          if (decoded is Map<String, dynamic>) {
            _settings = NoticeSettings.fromJson(decoded);
            await _saveToLocal();
            return true;
          }
        }
      }
    } catch (_) {}
    return false;
  }

  static void _fetchFromFirestoreAsync() {
    fetchFromFirestore();
  }

  /// Syncs updated settings directly to Cloud Firestore so changes propagate instantly to all users
  static Future<bool> syncSettingsToFirestore(NoticeSettings newSettings) async {
    _settings = newSettings;
    _settings.updatedAt = DateTime.now();
    await _saveToLocal();

    try {
      final body = json.encode({
        'fields': {
          'data': {
            'stringValue': json.encode(_settings.toJson()),
          }
        }
      });
      final headers = await FirebaseOwnerAuthService.instance.authHeaders();
      final res = await http.patch(
        Uri.parse(_firestoreDocUrl),
        headers: headers,
        body: body,
      ).timeout(const Duration(seconds: 8));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (e) {
      return false;
    }
  }

  /// Checks if notice should be shown for a given linked masjid
  static Future<bool> shouldShowNotice(String masjidId) async {
    await init();
    if (!_settings.isAutoNoticeEnabled(masjidId)) return false;

    // Check force instant
    final isForceInstant = _settings.isForceInstant(masjidId);

    // If not force instant, check snooze date
    if (!isForceInstant) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final snoozeStr = prefs.getString('auto_notice_snoozed_until_$masjidId');
        if (snoozeStr != null) {
          final snoozedUntil = DateTime.tryParse(snoozeStr);
          if (snoozedUntil != null && DateTime.now().isBefore(snoozedUntil)) {
            return false;
          }
        }
      } catch (_) {}
    }

    final m = JamaatTimesService.instance.findMasjidById(masjidId);
    if (m == null) return false;

    if (isForceInstant) {
      return true;
    }

    final timing = JamaatTimesService.instance.getTimingFor(m);
    final latestDate = JamaatTimesService.instance.getLatestUpdateDate(timing);
    DateTime? effectiveDate = latestDate;

    try {
      final prefs = await SharedPreferences.getInstance();
      final verifiedStr = prefs.getString('auto_notice_last_verified_$masjidId');
      if (verifiedStr != null) {
        final vDate = DateTime.tryParse(verifiedStr);
        if (vDate != null && (effectiveDate == null || vDate.isAfter(effectiveDate))) {
          effectiveDate = vDate;
        }
      }
    } catch (_) {}

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (effectiveDate == null) {
      return true;
    }
    final effectiveDay = DateTime(effectiveDate.year, effectiveDate.month, effectiveDate.day);
    return today.difference(effectiveDay).inDays >= _settings.overdueDays;
  }

  /// Checks if the current device is linked to an Imam/Committee masjid and if an overdue notice is due.
  static Future<void> checkAndShowImamNotice(BuildContext context) async {
    if (_isDialogShowing) return;
    await init();
    if (!context.mounted) return;

    final linkedId = JamaatTimesService.instance.linkedImamMasjidId;
    if (linkedId == null || linkedId.isEmpty) return;

    final masjid = JamaatTimesService.instance.findMasjidById(linkedId);
    final masjidName = masjid?.getNameFor('urdu') ?? linkedId;

    final shouldShow = await shouldShowNotice(linkedId);
    final isInstant = _settings.isForceInstant(linkedId);

    // Heartbeat check-in in background
    AppActivityService.recordImamCheckIn(
      masjidId: linkedId,
      masjidName: masjidName,
      noticeShown: shouldShow,
      noticeType: shouldShow ? (isInstant ? 'instant' : 'overdue') : 'none',
    );

    if (!shouldShow) return;
    if (masjid == null) return;

    if (!context.mounted) return;
    await showNoticeDialog(context, masjid);
  }

  /// Displays the modal dialog card to the Imam / Muazan / Committee member.
  /// Follows language rules: English & Urdu show in Urdu (RTL), while other languages
  /// show in their native translation with proper RTL/LTR directional layout.
  static Future<void> showNoticeDialog(
    BuildContext context,
    JamaatMasjidInfo masjid, {
    bool isPreview = false,
    VoidCallback? onOpenEditor,
  }) async {
    if (_isDialogShowing) return;
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
    _isDialogShowing = true;
    await init();
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
      _isDialogShowing = false;
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final currentLang = settings.language;

    // Rule: English and Urdu always display in Urdu (RTL).
    // Other languages display in their respective language with appropriate directionality.
    final bool useUrdu = currentLang == 'english' || currentLang == 'urdu';
    final targetLang = useUrdu ? 'urdu' : currentLang;

    final bool isRtl = ['urdu', 'sindhi', 'arabic', 'persian'].contains(targetLang);
    final textDirection = isRtl ? TextDirection.rtl : TextDirection.ltr;
    final textFont = AppTheme.getFontForLanguage(context, targetLang);

    final masjidName = masjid.getNameFor(targetLang);
    final masjidAddress = masjid.getAddressFor(targetLang);

    final timing = JamaatTimesService.instance.getTimingFor(masjid);
    final latestDate = JamaatTimesService.instance.getLatestUpdateDate(timing);
    final days = latestDate != null
        ? DateTime.now().difference(latestDate).inDays
        : _settings.overdueDays;
    final displayDays = days > 0 ? days : _settings.overdueDays;

    String dialogTitle;
    String greeting;
    String mainBody;
    String btnUpToDate;
    String btnChange;
    String btnLater;

    switch (targetLang) {
      case 'sindhi':
        dialogTitle = 'محترم امام صاحب / مؤذن صاحب / ڪميٽي ميمبر!';
        greeting = 'السلام عليڪم ورحمة الله وبرڪاته!';
        mainBody = 'گذريل $displayDays ڏينهن کان توهان جي مسجد جا جماعت جا وقت تبديل يا اپڊيٽ ناهن ٿيا.\nجيڪڏهن اوقات ۾ ڪو فرق يا تبديلي آهي ته مهرباني ڪري درست ڪريو. جيڪڏهن ڪا تبديلي ناهي ته تصديق ڪريو.';
        btnUpToDate = '✔️ اوقات بلڪل درست آهن (۵ ڏينهن)';
        btnChange = '✏️ هينئر وقت تبديل ڪريو';
        btnLater = '✕ بعد ۾ (Remind Later)';
        break;
      case 'arabic':
        dialogTitle = 'فضيلة الإمام / المؤذن / أعضاء اللجنة الموقرين!';
        greeting = 'السلام عليكم ورحمة الله وبركاته!';
        mainBody = 'لم يتم تحديث مواقيت صلاة الجماعة لمسجدكم منذ $displayDays يوماً.\nإذا حدث أي تغيير في المواقيت، يرجى التكرم بتعديلها. وإذا كانت متطابقة دون تغيير، يرجى التأكيد.';
        btnUpToDate = '✔️ المواقيت صحيحة تماماً (٥ أيام)';
        btnChange = '✏️ تعديل المواقيت الآن';
        btnLater = '✕ تذكير لاحقاً (Remind Later)';
        break;
      case 'persian':
        dialogTitle = 'امام، مؤذن و اعضای محترم کمیته مسجد!';
        greeting = 'السلام علیکم و رحمة الله و برکاته!';
        mainBody = 'اوقات نماز جماعت مسجد شما طی $displayDays روز گذشته به‌روزرسانی نشده است.\nدر صورت تغییر اوقات، لطفاً اصلاح فرمایید و در غیر این صورت تأیید نمایید.';
        btnUpToDate = '✔️ اوقات کاملاً درست است (۵ روز)';
        btnChange = '✏️ تغییر اوقات هم اکنون';
        btnLater = '✕ بعداً یادآوری شود (Remind Later)';
        break;
      case 'hindi':
        dialogTitle = 'आदरणीय इमाम / मुअज़्ज़िन साहिब / कमेटी सदस्य!';
        greeting = 'अस्सलामु अलैकुम व रहमतुल्लाहि व बरकातुहू!';
        mainBody = 'पिछले $displayDays दिनों से आपकी मस्जिद के जमाअत के समय अपडेट नहीं हुए हैं।\nयदि समय में कोई बदलाव हुआ है, तो कृपया सही करें। यदि कोई बदलाव नहीं हुआ है तो पुष्टि करें।';
        btnUpToDate = '✔️ समय बिल्कुल सही है (5 दिन)';
        btnChange = '✏️ अभी समय बदलें';
        btnLater = '✕ बाद में (Remind Later)';
        break;
      case 'bengali':
        dialogTitle = 'শ্রদ্ধেয় ইমাম / মুয়াজ্জিন সাহেব / মসজিদ কমিটি!';
        greeting = 'আসসালামু আলাইকুম ওয়া রাহমাতুল্লাহি ওয়া বারাকাতুহু!';
        mainBody = 'বিগত $displayDays দিন ধরে আপনার মসজিদের জামাতের সময় আপডেট করা হয়নি।\nসময় পরিবর্তন হয়ে থাকলে অনুগ্রহ করে সঠিক করুন। অপরিবর্তিত থাকলে নিশ্চিত করুন।';
        btnUpToDate = '✔️ সময় সম্পূর্ণ সঠিক আছে (৫ দিন)';
        btnChange = '✏️ এখনই সময় পরিবর্তন করুন';
        btnLater = '✕ পরে মনে করিয়ে দিন (Remind Later)';
        break;
      case 'turkish':
        dialogTitle = 'Sayın İmam / Müezzin / Cami Heyeti!';
        greeting = 'Esselamu aleyküm ve rahmetullahi ve berekatüh!';
        mainBody = 'Caminizin cemaat vakitleri son $displayDays gündür güncellenmedi.\nVakitlerde değişiklik varsa lütfen güncelleyiniz. Aynıysa lütfen onaylayınız.';
        btnUpToDate = '✔️ Vakitler Doğru (5 Gün)';
        btnChange = '✏️ Vakitleri Şimdi Değiştir';
        btnLater = '✕ Daha Sonra Hatırlat (Remind Later)';
        break;
      case 'indonesian':
        dialogTitle = 'Yth. Imam / Muadzin / Pengurus Masjid!';
        greeting = 'Assalamu\'alaikum Warahmatullahi Wabarakatuh!';
        mainBody = 'Waktu shalat berjamaah untuk masjid Anda belum diperbarui selama $displayDays hari terakhir.\nJika terdapat perubahan waktu, mohon perbarui. Jika tetap sama, silakan konfirmasi.';
        btnUpToDate = '✔️ Waktu Sudah Sesuai (5 Hari)';
        btnChange = '✏️ Ubah Waktu Sekarang';
        btnLater = '✕ Ingatkan Nanti (Remind Later)';
        break;
      case 'french':
        dialogTitle = 'Cher Imam / Muezzin / Membres du Comité!';
        greeting = 'As-Salamu Alaykoum Wa Rahmatoullahi Wa Barakatouh!';
        mainBody = 'Les horaires de prière en congrégation pour votre mosquée n\'ont pas été mis à jour depuis $displayDays jours.\nSi les horaires ont changé, veuillez les modifier. S\'ils sont identiques, veuillez confirmer.';
        btnUpToDate = '✔️ Horaires Corrects (5 jours)';
        btnChange = '✏️ Modifier les Horaires';
        btnLater = '✕ Rappeler Plus Tard (Remind Later)';
        break;
      case 'english':
      case 'urdu':
      default:
        dialogTitle = _settings.globalTitle;
        greeting = 'السلام علیکم ورحمۃ اللہ وبرکاتہ!';
        mainBody = _settings.formatNoticeBody(masjid.id, masjidName, displayDays);
        btnUpToDate = '✔️ اوقات بالکل درست ہیں (۵ دن کے لیے خاموش)';
        btnChange = '✏️ ابھی اوقات تبدیل کریں';
        btnLater = '✕ بعد میں (Remind Later)';
        break;
    }

    try {
      await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              content: Directionality(
                textDirection: textDirection,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header with Icon & Role
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDC2626).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(0xFFDC2626).withValues(alpha: 0.3),
                              ),
                            ),
                            child: const Icon(
                              Icons.notifications_active_rounded,
                              color: Color(0xFFDC2626),
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: isRtl ? CrossAxisAlignment.start : CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dialogTitle,
                                  textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: textFont,
                                    color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                  ),
                                ),
                                Text(
                                  greeting,
                                  textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: textFont,
                                    color: isDark ? Colors.white70 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      if (isPreview) ...[
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '🧪 Developer Preview (صرف آپ کو ٹیسٹنگ کے لیے نظر آ رہا ہے)',
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: textFont,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF2563EB),
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],

                      const SizedBox(height: 14),

                      // Masjid Name & Address Card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF2C1517) : const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFDC2626).withValues(alpha: 0.35),
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.mosque_rounded, size: 16, color: Color(0xFFDC2626)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    masjidName,
                                    textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.bold,
                                      fontFamily: textFont,
                                      color: isDark ? Colors.white : Colors.black87,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              masjidAddress,
                              textAlign: isRtl ? TextAlign.right : TextAlign.left,
                              style: TextStyle(
                                fontSize: 12,
                                fontFamily: textFont,
                                color: isDark ? Colors.white54 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Main Notice Body (Dynamically populated)
                      Text(
                        mainBody,
                        textAlign: isRtl ? TextAlign.right : TextAlign.left,
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: textFont,
                          color: isDark ? Colors.white70 : Colors.black87,
                          height: 1.45,
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Button 1: Up-to-date (Snoozes for 5 days)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2E7D32),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(
                          btnUpToDate,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            fontFamily: textFont,
                          ),
                        ),
                        onPressed: () async {
                          Navigator.of(dialogCtx).pop();
                          if (!isPreview) {
                            await JamaatTimesService.instance.confirmTimingsUpToDate(masjid.id);
                            await NotificationService.instance.cancelImamOverdueNotification();
                          }
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  useUrdu
                                      ? 'جزاک اللہ! اوقات کی تصدیق ہو گئی۔ اگلی یاد دہانی ۵ دن بعد آئے گی۔'
                                      : 'Timings confirmed. Next reminder in 5 days.',
                                  style: TextStyle(fontFamily: textFont),
                                ),
                                backgroundColor: const Color(0xFF1B4332),
                                duration: const Duration(seconds: 3),
                              ),
                            );
                          }
                        },
                      ),

                      const SizedBox(height: 8),

                      // Button 2: Change Timings
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          side: BorderSide(
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                            width: 1.2,
                          ),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: Icon(
                          Icons.edit_calendar_rounded,
                          size: 18,
                          color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                        ),
                        label: Text(
                          btnChange,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            fontFamily: textFont,
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(dialogCtx).pop();
                          if (onOpenEditor != null) {
                            onOpenEditor();
                          } else {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    useUrdu
                                        ? 'جماعت اوقات اسکرین پر جا کر ترمیم فرمائیں۔'
                                        : 'Please edit on the Jama\'at Times screen.',
                                    style: TextStyle(fontFamily: textFont),
                                  ),
                                  backgroundColor: const Color(0xFF1B4332),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          }
                        },
                      ),

                      const SizedBox(height: 6),

                      // Button 3: Later (Remind Later)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                        ),
                        onPressed: () async {
                          Navigator.of(dialogCtx).pop();
                          if (!isPreview) {
                            await JamaatTimesService.instance.snoozeNoticeForToday(masjid.id);
                            await NotificationService.instance.cancelImamOverdueNotification();
                          }
                        },
                        child: Text(
                          btnLater,
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: textFont,
                            color: isDark ? Colors.white54 : Colors.black45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    } finally {
      _isDialogShowing = false;
    }
  }
}
