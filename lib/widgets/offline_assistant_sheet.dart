import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/offline_assistant_service.dart';
import '../services/jamaat_times_service.dart';
import '../services/quran_download_service.dart';
import '../services/munajat_download_service.dart';
import '../services/ahmiyat_ramzan_download_service.dart';
import '../data/quran_data.dart';
import '../data/quran_data_15_line.dart';
import '../screens/quran_reader_screen.dart';
import '../screens/munajat_screen.dart';
import '../screens/munajat_reader_screen.dart';
import '../screens/ahmiyat_ramzan_reader_screen.dart';
import '../screens/auto_silent_settings_screen.dart';
import '../screens/mosque_finder_screen.dart';
import '../screens/clock_style_screen.dart';
import '../screens/date_time_settings_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/city_search_screen.dart';
import '../screens/hijri_calendar_screen.dart';
import '../screens/notification_health_screen.dart';
import '../screens/hidayat_screen.dart';
import '../screens/about_screen.dart';
import '../utils/url_helper.dart';
import '../utils/app_theme.dart';
import 'azan_preview_sheet.dart';

class _ChatMessage {
  final bool isUser;
  final String text;
  final AssistantResult? result;
  final DateTime time;

  const _ChatMessage({
    required this.isUser,
    required this.text,
    this.result,
    required this.time,
  });
}

/// Interactive Offline AI Chat Assistant Modal Sheet for Sukkur Salah.
class OfflineAssistantSheet extends StatefulWidget {
  final Function(int tabIndex)? onSelectTab;
  final VoidCallback? onOpenDrawer;

  const OfflineAssistantSheet({
    super.key,
    this.onSelectTab,
    this.onOpenDrawer,
  });

  /// Static helper to display the sheet.
  static Future<void> show(
    BuildContext context, {
    Function(int tabIndex)? onSelectTab,
    VoidCallback? onOpenDrawer,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OfflineAssistantSheet(
        onSelectTab: onSelectTab,
        onOpenDrawer: onOpenDrawer,
      ),
    );
  }

  @override
  State<OfflineAssistantSheet> createState() => _OfflineAssistantSheetState();
}

class _OfflineAssistantSheetState extends State<OfflineAssistantSheet> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  final List<_ChatMessage> _messages = [];
  bool _isProcessing = false;

  String _t(
    SettingsProvider settings, {
    required String en,
    required String ur,
    required String sd,
    String? ar,
    String? hi,
    String? bn,
    String? tr,
    String? id,
    String? fr,
    String? fa,
  }) {
    final lang = settings.language;
    if (lang == 'urdu') return ur;
    if (lang == 'sindhi') return sd;
    if (lang == 'arabic' && ar != null && ar.isNotEmpty) return ar;
    if (lang == 'hindi' && hi != null && hi.isNotEmpty) return hi;
    if (lang == 'bengali' && bn != null && bn.isNotEmpty) return bn;
    if (lang == 'turkish' && tr != null && tr.isNotEmpty) return tr;
    if (lang == 'indonesian' && id != null && id.isNotEmpty) return id;
    if (lang == 'french' && fr != null && fr.isNotEmpty) return fr;
    if (lang == 'persian' && fa != null && fa.isNotEmpty) return fa;
    return settings.translate(en, ur, sd, ar);
  }

  @override
  void initState() {
    super.initState();
    // Add initial AI greeting message
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final settings = Provider.of<SettingsProvider>(context, listen: false);
        final greeting = _t(
          settings,
          en: 'Assalamu Alaikum! I am your Sukkur Salah AI Assistant. Ask me anything about Sukkur prayer timings, mosque Jama\'at schedules, areas, or app options.',
          ur: 'السلام علیکم! میں آپ کا سکھر صلاۃ اسمارٹ معاون ہوں۔ مجھ سے سکھر جنتری کے اوقات، مساجد کی جماعت، علاقوں کی مساجد یا ایپ کے آپشنز کے بارے میں کچھ بھی پوچھیں۔',
          sd: 'اسلام عليڪم! مان اوهان جو سکر صلاۃ اسمارٽ مددگار آهيان. مون کان نماز جا وقت يا مسجدن جي جماعت بابت پڇو.',
          ar: 'السلام عليكم! أنا مساعد سكر صلاة الذكي. اسألني عن مواقيت الصلاة في سكر، جماعة المساجد، أو خيارات التطبيق.',
          hi: 'अस्सलाम वालेकुम! मैं आपका सुक्कुर सलाह एआई सहायक हूँ। मुझसे सुक्कुर नमाज़ के समय, मस्जिदों की जमाअत, इलाकों या ऐप विकल्पों के बारे में कुछ भी पूछें।',
          bn: 'আসসালামু আলাইকুম! আমি আপনার সুক্কুর সালাহ এআই সহকারী। সুক্কুরের নামাজের সময়, জামাতের সময়সূচী, এলাকা বা অ্যাপের বিকল্প সম্পর্কে আমাকে যেকোনো প্রশ্ন করুন।',
          tr: 'Ve Aleyküm Selam! Ben Sukkur Salah Yapay Zeka Asistanınızım. Sukkur namaz vakitleri, cami cemaat saatleri, bölgeler veya uygulama seçenekleri hakkında bana her şeyi sorabilirsiniz.',
          id: 'Assalamu\'alaikum! Saya Asisten AI Sukkur Salah Anda. Tanyakan apa saja tentang waktu salat Sukkur, jadwal jamaah masjid, area, atau opsi aplikasi.',
          fr: 'Assalamu Alaikum ! Je suis votre assistant IA Sukkur Salah. Posez-moi vos questions sur les horaires de prière à Sukkur, les horaires de congrégation des mosquées, les quartiers ou les options de l\'application.',
          fa: 'سلام علیکم! من دستیار هوشمند سکر صلاة هستم. هر سؤالی درباره اوقات نماز سکر، برنامه جماعت مساجد، محله‌ها یا گزینه‌های برنامه دارید بپرسید.',
        );
        setState(() {
          _messages.add(_ChatMessage(
            isUser: false,
            text: greeting,
            time: DateTime.now(),
          ));
        });
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    _textController.clear();
    setState(() {
      _messages.add(_ChatMessage(
        isUser: true,
        text: trimmed,
        time: DateTime.now(),
      ));
      _isProcessing = true;
    });

    _scrollToBottom();

    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final result = await OfflineAssistantService.instance.processQuery(
      rawQuery: trimmed,
      settings: settings,
    );

    if (mounted) {
      setState(() {
        _isProcessing = false;
        _messages.add(_ChatMessage(
          isUser: false,
          text: result.conversationalReply,
          result: result,
          time: DateTime.now(),
        ));
      });
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent + 80,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleAction(AssistantResult res) async {
    final navigator = Navigator.of(context);
    final settings = context.read<SettingsProvider>();
    final isUrdu = settings.isUrdu;

    if (res.routeName == 'munajat_manzil') {
      final ready = await MunajatDownloadService.instance.isMunajatAvailable() ||
          (await MunajatDownloadService.instance.downloadMunajat()) != null;
      if (!mounted) return;
      if (widget.onSelectTab != null) {
        widget.onSelectTab!(5);
      }
      navigator.pop();
      if (ready) {
        navigator.push(
          MaterialPageRoute(
            builder: (_) => MunajatReaderScreen(
              initialPage: res.bookPageNumber ?? 10,
              title: res.bookTitle ?? 'Munajat-e-Maqbool',
            ),
          ),
        );
      }
      return;
    } else if (res.routeName == 'ahmiyat_ramzan_topic') {
      final ready = await AhmiyatRamzanDownloadService.instance.isPdfAvailable() ||
          (await AhmiyatRamzanDownloadService.instance.downloadPdf()) != null;
      if (!mounted) return;
      if (widget.onSelectTab != null) {
        widget.onSelectTab!(5);
      }
      navigator.pop();
      if (ready) {
        navigator.push(
          MaterialPageRoute(
            builder: (_) => AhmiyatRamzanReaderScreen(
              initialPage: res.bookPageNumber ?? 5,
              title: res.bookTitle ?? 'Ahmiyat-e-Ramzan',
            ),
          ),
        );
      }
      return;
    }

    navigator.pop();
    if (res.routeName == 'munajat_index') {
      if (widget.onSelectTab != null) {
        widget.onSelectTab!(5);
      }
      navigator.push(
        MaterialPageRoute(
          builder: (_) => const MunajatScreen(initialShowManzils: true),
        ),
      );
    } else if (res.routeName == 'ahmiyat_ramzan_index') {
      if (widget.onSelectTab != null) {
        widget.onSelectTab!(5);
      }
      navigator.push(
        MaterialPageRoute(
          builder: (_) => const MunajatScreen(initialShowAhmiyatRamzan: true),
        ),
      );
    } else if (res.targetTabIndex != null && widget.onSelectTab != null) {
      widget.onSelectTab!(res.targetTabIndex!);
    } else if (res.routeName == 'auto_silent') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const AutoSilentSettingsScreen()),
      );
    } else if (res.routeName == 'mosque_finder') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const MosqueFinderScreen()),
      );
    } else if (res.routeName == 'clock_styles') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const ClockStyleScreen()),
      );
    } else if (res.routeName == 'date_time') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const DateTimeSettingsScreen()),
      );
    } else if (res.routeName == 'settings') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
    } else if (res.routeName == 'city_search') {
      final picked = await navigator.push<dynamic>(
        MaterialPageRoute(builder: (_) => const CitySearchScreen()),
      );
      if (picked != null) {
        await settings.setLocation(picked.lat, picked.lng, picked.name);
      }
    } else if (res.routeName == 'hijri_calendar') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const HijriCalendarScreen()),
      );
    } else if (res.routeName == 'notif_health') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const NotificationHealthScreen()),
      );
    } else if (res.routeName == 'hidayat') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const HidayatScreen()),
      );
    } else if (res.routeName == 'about') {
      navigator.push(
        MaterialPageRoute(builder: (_) => const AboutScreen()),
      );
    } else if (res.routeName == 'azan_sound') {
      showModalBottomSheet(
        context: navigator.context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => AzanPreviewSheet(isUrdu: isUrdu),
      );
    } else if (res.routeName == 'drawer' && widget.onOpenDrawer != null) {
      widget.onOpenDrawer!();
    } else if (res.routeName == 'play_store') {
      UrlHelper.safeLaunchPlayStore('pk.sukkur.salah');
    } else if (res.routeName == 'contact_whatsapp') {
      final uri = Uri.parse('https://wa.me/923317127861');
      UrlHelper.safeLaunch(uri);
    } else if (res.routeName == 'contact_email') {
      UrlHelper.safeLaunchEmail(email: 'mmsafiullah@yahoo.com');
    }
  }

  Future<void> _openQuranMushaf({
    required String quranType,
    int? surahNumber,
    int? parahNumber,
  }) async {
    final settings = context.read<SettingsProvider>();
    final is15Line = quranType == '15_line';

    // 1. Determine target page, surah, and parah
    int targetPage = 1;
    int targetParah = 1;
    int targetSurah = surahNumber ?? 1;
    String surahNameEn = 'Al-Fatihah';
    String surahNameArabic = 'الفاتحة';
    String surahNameLocal = 'Al-Fatihah';
    int targetAyah = 1;

    if (surahNumber != null && surahNumber >= 1 && surahNumber <= 114) {
      final s = QuranData.surahs[surahNumber - 1];
      surahNameEn = s.english;
      surahNameArabic = s.arabic;
      surahNameLocal = settings.translate(s.english, s.urdu, s.sindhi, s.arabic);
      targetSurah = s.number;
      targetPage = is15Line
          ? (Quran15LineData.surahStartPages[surahNumber] ?? 2)
          : (QuranData.surahStartPages[surahNumber] ?? 1);
      targetParah = is15Line
          ? Quran15LineData.getParahForPage(targetPage)
          : QuranData.getParahForPage(targetPage);
      targetAyah = settings.surahProgress[surahNumber] ?? 1;
      if (targetAyah < 1) targetAyah = 1;
    } else if (parahNumber != null && parahNumber >= 1 && parahNumber <= 30) {
      final p = QuranData.parahs[parahNumber - 1];
      targetParah = parahNumber;
      targetSurah = p.surahId;
      final parahWord = settings.translate('Parah', 'پارہ', 'پارو', 'جزء');
      final nameLocal = settings.translate(p.english, p.urdu, p.sindhi, p.arabic);
      surahNameEn = 'Parah $parahNumber – ${p.english}';
      surahNameArabic = p.arabic;
      surahNameLocal = '$parahWord $parahNumber – $nameLocal';
      targetPage = is15Line
          ? Quran15LineData.parahFirstPage(parahNumber)
          : (parahNumber == 1 ? 1 : p.startPage);
      targetAyah = p.ayahId;
    } else {
      // General Quran open
      final int? lastRead = is15Line ? settings.lastReadPage15 : settings.lastReadPage16;
      targetPage = lastRead ?? (is15Line ? 2 : 1);
      targetParah = is15Line
          ? Quran15LineData.getParahForPage(targetPage)
          : QuranData.getParahForPage(targetPage);
    }

    final navigator = Navigator.of(context);

    // 2. Ensure Quran file is ready
    final ready = await QuranDownloadService.instance.ensureQuranReady(
      context,
      quranType: quranType,
      parahNumber: targetParah,
    );
    if (!ready || !mounted) return;

    // 3. Set quranType in settings if changed
    if (settings.quranType != quranType) {
      await settings.setQuranType(quranType);
    }
    if (!mounted) return;

    // 4. Switch background tab to Quran (Tab index 4)
    if (widget.onSelectTab != null) {
      widget.onSelectTab!(4);
    }

    // 5. Dismiss the assistant sheet
    navigator.pop();

    // 6. Push the Quran Reader Screen
    navigator.push(
      MaterialPageRoute(
        builder: (_) => QuranReaderScreen(
          surahNumber: targetSurah,
          surahNameEn: surahNameEn,
          surahNameArabic: surahNameArabic,
          surahNameLocal: surahNameLocal,
          initialPage: targetPage,
          initialAyah: targetAyah,
          parahNumber: parahNumber,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = settings.isRtl;

    final bgColor = isDark ? const Color(0xFF161622) : Colors.white;
    final cardBg = isDark ? const Color(0xFF222236) : const Color(0xFFF4F6F9);
    final userBubbleBg = settings.displayThemeAccent();
    final textColor = isDark ? Colors.white : const Color(0xFF1F2937);
    final subTextColor = isDark ? Colors.white70 : Colors.black54;
    final primaryColor = settings.displayThemeAccent();

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: AnimatedPadding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        duration: const Duration(milliseconds: 150),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.88,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, -4),
              )
            ],
          ),
          child: Column(
            children: [
              // Pull Handle
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),

              // Header Bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.auto_awesome, color: primaryColor, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _t(
                              settings,
                              en: 'Sukkur Salah Help & AI Assistant',
                              ur: 'سکھر صلاۃ مدد و اسمارٹ معاون',
                              sd: 'سکر صلاۃ مدد ۽ اي آئي مددگار',
                              ar: 'مساعد سكر صلاة للمساعدة والذكاء الاصطناعي',
                              hi: 'सुक्कुर सलाह सहायता एवं एआई सहायक',
                              bn: 'সুক্কুর সালাহ সাহায্য ও এআই সহকারী',
                              tr: 'Sukkur Salah Yardım ve Yapay Zeka Asistanı',
                              id: 'Bantuan & Asisten AI Sukkur Salah',
                              fr: 'Aide & Assistant IA Sukkur Salah',
                              fa: 'راهنما و دستیار هوشمند سکر صلاة',
                            ),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                          ),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF10B981),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _t(
                                  settings,
                                  en: 'Online • 100% Offline Engine',
                                  ur: 'فعال • 100% آف لائن بغیر انٹرنیٹ',
                                  sd: 'فعال • 100% آف لائن',
                                  ar: 'يعمل أوفلاين بدون إنترنت',
                                  hi: 'ऑनलाइन • 100% ऑफलाइन इंजन',
                                  bn: 'অনলাইন • ১০০% অফলাইন ইঞ্জিন',
                                  tr: 'Çevrim içi • %100 Çevrim dışı Motor',
                                  id: 'Online • Mesin 100% Offline',
                                  fr: 'En ligne • Moteur 100% hors-ligne',
                                  fa: 'فعال • موتور ۱۰۰٪ آفلاین',
                                ),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: const Color(0xFF10B981),
                                  fontWeight: FontWeight.w600,
                                  fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: subTextColor, size: 22),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Messages Chat List
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  itemCount: _messages.length + (_isProcessing ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length && _isProcessing) {
                      return _buildTypingIndicator(cardBg, primaryColor, settings);
                    }
                    final msg = _messages[index];
                    return _buildMessageBubble(
                      msg,
                      settings,
                      isDark,
                      primaryColor,
                      userBubbleBg,
                      cardBg,
                      textColor,
                      subTextColor,
                    );
                  },
                ),
              ),

              // Bottom Input Bar
              Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                decoration: BoxDecoration(
                  color: cardBg,
                  border: Border(
                    top: BorderSide(
                      color: isDark ? Colors.white10 : Colors.black12,
                      width: 0.5,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: isDark ? Colors.white12 : Colors.black12,
                          ),
                        ),
                        child: TextField(
                          controller: _textController,
                          focusNode: _focusNode,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 14.5,
                            fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                          ),
                          textInputAction: TextInputAction.send,
                          onSubmitted: _sendMessage,
                          decoration: InputDecoration(
                            hintText: _t(
                              settings,
                              en: 'Ask anything (e.g. Babul Islam Isha)...',
                              ur: 'کچھ بھی پوچھیں (مثلاً باب الاسلام عشاء)...',
                              sd: 'ڪجهه به پڇو (مثلاً باب الاسلام عشاء)...',
                              ar: 'اكتب سؤالك هنا (مثلاً: عشاء باب الإسلام)...',
                              hi: 'कुछ भी पूछें (जैसे बाबुल इस्लाम इशा)...',
                              bn: 'যেকোনো প্রশ্ন করুন (যেমন: বাবুল ইসলাম এশা)...',
                              tr: 'Bir şey sorun (örn. Babul Islam Yatsı)...',
                              id: 'Tanyakan apa saja (misal: Babul Islam Isya)...',
                              fr: 'Posez une question (ex. Babul Islam Isha)...',
                              fa: 'هر سؤالی بپرسید (مثلاً عشاء باب الاسلام)...',
                            ),
                            hintStyle: TextStyle(
                              color: subTextColor.withValues(alpha: 0.6),
                              fontSize: 13.5,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: primaryColor,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: const Icon(Icons.send_rounded, color: Colors.white, size: 19),
                        onPressed: () => _sendMessage(_textController.text),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(Color cardBg, Color primaryColor, SettingsProvider settings) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2, color: primaryColor),
            ),
            const SizedBox(width: 8),
            Text(
              _t(
                settings,
                en: 'Thinking...',
                ur: 'سوچ رہا ہے...',
                sd: 'سوچي رهيو آهي...',
                ar: 'جارٍ التفكير...',
                hi: 'सोच रहा है...',
                bn: 'ভাবছে...',
                tr: 'Düşünüyor...',
                id: 'Sedang memproses...',
                fr: 'Réflexion en cours...',
                fa: 'در حال پردازش...',
              ),
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey,
                fontFamily: AppTheme.getFontForLanguage(context, settings.language),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    _ChatMessage msg,
    SettingsProvider settings,
    bool isDark,
    Color primaryColor,
    Color userBubbleBg,
    Color cardBg,
    Color textColor,
    Color subTextColor,
  ) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
          decoration: BoxDecoration(
            color: userBubbleBg,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            msg.text,
            style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.w500),
          ),
        ),
      );
    }

    // Assistant Bubble
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.88),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Chat bubble with reply text
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(18),
                  topRight: Radius.circular(18),
                  bottomRight: Radius.circular(18),
                  bottomLeft: Radius.circular(4),
                ),
                border: Border.all(
                  color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                ),
              ),
              child: Text(
                msg.text,
                style: TextStyle(color: textColor, fontSize: 14, height: 1.35),
              ),
            ),

            // Optional Rich Card (if a structured result exists)
            if (msg.result != null && msg.result!.type != AssistantResultType.help) ...[
              const SizedBox(height: 8),
              _buildResultCard(
                msg.result!,
                settings,
                isDark,
                primaryColor,
                cardBg,
                textColor,
                subTextColor,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(
    AssistantResult res,
    SettingsProvider settings,
    bool isDark,
    Color primaryColor,
    Color cardBg,
    Color textColor,
    Color subTextColor,
  ) {
    final isQuran = res.type == AssistantResultType.quranSurah ||
        res.type == AssistantResultType.quranParah ||
        res.quranSurahNumber != null ||
        res.quranParahNumber != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E2E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: res.type == AssistantResultType.sukkurJantri
              ? const Color(0xFF10B981).withValues(alpha: 0.4)
              : primaryColor.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(res.icon, size: 18, color: primaryColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  res.title,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textColor),
                ),
              ),
              if (res.badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    res.badgeText!,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: primaryColor),
                  ),
                ),
            ],
          ),

          // Quran 15-Line & 16-Line Option Buttons
          if (isQuran) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark ? Colors.black26 : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _t(
                      settings,
                      en: 'Choose Mushaf Edition:',
                      ur: 'مصحف کا انتخاب کریں:',
                      sd: 'مصحف چونڊيو:',
                      ar: 'اختر طبعة المصحف:',
                      hi: 'मुशफ़ संस्करण चुनें:',
                      bn: 'মুসহাফ সংস্করণ নির্বাচন করুন:',
                      tr: 'Mushaf Baskısını Seçin:',
                      id: 'Pilih Edisi Mushaf:',
                      fr: 'Choisissez l\'édition du Mushaf :',
                      fa: 'ویرایش مصحف را انتخاب کنید:',
                    ),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: subTextColor,
                      fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _openQuranMushaf(
                            quranType: '15_line',
                            surahNumber: res.quranSurahNumber,
                            parahNumber: res.quranParahNumber,
                          ),
                          icon: const Icon(Icons.menu_book_rounded, size: 15),
                          label: Text(
                            _t(
                              settings,
                              en: '15-Line Mushaf',
                              ur: '15 سطری مصحف',
                              sd: '15 سٽي مصحف',
                              ar: 'مصحف 15 سطر',
                              hi: '15-पंक्ति मुशफ़',
                              bn: '১৫ লাইনের মুসহাফ',
                              tr: '15 Satırlı Mushaf',
                              id: 'Mushaf 15 Baris',
                              fr: 'Mushaf à 15 lignes',
                              fa: 'مصحف ۱۵ خطی',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D9488), // Teal/emerald
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _openQuranMushaf(
                            quranType: '16_line',
                            surahNumber: res.quranSurahNumber,
                            parahNumber: res.quranParahNumber,
                          ),
                          icon: const Icon(Icons.auto_stories_rounded, size: 15),
                          label: Text(
                            _t(
                              settings,
                              en: '16-Line Mushaf',
                              ur: '16 سطری مصحف',
                              sd: '16 سٽي مصحف',
                              ar: 'مصحف 16 سطر',
                              hi: '16-पंक्ति मुशफ़',
                              bn: '১৬ লাইনের মুসহাফ',
                              tr: '16 Satırlı Mushaf',
                              id: 'Mushaf 16 Baris',
                              fr: 'Mushaf à 16 lignes',
                              fa: 'مصحف ۱۶ خطی',
                            ),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else if (res.routeName == 'contact_options') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      final uri = Uri.parse('https://wa.me/923317127861');
                      UrlHelper.safeLaunch(uri);
                    },
                    icon: const Icon(Icons.chat_rounded, size: 15),
                    label: Text(
                      _t(
                        settings,
                        en: 'WhatsApp / Call',
                        ur: 'واٹس ایپ / کال',
                        sd: 'واٽس ايپ / ڪال',
                        ar: 'واتساب / اتصال',
                        hi: 'व्हाट्सएप / कॉल',
                        bn: 'হোয়াটসঅ্যাপ / কল',
                        tr: 'WhatsApp / Ara',
                        id: 'WhatsApp / Panggilan',
                        fr: 'WhatsApp / Appel',
                        fa: 'واتساپ / تماس',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      UrlHelper.safeLaunchEmail(email: 'mmsafiullah@yahoo.com');
                    },
                    icon: const Icon(Icons.email_rounded, size: 15),
                    label: Text(
                      _t(
                        settings,
                        en: 'Send Email',
                        ur: 'ای میل بھیجیں',
                        sd: 'اي ميل موڪليو',
                        ar: 'إرسال بريد',
                        hi: 'ईमेल भेजें',
                        bn: 'ইমেল পাঠান',
                        tr: 'E-posta Gönder',
                        id: 'Kirim Email',
                        fr: 'Envoyer un e-mail',
                        fa: 'ارسال ایمیل',
                      ),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ] else if (res.actionLabel != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _handleAction(res),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text(res.actionLabel!),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],

          // Timings Grid
          if (res.timingsMap != null && res.timingsMap!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: res.timingsMap!.entries.map((e) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${e.key}: ', style: TextStyle(fontSize: 11, color: subTextColor)),
                      Text(e.value, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: textColor)),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          // List of Masjids
          if (res.masjids != null && res.masjids!.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...res.masjids!.take(8).map((m) {
              final t = JamaatTimesService.instance.getTimingForId(m.id) ?? m.defaultTimings;
              final name = m.localizedNames[settings.language] ?? m.nameKey;
              final address = m.localizedAddresses[settings.language] ?? m.addressKey;

              String timeHighlight = '';
              if (res.highlightedPrayer != null) {
                final p = res.highlightedPrayer!.toLowerCase();
                String timeVal = '';
                if (p == 'fajr') {
                  timeVal = t.fajr;
                } else if (p == 'zuhr') {
                  timeVal = t.zuhar;
                } else if (p == 'asr') {
                  timeVal = t.asar;
                } else if (p == 'maghrib') {
                  timeVal = t.maghrib;
                } else if (p == 'isha') {
                  timeVal = t.isha;
                } else if (p == 'jummah') {
                  timeVal = t.jummah;
                }
                timeHighlight = '${res.highlightedPrayer!.toUpperCase()}: $timeVal';
              } else {
                timeHighlight = 'Fajr ${t.fajr} • Isha ${t.isha}';
              }

              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Material(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showMasjidDetailsSheet(
                      m,
                      t,
                      settings,
                      isDark,
                      primaryColor,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.04),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.mosque_rounded, size: 16, color: primaryColor),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: textColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (address.isNotEmpty)
                                  Text(
                                    address,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: subTextColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: primaryColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              timeHighlight,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: primaryColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: subTextColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
            if (res.masjids!.length > 8)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: Text(
                    '+${res.masjids!.length - 8} ${_t(
                      settings,
                      en: 'more mosques',
                      ur: 'مزید مساجد',
                      sd: 'وڌيڪ مسجدون',
                      ar: 'مساجد أخرى',
                      hi: 'और मस्जिदें',
                      bn: 'টি আরও মসজিদ',
                      tr: 'cami daha',
                      id: 'masjid lainnya',
                      fr: 'autres mosquées',
                      fa: 'مسجد دیگر',
                    )}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: subTextColor,
                      fontStyle: FontStyle.italic,
                      fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _showMasjidDetailsSheet(
    JamaatMasjidInfo masjid,
    JamaatTiming timing,
    SettingsProvider settings,
    bool isDark,
    Color primaryColor,
  ) {
    final name = masjid.localizedNames[settings.language] ?? masjid.nameKey;
    final address = masjid.localizedAddresses[settings.language] ?? masjid.addressKey;
    final cityBadge = masjid.city == 'karachi'
        ? _t(
            settings,
            en: 'Karachi Mosque',
            ur: 'کراچی مسجد',
            sd: 'ڪراچي مسجد',
            ar: 'مسجد كراتشي',
            hi: 'कराची मस्जिद',
            bn: 'করাচি মসজিদ',
            tr: 'Karaçi Camii',
            id: 'Masjid Karachi',
            fr: 'Mosquée de Karachi',
            fa: 'مسجد کراچی',
          )
        : _t(
            settings,
            en: 'Sukkur Mosque',
            ur: 'سکھر مسجد',
            sd: 'سکر مسجد',
            ar: 'مسجد سكر',
            hi: 'सुक्कुर मस्जिद',
            bn: 'সুক্কুর মসজিদ',
            tr: 'Sukkur Camii',
            id: 'Masjid Sukkur',
            fr: 'Mosquée de Sukkur',
            fa: 'مسجد سکر',
          );

    final sheetBg = isDark ? const Color(0xFF1A1D24) : Colors.white;
    final tileBg = isDark ? const Color(0xFF232730) : const Color(0xFFF4F6FA);
    final textColor = isDark ? Colors.white : Colors.black87;
    final subTextColor = isDark ? Colors.white60 : Colors.black54;

    final entries = [
      MapEntry(_t(settings, en: 'Fajr', ur: 'فجر', sd: 'فجر', ar: 'الفجر', hi: 'फ़ज्र', bn: 'ফজর', tr: 'Fecir', id: 'Subuh', fr: 'Fajr', fa: 'فجر'), timing.fajr),
      MapEntry(_t(settings, en: 'Zuhr', ur: 'ظہر', sd: 'ظهر', ar: 'الظهر', hi: 'ज़ुहर', bn: 'যোহর', tr: 'Öğle', id: 'Zuhur', fr: 'Dhuhr', fa: 'ظهر'), timing.zuhar),
      MapEntry(_t(settings, en: 'Asr', ur: 'عصر', sd: 'عصر', ar: 'العصر', hi: 'अस्र', bn: 'আসর', tr: 'İkindi', id: 'Ashar', fr: 'Asr', fa: 'عصر'), timing.asar),
      MapEntry(_t(settings, en: 'Maghrib', ur: 'مغرب', sd: 'مغرب', ar: 'المغرب', hi: 'मगरिब', bn: 'মাগরিব', tr: 'Akşam', id: 'Magrib', fr: 'Maghrib', fa: 'مغرب'), timing.maghrib),
      MapEntry(_t(settings, en: 'Isha', ur: 'عشاء', sd: 'عشاء', ar: 'العشاء', hi: 'इशा', bn: 'এশা', tr: 'Yatsı', id: 'Isya', fr: 'Isha', fa: 'عشاء'), timing.isha),
      MapEntry(_t(settings, en: 'Jummah', ur: 'جمعہ', sd: 'جمعو', ar: 'الجمعة', hi: 'जुमा', bn: 'জুমুআ', tr: 'Cuma', id: 'Jumat', fr: 'Vendredi', fa: 'جمعه'), timing.jummah),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.mosque_rounded, size: 22, color: primaryColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        if (address.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              address,
                              style: TextStyle(fontSize: 12.5, color: subTextColor),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      cityBadge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.7,
                children: entries.map((e) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: tileBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          e.key,
                          style: TextStyle(fontSize: 12.5, color: subTextColor, fontWeight: FontWeight.w500),
                        ),
                        Text(
                          e.value.isNotEmpty ? e.value : '—',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textColor),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.onSelectTab != null) ...[
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          JamaatTimesService.instance.setSelectedCity(masjid.city);
                          Navigator.pop(ctx);
                          Navigator.pop(context);
                          widget.onSelectTab!(8);
                        },
                        icon: const Icon(Icons.mosque_rounded, size: 16),
                        label: Text(
                          _t(
                            settings,
                            en: 'Open Jama\'at Tab',
                            ur: 'جماعت ٹیب کھولیں',
                            sd: 'جماعت ٽئب کوليو',
                            ar: 'فتح تبويب الجماعة',
                            hi: 'जमाअत टैब खोलें',
                            bn: 'জামাত ট্যাব খুলুন',
                            tr: 'Cemaat Sekmesini Aç',
                            id: 'Buka Tab Jamaah',
                            fr: 'Ouvrir l\'onglet Jama\'at',
                            fa: 'باز کردن تب جماعت',
                          ),
                          style: TextStyle(
                            fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textColor,
                        side: BorderSide(color: isDark ? Colors.white24 : Colors.black26),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(
                        _t(
                          settings,
                          en: 'Close',
                          ur: 'بند کریں',
                          sd: 'بند ڪريو',
                          ar: 'إغلاق',
                          hi: 'बंद करें',
                          bn: 'বন্ধ করুন',
                          tr: 'Kapat',
                          id: 'Tutup',
                          fr: 'Fermer',
                          fa: 'بستن',
                        ),
                        style: TextStyle(
                          fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
