import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/url_helper.dart';
import '../l10n/world_translations.dart';
import '../l10n/world_translations_extra.dart';
import '../providers/settings_provider.dart';
import '../services/jamaat_times_service.dart';
import '../services/masjid_photo_service.dart';
import '../services/notification_service.dart';
import '../services/imam_notice_service.dart';
import '../services/app_activity_service.dart';
import '../services/widget_service.dart';
import '../utils/app_theme.dart';
import '../widgets/masjid_photo_manager_box.dart';
import '../widgets/timings_share_card.dart';
import 'developer_add_masjid_screen.dart';
import 'developer_dashboard_screen.dart';

class JamaatTimesScreen extends StatefulWidget {
  final bool isActive;
  const JamaatTimesScreen({super.key, this.isActive = true});

  @override
  State<JamaatTimesScreen> createState() => _JamaatTimesScreenState();
}

class _JamaatTimesScreenState extends State<JamaatTimesScreen> with WidgetsBindingObserver {
  int _selectedTabIndex = 0; // 0 = Individual Masajid, 1 = Combined Chart
  String _selectedPrayerFilter = 'All'; // 'All', 'Fajr', 'Zuhar', 'Asar', 'Maghrib', 'Isha', 'Jummah'
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _mainScrollController = ScrollController();
  bool _showFloatingSearchBar = false;
  Timer? _liveSyncTimer;
  Timer? _searchDebounce;

  List<String> _pinnedMasjidIds = [];
  static const String _legacyPinnedPrefsKey = 'pinned_jamaat_masjid_ids';
  String? _lastCity;

  String _getPinnedPrefsKey([String? city]) {
    final c = city ?? (mounted ? Provider.of<SettingsProvider>(context, listen: false).currentCity : 'sukkur');
    return 'pinned_jamaat_masjid_ids_$c';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final settings = Provider.of<SettingsProvider>(context);
    final city = settings.isKarachi ? 'karachi' : 'sukkur';
    if (_lastCity != city) {
      _lastCity = city;
      JamaatTimesService.instance.setSelectedCity(city);
      _loadPinnedMasajid(city);
      _showFloatingSearchBar = false;
      if (_mainScrollController.hasClients) {
        _mainScrollController.jumpTo(0);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    JamaatTimesService.instance.addListener(_onServiceUpdated);
    MasjidPhotoService.instance.addListener(_onServiceUpdated);
    _mainScrollController.addListener(_onMainScroll);
    _loadPinnedMasajid();
    _loadRemoteTimings();
    MasjidPhotoService.instance.fetchAllRemote();
    if (widget.isActive) {
      _startLiveSyncTimer();
    }
  }

  void _onMainScroll() {
    if (!_mainScrollController.hasClients) return;
    final shouldShow = _mainScrollController.offset > 340;
    if (shouldShow != _showFloatingSearchBar) {
      setState(() {
        _showFloatingSearchBar = shouldShow;
      });
    }
  }

  @override
  void didUpdateWidget(covariant JamaatTimesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _loadRemoteTimings(force: true);
      MasjidPhotoService.instance.fetchAllRemote();
      _startLiveSyncTimer();
      if (_mainScrollController.hasClients) {
        final shouldShow = _mainScrollController.offset > 340;
        if (_showFloatingSearchBar != shouldShow) {
          setState(() {
            _showFloatingSearchBar = shouldShow;
          });
        }
      }
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopLiveSyncTimer();
    }
  }

  void _startLiveSyncTimer() {
    _liveSyncTimer?.cancel();
    _liveSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && widget.isActive) {
        JamaatTimesService.instance.fetchFirestoreTimings(force: true);
      }
    });
  }

  void _stopLiveSyncTimer() {
    _liveSyncTimer?.cancel();
    _liveSyncTimer = null;
  }

  void _onServiceUpdated() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadPinnedMasajid([String? city]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getPinnedPrefsKey(city);
      final saved = prefs.getStringList(key) ?? (city == 'karachi' ? [] : (prefs.getStringList(_legacyPinnedPrefsKey) ?? []));
      if (mounted) {
        setState(() {
          _pinnedMasjidIds = saved;
        });
      }
    } catch (e) {
      debugPrint('Error loading pinned masajid: $e');
    }
  }

  Future<void> _savePinnedMasajid([String? city]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _getPinnedPrefsKey(city);
      await prefs.setStringList(key, _pinnedMasjidIds);
      WidgetService.updateWidget();
    } catch (e) {
      debugPrint('Error saving pinned masajid: $e');
    }
  }

  Future<void> _togglePinMasjid(JamaatMasjidInfo masjid, SettingsProvider settings) async {
    final id = masjid.id;
    final isPinned = _pinnedMasjidIds.contains(id);

    if (isPinned) {
      setState(() {
        _pinnedMasjidIds.remove(id);
      });
      _savePinnedMasajid();
      if (mounted) {
        _showPinFeedback(
          context,
          settings,
          isPinned: false,
          masjidName: _getMasjidName(settings, masjid),
        );
      }
    } else {
      if (_pinnedMasjidIds.length >= 3) {
        if (mounted) {
          _showMaxPinsReachedMessage(context, settings);
        }
        return;
      }
      setState(() {
        _pinnedMasjidIds.add(id);
      });
      _savePinnedMasajid();
      if (mounted) {
        _showPinFeedback(
          context,
          settings,
          isPinned: true,
          masjidName: _getMasjidName(settings, masjid),
        );
      }
    }
  }

  void _showMaxPinsReachedMessage(BuildContext context, SettingsProvider settings) {
    final lang = settings.language;
    String message;
    switch (lang) {
      case 'urdu':
        message = 'آپ زیادہ سے زیادہ ۳ مساجد کو پن کر سکتے ہیں۔ پہلے کسی ایک کو ان پن کریں۔';
        break;
      case 'sindhi':
        message = 'توهان وڌ ۾ وڌ ۳ مسجدن کي پن ڪري سگهو ٿا. مهرباني ڪري پهرين ڪنهن هڪ کي ان پن ڪريو.';
        break;
      case 'arabic':
        message = 'يمكنك تثبيت ما يصل إلى 3 مساجد فقط. يرجى إلغاء تثبيت مسجد أولاً.';
        break;
      case 'bengali':
        message = 'আপনি সর্বাধিক ৩টি মসজিদ পিন করতে পারেন। অনুগ্রহ করে প্রথমে একটি আনপিন করুন।';
        break;
      case 'hindi':
        message = 'आप अधिकतम 3 मस्जिदें पिन कर सकते हैं। कृपया पहले एक को अनपिन करें।';
        break;
      case 'turkish':
        message = 'En fazla 3 cami sabitleyebilirsiniz. Lütfen önce birinin sabitlemesini kaldırın.';
        break;
      case 'indonesian':
        message = 'Anda dapat menyematkan hingga 3 masjid. Harap lepas sematan salah satu terlebih dahulu.';
        break;
      case 'french':
        message = 'Vous pouvez épingler jusqu\'à 3 mosquées. Veuillez d\'abord en détacher une.';
        break;
      case 'persian':
        message = 'حداکثر می‌توانید ۳ مسجد را پین کنید. لطفاً ابتدا یکی را از حالت پین خارج کنید.';
        break;
      case 'english':
      default:
        message = 'You can pin up to 3 masajid. Please unpin one first.';
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontFamily: AppTheme.getFontForLanguage(context, lang),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFFC05621),
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }

  void _showPinFeedback(
    BuildContext context,
    SettingsProvider settings, {
    required bool isPinned,
    required String masjidName,
  }) {
    final lang = settings.language;
    String actionText;
    if (isPinned) {
      switch (lang) {
        case 'urdu':
          actionText = 'سب سے اوپر پن کر دی گئی';
          break;
        case 'sindhi':
          actionText = 'سڀ کان مٿي پن ڪئي وئي';
          break;
        case 'arabic':
          actionText = 'تم التثبيت في الأعلى';
          break;
        case 'bengali':
          actionText = 'শীর্ষে পিন করা হয়েছে';
          break;
        case 'hindi':
          actionText = 'शीर्ष पर पिन किया गया';
          break;
        case 'turkish':
          actionText = 'En üste sabitlendi';
          break;
        case 'indonesian':
          actionText = 'Disematkan ke atas';
          break;
        case 'french':
          actionText = 'Épinglée en haut';
          break;
        case 'persian':
          actionText = 'در بالا پین شد';
          break;
        default:
          actionText = 'Pinned to top';
      }
    } else {
      switch (lang) {
        case 'urdu':
          actionText = 'سے پن ہٹا دیا گیا';
          break;
        case 'sindhi':
          actionText = 'تان پن هٽايو ويو';
          break;
        case 'arabic':
          actionText = 'تم إلغاء التثبيت';
          break;
        case 'bengali':
          actionText = 'আনপিন করা হয়েছে';
          break;
        case 'hindi':
          actionText = 'अनपिन किया गया';
          break;
        case 'turkish':
          actionText = 'Sabitleme kaldırıldı';
          break;
        case 'indonesian':
          actionText = 'Sematan dilepas';
          break;
        case 'french':
          actionText = 'Détachée';
          break;
        case 'persian':
          actionText = 'از پین خارج شد';
          break;
        default:
          actionText = 'Unpinned';
      }
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              color: Colors.white,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$masjidName: $actionText',
                style: TextStyle(
                  fontFamily: AppTheme.getFontForLanguage(context, lang),
                  fontSize: 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        backgroundColor: isPinned ? const Color(0xFF1B4332) : const Color(0xFF4A5568),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _stopLiveSyncTimer();
    JamaatTimesService.instance.removeListener(_onServiceUpdated);
    MasjidPhotoService.instance.removeListener(_onServiceUpdated);
    _mainScrollController.removeListener(_onMainScroll);
    _searchController.dispose();
    _mainScrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.isActive) {
        _startLiveSyncTimer();
        _loadRemoteTimings(force: true);
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive) {
      _stopLiveSyncTimer();
    }
  }

  Future<bool> _loadRemoteTimings({bool force = false}) async {
    final success = await JamaatTimesService.instance.fetchRemoteGistTimings(force: force);
    if (mounted) setState(() {});
    return success;
  }

  String _t(
    SettingsProvider settings,
    String key, [
    String? ur,
    String? sd,
    String? ar,
  ]) {
    final lang = settings.language;
    final extraMap = additionalTranslations[lang];
    if (extraMap != null && extraMap.containsKey(key)) {
      return extraMap[key]!;
    }
    final map = worldTranslations[lang];
    if (map != null && map.containsKey(key)) {
      return map[key]!;
    }
    return settings.translate(key, ur ?? key, sd ?? ur ?? key, ar);
  }

  String _getMasjidName(SettingsProvider settings, JamaatMasjidInfo masjid, [String? overrideLang]) {
    final lang = overrideLang ?? settings.language;
    final dynamicName = masjid.getNameFor(lang);
    if (dynamicName.isNotEmpty && dynamicName != masjid.nameKey) {
      return dynamicName;
    }
    final extraMap = additionalTranslations[lang];
    if (extraMap != null && extraMap.containsKey(masjid.nameKey)) {
      return extraMap[masjid.nameKey]!;
    }
    final map = worldTranslations[lang];
    if (map != null && map.containsKey(masjid.nameKey)) {
      return map[masjid.nameKey]!;
    }
    if (dynamicName.isNotEmpty) {
      return dynamicName;
    }
    if (overrideLang != null) {
      if (overrideLang.toLowerCase() == 'urdu') {
        return masjid.getNameFor('urdu');
      } else if (overrideLang.toLowerCase() == 'english') {
        return masjid.nameKey;
      }
    }
    return settings.translate(
      masjid.nameKey,
      masjid.getNameFor('urdu'),
      masjid.getNameFor('sindhi'),
      masjid.getNameFor('arabic'),
    );
  }

  String _mapButtonLabel(String lang, {bool full = false}) {
    switch (lang.toLowerCase()) {
      case 'urdu':
        return full ? 'میپس میں کھولیں' : 'لوکیشن';
      case 'sindhi':
        return full ? 'ميپس ۾ کوليو' : 'لوڪيشن';
      case 'arabic':
        return full ? 'فتح في الخرائط' : 'الموقع';
      case 'persian':
        return full ? 'باز کردن در نقشه' : 'مکان';
      case 'turkish':
        return full ? 'Haritada Aç' : 'Harita';
      case 'french':
        return full ? 'Ouvrir dans Maps' : 'Carte';
      case 'hindi':
        return full ? 'मैप्स में खोलें' : 'लोकेशन';
      case 'bengali':
        return full ? 'ম্যাপে খুলুন' : 'ম্যাপ';
      case 'indonesian':
        return full ? 'Buka di Maps' : 'Peta';
      default:
        return full ? 'Open in Maps' : 'Map';
    }
  }

  String _getMasjidAddress(SettingsProvider settings, JamaatMasjidInfo masjid, [String? overrideLang]) {
    final lang = overrideLang ?? settings.language;
    final dynamicAddress = masjid.getAddressFor(lang);
    if (dynamicAddress.isNotEmpty && dynamicAddress != masjid.addressKey) {
      return dynamicAddress;
    }
    final extraMap = additionalTranslations[lang];
    if (extraMap != null && extraMap.containsKey(masjid.addressKey)) {
      return extraMap[masjid.addressKey]!;
    }
    final map = worldTranslations[lang];
    if (map != null && map.containsKey(masjid.addressKey)) {
      return map[masjid.addressKey]!;
    }
    if (dynamicAddress.isNotEmpty) {
      return dynamicAddress;
    }
    if (overrideLang != null) {
      if (overrideLang.toLowerCase() == 'urdu') {
        return masjid.getAddressFor('urdu');
      } else if (overrideLang.toLowerCase() == 'english') {
        return masjid.addressKey;
      }
    }
    return settings.translate(
      masjid.addressKey,
      masjid.getAddressFor('urdu'),
      masjid.getAddressFor('sindhi'),
      masjid.getAddressFor('arabic'),
    );
  }

  String _getPrayerDisplayName(SettingsProvider settings, String nameKey) {
    final lang = settings.language;
    final name = _t(settings, nameKey);
    if (lang == 'english') {
      const urduMap = {
        'Fajr': 'فجر',
        'Fajar': 'فجر',
        'Zuhar': 'ظہر',
        'Zuhr': 'ظہر',
        'Asar': 'عصر',
        'Asr': 'عصر',
        'Maghrib': 'مغرب',
        'Isha': 'عشاء',
        'Jummah': 'جمعہ',
      };
      final urdu = urduMap[nameKey];
      if (urdu != null) {
        return '$name ($urdu)';
      }
    }
    return name;
  }

  Map<String, String> _getJamaatNoticeNote(String lang) {
    switch (lang) {
      case 'urdu':
        return {
          'prefix': 'نوٹ:',
          'body':
              'مسجد کی جانب سے جماعت کے اوقات میں بروقت تبدیلی نہ کرنے کی صورت میں درج شدہ اوقات اور اصل اوقاتِ جماعت میں فرق ہو سکتا ہے۔ جماعت کے اوقات کی تبدیلی کی صورت میں اس کے اطلاق کی تاریخ درج کی جاتی ہے۔ (تازہ ترین باجماعت اوقات دیکھنے کے لیے انٹرنیٹ کنکشن کا فعال ہونا ضروری ہے۔)',
        };
      case 'sindhi':
        return {
          'prefix': 'نوٽ:',
          'body':
              'مسجد طرفان جماعت جي وقتن ۾ بروقت تبديلي نه ڪرڻ جي صورت ۾ لکيل وقتن ۽ اصل جماعت جي وقتن ۾ فرق ٿي سگهي ٿو. جماعت جي وقتن جي تبديليءَ جي صورت ۾ ان جي لاڳو ٿيڻ جي تاريخ لکي ويندي آهي. (تازو ترين باجماعت وقت ڏسڻ لاءِ انٽرنيٽ ڪنيڪشن جو فعال هجڻ ضروري آهي.)',
        };
      case 'arabic':
        return {
          'prefix': 'ملاحظة:',
          'body':
              'في حال عدم قيام المسجد بتعديل أوقات صلاة الجماعة في الوقت المناسب، قد تختلف الأوقات المنشورة عن أوقات الجماعة الفعلية. وكلما تغير جدول الجماعة، سيتم تحديد تاريخ سريان التغيير. (يرجى التأكد من اتصالك بالإنترنت لعرض أحدث مواقيت صلاة الجماعة المحدثة.)',
        };
      case 'indonesian':
        return {
          'prefix': 'Catatan:',
          'body':
              'Jika pihak Masjid tidak memperbarui waktu salat berjamaah tepat waktu, waktu yang dipublikasikan mungkin berbeda dari waktu salat berjamaah sebenarnya. Setiap kali jadwal salat berjamaah diubah, tanggal berlakunya perubahan akan dicantumkan. (Pastikan koneksi internet Anda aktif untuk melihat waktu salat berjamaah terbaru.)',
        };
      case 'french':
        return {
          'prefix': 'Remarque :',
          'body':
              'Si la mosquée ne met pas à jour les horaires de prière en Jama\'at à temps, les horaires publiés peuvent différer des horaires réels de la Jama\'at. Chaque fois que l\'horaire de la Jama\'at est modifié, la date d\'effet du changement sera indiquée. (Veuillez vous assurer que votre connexion Internet est active pour voir les derniers horaires de Jama\'at mis à jour.)',
        };
      case 'hindi':
        return {
          'prefix': 'नोट:',
          'body':
              'यदि मस्जिद की ओर से जमात के समय में समय पर बदलाव नहीं किया जाता है, तो प्रकाशित समय वास्तविक जमात के समय से भिन्न हो सकता है। जब भी जमात के समय में बदलाव होगा, बदलाव के प्रभावी होने की तारीख दर्शाई जाएगी। (नवीनतम अपडेट किए गए जमात समय देखने के लिए कृपया सुनिश्चित करें कि आपका इंटरनेट कनेक्शन सक्रिय है।)',
        };
      case 'persian':
        return {
          'prefix': 'یادداشت:',
          'body':
              'در صورتی که مسجد اوقات نماز جماعت را به‌موقع تغییر ندهد، ممکن است اوقات اعلام‌شده با اوقات واقعی جماعت متفاوت باشد. هر زمان که برنامه جماعت تغییر کند، تاریخ اعمال تغییر مشخص خواهد شد. (لطفاً برای مشاهده آخرین اوقات به‌روزشده جماعت، از فعال بودن اتصال اینترنت خود اطمینان حاصل کنید.)',
        };
      case 'turkish':
        return {
          'prefix': 'Not:',
          'body':
              'Mescid tarafından cemaatle namaz vakitlerinde zamanında değişiklik yapılmaması durumunda, yayınlanan vakitler gerçek cemaat vakitlerinden farklı olabilir. Cemaat programı her değiştiğinde, değişikliğin geçerlilik tarihi belirtilecektir. (En güncel cemaat vakitlerini görebilmek için lütfen internet bağlantınızın aktif olduğundan emin olun.)',
        };
      case 'bengali':
        return {
          'prefix': 'নোট:',
          'body':
              'মসজিদের পক্ষ থেকে জামাতের নামাজের সময় সময়মতো পরিবর্তন না করা হলে, প্রকাশিত সময়সূচী প্রকৃত জামাতের সময় থেকে ভিন্ন হতে পারে। যখনই জামাতের সময়সূচী পরিবর্তিত হবে, পরিবর্তনের কার্যকরের তারিখ নির্দেশ করা হবে। (সর্বশেষ আপডেট করা জামাতের সময় দেখতে আপনার ইন্টারনেট সংযোগ চালু আছে তা নিশ্চিত করুন।)',
        };
      case 'english':
      default:
        return {
          'prefix': 'Note:',
          'body':
              'If the Masjid does not update its Jama\'at timings promptly, the published timings may differ from the actual Jama\'at times. Whenever the Jama\'at schedule is changed, the effective date of the change will be indicated. (Please ensure your internet connection is active to view the latest updated Jama\'at times.)',
        };
    }
  }

  String _getIndividualTabTitle(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'انفرادی مساجد';
      case 'sindhi':
        return 'انفرادي مساجد';
      case 'arabic':
        return 'المساجد الفردية';
      case 'indonesian':
        return 'Masjid Individual';
      case 'turkish':
        return 'Bireysel Camiler';
      case 'bengali':
        return 'ব্যক্তিগত মসজিদ';
      case 'persian':
        return 'مساجد انفرادی';
      case 'hindi':
        return 'व्यक्तिगत मस्जिदें';
      case 'french':
        return 'Mosquées individuelles';
      default:
        return 'Individual Masajid';
    }
  }

  String _getCombinedTabTitle(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'مشترکہ چارٹ';
      case 'sindhi':
        return 'ملايل چارٽ';
      case 'arabic':
        return 'الجدول المشترك';
      case 'indonesian':
        return 'Bagan Gabungan';
      case 'turkish':
        return 'Birleşik Çizelge';
      case 'bengali':
        return 'সম্মিলিত চার্ট';
      case 'persian':
        return 'جدول ترکیبی';
      case 'hindi':
        return 'संयुक्त चार्ट';
      case 'french':
        return 'Tableau combiné';
      default:
        return 'Combined Chart';
    }
  }

  String _getIndividualSubtext(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'تمام ۱۰ زبانوں میں نام یا علاقے سے مسجد تلاش کریں، یا باجماعت اوقات دیکھنے کے لیے نیچے ٹیپ کریں۔';
      case 'sindhi':
        return 'سڀني ۱۰ ٻولين ۾ نالي يا علائقي سان مسجد ڳوليو، يا باجماعت وقت ڏسڻ لاءِ هيٺ ٽيپ ڪريو.';
      case 'arabic':
        return 'ابحث عن أي مسجد بالاسم أو المنطقة بجميع اللغات الـ 10، أو انقر أدناه لعرض مواقيت صلاة الجماعة.';
      case 'hindi':
        return 'सभी 10 भाषाओं में नाम या क्षेत्र से मस्जिद खोजें, या समय देखने के लिए नीचे टैप करें।';
      case 'bengali':
        return '১০টি ভাষায় নাম বা এলাকা দিয়ে মসজিদ খুঁজুন, অথবা সময়সূচি দেখতে নিচে ট্যাপ করুন।';
      case 'persian':
        return 'در تمام ۱۰ زبان با نام یا منطقه مسجد را جستجو کنید، یا برای مشاهده اوقات در زیر ضربه بزنید.';
      case 'turkish':
        return 'Camileri 10 dilde ad veya bölge ile arayın veya vakitleri görmek için dokunun.';
      case 'french':
        return 'Recherchez une mosquée dans les 10 langues par nom ou quartier, ou appuyez ci-dessous.';
      case 'indonesian':
        return 'Cari masjid dalam 10 bahasa berdasarkan nama atau wilayah, atau ketuk di bawah untuk jadwal.';
      case 'english':
      default:
        return 'Search any Masjid by name or area in all 10 languages, or tap below to view complete congregational timings.';
    }
  }

  String _getCombinedSubtext(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'تمام مساجد کے باجماعت نمازوں کے اوقات ترتیب وار دیکھیں۔';
      case 'sindhi':
        return 'سڀني مساجدن جي باجماعت نمازن جا وقت ترتيب سان ڏسو.';
      case 'arabic':
        return 'عرض مواقيت صلاة الجماعة مرتبة زمنيًا لجميع المساجد.';
      case 'indonesian':
        return 'Lihat waktu shalat berjamaah yang diurutkan secara kronologis untuk semua Masjid.';
      case 'turkish':
        return 'Tüm Camiler için kronologique olarak sıralanmış cemaat namazı vakitlerini görüntüleyin.';
      case 'bengali':
        return 'সকল মসজিদের জামায়াতের নামাজের সময় ক্রমানুসারে দেখুন।';
      case 'persian':
        return 'نمایش زمان‌های نماز جماعت به ترتیب زمانی برای همه مساجد.';
      case 'hindi':
        return 'सभी मस्जिदों के लिए क्रमानुसार सामूहिक प्रार्थना के समय देखें।';
      case 'french':
        return 'Affichez les heures de prière en congrégation classées par ordre chronologique pour toutes les mosquées.';
      default:
        return 'View congregational prayer times sorted chronologically for all Masajid.';
    }
  }

  String _getMasajidLabel(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'مساجد';
      case 'sindhi':
        return 'مساجدون';
      case 'arabic':
        return 'المساجد';
      case 'hindi':
        return 'मस्जिदें';
      case 'indonesian':
        return 'Masjid';
      case 'turkish':
        return 'Camiler';
      case 'bengali':
        return 'মসজিদ';
      case 'persian':
        return 'مساجد';
      case 'french':
        return 'Mosquées';
      default:
        return 'Masajid';
    }
  }

  String _getNotSetLabel(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'طے نہیں';
      case 'sindhi':
        return 'مقرر ناهي';
      case 'arabic':
        return 'غير محدد';
      case 'hindi':
        return 'सेट नहीं है';
      case 'indonesian':
        return 'Belum Diatur';
      case 'turkish':
        return 'Ayarlanmadı';
      case 'bengali':
        return 'সেট করা নেই';
      case 'persian':
        return 'تنظیم نشده';
      case 'french':
        return 'Non défini';
      default:
        return 'Not Set';
    }
  }

  String _getTurnOffPrayerTooltip(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'جماعت کا وقت بند کریں / ختم کریں';
      case 'sindhi':
        return 'جماعت جو وقت بند ڪريو / ختم ڪريو';
      case 'arabic':
        return 'إيقاف وقت الجماعة / إزالة';
      case 'hindi':
        return 'जमात का समय बंद करें / हटाएं';
      case 'indonesian':
        return 'Matikan waktu Jamaah / Hapus';
      case 'turkish':
        return 'Cemaat vaktini kapat / Kaldır';
      case 'bengali':
        return 'জামায়াতের সময় বন্ধ করুন / মুছুন';
      case 'persian':
        return 'خاموش کردن وقت جماعت / حذف';
      case 'french':
        return 'Désactiver l\'heure de prière / Supprimer';
      default:
        return 'Turn Off / Clear Jama\'at Time';
    }
  }

  int _parseTimeToMinutes(String timeStr) {
    final clean = timeStr.trim();
    final lower = clean.toLowerCase();
    if (lower.contains('sunset') || clean.contains('غروب')) {
      return 18 * 60 + 30; // ~6:30 PM default for Maghrib sorting
    }

    final regExp = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM|am|pm)?');
    final match = regExp.firstMatch(clean);
    if (match != null) {
      int hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      final period = match.group(3)?.toUpperCase();

      if (period == 'PM' && hour < 12) {
        hour += 12;
      } else if (period == 'AM' && hour == 12) {
        hour = 0;
      }
      return hour * 60 + minute;
    }
    return 9999;
  }

  String _getJamaatTimesUpdatedMessage(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'اوقاتِ جماعت تازہ ہو گئے';
      case 'sindhi':
        return 'جماعت جا وقت تازه ٿي ويا';
      case 'arabic':
        return 'تم تحديث مواقيت الجماعة';
      case 'indonesian':
        return 'Waktu jamaah telah diperbarui';
      case 'turkish':
        return 'Cemaat vakitleri güncellendi';
      case 'bengali':
        return 'জামাতের সময় আপডেট হয়েছে';
      case 'persian':
        return 'اوقات جماعت به‌روزرسانی شد';
      case 'hindi':
        return 'जमाअत का समय अपडेट हो गया';
      case 'french':
        return 'Horaires de la prière en groupe mis à jour';
      default:
        return "Jama'at times updated";
    }
  }

  String _getJamaatTimesFailedMessage(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'اوقاتِ جماعت تازہ نہ ہو سکے، انٹرنیٹ چیک کریں';
      case 'sindhi':
        return 'جماعت جا وقت تازه نه ٿي سگهيا، انٽرنيٽ چيڪ ڪريو';
      case 'arabic':
        return 'تعذر تحديث مواقيت الجماعة، تحقق من الاتصال';
      case 'indonesian':
        return 'Gagal memperbarui waktu jamaah, periksa koneksi';
      case 'turkish':
        return 'Cemaat vakitleri güncellenemedi, bağlantıyı kontrol edin';
      case 'bengali':
        return 'জামাতের সময় আপডেট করা যায়নি, ইন্টারনেট পরীক্ষা করুন';
      case 'persian':
        return 'به‌روزرسانی اوقات جماعت ناموفق بود، اینترنت را بررسی کنید';
      case 'hindi':
        return 'जमाअत का समय अपडेट नहीं हो सका, इंटरनेट जांचें';
      case 'french':
        return 'Échec de la mise à jour des horaires, vérifiez la connexion';
      default:
        return "Could not update Jama'at times. Check connection";
    }
  }

  String _getRefreshTimingsTooltip(SettingsProvider settings) {
    switch (settings.language) {
      case 'urdu':
        return 'اوقات تازہ کریں';
      case 'sindhi':
        return 'وقت تازه ڪريو';
      case 'arabic':
        return 'تحديث المواقيت';
      case 'indonesian':
        return 'Perbarui Waktu';
      case 'turkish':
        return 'Vakitleri Güncelle';
      case 'bengali':
        return 'সময় আপডেট করুন';
      case 'persian':
        return 'به‌روزرسانی اوقات';
      case 'hindi':
        return 'समय अपडेट करें';
      case 'french':
        return 'Actualiser les horaires';
      default:
        return 'Refresh Timings';
    }
  }

  Color _getJamaatAccent(SettingsProvider settings) {
    if (settings.displayTheme == DisplayTheme.defaultLight) {
      return const Color(0xFF1B4332);
    }
    return settings.displayThemeAccent();
  }

  Color _getJamaatLightAccent(SettingsProvider settings, bool isDark) {
    if (settings.displayTheme == DisplayTheme.defaultLight) {
      return isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332);
    }
    return settings.displayThemeAccent();
  }

  List<Color> _getJamaatHeroGradient(SettingsProvider settings, bool isDark) {
    if (settings.displayTheme == DisplayTheme.defaultLight) {
      return isDark
          ? const [Color(0xFF1E282A), Color(0xFF151C1E)]
          : const [Color(0xFF1B4332), Color(0xFF2D6A4F)];
    }
    if (isDark) {
      switch (settings.displayTheme) {
        case DisplayTheme.pearlEmerald:
          return const [Color(0xFF104937), Color(0xFF0B3528)];
        case DisplayTheme.ivoryMarble:
          return const [Color(0xFF5A3E1B), Color(0xFF3E2A12)];
        case DisplayTheme.alabasterTeal:
          return const [Color(0xFF11474D), Color(0xFF0B3136)];
        case DisplayTheme.porcelainSapphire:
          return const [Color(0xFF183B66), Color(0xFF102847)];
        case DisplayTheme.emeraldMasjid:
        case DisplayTheme.emeraldMasjidWhite:
          return const [Color(0xFF0A422E), Color(0xFF062B1D)];
        case DisplayTheme.skyGlow:
        case DisplayTheme.slateTealWhite:
          return const [Color(0xFF1E3A45), Color(0xFF14272F)];
        case DisplayTheme.softOcean:
          return const [Color(0xFF1B3645), Color(0xFF10232E)];
        case DisplayTheme.defaultLight:
          return const [Color(0xFF1E282A), Color(0xFF151C1E)];
      }
    } else {
      switch (settings.displayTheme) {
        case DisplayTheme.pearlEmerald:
          return const [Color(0xFF0E6B4F), Color(0xFF148362)];
        case DisplayTheme.ivoryMarble:
          return const [Color(0xFF8B5E26), Color(0xFFB07D3B)];
        case DisplayTheme.alabasterTeal:
          return const [Color(0xFF0F5C63), Color(0xFF177880)];
        case DisplayTheme.porcelainSapphire:
          return const [Color(0xFF1B4F8A), Color(0xFF2768B0)];
        case DisplayTheme.emeraldMasjid:
        case DisplayTheme.emeraldMasjidWhite:
          return const [Color(0xFF0E6344), Color(0xFF083D29)];
        case DisplayTheme.skyGlow:
        case DisplayTheme.slateTealWhite:
          return const [Color(0xFF2E6679), Color(0xFF1D4552)];
        case DisplayTheme.softOcean:
          return const [Color(0xFF2C5368), Color(0xFF1A3848)];
        case DisplayTheme.defaultLight:
          return const [Color(0xFF1B4332), Color(0xFF2D6A4F)];
      }
    }
  }

  void _showJamaatTableModal(
    BuildContext context,
    JamaatMasjidInfo masjid,
    SettingsProvider settings,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = settings.language;

    // Trigger live background Firestore check whenever a user opens a Masjid card
    JamaatTimesService.instance.fetchFirestoreTimings(force: true);

    bool isRefreshing = false;
    bool isPopping = false;
    String? actionFeedbackMsg;
    IconData? actionFeedbackIcon;
    Color actionFeedbackColor = Colors.white;
    int actionFeedbackToken = 0;
    final modalScrollController = ScrollController();
    double dragStartX = 0.0;
    double dragStartY = 0.0;
    bool canDismissFromTop = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        void safePop() {
          if (!isPopping && ctx.mounted) {
            isPopping = true;
            Navigator.of(ctx).pop();
          }
        }

        return ListenableBuilder(
          listenable: Listenable.merge([JamaatTimesService.instance, settings]),
          builder: (listenCtx, _) => StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final timing = JamaatTimesService.instance.getTimingFor(masjid);
            void showInCardFeedback(
              String msg,
              IconData icon, {
              Color color = Colors.white,
            }) {
              final token = ++actionFeedbackToken;
              setModalState(() {
                actionFeedbackMsg = msg;
                actionFeedbackIcon = icon;
                actionFeedbackColor = color;
              });
              Future.delayed(const Duration(seconds: 3), () {
                if (modalCtx.mounted && actionFeedbackToken == token) {
                  setModalState(() {
                    actionFeedbackMsg = null;
                  });
                }
              });
            }
            return Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (event) {
                dragStartX = event.position.dx;
                dragStartY = event.position.dy;
                // If modal is at the very top (Screenshot 2 state), allow downward swipe to dismiss.
                // If modal is scrolled down (Screenshot 1 state: offset > 1.0), do NOT allow dismiss;
                // downward swipe will only scroll the content back up to the top!
                if (modalScrollController.hasClients) {
                  canDismissFromTop = modalScrollController.offset <= 1.0;
                } else {
                  canDismissFromTop = true;
                }
              },
              onPointerMove: (event) {
                if (isPopping) return;
                final deltaX = (event.position.dx - dragStartX).abs();
                final deltaY = event.position.dy - dragStartY;

                // When user scrolls down the list (swiping finger up), cancel top dismiss
                if (modalScrollController.hasClients && modalScrollController.offset > 1.0) {
                  canDismissFromTop = false;
                }

                // Only close if started at the top (Screenshot 2) and dragging downwards vertically
                if (canDismissFromTop && deltaY > 40 && deltaY > deltaX) {
                  final currentOffset = modalScrollController.hasClients ? modalScrollController.offset : 0.0;
                  if (currentOffset <= 1.0) {
                    safePop();
                  } else {
                    canDismissFromTop = false;
                  }
                }
              },
              onPointerUp: (event) {
                if (isPopping) return;
                final deltaX = (event.position.dx - dragStartX).abs();
                final deltaY = event.position.dy - dragStartY;
                if (canDismissFromTop && deltaY > 25 && deltaY > deltaX) {
                  final currentOffset = modalScrollController.hasClients ? modalScrollController.offset : 0.0;
                  if (currentOffset <= 1.0) {
                    safePop();
                  }
                }
                canDismissFromTop = false;
              },
              onPointerCancel: (_) {
                canDismissFromTop = false;
              },
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.9,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1A2224) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 20,
                      offset: const Offset(0, -6),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Drag Handle Area ─────────────────────────
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragUpdate: (details) {
                          if (details.primaryDelta != null && details.primaryDelta! > 4) {
                            if (modalScrollController.hasClients && modalScrollController.offset > 1.0) {
                              modalScrollController.animateTo(
                                0,
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeOut,
                              );
                            } else {
                              safePop();
                            }
                          }
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.only(top: 12, bottom: 14),
                          alignment: Alignment.center,
                          child: Container(
                            width: 44,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white30 : Colors.black26,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),

                      // ── Scrollable Content Area ──────────────────
                      Flexible(
                        child: SingleChildScrollView(
                          controller: modalScrollController,
                          physics: const ClampingScrollPhysics(),
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.of(ctx).padding.bottom + 16,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                // ── Header Card ──────────────────────────────────────
                                Builder(
                                  builder: (_) {
                                    final photoBytes = MasjidPhotoService.instance.getPhotoBytes(masjid.id);
                                    final hasPhoto = photoBytes != null;
                                    final mapUrl = JamaatTimesService.instance.getMasjidMapUrl(masjid.id);
                                    final hasMap = mapUrl != null && mapUrl.isNotEmpty;
                                    final heroColors = _getJamaatHeroGradient(settings, isDark);
                                    final isPinned = _pinnedMasjidIds.contains(masjid.id);
                                    final isFav = settings.favoriteMasjidId == masjid.id;
                                    final labelFont = AppTheme.getFontForLanguage(context, lang);

                                    Widget buildActionBtn({
                                      required String tooltip,
                                      required IconData icon,
                                      required String label,
                                      required VoidCallback? onTap,
                                      Color? activeBg,
                                      Color iconColor = Colors.white,
                                      bool loading = false,
                                    }) {
                                      return Expanded(
                                        child: Tooltip(
                                          message: tooltip,
                                          child: Material(
                                            color: activeBg ?? Colors.white.withValues(alpha: 0.13),
                                            borderRadius: BorderRadius.circular(14),
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(14),
                                              onTap: onTap,
                                              child: Padding(
                                                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    loading
                                                        ? const SizedBox(
                                                            width: 18,
                                                            height: 18,
                                                            child: CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                                            ),
                                                          )
                                                        : Icon(icon, color: iconColor, size: 19),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      label,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w600,
                                                        color: iconColor.withValues(alpha: 0.95),
                                                        fontFamily: labelFont,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    }

                                    return Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 16),
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: heroColors,
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        borderRadius: BorderRadius.circular(20),
                                        boxShadow: [
                                          BoxShadow(
                                            color: (isDark ? Colors.black : _getJamaatAccent(settings))
                                                .withValues(alpha: 0.25),
                                            blurRadius: 10,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(20),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (hasPhoto)
                                              GestureDetector(
                                                onTap: () => MasjidPhotoService.showFullPhotoDialog(
                                                  context,
                                                  photoBytes,
                                                  _getMasjidName(settings, masjid),
                                                ),
                                                child: Stack(
                                                  children: [
                                                    Image.memory(
                                                      photoBytes,
                                                      height: 152,
                                                      width: double.infinity,
                                                      fit: BoxFit.cover,
                                                      cacheWidth: 720,
                                                      gaplessPlayback: true,
                                                    ),
                                                    Positioned(
                                                      top: 10,
                                                      right: 10,
                                                      child: Container(
                                                        padding: const EdgeInsets.all(6),
                                                        decoration: BoxDecoration(
                                                          color: Colors.black.withValues(alpha: 0.52),
                                                          shape: BoxShape.circle,
                                                        ),
                                                        child: const Icon(
                                                          Icons.open_in_full_rounded,
                                                          size: 15,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            Padding(
                                              padding: EdgeInsets.fromLTRB(
                                                14,
                                                hasPhoto ? 10 : 14,
                                                14,
                                                12,
                                              ),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (hasPhoto) ...[
                                                    Text(
                                                      _getMasjidName(settings, masjid),
                                                      textAlign: TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: 18,
                                                        fontWeight: FontWeight.bold,
                                                        color: Colors.white,
                                                        fontFamily: labelFont,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _getMasjidAddress(settings, masjid),
                                                      textAlign: TextAlign.center,
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        color: Colors.white70,
                                                        fontWeight: FontWeight.w400,
                                                        fontFamily: labelFont,
                                                      ),
                                                    ),
                                                  ] else
                                                    Row(
                                                      children: [
                                                        Container(
                                                          padding: const EdgeInsets.all(10),
                                                          decoration: BoxDecoration(
                                                            color: Colors.white.withValues(alpha: 0.15),
                                                            shape: BoxShape.circle,
                                                          ),
                                                          child: const Icon(
                                                            Icons.access_time_filled_rounded,
                                                            size: 26,
                                                            color: Colors.white,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 12),
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment: CrossAxisAlignment.start,
                                                            children: [
                                                              Text(
                                                                _getMasjidName(settings, masjid),
                                                                style: TextStyle(
                                                                  fontSize: 17.5,
                                                                  fontWeight: FontWeight.bold,
                                                                  color: Colors.white,
                                                                  fontFamily: labelFont,
                                                                ),
                                                              ),
                                                              const SizedBox(height: 2),
                                                              Text(
                                                                _getMasjidAddress(settings, masjid),
                                                                style: TextStyle(
                                                                  fontSize: 12.5,
                                                                  color: Colors.white70,
                                                                  fontWeight: FontWeight.w400,
                                                                  fontFamily: labelFont,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  const SizedBox(height: 10),
                                                  Divider(
                                                    height: 1,
                                                    thickness: 0.7,
                                                    color: Colors.white.withValues(alpha: 0.16),
                                                  ),
                                                  const SizedBox(height: 9),
                                                  Row(
                                                    children: [
                                                      // 1. Pin to Top
                                                      buildActionBtn(
                                                        tooltip: isPinned
                                                            ? _t(settings, 'Unpin', 'ان پن کریں', 'ان پن ڪريو', 'إلغاء التثبيت')
                                                            : _t(settings, 'Pin to top (max 3)', 'سب سے اوپر پن کریں (زیادہ سے زیادہ ۳)', 'سڀ کان مٿي پن ڪريو (وڌ ۾ وڌ ۳)', 'تثبيت في الأعلى (بحد أقصى 3)'),
                                                        icon: isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                                                        label: _detailActionLabel(lang, isPinned ? 'pinned' : 'pin'),
                                                        activeBg: isPinned ? const Color(0xFFFFD54F).withValues(alpha: 0.22) : null,
                                                        iconColor: isPinned ? const Color(0xFFFFD54F) : Colors.white,
                                                        onTap: () {
                                                          final wasPinned = _pinnedMasjidIds.contains(masjid.id);
                                                          final wasFull = !wasPinned && _pinnedMasjidIds.length >= 3;
                                                          _togglePinMasjid(masjid, settings);
                                                          if (wasFull) {
                                                            showInCardFeedback(
                                                              _detailActionFeedback(lang, 'pin_max'),
                                                              Icons.info_outline_rounded,
                                                              color: const Color(0xFFFFD54F),
                                                            );
                                                          } else if (wasPinned) {
                                                            showInCardFeedback(
                                                              _detailActionFeedback(lang, 'unpinned'),
                                                              Icons.push_pin_outlined,
                                                            );
                                                          } else {
                                                            showInCardFeedback(
                                                              _detailActionFeedback(lang, 'pinned'),
                                                              Icons.push_pin_rounded,
                                                              color: const Color(0xFFFFD54F),
                                                            );
                                                          }
                                                        },
                                                      ),
                                                      const SizedBox(width: 7),
                                                      // 2. Refresh Timings
                                                      buildActionBtn(
                                                        tooltip: _getRefreshTimingsTooltip(settings),
                                                        icon: Icons.refresh_rounded,
                                                        label: _detailActionLabel(lang, 'sync'),
                                                        loading: isRefreshing,
                                                        onTap: isRefreshing
                                                            ? null
                                                            : () async {
                                                                setModalState(() => isRefreshing = true);
                                                                final success = await JamaatTimesService.instance.fetchRemoteGistTimings(force: true);
                                                                if (context.mounted) {
                                                                  setState(() {});
                                                                }
                                                                if (modalCtx.mounted) {
                                                                  setModalState(() => isRefreshing = false);
                                                                  showInCardFeedback(
                                                                    _detailActionFeedback(lang, success ? 'sync_ok' : 'sync_fail'),
                                                                    success ? Icons.check_circle_rounded : Icons.cloud_off_rounded,
                                                                    color: success ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
                                                                  );
                                                                }
                                                              },
                                                      ),
                                                      const SizedBox(width: 7),
                                                      // 3. Favorite Masjid for Alarms
                                                      buildActionBtn(
                                                        tooltip: _t(
                                                          settings,
                                                          'Set as Favorite Masjid for Jama\'at Alarms',
                                                          'باجماعت الارم کے لیے پسندیدہ مسجد مقرر کریں',
                                                          'باجماعت الارم لاءِ پسنديده مسجد مقرر ڪريو',
                                                          'تعيين كمسجد مفضل لمنبهات صلاة الجماعة',
                                                        ),
                                                        icon: isFav ? Icons.star_rounded : Icons.star_outline_rounded,
                                                        label: _detailActionLabel(lang, 'fav'),
                                                        activeBg: isFav ? const Color(0xFFE5C158).withValues(alpha: 0.22) : null,
                                                        iconColor: isFav ? const Color(0xFFE5C158) : Colors.white,
                                                        onTap: () {
                                                          final isRemoving = settings.favoriteMasjidId == masjid.id;
                                                          settings.setFavoriteMasjidId(masjid.id);
                                                          showInCardFeedback(
                                                            _detailActionFeedback(lang, isRemoving ? 'fav_removed' : 'fav_added'),
                                                            isRemoving ? Icons.star_outline_rounded : Icons.star_rounded,
                                                            color: isRemoving ? Colors.white : const Color(0xFFE5C158),
                                                          );
                                                        },
                                                      ),
                                                      const SizedBox(width: 7),
                                                      // 4. Share Masjid Card
                                                      buildActionBtn(
                                                        tooltip: _t(
                                                          settings,
                                                          'Share Masjid Jama\'at Times Card',
                                                          'مسجد باجماعت کارڈ شیئر کریں',
                                                          'مسجد باجماعت ڪارڊ شيئر ڪريو',
                                                          'مشاركة بطاقة صلاة الجماعة للمسجد',
                                                        ),
                                                        icon: Icons.share_rounded,
                                                        label: _detailActionLabel(lang, 'share'),
                                                        onTap: () {
                                                          showInCardFeedback(
                                                            _detailActionFeedback(lang, 'share'),
                                                            Icons.share_rounded,
                                                          );
                                                          TimingsShareService.showMasjidShareModal(
                                                            context: context,
                                                            masjid: masjid,
                                                            timing: timing,
                                                            date: DateTime.now(),
                                                            settings: settings,
                                                          );
                                                        },
                                                      ),
                                                      if (hasMap) ...[
                                                        const SizedBox(width: 7),
                                                        // 5. Open in Google Maps
                                                        buildActionBtn(
                                                          tooltip: _mapButtonLabel(lang, full: true),
                                                          icon: Icons.location_on_rounded,
                                                          label: _mapButtonLabel(lang),
                                                          activeBg: const Color(0xFF38BDF8).withValues(alpha: 0.24),
                                                          iconColor: const Color(0xFFE0F2FE),
                                                          onTap: () async {
                                                            showInCardFeedback(
                                                              _detailActionFeedback(lang, 'map'),
                                                              Icons.location_on_rounded,
                                                              color: const Color(0xFF7DD3FC),
                                                            );
                                                            final uri = Uri.tryParse(JamaatTimesService.normalizeMapUrl(mapUrl));
                                                            if (uri != null) {
                                                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                                                            }
                                                          },
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                  AnimatedSize(
                                                    duration: const Duration(milliseconds: 220),
                                                    curve: Curves.easeOut,
                                                    child: AnimatedSwitcher(
                                                      duration: const Duration(milliseconds: 220),
                                                      child: actionFeedbackMsg == null
                                                          ? const SizedBox.shrink()
                                                          : Container(
                                                              key: ValueKey(actionFeedbackToken),
                                                              width: double.infinity,
                                                              margin: const EdgeInsets.only(top: 9),
                                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                                              decoration: BoxDecoration(
                                                                color: Colors.black.withValues(alpha: 0.28),
                                                                borderRadius: BorderRadius.circular(12),
                                                                border: Border.all(
                                                                  color: actionFeedbackColor.withValues(alpha: 0.35),
                                                                ),
                                                              ),
                                                              child: Row(
                                                                mainAxisAlignment: MainAxisAlignment.center,
                                                                children: [
                                                                  Icon(
                                                                    actionFeedbackIcon ?? Icons.info_outline_rounded,
                                                                    size: 15,
                                                                    color: actionFeedbackColor,
                                                                  ),
                                                                  const SizedBox(width: 6),
                                                                  Flexible(
                                                                    child: Text(
                                                                      actionFeedbackMsg!,
                                                                      textAlign: TextAlign.center,
                                                                      style: TextStyle(
                                                                        fontSize: 11.5,
                                                                        fontWeight: FontWeight.w600,
                                                                        color: Colors.white,
                                                                        fontFamily: labelFont,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),

              const SizedBox(height: 12),

              // ── Imam Overdue Notice Banner (if linked and overdue) ──
              if (JamaatTimesService.instance.linkedImamMasjidId == masjid.id) ...[
                FutureBuilder<bool>(
                  future: JamaatTimesService.instance.shouldShowImamNotice(masjid.id),
                  builder: (ctx, snap) {
                    if (snap.data != true) return const SizedBox.shrink();
                    final currentLang = settings.language;
                    final bool useUrdu = currentLang == 'english' || currentLang == 'urdu';
                    final targetLang = useUrdu ? 'urdu' : currentLang;
                    final bool isRtl = ['urdu', 'sindhi', 'arabic', 'persian'].contains(targetLang);
                    final textDirection = isRtl ? TextDirection.rtl : TextDirection.ltr;
                    final textFont = AppTheme.getFontForLanguage(context, targetLang);

                    final timing = JamaatTimesService.instance.getTimingFor(masjid);
                    final latestDate = JamaatTimesService.instance.getLatestUpdateDate(timing);
                    final daysPassed = latestDate != null
                        ? DateTime.now().difference(latestDate).inDays
                        : ImamNoticeService.settings.overdueDays;
                    final displayDays = daysPassed > 0 ? daysPassed : ImamNoticeService.settings.overdueDays;

                    String cardTitle;
                    String cardBody;
                    String btnUpToDate;
                    String btnChange;

                    switch (targetLang) {
                      case 'sindhi':
                        cardTitle = 'ياد ڏياريندڙ: وقت $displayDays ڏينهن کان تبديل ناهن ٿيا';
                        cardBody = 'جيڪڏهن اوقات ۾ ڪو فرق يا تبديلي آهي ته مهرباني ڪري درست ڪريو، نه ته تصديق ڪريو.';
                        btnUpToDate = '✔️ درست آهن (۵ ڏينهن)';
                        btnChange = '✏️ تبديل ڪريو';
                        break;
                      case 'arabic':
                        cardTitle = 'تنبيه: لم يتم تحديث الأوقات منذ $displayDays يوماً';
                        cardBody = 'إذا تغيرت الأوقات، يرجى التكرم بتعديلها. وإذا كانت متطابقة دون تغيير، يرجى التأكيد.';
                        btnUpToDate = '✔️ محدثة (٥ أيام)';
                        btnChange = '✏️ تعديل المواقيت';
                        break;
                      case 'persian':
                        cardTitle = 'یادآوری: اوقات $displayDays روز است به‌روز نشده‌اند';
                        cardBody = 'اگر اوقات تغییر کرده لطفاً اصلاح نمایید، در غیر این صورت تأیید فرمایید.';
                        btnUpToDate = '✔️ به‌روز است (۵ روز)';
                        btnChange = '✏️ تغییر اوقات';
                        break;
                      case 'hindi':
                        cardTitle = 'सूचना: समय $displayDays दिनों से अपडेट नहीं हुआ है';
                        cardBody = 'यदि समय में बदलाव हुआ है तो कृपया अपडेट करें। यदि वही है तो "सही है" पर टैप करें।';
                        btnUpToDate = '✔️ सही है (5 दिन)';
                        btnChange = '✏️ समय बदलें';
                        break;
                      case 'bengali':
                        cardTitle = 'বিজ্ঞপ্তি: $displayDays দিন ধরে সময় আপডেট করা হয়নি';
                        cardBody = 'সময় পরিবর্তিত হলে অনুগ্রহ করে সঠিক করুন। একই থাকলে "সঠিক আছে" চাপুন।';
                        btnUpToDate = '✔️ সঠিক আছে (৫ দিন)';
                        btnChange = '✏️ পরিবর্তন';
                        break;
                      case 'turkish':
                        cardTitle = 'Bildirim: Vakitler $displayDays gündür güncellenmedi';
                        cardBody = 'Vakitlerde değişiklik varsa lütfen güncelleyiniz. Aynıysa lütfen onaylayınız.';
                        btnUpToDate = '✔️ Güncel (5 Gün)';
                        btnChange = '✏️ Vakitleri Değiştir';
                        break;
                      case 'indonesian':
                        cardTitle = 'Pemberitahuan: Waktu belum diperbarui selama $displayDays hari';
                        cardBody = 'Jika ada perubahan waktu, mohon perbarui. Jika tetap sama, silakan konfirmasi.';
                        btnUpToDate = '✔️ Sesuai (5 Hari)';
                        btnChange = '✏️ Ubah Waktu';
                        break;
                      case 'french':
                        cardTitle = 'Avis : Horaires non mis à jour depuis $displayDays jours';
                        cardBody = 'Si les horaires ont changé, veuillez les modifier. Sinon, veuillez confirmer.';
                        btnUpToDate = '✔️ À jour (5 jours)';
                        btnChange = '✏️ Modifier';
                        break;
                      case 'english':
                      case 'urdu':
                      default:
                        cardTitle = 'یاد دہانی: اوقات $displayDays دن سے تبدیل نہیں ہوئے';
                        cardBody = 'اگر اوقات میں کوئی فرق یا تبدیلی ہوئی ہے، تو براہِ کرم درست کر لیں۔ اگر اوقات میں کوئی تبدیلی نہیں ہوئی تو نیچے "اوقات درست ہیں" پر ٹیپ فرما دیں۔';
                        btnUpToDate = '✔️ اوقات درست ہیں (۵ دن)';
                        btnChange = '✏️ اوقات تبدیل کریں';
                        break;
                    }

                    return Directionality(
                      textDirection: textDirection,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF2C1517) : const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFDC2626),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFDC2626).withValues(alpha: isDark ? 0.2 : 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.warning_amber_rounded, size: 20, color: Color(0xFFDC2626)),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      cardTitle,
                                      textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        fontFamily: textFont,
                                        color: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                cardBody,
                                textAlign: isRtl ? TextAlign.right : TextAlign.left,
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.4,
                                  fontFamily: textFont,
                                  color: isDark ? Colors.white.withValues(alpha: 0.9) : const Color(0xFF374151),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF2E7D32),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      icon: const Icon(Icons.check_circle_rounded, size: 14),
                                      label: Text(
                                        btnUpToDate,
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: textFont),
                                      ),
                                      onPressed: () async {
                                        await JamaatTimesService.instance.confirmTimingsUpToDate(masjid.id);
                                        await NotificationService.instance.cancelImamOverdueNotification();
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFFDC2626),
                                        side: const BorderSide(color: Color(0xFFDC2626), width: 1.2),
                                        padding: const EdgeInsets.symmetric(vertical: 9),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      icon: const Icon(Icons.edit_calendar_rounded, size: 14, color: Color(0xFFDC2626)),
                                      label: Text(
                                        btnChange,
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, fontFamily: textFont, color: const Color(0xFFDC2626)),
                                      ),
                                      onPressed: () {
                                        _showEditJamaatTimesSheet(
                                          context,
                                          masjid,
                                          settings,
                                          onUpdated: () {
                                            if (mounted) setState(() {});
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],

              // ── Prayer Timings Table ──────────────────────────────
              Builder(
                builder: (_) {
                  final nextPrayerKey = _getNextJamaatKey(timing);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF222C2E)
                            : const Color(0xFFF7F9FA),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(17),
                        child: Column(
                          children: [
                            // Table Header
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 11),
                              decoration: BoxDecoration(
                                color: _getJamaatAccent(settings).withValues(alpha: 0.12),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _t(settings, 'Prayer Name', 'نماز کا نام',
                                          'نماز جو نالو', 'اسم الصلاة'),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: _getJamaatLightAccent(settings, isDark),
                                        fontFamily: AppTheme.getFontForLanguage(
                                            context, lang),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _t(settings, 'Jama\'at Time', 'جماعت کا وقت',
                                        'جماعت جو وقت', 'وقت الجماعة'),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.bold,
                                      color: _getJamaatLightAccent(settings, isDark),
                                      fontFamily:
                                          AppTheme.getFontForLanguage(context, lang),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Divider(height: 1),

                            // Prayer Rows (Fajr, Zuhar, Asar, Maghrib, Isha, Jummah)
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Fajr',
                              subNoteKey: timing.fajrUpdated.trim().isEmpty ? 'Fixed' : null,
                              customNote: timing.getNoteFor('Fajr', lang).isNotEmpty
                                  ? timing.getNoteFor('Fajr', lang)
                                  : null,
                              time: timing.fajr,
                              lastUpdated: timing.fajrUpdated,
                              icon: Icons.wb_twilight_rounded,
                              isDark: isDark,
                              isNext: nextPrayerKey == 'Fajr',
                            ),
                            const Divider(height: 1),
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Zuhar',
                              subNoteKey: timing.zuharUpdated.trim().isEmpty ? 'Fixed' : null,
                              customNote: timing.getNoteFor('Zuhar', lang).isNotEmpty
                                  ? timing.getNoteFor('Zuhar', lang)
                                  : null,
                              time: timing.zuhar,
                              lastUpdated: timing.zuharUpdated,
                              icon: Icons.wb_sunny_rounded,
                              isDark: isDark,
                              isNext: nextPrayerKey == 'Zuhar',
                            ),
                            const Divider(height: 1),
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Asar',
                              subNoteKey: timing.asarUpdated.trim().isEmpty ? 'Fixed' : null,
                              customNote: timing.getNoteFor('Asar', lang).isNotEmpty
                                  ? timing.getNoteFor('Asar', lang)
                                  : null,
                              time: timing.asar,
                              lastUpdated: timing.asarUpdated,
                              icon: Icons.wb_cloudy_rounded,
                              isDark: isDark,
                              isNext: nextPrayerKey == 'Asar',
                            ),
                            const Divider(height: 1),
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Maghrib',
                              subNoteKey: 'According to daily Maghrib time',
                              customNote: timing.getNoteFor('Maghrib', lang).isNotEmpty
                                  ? timing.getNoteFor('Maghrib', lang)
                                  : null,
                              time: timing.maghrib,
                              lastUpdated: '',
                              icon: Icons.nights_stay_rounded,
                              isDark: isDark,
                              isNext: nextPrayerKey == 'Maghrib',
                            ),
                            const Divider(height: 1),
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Isha',
                              subNoteKey: timing.ishaUpdated.trim().isEmpty ? 'Fixed' : null,
                              customNote: timing.getNoteFor('Isha', lang).isNotEmpty
                                  ? timing.getNoteFor('Isha', lang)
                                  : null,
                              time: timing.isha,
                              lastUpdated: timing.ishaUpdated,
                              icon: Icons.bedtime_rounded,
                              isDark: isDark,
                              isNext: nextPrayerKey == 'Isha',
                            ),
                            const Divider(height: 1),
                            _buildPrayerTableRow(
                              context,
                              settings,
                              nameKey: 'Jummah',
                              subNoteKey: timing.jummahUpdated.trim().isEmpty ? 'Fixed' : null,
                              customNote: timing.getNoteFor('Jummah', lang).isNotEmpty
                                  ? timing.getNoteFor('Jummah', lang)
                                  : null,
                              time: timing.jummah,
                              lastUpdated: timing.jummahUpdated,
                              icon: Icons.star_rounded,
                              isDark: isDark,
                              isLast: true,
                              isNext: nextPrayerKey == 'Jummah',
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 12),

              // ── Report Timing Difference Bar ──────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _reportTimingUpdate(context, settings, masjid, timing),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E282A)
                            : const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? _getJamaatAccent(settings).withValues(alpha: 0.4)
                              : _getJamaatAccent(settings).withValues(alpha: 0.25),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: _getJamaatAccent(settings).withValues(alpha: isDark ? 0.4 : 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.camera_alt_outlined,
                              size: 18,
                              color: _getJamaatAccent(settings),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _t(
                                    settings,
                                    'Timing difference? Report to developer',
                                    'اوقات میں فرق ہے؟ تصویر/اطلاع بھیجیں',
                                    'وقتن ۾ فرق آهي؟ تصوير/اطلاع موڪليو',
                                    'اختلاف في المواقيت؟ أبلغ المطور',
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                    color: _getJamaatLightAccent(settings, isDark),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _t(
                                    settings,
                                    'Tap to WhatsApp clock photo or updated time',
                                    'گھڑی کی تصویر یا نیا وقت واٹس ایپ کرنے کے لیے ٹیپ کریں',
                                    'ڪلاڪ جي تصوير يا نئون وقت واٽس ايپ ڪرڻ لاءِ ٽيپ ڪريو',
                                    'انقر لإرسال صورة الساعة أو الوقت عبر واتساب',
                                  ),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chat_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF25D366),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // ── Jama'at Timing Notice ─────────────────────────────
              Builder(
                builder: (context) {
                  final notice = _getJamaatNoticeNote(lang);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1E282A).withValues(alpha: 0.7)
                            : const Color(0xFFF4F8F5),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF81C784).withValues(alpha: 0.25)
                              : const Color(0xFF1B4332).withValues(alpha: 0.18),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFF81C784)
                                  : const Color(0xFF1B4332),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${notice['prefix']} ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: isDark
                                          ? const Color(0xFF81C784)
                                          : const Color(0xFF1B4332),
                                    ),
                                  ),
                                  TextSpan(
                                    text: notice['body'],
                                    style: TextStyle(
                                      fontWeight: FontWeight.w400,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                              style: TextStyle(
                                fontSize: 11.5,
                                height: 1.45,
                                fontFamily: AppTheme.getFontForLanguage(context, lang),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 12),

              // ── Masjid Committee Login / Edit Timings Button ─────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _showMasjidAdminLoginDialog(
                      context,
                      masjid,
                      settings,
                      onUpdated: () {
                        setModalState(() {});
                        if (mounted) setState(() {});
                      },
                    ),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1B382B).withValues(alpha: 0.6)
                            : const Color(0xFFE8F5E9),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF81C784).withValues(alpha: 0.5)
                              : const Color(0xFF2E7D32).withValues(alpha: 0.35),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1B4332).withValues(alpha: isDark ? 0.5 : 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.admin_panel_settings_rounded,
                              size: 20,
                              color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _t(settings, 'Masjid Committee Login'),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                    color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _t(settings, 'Authorized mosque representative login'),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                    color: isDark ? Colors.white60 : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.lock_open_rounded,
                            size: 18,
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    ],
  ),
),
),
);
},
),
);
},
).whenComplete(modalScrollController.dispose);
}

  TimeOfDay _parseTimeOfDay(String timeStr, {TimeOfDay fallback = const TimeOfDay(hour: 12, minute: 0)}) {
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

  void _showMasjidAdminLoginDialog(
    BuildContext context,
    JamaatMasjidInfo masjid,
    SettingsProvider settings, {
    required VoidCallback onUpdated,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = settings.language;
    final pinController = TextEditingController();
    final focusNode = FocusNode();
    String? errorText;
    bool obscurePin = true;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dCtx, setDialogState) {
            void submitPin() {
              final pin = pinController.text.trim();
              final master = JamaatTimesService.instance.masterAdminPin;
              if (pin == '25081989' || (master.isNotEmpty && pin == master)) {
                Navigator.of(dialogCtx).pop();
                _showMasterAdminOptionsModal(
                  context,
                  masjid,
                  settings,
                  onUpdated: onUpdated,
                );
                return;
              }
              if (JamaatTimesService.instance.verifyMasjidPin(masjid.id, pin)) {
                // Link this phone as Imam/Committee for this mosque
                JamaatTimesService.instance.linkImamMasjid(masjid.id);
                Navigator.of(dialogCtx).pop();
                _showEditJamaatTimesSheet(
                  context,
                  masjid,
                  settings,
                  onUpdated: onUpdated,
                );
              } else {
                setDialogState(() {
                  errorText = _t(settings, 'Invalid PIN. Contact admin if forgotten.');
                });
              }
            }

            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF222C2E) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1B4332).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.security_rounded,
                      color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _t(settings, 'Enter Masjid PIN'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _getEnterPinSubtitle(settings),
                    style: TextStyle(
                      fontSize: 13,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                      color: isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _getMasjidName(settings, masjid),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                      color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => focusNode.requestFocus(),
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1A2224) : const Color(0xFFF4F6F6),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: errorText != null
                                  ? Colors.redAccent
                                  : (focusNode.hasFocus
                                      ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                      : (isDark ? Colors.white24 : Colors.black12)),
                              width: (errorText != null || focusNode.hasFocus) ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.key_rounded,
                                size: 20,
                                color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                    children: List.generate(8, (index) {
                                      final text = pinController.text;
                                      final isFilled = index < text.length;
                                      if (isFilled) {
                                        return SizedBox(
                                          width: 16,
                                          child: Center(
                                            child: Text(
                                              obscurePin ? '●' : text[index],
                                              style: TextStyle(
                                                fontSize: obscurePin ? 13 : 16,
                                                fontWeight: FontWeight.bold,
                                                color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                              ),
                                            ),
                                          ),
                                        );
                                      }
                                      return SizedBox(
                                        width: 16,
                                        child: Center(
                                          child: Text(
                                            '—',
                                            style: TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? Colors.white30 : Colors.black26,
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 36),
                            ],
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          right: 44,
                          child: Opacity(
                            opacity: 0.0,
                            child: TextField(
                              controller: pinController,
                              focusNode: focusNode,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(8),
                              ],
                              autofocus: true,
                              cursorColor: Colors.transparent,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                counterText: '',
                              ),
                              onChanged: (_) {
                                if (errorText != null) {
                                  setDialogState(() => errorText = null);
                                } else {
                                  setDialogState(() {});
                                }
                              },
                              onSubmitted: (_) => submitPin(),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 4,
                          child: IconButton(
                            splashRadius: 18,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                            icon: Icon(
                              obscurePin ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                              size: 20,
                              color: isDark ? Colors.white60 : Colors.black54,
                            ),
                            onPressed: () {
                              setDialogState(() {
                                obscurePin = !obscurePin;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      errorText!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(
                    _t(settings, 'Cancel'),
                    style: TextStyle(
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: submitPin,
                  child: Text(
                    _t(settings, 'Login & Edit Times'),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showMasterAdminOptionsModal(
    BuildContext context,
    JamaatMasjidInfo masjid,
    SettingsProvider settings, {
    required VoidCallback onUpdated,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = settings.language;
    final isRtl = settings.isRtl;
    final masjidName = _getMasjidName(settings, masjid);

    String getHeaderTitle() {
      switch (lang) {
        case 'urdu': return 'ماسٹر ایڈمن اختیارات';
        case 'sindhi': return 'ماسٽر ايڊمن جا اختيار';
        case 'arabic': return 'خيارات المسؤول العام';
        case 'hindi': return 'मास्टर एडमिन विकल्प';
        case 'bengali': return 'মাস্টার অ্যাডমিন অপশন';
        case 'persian': return 'گزینه‌های مدیر ارشد';
        case 'turkish': return 'Ana Yönetici Seçenekleri';
        case 'french': return 'Options d\'administration principale';
        case 'indonesian': return 'Opsi Master Admin';
        default: return 'Master Admin Options';
      }
    }

    String getEditTitle() {
      switch (lang) {
        case 'urdu': return '$masjidName کے اوقات تبدیل کریں';
        case 'sindhi': return '$masjidName جا وقت تبديل ڪريو';
        case 'arabic': return 'تعديل مواقيت $masjidName';
        case 'hindi': return '$masjidName के समय संपादित करें';
        case 'bengali': return '$masjidName এর সময় পরিবর্তন করুন';
        case 'persian': return 'ویرایش اوقات $masjidName';
        case 'turkish': return '$masjidName Vakitlerini Düzenle';
        case 'french': return 'Modifier les horaires de $masjidName';
        case 'indonesian': return 'Edit Waktu $masjidName';
        default: return 'Edit $masjidName Timings';
      }
    }

    String getEditSubtitle() {
      switch (lang) {
        case 'urdu': return 'اس مسجد کے اوقات براہ راست ماسٹر موڈ سے تبدیل کریں';
        case 'sindhi': return 'هن مسجد جا وقت سڌو ماسٽر موڊ مان تبديل ڪريو';
        case 'arabic': return 'وصول المسؤول المباشر لتحديث هذا المسجد';
        case 'hindi': return 'इस मस्जिद को अपडेट करने के लिए डायरेक्ट मास्टर एक्सेस';
        case 'bengali': return 'এই মসজিদ আপডেট করার জন্য সরাসরি মাস্টার অ্যাক্সেস';
        case 'persian': return 'دسترسی مستقیم مدیر برای به‌روزرسانی این مسجد';
        case 'turkish': return 'Bu camiyi güncellemek için doğrudan yönetici erişimi';
        case 'french': return 'Accès administrateur direct pour modifier cette mosquée';
        case 'indonesian': return 'Akses Master langsung untuk memperbarui masjid ini';
        default: return 'Direct Master access to update this mosque';
      }
    }

    String getAddMasjidTitle() {
      switch (lang) {
        case 'urdu': return 'نئی مسجد شامل کریں (تمام 10 زبانیں)';
        case 'sindhi': return 'نئين مسجد شامل ڪريو (سڀ ۱۰ ٻوليون)';
        case 'arabic': return 'إضافة مسجد جديد (بكل اللغات العشر)';
        case 'hindi': return 'नई मस्जिद जोड़ें (सभी 10 भाषाएं)';
        case 'bengali': return 'নতুন মসজিদ যোগ করুন (সকল ১০টি ভাষা)';
        case 'persian': return 'افزودن مسجد جدید (همه ۱۰ زبان)';
        case 'turkish': return 'Yeni Cami Ekle (10 Dilde)';
        case 'french': return 'Ajouter une nouvelle mosquée (10 langues)';
        case 'indonesian': return 'Tambah Masjid Baru (10 Bahasa)';
        default: return 'Add New Masjid (All 10 Languages)';
      }
    }

    String getAddMasjidSubtitle() {
      switch (lang) {
        case 'urdu': return 'نئی مسجد، اوقات اور پن کوڈ کلاؤڈ پر شامل کریں';
        case 'sindhi': return 'نئين مسجد، وقت ۽ پن ڪوڊ ڪلائوڊ تي شامل ڪريو';
        case 'arabic': return 'تسجيل مسجد جديد مع المواقيت والرقم السري في السحابة';
        case 'hindi': return 'समय और पिन के साथ नई मस्जिद को क्लाउड पर जोड़ें';
        case 'bengali': return 'সময় এবং পিন সহ নতুন মসজিদ ক্লাউডে যোগ করুন';
        case 'persian': return 'ثبت مسجد جدید همراه با اوقات و پین در سرور ابری';
        case 'turkish': return 'Yeni camiyi vakitleri ve PIN kodu ile buluta kaydedin';
        case 'french': return 'Enregistrer une nouvelle mosquée avec horaires et PIN sur le Cloud';
        case 'indonesian': return 'Daftarkan masjid baru dengan jadwal & PIN ke Cloud';
        default: return 'Register new mosque with timings & PIN to Gist & Cloud';
      }
    }

    String getLogTitle() {
      switch (lang) {
        case 'urdu': return 'ڈیولپر ہب کھولیں (کنٹرول سینٹر)';
        case 'sindhi': return 'ڊولپر هب کوليو (ڪنٽرول سينٽر)';
        case 'arabic': return 'لوحة تحكم المطورين المركزية';
        case 'hindi': return 'डेवलपर हब खोलें (कंट्रोल सेंटर)';
        case 'bengali': return 'ডেভেলপার হাব খুলুন (কন্ট্রোল সেন্টার)';
        case 'persian': return 'باز کردن مرکز کنترل توسعه‌دهنده';
        case 'turkish': return 'Geliştirici Merkezini Aç (Kontrol Merkezi)';
        case 'french': return 'Ouvrir le centre de contrôle développeur';
        case 'indonesian': return 'Buka Pusat Kontrol Pengembang';
        default: return 'Open Developer Hub (Control Center)';
      }
    }

    String getLogSubtitle() {
      switch (lang) {
        case 'urdu': return 'تمام مساجد، ہجری کیلنڈر، گسٹ اور سیکیورٹی کی لائیو مینجمنٹ';
        case 'sindhi': return 'سڀني مسجدن، هجري ڪيلنڊر ۽ سيڪيورٽي جي لائيو مئنيجمينٽ';
        case 'arabic': return 'إدارة كاملة للمساجد والتقويم الهجري وأمان التطبيق';
        case 'hindi': return 'सभी मस्जिदों, हिजरी कैलेंडर और सुरक्षा का पूरा प्रबंधन';
        case 'bengali': return 'সকল মসজিদ, হিজরি ক্যালেন্ডার এবং নিরাপত্তা ব্যবস্থাপনা';
        case 'persian': return 'مدیریت یکپارچه مساجد، تقویم هجری و امنیت';
        case 'turkish': return 'Tüm camiler, hicri takvim ve güvenlik yönetimi';
        case 'french': return 'Gestion complète des mosquées, calendrier hégirien et sécurité';
        case 'indonesian': return 'Pusat kelola masjid, kalender hijriyah & keamanan';
        default: return 'Manage all mosques, Hijri calendar, Gist sync & security';
      }
    }

    String getEditDetailsTitle() {
      switch (lang) {
        case 'urdu': return 'مسجد کی تفصیلات تبدیل کریں';
        case 'sindhi': return 'مسجد جا تفصيل تبديل ڪريو';
        case 'arabic': return 'تعديل تفاصيل المسجد';
        case 'hindi': return 'मस्जिद का विवरण बदलें';
        case 'bengali': return 'মসজিদের বিবরণ সম্পাদনা করুন';
        case 'persian': return 'ویرایش مشخصات مسجد';
        case 'turkish': return 'Cami Bilgilerini Düzenle';
        case 'french': return 'Modifier les détails de la mosquée';
        case 'indonesian': return 'Ubah Detail Masjid';
        default: return 'Edit Mosque Details';
      }
    }

    String getEditDetailsSubtitle() {
      switch (lang) {
        case 'urdu': return 'نام، پتہ، ۱۰ زبانوں کے تراجم اور پن کوڈ تبدیل کریں';
        case 'sindhi': return 'نالو، پتو، ۱۰ ٻولين جا ترجما ۽ پن ڪوڊ تبديل ڪريو';
        case 'arabic': return 'تعديل الاسم والعنوان والترجمات لـ 10 لغات ورمز PIN';
        case 'hindi': return 'नाम, पता, 10 भाषाओं के अनुवाद और पिन कोड बदलें';
        case 'bengali': return 'নাম, ঠিকানা, ১০টি ভাষার অনুবাদ এবং পিন কোড পরিবর্তন করুন';
        case 'persian': return 'ویرایش نام، نشانی، ترجمه ۱۰ زبان و پین کد';
        case 'turkish': return 'İsim, adres, 10 dilde çeviri ve PIN kodunu düzenle';
        case 'french': return 'Modifier le nom, l\'adresse, les traductions en 10 langues et le code PIN';
        case 'indonesian': return 'Ubah nama, alamat, terjemahan 10 bahasa & kode PIN';
        default: return 'Edit name, address, 10-language translations & PIN';
      }
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return Directionality(
          textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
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
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.shield_rounded,
                        color: Color(0xFF2E7D32),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      getHeaderTitle(),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Tile 1: Edit Current Mosque Timings
                ListTile(
                  leading: const Icon(Icons.edit_calendar_rounded, color: Color(0xFF1B4332)),
                  title: Text(
                    getEditTitle(),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  subtitle: Text(
                    getEditSubtitle(),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showEditJamaatTimesSheet(
                      context,
                      masjid,
                      settings,
                      onUpdated: onUpdated,
                    );
                  },
                ),
                const SizedBox(height: 10),
                // Tile 2: Edit Mosque Details (Name, Address, 10 Languages)
                ListTile(
                  leading: const Icon(Icons.edit_note_rounded, color: Color(0xFF1B4332)),
                  title: Text(
                    getEditDetailsTitle(),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  subtitle: Text(
                    getEditDetailsSubtitle(),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => DeveloperAddMasjidScreen(initialMasjid: masjid),
                      ),
                    ).then((added) {
                      if (added == true) {
                        onUpdated();
                        if (mounted) setState(() {});
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                // Tile 3: Add New Mosque (All 10 Languages)
                ListTile(
                  leading: const Icon(Icons.add_business_rounded, color: Color(0xFF2E7D32)),
                  title: Text(
                    getAddMasjidTitle(),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  subtitle: Text(
                    getAddMasjidSubtitle(),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => const DeveloperAddMasjidScreen(),
                      ),
                    ).then((added) {
                      if (added == true) {
                        onUpdated();
                        if (mounted) setState(() {});
                      }
                    });
                  },
                ),
                const SizedBox(height: 10),
                // Tile 3: Open Developer Hub (Control Center)
                ListTile(
                  leading: const Icon(Icons.terminal_rounded, color: Color(0xFF2E7D32)),
                  title: Text(
                    getLogTitle(),
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  subtitle: Text(
                    getLogSubtitle(),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(color: isDark ? Colors.white12 : Colors.black12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (ctx) => const DeveloperDashboardScreen(),
                      ),
                    ).then((_) {
                      onUpdated();
                      if (mounted) setState(() {});
                    });
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEditJamaatTimesSheet(
    BuildContext context,
    JamaatMasjidInfo masjid,
    SettingsProvider settings, {
    required VoidCallback onUpdated,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = settings.language;
    final currentTiming = JamaatTimesService.instance.getTimingFor(masjid);

    String fajr = currentTiming.fajr;
    String zuhar = currentTiming.zuhar;
    String asar = currentTiming.asar;
    String isha = currentTiming.isha;
    String jummah = currentTiming.jummah;
    final Set<String> modifiedPrayers = {};
    bool isSaving = false;

    // Heartbeat: mark that this mosque's timings are currently being edited
    AppActivityService.recordImamAction(
      masjidId: masjid.id,
      masjidName: masjid.getNameFor('urdu'),
      action: 'editing',
    );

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
                helpText: _getTimePickerHelpText(lang),
                confirmText: _getTimePickerConfirmText(lang),
                cancelText: _getTimePickerCancelText(lang),
                hourLabelText: _getTimePickerHourLabel(lang),
                minuteLabelText: _getTimePickerMinuteLabel(lang),
                builder: (pickerCtx, child) {
                  return Theme(
                    data: Theme.of(pickerCtx).copyWith(
                      colorScheme: ColorScheme.light(
                        primary: const Color(0xFF1B4332),
                        onPrimary: Colors.white,
                        onSurface: isDark ? Colors.white : Colors.black87,
                        surface: isDark ? const Color(0xFF222C2E) : Colors.white,
                      ),
                      textTheme: Theme.of(pickerCtx).textTheme.apply(
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                      ),
                    ),
                    child: Directionality(
                      textDirection: settings.isRtl ? TextDirection.rtl : TextDirection.ltr,
                      child: child!,
                    ),
                  );
                },
              );
              if (picked != null) {
                final formatted = _formatTimeOfDay(picked);
                setSheetState(() {
                  onPicked(formatted);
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
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B4332).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(18),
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
                                _t(settings, 'Update Jama\'at Times'),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: AppTheme.getFontForLanguage(context, lang),
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              Text(
                                _getMasjidName(settings, masjid),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontFamily: AppTheme.getFontForLanguage(context, lang),
                                  color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(sCtx).pop(),
                          icon: Icon(
                            Icons.close_rounded,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    MasjidPhotoManagerBox(
                      masjidId: masjid.id,
                      masjidName: _getMasjidName(settings, masjid),
                      language: lang,
                      isDeveloper: false,
                      onChanged: () {
                        if (mounted) setState(() {});
                      },
                    ),
                    const SizedBox(height: 14),

                    // Fajr
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Fajr',
                      timeValue: fajr,
                      icon: Icons.wb_twilight_rounded,
                      onTap: () => pickTimeFor(fajr, (v) {
                        fajr = v;
                        modifiedPrayers.add('fajr');
                      }, fallback: const TimeOfDay(hour: 5, minute: 15)),
                      onClear: () => setSheetState(() {
                        fajr = '';
                        modifiedPrayers.add('fajr');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Zuhar
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Zuhar',
                      timeValue: zuhar,
                      icon: Icons.wb_sunny_rounded,
                      onTap: () => pickTimeFor(zuhar, (v) {
                        zuhar = v;
                        modifiedPrayers.add('zuhar');
                      }, fallback: const TimeOfDay(hour: 13, minute: 15)),
                      onClear: () => setSheetState(() {
                        zuhar = '';
                        modifiedPrayers.add('zuhar');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Asar
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Asar',
                      timeValue: asar,
                      icon: Icons.brightness_5_rounded,
                      onTap: () => pickTimeFor(asar, (v) {
                        asar = v;
                        modifiedPrayers.add('asar');
                      }, fallback: const TimeOfDay(hour: 16, minute: 45)),
                      onClear: () => setSheetState(() {
                        asar = '';
                        modifiedPrayers.add('asar');
                      }),
                    ),
                    const SizedBox(height: 8),

                    // Maghrib (Locked - strictly follows Sukkur Jantri Sunset)
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Maghrib',
                      timeValue: currentTiming.maghrib,
                      icon: Icons.nights_stay_rounded,
                      isLocked: true,
                      subtitle: _t(settings, 'Fixed at Sunset (Sukkur Jantri)'),
                      onTap: () {},
                    ),
                    const SizedBox(height: 8),

                    // Isha
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Isha',
                      timeValue: isha,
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
                    _buildEditPrayerRow(
                      context: context,
                      settings: settings,
                      isDark: isDark,
                      prayerNameKey: 'Jummah',
                      timeValue: jummah,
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
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                            onPressed: isSaving ? null : () => Navigator.of(sCtx).pop(),
                            child: Text(
                              _t(settings, 'Cancel'),
                              style: TextStyle(
                                fontFamily: AppTheme.getFontForLanguage(context, lang),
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
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                            ),
                            icon: isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.check_circle_outline_rounded, size: 20),
                            label: Text(
                              _t(settings, 'Save & Update'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                fontFamily: AppTheme.getFontForLanguage(context, lang),
                              ),
                            ),
                            onPressed: isSaving
                                ? null
                                : () async {
                                    setSheetState(() => isSaving = true);
                                    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
                                    final now = DateTime.now();
                                    final todayStr = '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]} ${now.year}';
                                    final forceStampAll = modifiedPrayers.isEmpty &&
                                        fajr == currentTiming.fajr &&
                                        zuhar == currentTiming.zuhar &&
                                        asar == currentTiming.asar &&
                                        isha == currentTiming.isha &&
                                        jummah == currentTiming.jummah;

                                    String resolveUpdated(String key, String newTime, String oldTime, String oldUpdated) {
                                      if (newTime != oldTime || modifiedPrayers.contains(key)) {
                                        return todayStr;
                                      }
                                      if (forceStampAll) {
                                        return oldUpdated.trim().isEmpty ? '' : todayStr;
                                      }
                                      return oldUpdated;
                                    }

                                    final updatedTiming = JamaatTiming(
                                      fajr: fajr,
                                      fajrUpdated: resolveUpdated('fajr', fajr, currentTiming.fajr, currentTiming.fajrUpdated),
                                      fajrNoteUr: currentTiming.fajrNoteUr,
                                      fajrNoteEn: currentTiming.fajrNoteEn,
                                      zuhar: zuhar,
                                      zuharUpdated: resolveUpdated('zuhar', zuhar, currentTiming.zuhar, currentTiming.zuharUpdated),
                                      zuharNoteUr: currentTiming.zuharNoteUr,
                                      zuharNoteEn: currentTiming.zuharNoteEn,
                                      asar: asar,
                                      asarUpdated: resolveUpdated('asar', asar, currentTiming.asar, currentTiming.asarUpdated),
                                      asarNoteUr: currentTiming.asarNoteUr,
                                      asarNoteEn: currentTiming.asarNoteEn,
                                      maghrib: 'Sunset',
                                      maghribNoteUr: currentTiming.maghribNoteUr,
                                      maghribNoteEn: currentTiming.maghribNoteEn,
                                      isha: isha,
                                      ishaUpdated: resolveUpdated('isha', isha, currentTiming.isha, currentTiming.ishaUpdated),
                                      ishaNoteUr: currentTiming.ishaNoteUr,
                                      ishaNoteEn: currentTiming.ishaNoteEn,
                                      jummah: jummah,
                                      jummahUpdated: resolveUpdated('jummah', jummah, currentTiming.jummah, currentTiming.jummahUpdated),
                                      jummahNoteUr: currentTiming.jummahNoteUr,
                                      jummahNoteEn: currentTiming.jummahNoteEn,
                                    );

                                    // 1. Update cache immediately & await live Firestore sync
                                    final synced = await JamaatTimesService.instance.updateTimingForMasjid(
                                      masjidId: masjid.id,
                                      newTiming: updatedTiming,
                                    );

                                    // 2. Close sheet
                                    if (sCtx.mounted) {
                                      Navigator.of(sCtx).pop();
                                    }

                                    // 3. Immediately refresh parent list & details
                                    onUpdated();

                                    // 4. Show confirmation snackbar
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          backgroundColor: synced ? const Color(0xFF1B4332) : const Color(0xFFB71C1C),
                                          behavior: SnackBarBehavior.floating,
                                          content: Row(
                                            children: [
                                              Icon(
                                                synced ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  synced
                                                      ? _t(settings, 'Jama\'at times updated successfully!', 'نماز کے اوقات کامیابی سے اپڈیٹ ہو گئے!', 'نماز جا اوقات ڪاميابي سان اپڊيٽ ٿي ويا!', 'تم تحديث أوقات صلاة الجماعة بنجاح!')
                                                      : _t(settings, 'Saved on phone, but cloud sync failed. Please check internet connection.', 'فون پر محفوظ ہو گیا مگر کلاؤڈ سنک نہیں ہو سکا۔ انٹرنیٹ کنکشن چیک کریں۔', 'فون تي محفوظ ٿي ويو پر ڪلائوڊ سنڪ نه ٿي سگهيو. انٽرنيٽ چيڪ ڪريو.', 'تم الحفظ على الهاتف، لكن تعذر المزامنة السحابية. يرجى التحقق من الاتصال بالإنترنت.'),
                                                  style: TextStyle(
                                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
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

  Widget _buildEditPrayerRow({
    required BuildContext context,
    required SettingsProvider settings,
    required bool isDark,
    required String prayerNameKey,
    required String timeValue,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onClear,
    bool isLocked = false,
    String? subtitle,
  }) {
    final lang = settings.language;
    final bool hasValidTime = timeValue.trim().isNotEmpty &&
        timeValue.trim() != '-' &&
        timeValue.trim().toLowerCase() != 'off' &&
        timeValue.trim() != '--:--';

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLocked
            ? () {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: const Color(0xFF1B4332),
                    content: Row(
                      children: [
                        const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _t(settings, 'Maghrib time is fixed according to Sukkur Jantri sunset time and cannot be changed.'),
                            style: TextStyle(
                              fontFamily: AppTheme.getFontForLanguage(context, lang),
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
            : onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF222C2E) : const Color(0xFFF7F9FA),
            borderRadius: BorderRadius.circular(18),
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
                      _getPrayerDisplayName(settings, prayerNameKey),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          fontFamily: AppTheme.getFontForLanguage(context, lang),
                          color: isDark ? const Color(0xFF81C784) : const Color(0xFF2D6A4F),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isLocked
                      ? (isDark ? Colors.white12 : Colors.grey.withValues(alpha: 0.15))
                      : const Color(0xFF1B4332).withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isLocked
                        ? (isDark ? Colors.white24 : Colors.grey.withValues(alpha: 0.3))
                        : const Color(0xFF1B4332).withValues(alpha: isDark ? 0.4 : 0.2),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Directionality(
                      textDirection: hasValidTime ? TextDirection.ltr : (settings.isRtl ? TextDirection.rtl : TextDirection.ltr),
                      child: Text(
                        hasValidTime ? '\u200E${timeValue.trim()}\u200E' : _getNotSetLabel(settings),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          fontFamily: hasValidTime ? null : AppTheme.getFontForLanguage(context, lang),
                          color: isLocked
                              ? (isDark ? Colors.white70 : Colors.black87)
                              : (hasValidTime
                                  ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                  : (isDark ? Colors.white38 : Colors.black45)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      isLocked ? Icons.lock_outline_rounded : Icons.edit_rounded,
                      size: 15,
                      color: isLocked
                          ? (isDark ? Colors.white60 : Colors.black54)
                          : (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332)),
                    ),
                  ],
                ),
              ),
              if (!isLocked && onClear != null && hasValidTime) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: _getTurnOffPrayerTooltip(settings),
                  child: InkWell(
                    onTap: onClear,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.red.withValues(alpha: 0.25) : const Color(0xFFFFEBEE),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? Colors.red.withValues(alpha: 0.45) : const Color(0xFFEF9A9A),
                          width: 1,
                        ),
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: isDark ? Colors.redAccent[100] : const Color(0xFFC62828),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reportTimingUpdate(
    BuildContext context,
    SettingsProvider settings,
    JamaatMasjidInfo masjid,
    JamaatTiming timing,
  ) async {
    final lang = settings.language.toLowerCase().trim();
    // Urdu, Sindhi, and Arabic all generate Urdu WhatsApp message as requested; other languages in English
    final isUrduFamily = lang == 'urdu' || lang == 'sindhi' || lang == 'arabic' || lang == 'ur' || lang == 'sd' || lang == 'ar';

    final masjidName = _getMasjidName(settings, masjid, isUrduFamily ? 'urdu' : 'english');
    final masjidAddress = _getMasjidAddress(settings, masjid, isUrduFamily ? 'urdu' : 'english');

    String formatTime(String time) {
      final t = time.trim();
      if (t.isEmpty) return '';
      // Force Left-to-Right rendering so AM/PM is always placed with minutes exactly like English in WhatsApp
      return '\u200E$t\u200E';
    }

    final String body;
    if (isUrduFamily) {
      body = '''*[نمازِ باجماعت کے اوقات میں تصحیح/اپڈیٹ]*
مسجد: $masjidName
پتہ: $masjidAddress

السلام علیکم،

ایپ میں موجود اوقات:
• فجر: ${formatTime(timing.fajr)}
• ظہر: ${formatTime(timing.zuhar)}
• عصر: ${formatTime(timing.asar)}
• مغرب: ${formatTime(timing.maghrib)}
• عشاء: ${formatTime(timing.isha)}
• جمعہ: ${formatTime(timing.jummah)}

صحیح / نئے اوقات:
• فجر: 
• ظہر: 
• عصر: 
• مغرب: 
• عشاء: 
• جمعہ: 

(اگر ممکن ہو تو برائے مہربانی مسجد کی گھڑی یا بورڈ کی تصویر بھی بھیجیں)

جزاکم اللہ خیراً''';
    } else {
      body = '''*[Jama'at Time Update]*
Masjid: $masjidName
Address: $masjidAddress

Assalam-o-Alaikum,

Current App Timings:
• Fajr: ${formatTime(timing.fajr)}
• Zuhar: ${formatTime(timing.zuhar)}
• Asar: ${formatTime(timing.asar)}
• Maghrib: ${formatTime(timing.maghrib)}
• Isha: ${formatTime(timing.isha)}
• Jummah: ${formatTime(timing.jummah)}

Correct / Updated Timings:
• Fajr: 
• Zuhar: 
• Asar: 
• Maghrib: 
• Isha: 
• Jummah: 

(Please attach a photo of the Masjid clock/board if possible)

JazakAllah Khair''';
    }

    const whatsappNumber = '923317127861';
    try {
      final launched = await UrlHelper.safeLaunchWhatsApp(
        phoneNumber: whatsappNumber,
        message: body,
      );
      if (launched) return;
    } catch (e) {
      debugPrint('Could not launch WhatsApp: $e');
    }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t(
                settings,
                'Please WhatsApp update to +92 331 7127861',
                'براہ کرم نیا وقت +92 331 7127861 پر واٹس ایپ کریں',
                'مهرباني ڪري نئون وقت +92 331 7127861 تي واٽس ايپ ڪريو',
                'يرجى إرسال التحديث عبر واتساب إلى +92 331 7127861',
              ),
            ),
            backgroundColor: const Color(0xFF0F5A44),
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }

  String _detailActionLabel(String lang, String key) {
    final l = lang.toLowerCase();
    switch (key) {
      case 'pin':
        switch (l) {
          case 'urdu': return 'پن';
          case 'sindhi': return 'پن';
          case 'arabic': return 'تثبيت';
          case 'persian': return 'سنجاق';
          case 'turkish': return 'Sabitle';
          case 'french': return 'Épingler';
          case 'hindi': return 'पिन';
          case 'bengali': return 'পিন';
          case 'indonesian': return 'Semat';
          default: return 'Pin';
        }
      case 'pinned':
        switch (l) {
          case 'urdu': return 'پن شدہ';
          case 'sindhi': return 'پن ٿيل';
          case 'arabic': return 'مثبت';
          case 'persian': return 'سنجاق';
          case 'turkish': return 'Sabit';
          case 'french': return 'Épinglé';
          case 'hindi': return 'पिन';
          case 'bengali': return 'পিনড';
          case 'indonesian': return 'Disemat';
          default: return 'Pinned';
        }
      case 'sync':
        switch (l) {
          case 'urdu': return 'ریفریش';
          case 'sindhi': return 'تازو';
          case 'arabic': return 'تحديث';
          case 'persian': return 'بروز';
          case 'turkish': return 'Yenile';
          case 'french': return 'Actual.';
          case 'hindi': return 'रिफ्रेश';
          case 'bengali': return 'রিফ্রেশ';
          case 'indonesian': return 'Segar';
          default: return 'Sync';
        }
      case 'fav':
        switch (l) {
          case 'urdu': return 'پسندیدہ';
          case 'sindhi': return 'پسنديده';
          case 'arabic': return 'مفضل';
          case 'persian': return 'برگزیده';
          case 'turkish': return 'Favori';
          case 'french': return 'Favori';
          case 'hindi': return 'पसंद';
          case 'bengali': return 'প্রিয়';
          case 'indonesian': return 'Favorit';
          default: return 'Fav';
        }
      case 'share':
      default:
        switch (l) {
          case 'urdu': return 'شیئر';
          case 'sindhi': return 'شيئر';
          case 'arabic': return 'مشاركة';
          case 'persian': return 'اشتراک';
          case 'turkish': return 'Paylaş';
          case 'french': return 'Partager';
          case 'hindi': return 'शेयर';
          case 'bengali': return 'শেয়ার';
          case 'indonesian': return 'Bagikan';
          default: return 'Share';
        }
    }
  }

  String _detailActionFeedback(String lang, String key) {
    final l = lang.toLowerCase();
    switch (key) {
      case 'pinned':
        switch (l) {
          case 'urdu': return 'یہ مسجد فہرست میں سب سے اوپر پن ہو گئی';
          case 'sindhi': return 'هي مسجد فهرست ۾ سڀ کان مٿي پن ٿي وئي';
          case 'arabic': return 'تم تثبيت المسجد في أعلى القائمة';
          case 'persian': return 'این مسجد در بالای فهرست سنجاق شد';
          case 'turkish': return 'Cami listenin en üstüne sabitlendi';
          case 'french': return 'Mosquée épinglée en haut de la liste';
          case 'hindi': return 'यह मस्जिद सूची में सबसे ऊपर पिन हो गई';
          case 'bengali': return 'মসজিদটি তালিকার শীর্ষে পিন করা হয়েছে';
          case 'indonesian': return 'Masjid disematkan di bagian atas daftar';
          default: return 'Pinned to top of masjid list';
        }
      case 'unpinned':
        switch (l) {
          case 'urdu': return 'یہ مسجد پن فہرست سے ہٹا دی گئی';
          case 'sindhi': return 'هي مسجد پن فهرست مان هٽائي وئي';
          case 'arabic': return 'تم إلغاء تثبيت المسجد من الأعلى';
          case 'persian': return 'سنجاق این مسجد برداشته شد';
          case 'turkish': return 'Cami sabitlenenlerden kaldırıldı';
          case 'french': return 'Mosquée retirée des favoris épinglés';
          case 'hindi': return 'यह मस्जिद पिन सूची से हटा दी गई';
          case 'bengali': return 'মসজিদটি পিন তালিকা থেকে সরানো হয়েছে';
          case 'indonesian': return 'Sematkan masjid dihapus dari daftar atas';
          default: return 'Unpinned from top of list';
        }
      case 'pin_max':
        switch (l) {
          case 'urdu': return 'زیادہ سے زیادہ 3 مساجد پن ہو سکتی ہیں';
          case 'sindhi': return 'وڌ ۾ وڌ 3 مسجدون پن ڪري سگهجن ٿيون';
          case 'arabic': return 'يمكن تثبيت 3 مساجد كحد أقصى';
          case 'persian': return 'حداکثر ۳ مسجد می‌توان سنجاق کرد';
          case 'turkish': return 'En fazla 3 cami sabitlenebilir';
          case 'french': return 'Maximum 3 mosquées peuvent être épinglées';
          case 'hindi': return 'अधिकतम 3 मस्जिदें ही पिन की जा सकती हैं';
          case 'bengali': return 'সর্বোচ্চ ৩টি মসজিদ পিন করা যাবে';
          case 'indonesian': return 'Maksimal 3 masjid dapat disematkan';
          default: return 'Maximum 3 masajid can be pinned';
        }
      case 'sync_ok':
        switch (l) {
          case 'urdu': return 'تازہ ترین باجماعت اوقات سنک ہو گئے!';
          case 'sindhi': return 'تازو ترين جماعت جا وقت سنڪ ٿي ويا!';
          case 'arabic': return 'تم تحديث أحدث مواقيت الجماعة!';
          case 'persian': return 'جدیدترین اوقات جماعت همگام‌سازی شد!';
          case 'turkish': return 'En güncel cemaat vakitleri eşitlendi!';
          case 'french': return 'Derniers horaires de Jama\'at synchronisés !';
          case 'hindi': return 'नवीनतम जमाअत समय सिंक हो गए!';
          case 'bengali': return 'সর্বশেষ জামাতের সময় আপডেট হয়েছে!';
          case 'indonesian': return 'Waktu jama\'ah terbaru berhasil disinkronkan!';
          default: return 'Latest Jama\'at timings synced!';
        }
      case 'sync_fail':
        switch (l) {
          case 'urdu': return 'انٹرنیٹ نہیں — محفوظ اوقات دکھائے جا رہے ہیں';
          case 'sindhi': return 'انٽرنيٽ ناهي — محفوظ وقت ڏيکاريا پيا وڃن';
          case 'arabic': return 'تعذر التحديث — يتم عرض المواقيت المحفوظة';
          case 'persian': return 'آفلاین — اوقات ذخیره‌شده نمایش داده می‌شود';
          case 'turkish': return 'Eşitlenemedi — kayıtlı vakitler gösteriliyor';
          case 'french': return 'Hors ligne — horaires enregistrés affichés';
          case 'hindi': return 'सिंक नहीं हो सका — सहेजे गए समय दिखाए जा रहे हैं';
          case 'bengali': return 'সিঙ্ক করা যায়নি — সংরক্ষিত সময় দেখানো হচ্ছে';
          case 'indonesian': return 'Gagal sinkron — menampilkan jadwal tersimpan';
          default: return 'Could not sync — showing saved timings';
        }
      case 'fav_added':
        switch (l) {
          case 'urdu': return 'باجماعت الارم کے لیے پسندیدہ مسجد منتخب ہو گئی';
          case 'sindhi': return 'باجماعت الارم لاءِ پسنديده مسجد محفوظ ٿي وئي';
          case 'arabic': return 'تم الحفظ كمسجد مفضل لمنبهات الجماعة';
          case 'persian': return 'به عنوان مسجد برگزیده برای هشدار جماعت ذخیره شد';
          case 'turkish': return 'Cemaat alarmları için favori cami olarak kaydedildi';
          case 'french': return 'Enregistrée comme mosquée favorite pour les alarmes';
          case 'hindi': return 'जमाअत अलार्म के लिए पसंदीदा मस्जिद चुनी गई';
          case 'bengali': return 'জামাত অ্যালার্মের জন্য প্রিয় মসজিদ হিসেবে সংরক্ষিত';
          case 'indonesian': return 'Disimpan sebagai Masjid Favorit untuk Alarm Jama\'ah';
          default: return 'Saved as Favorite Masjid for Jama\'at Alarms';
        }
      case 'fav_removed':
        switch (l) {
          case 'urdu': return 'پسندیدہ مسجد سے ہٹا دیا گیا';
          case 'sindhi': return 'پسنديده مسجد مان هٽايو ويو';
          case 'arabic': return 'تمت الإزالة من المسجد المفضل';
          case 'persian': return 'از مسجد برگزیده حذف شد';
          case 'turkish': return 'Favori camilerden kaldırıldı';
          case 'french': return 'Retirée des mosquées favorites';
          case 'hindi': return 'पसंदीदा मस्जिद से हटाया गया';
          case 'bengali': return 'প্রিয় মসজিদ থেকে সরানো হয়েছে';
          case 'indonesian': return 'Dihapus dari Masjid Favorit';
          default: return 'Removed from Favorite Masjid';
        }
      case 'share':
        switch (l) {
          case 'urdu': return 'مسجد اوقات کا شیئر کارڈ کھولا جا رہا ہے...';
          case 'sindhi': return 'مسجد وقتن جو شيئر ڪارڊ کوليو پيو وڃي...';
          case 'arabic': return 'جارٍ فتح بطاقة مشاركة مواقيت المسجد...';
          case 'persian': return 'در حال باز کردن کارت اشتراک اوقات مسجد...';
          case 'turkish': return 'Cami vakitleri paylaşım kartı açılıyor...';
          case 'french': return 'Ouverture de la carte de partage des horaires...';
          case 'hindi': return 'मस्जिद समय का शेयर कार्ड खोला जा रहा है...';
          case 'bengali': return 'মসজিদের সময় শেয়ার কার্ড খোলা হচ্ছে...';
          case 'indonesian': return 'Membuka kartu berbagi jadwal masjid...';
          default: return 'Opening masjid timings share card...';
        }
      case 'map':
      default:
        switch (l) {
          case 'urdu': return 'مسجد کی لوکیشن گوگل میپس میں کھولی جا رہی ہے...';
          case 'sindhi': return 'مسجد جي لوڪيشن گوگل ميپس ۾ کولي پئي وڃي...';
          case 'arabic': return 'جارٍ فتح موقع المسجد في خرائط جوجل...';
          case 'persian': return 'در حال باز کردن موقعیت مسجد در گوگل مپس...';
          case 'turkish': return 'Cami konumu Google Haritalar\'da açılıyor...';
          case 'french': return 'Ouverture de la localisation sur Google Maps...';
          case 'hindi': return 'मस्जिद की लोकेशन गूगल मैप्स में खोली जा रही है...';
          case 'bengali': return 'গুগল ম্যাপে মসজিদের লোকেশন খোলা হচ্ছে...';
          case 'indonesian': return 'Membuka lokasi masjid di Google Maps...';
          default: return 'Opening masjid location in Google Maps...';
        }
    }
  }

  String _nextBadgeLabel(String lang) {
    switch (lang.toLowerCase()) {
      case 'urdu': return 'اگلی';
      case 'sindhi': return 'ايندڙ';
      case 'arabic': return 'التالية';
      case 'persian': return 'بعدی';
      case 'turkish': return 'SIRADAKİ';
      case 'french': return 'SUIV.';
      case 'hindi': return 'अगली';
      case 'bengali': return 'পরবর্তী';
      case 'indonesian': return 'BERIKUT';
      default: return 'NEXT';
    }
  }

  int? _parseJamaatMinutes(String raw) {
    final s = raw.trim().toUpperCase();
    final match = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)$').firstMatch(s);
    if (match == null) return null;
    int hour = int.tryParse(match.group(1)!) ?? 0;
    final minute = int.tryParse(match.group(2)!) ?? 0;
    final period = match.group(3)!;
    if (period == 'AM') {
      if (hour == 12) hour = 0;
    } else {
      if (hour != 12) hour += 12;
    }
    return hour * 60 + minute;
  }

  String? _getNextJamaatKey(JamaatTiming timing) {
    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;
    final isFriday = now.weekday == DateTime.friday;
    final entries = <(String, int?)>[
      ('Fajr', _parseJamaatMinutes(timing.fajr)),
      if (isFriday && _parseJamaatMinutes(timing.jummah) != null)
        ('Jummah', _parseJamaatMinutes(timing.jummah))
      else
        ('Zuhar', _parseJamaatMinutes(timing.zuhar)),
      ('Asar', _parseJamaatMinutes(timing.asar)),
      ('Maghrib', _parseJamaatMinutes(timing.maghrib)),
      ('Isha', _parseJamaatMinutes(timing.isha)),
    ];
    for (final (key, mins) in entries) {
      if (mins != null && mins >= nowMinutes) {
        return key;
      }
    }
    // After Isha, next prayer is Fajr
    return _parseJamaatMinutes(timing.fajr) != null ? 'Fajr' : null;
  }

  Widget _buildPrayerTableRow(
    BuildContext context,
    SettingsProvider settings, {
    required String nameKey,
    String? subNoteKey,
    String? customNote,
    required String time,
    required String lastUpdated,
    required IconData icon,
    required bool isDark,
    bool isLast = false,
    bool isNext = false,
  }) {
    final lang = settings.language;
    String getPrayerDisplayName() {
      return _getPrayerDisplayName(settings, nameKey);
    }

    final cleanTime = time.trim();
    final bool isTimeSet = cleanTime.isNotEmpty &&
        cleanTime != '-' &&
        cleanTime.toLowerCase() != 'off' &&
        cleanTime.toLowerCase() != 'null' &&
        cleanTime != '--:--';

    final bool hasCustomNote = customNote != null && customNote.isNotEmpty;
    final String displayTime = isTimeSet ? cleanTime : '--:--';
    final bool showLastUpdated = isTimeSet && !hasCustomNote && (subNoteKey != null || lastUpdated.trim().isNotEmpty);
    final bool highlight = isNext && isTimeSet;
    final Color accent = _getJamaatAccent(settings);

    return Container(
      color: highlight
          ? accent.withValues(alpha: isDark ? 0.2 : 0.09)
          : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 20,
                color: highlight
                    ? (isDark ? const Color(0xFF81C784) : accent)
                    : (isTimeSet ? const Color(0xFF2D6A4F) : (isDark ? Colors.white38 : Colors.grey)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 2,
                  children: [
                    Text(
                      getPrayerDisplayName(),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: highlight ? FontWeight.bold : FontWeight.w600,
                        color: highlight
                            ? (isDark ? const Color(0xFFA5D6A7) : accent)
                            : (isDark ? Colors.white : Colors.black87),
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                      ),
                    ),
                    if (highlight)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _nextBadgeLabel(lang),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                            fontFamily: AppTheme.getFontForLanguage(context, lang),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 95,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 5.5),
                    decoration: BoxDecoration(
                      color: highlight
                          ? accent
                          : (isTimeSet
                              ? const Color(0xFF1B4332).withValues(alpha: isDark ? 0.25 : 0.08)
                              : (isDark ? Colors.white.withValues(alpha: 0.06) : Colors.black.withValues(alpha: 0.04))),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: highlight
                            ? accent
                            : (isTimeSet
                                ? const Color(0xFF1B4332).withValues(alpha: 0.2)
                                : (isDark ? Colors.white10 : Colors.black12)),
                      ),
                    ),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        displayTime,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: highlight
                              ? Colors.white
                              : (isTimeSet
                                  ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                  : (isDark ? Colors.white38 : Colors.black38)),
                        ),
                      ),
                    ),
                  ),
                  if (showLastUpdated) ...[
                    const SizedBox(height: 3),
                    Text(
                      subNoteKey != null
                          ? '(${_t(settings, subNoteKey)})'
                          : '${_t(settings, "Last Updated")}: \u200E${JamaatTiming.normalizeDate(lastUpdated)}\u200E',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: isDark ? Colors.white70 : Colors.grey[700],
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
                        fontWeight: FontWeight.w400,
                      ),
                      textAlign: TextAlign.end,
                    ),
                  ],
                ],
              ),
            ],
          ),
          if (hasCustomNote) ...[
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                customNote,
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1B4332),
                  fontFamily: AppTheme.getFontForLanguage(context, lang),
                  fontWeight: FontWeight.w400,
                ),
                maxLines: 1,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAddMasjidGuideCard(
    SettingsProvider settings,
    bool isDark,
    Color accent,
  ) {
    final lang = settings.language;
    final isRtl = settings.isRtl;

    const titles = <String, String>{
      'english': 'How to add your Masjid',
      'urdu': 'اپنی مسجد شامل کروانے کا طریقہ',
      'sindhi': 'پنهنجي مسجد شامل ڪرائڻ جو طريقو',
      'arabic': 'طريقة إضافة مسجدك',
      'hindi': 'अपनी मस्जिद शामिल करवाने का तरीका',
      'bengali': 'আপনার মসজিদ যুক্ত করার নিয়ম',
      'turkish': 'Camii Ekleme Yöntemi',
      'indonesian': 'Cara Menambahkan Masjid Anda',
      'malay': 'Cara Menambah Masjid Anda',
      'french': 'Comment ajouter votre mosquée',
    };

    const bodies = <String, String>{
      'english':
          'To add your Masjid to the Sukkur Salah application, please send the Masjid name, address, and Jama\'at timings to 03317127861. You will be given instructions and 1 PIN to update your Masjid timings, which you can enter to update timings yourself. Kindly update the timings in the app as soon as they change so everyone receives accurate timings. If timings are not updated, the Masjid is blocked/removed from the application.',
      'urdu':
          'اپنی مسجد سکھر صلاۃ ایپلیکیشن میں شامل کروانے کے لیے اس نمبر 03317127861 پر مسجد کا نام، پتہ اور جماعت کے اوقات بھیجیں۔ آپ کو اوقات تبدیل کرنے کا طریقہ اور مسجد کے اوقات تبدیل کرنے کے لیے 1 پن دیا جائے گا، جس کو انٹر کر کے آپ خود اپنی مسجد کے اوقات تبدیل کر سکیں گے۔ براہِ مہربانی جیسے ہی اوقات تبدیل ہوں تو ایپلیکیشن میں بھی تبدیل کر دیں، تاکہ سب تک درست اوقات پہنچ سکیں۔ اوقات تبدیل نہ کرنے کی صورت میں مسجد ایپلیکیشن سے بلاک / ہٹا دی جاتی ہے۔',
      'sindhi':
          'پنهنجي مسجد سکر صلاۃ ايپليڪيشن ۾ شامل ڪرائڻ لاءِ هن نمبر 03317127861 تي مسجد جو نالو، پتو ۽ جماعت جا وقت موڪليو. توهان کي وقت تبديل ڪرڻ جو طريقو ۽ مسجد جا وقت تبديل ڪرڻ لاءِ 1 پن ڏنو ويندو، جنهن کي داخل ڪري توهان پاڻ پنهنجي مسجد جا وقت تبديل ڪري سگهندا. مهرباني ڪري جيئن ئي وقت تبديل ٿين ته ايپليڪيشن ۾ به تبديل ڪري ڇڏيو، ته جيئن سڀني تائين درست وقت پهچي سگهن. وقت تبديل نه ڪرڻ جي صورت ۾ مسجد ايپليڪيشن مان بلاڪ / هٽائي ويندي آهي.',
      'arabic':
          'لإضافة مسجدك إلى تطبيق سكهّر صلاة، يرجى إرسال اسم المسجد والعنوان وأوقات الجماعة إلى الرقم 03317127861. سيتم تزويدك بطريقة تعديل الأوقات ورمز PIN واحد لتعديل أوقات مسجدك بنفسك. يرجى تحديث الأوقات في التطبيق فور تغيرها ليصل التوقيت الصحيح للجميع. في حال عدم تحديث الأوقات يتم حظر المسجد أو إزالته من التطبيق.',
      'hindi':
          'अपनी मस्जिद को सुक्कुर सलात एप्लिकेशन में शामिल करवाने के लिए इस नंबर 03317127861 पर मस्जिद का नाम, पता और जमाअत के औकात भेजें। आपको औकात बदलने का तरीका और मस्जिद के औकात बदलने के लिए 1 पिन दिया जाएगा, जिसे दर्ज करके आप खुद अपनी मस्जिद के औकात बदल सकेंगे। कृपया जैसे ही औकात बदलें तो एप्लिकेशन में भी बदल दें, ताकि सभी तक सही औकात पहुंच सकें। औकात न बदलने की स्थिति में मस्जिद एप्लिकेशन से ब्लॉक / हटा दी जाती है।',
      'bengali':
          'আপনার মসজিদ সুক্কুর সালাহ অ্যাপ্লিকেশনে যুক্ত করতে 03317127861 নম্বরে মসজিদের নাম, ঠিকানা এবং জামাতের সময়সূচি পাঠান। আপনাকে সময় পরিবর্তনের নিয়ম এবং মসজিদের সময় পরিবর্তনের জন্য ১টি পিন দেওয়া হবে, যা দিয়ে আপনি নিজেই আপনার মসজিদের সময় পরিবর্তন করতে পারবেন। অনুগ্রহ করে সময় পরিবর্তন হওয়ার সাথে সাথে অ্যাপেও আপডেট করুন, যাতে সবার কাছে সঠিক সময় পৌঁছায়। সময় আপডেট না করলে মসজিদ অ্যাপ থেকে ব্লক / সরিয়ে দেওয়া হয়।',
      'turkish':
          'Caminizi Sukkur Salah uygulamasına eklemek için 03317127861 numarasına cami adını, adresini ve cemaat vakitlerini gönderin. Vakitleri güncelleme talimatları ve kendi caminizin vakitlerini güncelleyebilmeniz için 1 PIN verilecektir. Herkesin doğru vakitlere ulaşabilmesi için vakitler değişir değişmez lütfen uygulamada da güncelleyin. Vakitler güncellenmediği takdirde cami uygulamadan engellenir / kaldırılır.',
      'indonesian':
          'Untuk menambahkan Masjid Anda ke aplikasi Sukkur Salah, kirimkan nama Masjid, alamat, dan jadwal Jamaah ke nomor 03317127861. Anda akan diberikan cara mengubah jadwal dan 1 PIN untuk mengubah jadwal Masjid Anda sendiri. Mohon segera perbarui jadwal di aplikasi setiap kali ada perubahan agar semua orang mendapatkan jadwal yang akurat. Jika jadwal tidak diperbarui, Masjid akan diblokir / dihapus dari aplikasi.',
      'malay':
          'Untuk menambah Masjid anda ke aplikasi Sukkur Salah, sila hantar nama Masjid, alamat, dan waktu Jamaah ke nombor 03317127861. Anda akan diberikan cara menukar waktu dan 1 PIN untuk menukar waktu Masjid anda sendiri. Sila kemas kini waktu dalam aplikasi sebaik sahaja ia berubah supaya semua orang mendapat waktu yang tepat. Sekiranya waktu tidak dikemas kini, Masjid akan disekat / dikeluarkan dari aplikasi.',
      'french':
          'Pour ajouter votre mosquée à l\'application Sukkur Salah, envoyez le nom de la mosquée, l\'adresse et les horaires de Jama\'at au 03317127861. Vous recevrez les instructions et 1 code PIN pour modifier vous-même les horaires de votre mosquée. Veuillez mettre à jour les horaires dans l\'application dès qu\'ils changent afin que chacun reçoive des horaires exacts. À défaut de mise à jour, la mosquée est bloquée / supprimée de l\'application.',
    };

    final title = titles[lang] ?? titles['english']!;
    final body = bodies[lang] ?? bodies['english']!;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.35 : 0.25),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(Icons.add_business_rounded, color: accent, size: 22),
          title: Text(
            title,
            style: TextStyle(
              fontSize: isRtl ? 15 : 13.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          children: [
            Text(
              body,
              textAlign: isRtl ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                fontSize: isRtl ? 14 : 12.5,
                height: 1.6,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => UrlHelper.safeLaunch(Uri.parse('https://wa.me/923317127861')),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFF25D366).withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chat_rounded, color: Color(0xFF128C7E), size: 18),
                    SizedBox(width: 8),
                    Text(
                      '03317127861 (WhatsApp)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF128C7E),
                        decoration: TextDecoration.underline,
                        decorationColor: Color(0xFF128C7E),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = settings.language;
    final accent = _getJamaatAccent(settings);
    final heroGradient = _getJamaatHeroGradient(settings, isDark);
    final isFloatingVisible = _showFloatingSearchBar &&
        _mainScrollController.hasClients &&
        _mainScrollController.offset > 340;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF121619) : const Color(0xFFF4F6F8),
      appBar: AppBar(
        centerTitle: true,
        leading: const SizedBox(width: 56),
        leadingWidth: 56,
        iconTheme: IconThemeData(
          color: isDark ? Colors.white70 : Colors.black87,
        ),
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            settings.isKarachi
                ? _t(
                    settings,
                    'Masajid Jama\'at Times (Karachi)',
                    'اوقاتِ جماعتِ مساجد (کراچی)',
                    'مساجدن جي جماعت جا وقت (ڪراچي)',
                    'مواقيت الجماعة للمساجد (كراتشي)',
                  )
                : _t(
                    settings,
                    'Masajid Jama\'at Times (Sukkur)',
                    'اوقاتِ جماعتِ مساجد (سکھر)',
                    'مساجدن جي جماعت جا وقت (سکر)',
                    'مواقيت الجماعة للمساجد (سَكَر)',
                  ),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: settings.isRtl ? 20 : 17,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: _getRefreshTimingsTooltip(settings),
            onPressed: () async {
              final success = await _loadRemoteTimings(force: true);
              if (context.mounted) {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    backgroundColor: success
                        ? const Color(0xFF1B4332)
                        : const Color(0xFFB00020),
                    content: Text(
                      success
                          ? _getJamaatTimesUpdatedMessage(settings)
                          : _getJamaatTimesFailedMessage(settings),
                      style: TextStyle(
                        color: Colors.white,
                        fontFamily: AppTheme.getFontForLanguage(
                          context,
                          settings.language,
                        ),
                      ),
                    ),
                    duration: const Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
        ],
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: const Color(0xFF1B4332),
            onRefresh: () => _loadRemoteTimings(force: true),
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                final shouldShow = notification.metrics.pixels > 340;
                if (shouldShow != _showFloatingSearchBar) {
                  setState(() {
                    _showFloatingSearchBar = shouldShow;
                  });
                }
                return false;
              },
              child: SingleChildScrollView(
                key: PageStorageKey<String>(
                    'jamaat_main_scroll_view_${settings.isKarachi ? "karachi" : "sukkur"}'),
                controller: _mainScrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
          children: [
            // ── Main Header Card ──────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: heroGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: (isDark ? Colors.black : accent).withValues(alpha: 0.3),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Featured Header Image
                  Container(
                    height: 120,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      image: DecorationImage(
                        image: AssetImage(settings.isKarachi
                            ? 'assets/images/mazar_e_quaid.jpg'
                            : 'assets/images/landsdowne_bridge.jpg'),
                        fit: BoxFit.cover,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                        width: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    settings.isKarachi
                        ? _t(
                            settings,
                            'Masajid Jama\'at Times (Karachi)',
                            'اوقاتِ جماعتِ مساجد (کراچی)',
                            'مساجدن جي جماعت جا وقت (ڪراچي)',
                            'مواقيت الجماعة للمساجد (كراتشي)',
                          )
                        : _t(
                            settings,
                            'Masajid Jama\'at Times (Sukkur)',
                            'اوقاتِ جماعتِ مساجد (سکھر)',
                            'مساجدن جي جماعت جا وقت (سکر)',
                            'مواقيت الجماعة للمساجد (سَكَر)',
                          ),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _selectedTabIndex == 0
                        ? _getIndividualSubtext(settings)
                        : _getCombinedSubtext(settings),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.white70,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            if (!settings.isKarachi) ...[
              _buildAddMasjidGuideCard(settings, isDark, accent),
              const SizedBox(height: 12),
            ],

            // ── Segmented Tab Selector (Individual Masajid vs Combined Chart) ──
            Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF1E2628)
                    : const Color(0xFFE8ECEF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: accent.withValues(alpha: isDark ? 0.3 : 0.15),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTabIndex = 0),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: _selectedTabIndex == 0
                              ? accent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: _selectedTabIndex == 0
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.35),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  )
                                ]
                              : [],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _getIndividualTabTitle(settings),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: _selectedTabIndex == 0
                                ? Colors.white
                                : (isDark ? Colors.white70 : Colors.black87),
                            fontFamily:
                                AppTheme.getFontForLanguage(context, lang),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTabIndex = 1),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          color: _selectedTabIndex == 1
                              ? accent
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: _selectedTabIndex == 1
                              ? [
                                  BoxShadow(
                                    color: accent.withValues(alpha: 0.35),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  )
                                ]
                              : [],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _getCombinedTabTitle(settings),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: _selectedTabIndex == 1
                                ? Colors.white
                                : (isDark ? Colors.white70 : Colors.black87),
                            fontFamily:
                                AppTheme.getFontForLanguage(context, lang),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // ── Search Bar (Multi-language across 10 languages) ───────
            _buildSearchBar(context, settings, isDark, lang),

            // ── View Content: Individual List or Combined Chart ───────
            if (_selectedTabIndex == 1) ...[
              _buildPrayerFilterBar(context, settings, isDark, lang),
              const SizedBox(height: 16),
            ],

            if (_selectedTabIndex == 0)
              ..._buildIndividualMasajidList(context, settings, isDark, lang)
            else
              ..._buildCombinedChartView(context, settings, isDark, lang),
          ],
        ),
      ),
      ),
      ),
          Positioned(
            top: 10,
            left: 16,
            right: 16,
            child: AnimatedSlide(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOutCubic,
              offset: isFloatingVisible
                  ? Offset.zero
                  : const Offset(0, -1.5),
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: isFloatingVisible ? 1.0 : 0.0,
                child: IgnorePointer(
                  ignoring: !isFloatingVisible,
                  child: _buildSearchBar(
                    context,
                    settings,
                    isDark,
                    lang,
                    isFloating: true,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Normalizes text across all 10 scripts (Arabic/Urdu/Sindhi/Persian/Latin/Indic)
  String _normalizeForSearch(String input) {
    if (input.isEmpty) return '';
    var s = input.trim().toLowerCase();

    // Remove Arabic/Urdu harakat / diacritics
    s = s.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u06D6-\u06ED]'), '');

    // Normalize honorific symbols
    s = s.replaceAll('ﷺ', '').replaceAll('ﷻ', '');

    // Normalize Arabic / Urdu / Persian / Sindhi letters to common base
    s = s.replaceAll(RegExp(r'[يىیئ]'), 'ی');
    s = s.replaceAll(RegExp(r'[كکڪ]'), 'ک');
    s = s.replaceAll(RegExp(r'[ہھهة]'), 'ہ');
    s = s.replaceAll(RegExp(r'[أإآٱا]'), 'ا');
    s = s.replaceAll('ؤ', 'و');

    // Normalize European accents (Turkish / French)
    s = s.replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ûü]'), 'u')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll('ş', 's')
        .replaceAll('ğ', 'g')
        .replaceAll('ı', 'i');

    return s;
  }

  /// Checks if a masjid matches search query in ANY of the 10 languages
  /// Checks if a masjid matches search query in ANY of the 10 languages, including translations.
  bool _masjidMatchesSearch(JamaatMasjidInfo masjid, String query) {
    final cleanQuery = _normalizeForSearch(query);
    if (cleanQuery.isEmpty) return true;

    // Base candidates: id, keys, localized overrides
    final Set<String> candidates = {
      masjid.id,
      masjid.nameKey,
      masjid.addressKey,
      ...masjid.localizedNames.values,
      ...masjid.localizedAddresses.values,
    };

    // Add translated strings from additionalTranslations for all 10 languages
    for (final lang in additionalTranslations.keys) {
      final map = additionalTranslations[lang];
      if (map == null) continue;
      final nameTrans = map[masjid.nameKey];
      if (nameTrans != null && nameTrans.isNotEmpty) candidates.add(nameTrans);
      final addrTrans = map[masjid.addressKey];
      if (addrTrans != null && addrTrans.isNotEmpty) candidates.add(addrTrans);
    }

    // Add translated strings from worldTranslations for all supported languages
    for (final lang in worldTranslations.keys) {
      final map = worldTranslations[lang];
      if (map == null) continue;
      final nameTrans = map[masjid.nameKey];
      if (nameTrans != null && nameTrans.isNotEmpty) candidates.add(nameTrans);
      final addrTrans = map[masjid.addressKey];
      if (addrTrans != null && addrTrans.isNotEmpty) candidates.add(addrTrans);
    }

    // Normalise each candidate using the same routine as the query
    final normCandidates = candidates.map(_normalizeForSearch).toList();
    final combined = normCandidates.join(' ');
    final combinedNoSpaces = combined.replaceAll(' ', '');

    // Direct substring match (with or without spaces)
    if (combined.contains(cleanQuery) ||
        combinedNoSpaces.contains(cleanQuery.replaceAll(' ', ''))) {
      return true;
    }

    // Token‑based match – every token from the query must appear somewhere in the candidates
    final tokens = cleanQuery.split(' ').where((t) => t.isNotEmpty).toList();
    bool allTokensFound = true;
    for (final token in tokens) {
      if (!combined.contains(token) && !combinedNoSpaces.contains(token)) {
        allTokensFound = false;
        break;
      }
    }
    if (allTokensFound) return true;

    return false;
  }

  Widget _buildSearchBar(
    BuildContext context,
    SettingsProvider settings,
    bool isDark,
    String lang, {
    bool isFloating = false,
  }) {
    final isRtl = settings.isRtl;

    String getPlaceholder() {
      switch (lang) {
        case 'urdu':
          return 'مسجد کا نام یا علاقہ تلاش کریں...';
        case 'sindhi':
          return 'مسجد جو نالو يا علائقو ڳوليو...';
        case 'arabic':
          return 'ابحث باسم المسجد أو المنطقة...';
        case 'hindi':
          return 'मस्जिद का नाम या क्षेत्र खोजें...';
        case 'bengali':
          return 'মসজিদের নাম বা এলাকা অনুসন্ধান করুন...';
        case 'persian':
          return 'جستجوی نام مسجد یا منطقه...';
        case 'turkish':
          return 'Cami adı veya bölge ara...';
        case 'french':
          return 'Rechercher une mosquée ou un quartier...';
        case 'indonesian':
          return 'Cari nama masjid atau wilayah...';
        case 'english':
        default:
          return 'Search masjid name or area...';
      }
    }

    return Container(
      margin: EdgeInsets.only(bottom: isFloating ? 0 : 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2628) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _searchQuery.isNotEmpty
              ? const Color(0xFF1B4332)
              : (isFloating
                  ? const Color(0xFF1B4332).withValues(alpha: isDark ? 0.6 : 0.4)
                  : (isDark ? Colors.white12 : const Color(0xFFE0E0E0))),
          width: isFloating ? 1.5 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: isFloating
                  ? (isDark ? 0.45 : 0.15)
                  : (isDark ? 0.2 : 0.04),
            ),
            blurRadius: isFloating ? 12 : 8,
            offset: Offset(0, isFloating ? 4 : 2),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        onChanged: (val) {
          _searchDebounce?.cancel();
          _searchDebounce = Timer(const Duration(milliseconds: 120), () {
            if (mounted && _searchQuery != val) {
              setState(() => _searchQuery = val);
            }
          });
        },
        style: TextStyle(
          fontSize: 14,
          color: isDark ? Colors.white : Colors.black87,
          fontFamily: AppTheme.getFontForLanguage(context, lang),
        ),
        decoration: InputDecoration(
          hintText: getPlaceholder(),
          hintTextDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          hintStyle: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white38 : Colors.black38,
            fontFamily: AppTheme.getFontForLanguage(context, lang),
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Color(0xFF1B4332),
            size: 22,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  tooltip: _t(settings, 'Clear', 'صاف کریں', 'صاف ڪريو', 'مسح'),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        ),
      ),
    );
  }

  Widget _buildEmptySearchState(
    BuildContext context,
    SettingsProvider settings,
    bool isDark,
    String lang,
  ) {
    final bool isKarachiWelcome = _searchQuery.isEmpty && settings.isKarachi;

    String getEmptyTitle() {
      if (isKarachiWelcome) {
        switch (lang) {
          case 'urdu':
            return 'کراچی کی مساجد';
          case 'sindhi':
            return 'ڪراچي جون مسجدون';
          case 'arabic':
            return 'مساجد كراتشي';
          case 'hindi':
            return 'कराची की मस्जिदें';
          case 'bengali':
            return 'করাচির মসজিদসমূহ';
          case 'persian':
            return 'مساجد کراچی';
          case 'turkish':
            return 'Karaçi Camileri';
          case 'french':
            return 'Mosquées de Karachi';
          case 'indonesian':
            return 'Masjid-masjid Karachi';
          default:
            return 'Karachi Masajid';
        }
      }
      switch (lang) {
        case 'urdu':
          return 'کوئی مسجد نہیں ملی';
        case 'sindhi':
          return 'ڪابه مسجد نه ملي';
        case 'arabic':
          return 'لم يتم العثور على أي مسجد';
        case 'hindi':
          return 'कोई मस्जिद नहीं मिली';
        case 'bengali':
          return 'কোনো মসজিদ পাওয়া যায়নি';
        case 'persian':
          return 'هیچ مسجدی یافت نشد';
        case 'turkish':
          return 'Eşleşen cami bulunamadı';
        case 'french':
          return 'Aucune mosquée trouvée';
        case 'indonesian':
          return 'Tidak ada masjid yang ditemukan';
        default:
          return 'No Masajid Found';
      }
    }

    String getEmptySubtitle() {
      if (isKarachiWelcome) {
        switch (lang) {
          case 'urdu':
            return 'کراچی ماڈیول فعال ہے۔ مساجد کے باجماعت اوقات جلد شامل کیے جائیں گے۔';
          case 'sindhi':
            return 'ڪراچي ماڊيول فعال آهي. مسجدن جا باجماعت وقت جلد شامل ڪيا ويندا.';
          case 'arabic':
            return 'وحدة كراتشي مفعلة. ستتم إضافة مواقيت جماعة المساجد قريباً.';
          case 'hindi':
            return 'कराची मॉड्यूल सक्रिय है। मस्जिदों के जमाअत के समय जल्द जोड़े जाएंगे।';
          case 'bengali':
            return 'করাচি মডিউল সক্রিয় রয়েছে। মসজিদের জামায়াত সময়সূচি শীঘ্রই যুক্ত করা হবে।';
          case 'persian':
            return 'ماژول کراچی فعال است. اوقات جماعت مساجد به زودی اضافه خواهد شد.';
          case 'turkish':
            return 'Karaçi modülü aktif. Cami cemaat vakitleri yakında eklenecektir.';
          case 'french':
            return 'Module Karachi actif. Les horaires de jama\'at des mosquées seront bientôt ajoutés.';
          case 'indonesian':
            return 'Modul Karachi aktif. Jadwal jamaah masjid akan segera ditambahkan.';
          default:
            return 'Karachi module is active. Mosque Jama\'at times will be added soon.';
        }
      }
      switch (lang) {
        case 'urdu':
          return 'براہ کرم کوئی دوسرا نام یا علاقہ تلاش کریں۔';
        case 'sindhi':
          return 'مهرباني ڪري ڪو ٻيو نالو يا علائقو ڳوليو.';
        case 'arabic':
          return 'يرجى محاولة البحث باسم آخر أو منطقة أخرى.';
        case 'hindi':
          return 'कृपया किसी अन्य नाम या क्षेत्र से खोजें।';
        case 'bengali':
          return 'অনুগ্রহ করে অন্য কোনো নাম বা এলাকা দিয়ে অনুসন্ধান করুন।';
        case 'persian':
          return 'لطفاً نام یا منطقه دیگری را جستجو کنید.';
        case 'turkish':
          return 'Lütfen başka bir ad veya bölge ile arayın.';
        case 'french':
          return 'Veuillez essayer un autre nom ou quartier.';
        case 'indonesian':
          return 'Silakan coba cari dengan nama atau wilayah lain.';
        default:
          return 'Please try searching with a different name or area.';
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      margin: const EdgeInsets.only(top: 8, bottom: 20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2628) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE8ECEF),
          width: 1.2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF1B4332)
                  .withValues(alpha: isDark ? 0.25 : 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isKarachiWelcome ? Icons.mosque_rounded : Icons.search_off_rounded,
              size: 40,
              color:
                  isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            getEmptyTitle(),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
              fontFamily: AppTheme.getFontForLanguage(context, lang),
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            getEmptySubtitle(),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white60 : Colors.black54,
              fontFamily: AppTheme.getFontForLanguage(context, lang),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerFilterBar(
    BuildContext context,
    SettingsProvider settings,
    bool isDark,
    String lang,
  ) {
    final filterItems = [
      {'key': 'All', 'icon': Icons.grid_view_rounded},
      {'key': 'Fajr', 'icon': Icons.wb_twilight_rounded},
      {'key': 'Zuhar', 'icon': Icons.wb_sunny_rounded},
      {'key': 'Asar', 'icon': Icons.wb_cloudy_rounded},
      {'key': 'Maghrib', 'icon': Icons.nights_stay_rounded},
      {'key': 'Isha', 'icon': Icons.bedtime_rounded},
      {'key': 'Jummah', 'icon': Icons.star_rounded},
    ];

    String getPrayerFilterLabel(String key) {
      if (key == 'All') {
        switch (lang) {
          case 'urdu':
            return 'تمام نمازیں';
          case 'sindhi':
            return 'سڀ نمازون';
          case 'arabic':
            return 'جميع الصلوات';
          case 'indonesian':
            return 'Semua Shalat';
          case 'turkish':
            return 'Tüm Namazlar';
          case 'bengali':
            return 'সব নামায';
          case 'persian':
            return 'همه نمازها';
          case 'hindi':
            return 'सभी प्रार्थनाएं';
          case 'french':
            return 'Toutes les prières';
          default:
            return 'All Prayers';
        }
      }
      return _getPrayerDisplayName(settings, key);
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final item in filterItems)
            GestureDetector(
              onTap: () => setState(
                  () => _selectedPrayerFilter = item['key'] as String),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: _selectedPrayerFilter == item['key']
                      ? const Color(0xFF1B4332)
                      : (isDark ? const Color(0xFF1E2628) : Colors.white),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _selectedPrayerFilter == item['key']
                        ? const Color(0xFF1B4332)
                        : (isDark ? Colors.white24 : Colors.black12),
                    width: 1.2,
                  ),
                  boxShadow: _selectedPrayerFilter == item['key']
                      ? [
                          BoxShadow(
                            color: const Color(0xFF1B4332)
                                .withValues(alpha: 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          )
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item['icon'] as IconData,
                      size: 16,
                      color: _selectedPrayerFilter == item['key']
                          ? Colors.white
                          : (isDark
                              ? const Color(0xFF81C784)
                              : const Color(0xFF1B4332)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      getPrayerFilterLabel(item['key'] as String),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _selectedPrayerFilter == item['key']
                            ? FontWeight.bold
                            : FontWeight.w500,
                        color: _selectedPrayerFilter == item['key']
                            ? Colors.white
                            : (isDark ? Colors.white70 : Colors.black87),
                        fontFamily: AppTheme.getFontForLanguage(context, lang),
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

  List<Widget> _buildIndividualMasajidList(
    BuildContext context,
    SettingsProvider settings,
    bool isDark,
    String lang,
  ) {
    final all = JamaatTimesService.instance.getMasjidList(city: settings.isKarachi ? 'karachi' : 'sukkur');
    final list = all.where((m) => _masjidMatchesSearch(m, _searchQuery)).toList();

    // Preserve 100% exact original order, only placing pinned masajid on top
    List<JamaatMasjidInfo> displayList;
    if (_pinnedMasjidIds.isEmpty) {
      displayList = list;
    } else {
      final pinned = <JamaatMasjidInfo>[];
      for (final id in _pinnedMasjidIds) {
        for (final m in list) {
          if (m.id == id) {
            pinned.add(m);
            break;
          }
        }
      }
      final unpinned = list.where((m) => !_pinnedMasjidIds.contains(m.id)).toList();
      displayList = [...pinned, ...unpinned];
    }

    // If this device is linked as an Imam for a masjid, pin his mosque at the very top
    final linkedImamId = JamaatTimesService.instance.linkedImamMasjidId;
    if (linkedImamId != null && linkedImamId.isNotEmpty) {
      final idx = displayList.indexWhere((m) => m.id == linkedImamId);
      if (idx > 0) {
        final imamMasjid = displayList.removeAt(idx);
        displayList.insert(0, imamMasjid);
      }
    }

    if (displayList.isEmpty) {
      return [
        _buildEmptySearchState(context, settings, isDark, lang),
      ];
    }
    return [
      for (final masjid in displayList)
        Padding(
          key: ValueKey('masjid_item_${masjid.id}'),
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildMasjidJamaatBar(
            context: context,
            settings: settings,
            masjid: masjid,
            isDark: isDark,
            lang: lang,
            isPinned: _pinnedMasjidIds.contains(masjid.id),
            onTogglePin: () => _togglePinMasjid(masjid, settings),
            onTap: () => _showJamaatTableModal(
              context,
              masjid,
              settings,
            ),
          ),
        ),
    ];
  }

  List<Widget> _buildCombinedChartView(
    BuildContext context,
    SettingsProvider settings,
    bool isDark,
    String lang,
  ) {
    final allMasajid = JamaatTimesService.instance
        .getMasjidList(city: settings.isKarachi ? 'karachi' : 'sukkur')
        .where((m) => _masjidMatchesSearch(m, _searchQuery))
        .toList();
    if (allMasajid.isEmpty) {
      return [
        _buildEmptySearchState(context, settings, isDark, lang),
      ];
    }
    final prayers = [
      {
        'key': 'Fajr',
        'icon': Icons.wb_twilight_rounded,
      },
      {
        'key': 'Zuhar',
        'icon': Icons.wb_sunny_rounded,
      },
      {
        'key': 'Asar',
        'icon': Icons.wb_cloudy_rounded,
      },
      {
        'key': 'Maghrib',
        'icon': Icons.nights_stay_rounded,
      },
      {
        'key': 'Isha',
        'icon': Icons.bedtime_rounded,
      },
      {
        'key': 'Jummah',
        'icon': Icons.star_rounded,
      },
    ];

    final activePrayers = _selectedPrayerFilter == 'All'
        ? prayers
        : prayers.where((p) => p['key'] == _selectedPrayerFilter).toList();

    String getPrayerDisplayName(String nameKey) {
      return _getPrayerDisplayName(settings, nameKey);
    }

    final widgets = <Widget>[];

    for (final p in activePrayers) {
      final pKey = p['key'] as String;
      final icon = p['icon'] as IconData;

      // Group masajid by their time for this prayer
      final timeMap = <String, List<JamaatMasjidInfo>>{};

      for (final masjid in allMasajid) {
        final timing = JamaatTimesService.instance.getTimingFor(masjid);
        String timeVal;
        switch (pKey) {
          case 'Fajr':
            timeVal = timing.fajr;
            break;
          case 'Zuhar':
            timeVal = timing.zuhar;
            break;
          case 'Asar':
            timeVal = timing.asar;
            break;
          case 'Maghrib':
            timeVal = timing.maghrib;
            break;
          case 'Isha':
            timeVal = timing.isha;
            break;
          case 'Jummah':
            timeVal = timing.jummah;
            break;
          default:
            timeVal = '';
        }
        final clean = timeVal.trim();
        final finalVal = (clean.isEmpty || clean == '-' || clean.toLowerCase() == 'off' || clean == '--:--')
            ? '--:--'
            : clean;
        timeMap.putIfAbsent(finalVal, () => []).add(masjid);
      }

      // Sort time slots chronologically
      final sortedTimes = timeMap.keys.toList()
        ..sort((a, b) => _parseTimeToMinutes(a).compareTo(_parseTimeToMinutes(b)));

      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E2628) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _getJamaatAccent(settings)
                  .withValues(alpha: isDark ? 0.3 : 0.15),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Prayer Header Banner
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: _getJamaatHeroGradient(settings, isDark),
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        icon,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        getPrayerDisplayName(pKey),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          fontFamily:
                              AppTheme.getFontForLanguage(context, lang),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Text(
                        '${allMasajid.length} ${_getMasajidLabel(settings)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Time Slots List
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (final timeSlot in sortedTimes) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF141A1C)
                              : const Color(0xFFF7F9FA),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Time Slot Badge
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF1B4332)
                                        .withValues(alpha: isDark ? 0.3 : 0.12),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: const Color(0xFF1B4332)
                                          .withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      timeSlot,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? const Color(0xFF81C784)
                                            : const Color(0xFF1B4332),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '(${timeMap[timeSlot]!.length} ${_getMasajidLabel(settings)})',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white54
                                        : Colors.grey[600],
                                    fontFamily: AppTheme.getFontForLanguage(
                                        context, lang),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // List of Masajid under this time slot
                            for (final masjid in timeMap[timeSlot]!) ...[
                              InkWell(
                                onTap: () => _showJamaatTableModal(
                                  context,
                                  masjid,
                                  settings,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 6, horizontal: 4),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          image: const DecorationImage(
                                            image: AssetImage(
                                                'assets/images/masjid_2.jpg'),
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _getMasjidName(settings, masjid),
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                fontFamily:
                                                    AppTheme.getFontForLanguage(
                                                        context, lang),
                                                color: isDark
                                                    ? Colors.white
                                                    : Colors.black87,
                                              ),
                                            ),
                                            Text(
                                              _getMasjidAddress(settings, masjid),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: isDark
                                                    ? Colors.white54
                                                    : Colors.grey[600],
                                                fontFamily:
                                                    AppTheme.getFontForLanguage(
                                                        context, lang),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: isDark
                                            ? Colors.white38
                                            : Colors.grey[400],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (masjid != timeMap[timeSlot]!.last)
                                Divider(
                                  height: 8,
                                  color: isDark
                                      ? Colors.white10
                                      : Colors.black.withValues(alpha: 0.04),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildMasjidJamaatBar({
    required BuildContext context,
    required SettingsProvider settings,
    required JamaatMasjidInfo masjid,
    required bool isDark,
    required String lang,
    required VoidCallback onTap,
    required bool isPinned,
    required VoidCallback onTogglePin,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E2628) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isPinned
                ? (isDark
                    ? const Color(0xFFFFD54F).withValues(alpha: 0.6)
                    : const Color(0xFFD97706).withValues(alpha: 0.45))
                : const Color(0xFF1B4332).withValues(alpha: isDark ? 0.3 : 0.15),
            width: isPinned ? 1.6 : 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: isPinned
                  ? (isDark
                      ? const Color(0xFFFFD54F).withValues(alpha: 0.15)
                      : const Color(0xFFD97706).withValues(alpha: 0.08))
                  : Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            Builder(
              builder: (_) {
                final photoBytes = MasjidPhotoService.instance.getPhotoBytes(masjid.id);
                final avatar = Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    color: const Color(0xFF1B4332).withValues(alpha: 0.15),
                    border: Border.all(
                      color: isPinned
                          ? (isDark ? const Color(0xFFFFD54F) : const Color(0xFFD97706))
                          : (photoBytes != null
                              ? const Color(0xFF10B981)
                              : const Color(0xFF1B4332).withValues(alpha: 0.3)),
                      width: photoBytes != null ? 1.5 : 1,
                    ),
                    image: DecorationImage(
                      image: photoBytes != null
                          ? ResizeImage(MemoryImage(photoBytes), width: 144) as ImageProvider
                          : const AssetImage('assets/images/masjid_2.jpg'),
                      fit: BoxFit.cover,
                    ),
                  ),
                );
                if (photoBytes == null) return avatar;
                return GestureDetector(
                  onTap: () => MasjidPhotoService.showFullPhotoDialog(
                    context,
                    photoBytes,
                    _getMasjidName(settings, masjid),
                  ),
                  child: avatar,
                );
              },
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
                          _getMasjidName(settings, masjid),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            fontFamily: AppTheme.getFontForLanguage(context, lang),
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      if (isPinned) ...[
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFFFFD54F).withValues(alpha: 0.2)
                                : const Color(0xFFD97706).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFFFFD54F).withValues(alpha: 0.4)
                                  : const Color(0xFFD97706).withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            _t(settings, 'PINNED', 'پن شدہ', 'پن ٿيل', 'مثبت'),
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: isDark ? const Color(0xFFFFD54F) : const Color(0xFFD97706),
                              fontFamily: AppTheme.getFontForLanguage(context, lang),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _getMasjidAddress(settings, masjid),
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: AppTheme.getFontForLanguage(context, lang),
                      color: isDark ? Colors.white54 : Colors.grey[600],
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Builder(
                    builder: (_) {
                      final mapUrl = JamaatTimesService.instance.getMasjidMapUrl(masjid.id);
                      if (mapUrl == null || mapUrl.isEmpty) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: GestureDetector(
                          onTap: () async {
                            final uri = Uri.tryParse(JamaatTimesService.normalizeMapUrl(mapUrl));
                            if (uri != null) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0284C7).withValues(alpha: 0.22)
                                  : const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
                                    : const Color(0xFF7DD3FC),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.location_on_rounded,
                                  size: 13,
                                  color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  _mapButtonLabel(lang),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0369A1),
                                    fontFamily: AppTheme.getFontForLanguage(context, lang),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (JamaatTimesService.instance.linkedImamMasjidId == masjid.id) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E3A2F)
                          : const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF81C784)
                            : const Color(0xFF2E7D32),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.star_rounded, size: 11, color: Color(0xFF10B981)),
                        const SizedBox(width: 2),
                        Text(
                          () {
                            switch (lang) {
                              case 'urdu':
                                return 'میری مسجد';
                              case 'sindhi':
                                return 'منهنجي مسجد';
                              case 'arabic':
                                return 'مسجدي';
                              case 'hindi':
                                return 'मेरी मस्जिद';
                              case 'bengali':
                                return 'আমার মসজিদ';
                              case 'persian':
                                return 'مسجد من';
                              case 'turkish':
                                return 'Benim Camim';
                              case 'indonesian':
                                return 'Masjid Saya';
                              case 'french':
                                return 'Ma Mosquée';
                              case 'english':
                              default:
                                return 'MY MASJID';
                            }
                          }(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                            fontFamily: AppTheme.getFontForLanguage(context, lang),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B4332).withValues(alpha: isDark ? 0.2 : 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _t(settings, "Jama'at Time", "جماعت کا وقت", "جماعت جو وقت", "وقت الجماعة"),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                          fontFamily: AppTheme.getFontForLanguage(context, lang),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                // Pin/Unpin Icon Button below Jama'at Time
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTogglePin,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      child: Icon(
                        isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                        size: 19,
                        color: isPinned
                            ? (isDark ? const Color(0xFFFFD54F) : const Color(0xFFD97706))
                            : (isDark ? Colors.white30 : Colors.grey[400]),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _getTimePickerHelpText(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'وقت منتخب کریں';
      case 'sindhi':
        return 'وقت چونڊيو';
      case 'arabic':
        return 'اختر الوقت';
      case 'persian':
      case 'farsi':
        return 'انتخاب زمان';
      case 'hindi':
        return 'समय चुनें';
      case 'bengali':
        return 'সময় নির্বাচন করুন';
      case 'turkish':
        return 'Zaman seçin';
      case 'french':
        return 'Sélectionner l\'heure';
      case 'indonesian':
        return 'Pilih Waktu';
      case 'english':
      default:
        return 'Select Time';
    }
  }

  static String _getTimePickerConfirmText(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'ٹھیک ہے';
      case 'sindhi':
        return 'ٺيڪ';
      case 'arabic':
        return 'موافق';
      case 'persian':
      case 'farsi':
        return 'تأیید';
      case 'hindi':
        return 'ठीक है';
      case 'bengali':
        return 'ठीक আছে';
      case 'turkish':
        return 'Tamam';
      case 'french':
        return 'OK';
      case 'indonesian':
        return 'OKE';
      case 'english':
      default:
        return 'OK';
    }
  }

  static String _getTimePickerCancelText(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'منسوخ';
      case 'sindhi':
        return 'منسوخ';
      case 'arabic':
        return 'إلغاء';
      case 'persian':
      case 'farsi':
        return 'لغو';
      case 'hindi':
        return 'رद्द करें';
      case 'bengali':
        return 'বাতিল';
      case 'turkish':
        return 'İptal';
      case 'french':
        return 'Annuler';
      case 'indonesian':
        return 'Batal';
      case 'english':
      default:
        return 'Cancel';
    }
  }

  static String _getTimePickerHourLabel(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'گھنٹہ';
      case 'sindhi':
        return 'ڪلاڪ';
      case 'arabic':
        return 'ساعة';
      case 'persian':
      case 'farsi':
        return 'ساعت';
      case 'hindi':
        return 'घंटा';
      case 'bengali':
        return 'ঘণ্টা';
      case 'turkish':
        return 'Saat';
      case 'french':
        return 'Heure';
      case 'indonesian':
        return 'Jam';
      case 'english':
      default:
        return 'Hour';
    }
  }

  static String _getTimePickerMinuteLabel(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'منٹ';
      case 'sindhi':
        return 'منٽ';
      case 'arabic':
        return 'دقيقة';
      case 'persian':
      case 'farsi':
        return 'دقیقه';
      case 'hindi':
        return 'मिनट';
      case 'bengali':
        return 'মিনিট';
      case 'turkish':
        return 'Dakika';
      case 'french':
        return 'Minute';
      case 'indonesian':
        return 'Menit';
      case 'english':
      default:
        return 'Minute';
    }
  }

  static String _getEnterPinSubtitle(SettingsProvider settings) {
    switch (settings.language.toLowerCase()) {
      case 'urdu':
        return 'اس مسجد کا 8 ہندسوں کا پن درج کریں';
      case 'sindhi':
        return 'هن مسجد جو 8 انگن وارو پن داخل ڪريو';
      case 'arabic':
        return 'أدخل رمز المسجد المكون من 8 أرقام';
      case 'persian':
      case 'farsi':
        return 'پین کد ۸ رقمی این مسجد را وارد کنید';
      case 'hindi':
        return 'इस मस्जिद का 8 अंकों का पिन दर्ज करें';
      case 'bengali':
        return 'এই মসজিদের ৮ অঙ্কের পিন দিন';
      case 'turkish':
        return 'Bu cami için 8 haneli PIN\'i girin';
      case 'french':
        return 'Entrez le code PIN à 8 chiffres de cette mosquée';
      case 'indonesian':
        return 'Masukkan 8 digit PIN untuk masjid ini';
      case 'english':
      default:
        return 'Enter 8-digit PIN for this mosque';
    }
  }
}

