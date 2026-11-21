import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/services/offline_assistant_service.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('OfflineAssistantService Quran & Parah Tests', () {
    final assistant = OfflineAssistantService.instance;
    final settings = SettingsProvider();

    test('Identifies Surah Yasin by phonetic variations', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open surah yasin', settings: settings);
      expect(r1.type, AssistantResultType.quranSurah);
      expect(r1.quranSurahNumber, 36);

      final r2 = await assistant.processQuery(rawQuery: 'surah yaseen', settings: settings);
      expect(r2.type, AssistantResultType.quranSurah);
      expect(r2.quranSurahNumber, 36);

      final r3 = await assistant.processQuery(rawQuery: 'سورۃ یس', settings: settings);
      expect(r3.type, AssistantResultType.quranSurah);
      expect(r3.quranSurahNumber, 36);
    });

    test('Identifies Surah by number', () async {
      final r = await assistant.processQuery(rawQuery: 'surah 67', settings: settings);
      expect(r.type, AssistantResultType.quranSurah);
      expect(r.quranSurahNumber, 67);
    });

    test('Identifies Parah by number', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open parah 1', settings: settings);
      expect(r1.type, AssistantResultType.quranParah);
      expect(r1.quranParahNumber, 1);

      final r2 = await assistant.processQuery(rawQuery: 'juz 30', settings: settings);
      expect(r2.type, AssistantResultType.quranParah);
      expect(r2.quranParahNumber, 30);

      final r3 = await assistant.processQuery(rawQuery: 'پارہ 30', settings: settings);
      expect(r3.type, AssistantResultType.quranParah);
      expect(r3.quranParahNumber, 30);

      final r4 = await assistant.processQuery(rawQuery: 'sipara 15', settings: settings);
      expect(r4.type, AssistantResultType.quranParah);
      expect(r4.quranParahNumber, 15);
    });

    test('Identifies Parah by name', () async {
      final r1 = await assistant.processQuery(rawQuery: 'alif lam meem', settings: settings);
      expect(r1.type, AssistantResultType.quranParah);
      expect(r1.quranParahNumber, 1);

      final r2 = await assistant.processQuery(rawQuery: 'tabarakallazi', settings: settings);
      expect(r2.type, AssistantResultType.quranParah);
      expect(r2.quranParahNumber, 29);

      final r3 = await assistant.processQuery(rawQuery: 'juz amma', settings: settings);
      expect(r3.type, AssistantResultType.quranParah);
      expect(r3.quranParahNumber, 30);
    });

    test('General Quran request returns choice', () async {
      final r = await assistant.processQuery(rawQuery: 'open quran', settings: settings);
      expect(r.type, AssistantResultType.quranSurah);
      expect(r.targetTabIndex, 4);
    });

    test('Identifies specific Manzils in Munajat-e-Maqbool', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open manzil 1', settings: settings);
      expect(r1.routeName, 'munajat_manzil');
      expect(r1.bookPageNumber, 10);

      final r2 = await assistant.processQuery(rawQuery: '2nd manzil', settings: settings);
      expect(r2.routeName, 'munajat_manzil');
      expect(r2.bookPageNumber, 28);

      final r3 = await assistant.processQuery(rawQuery: 'ساتویں منزل', settings: settings);
      expect(r3.routeName, 'munajat_manzil');
      expect(r3.bookPageNumber, 120);
    });

    test('Identifies Munajat-e-Maqbool Index query', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open munajat', settings: settings);
      expect(r1.routeName, 'munajat_index');

      final r2 = await assistant.processQuery(rawQuery: 'مناجات مقبول کھولیں', settings: settings);
      expect(r2.routeName, 'munajat_index');
    });

    test('Identifies Ahmiyat-e-Ramzan chapters and index', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open ahmiyat ramzan chapter 2', settings: settings);
      expect(r1.routeName, 'ahmiyat_ramzan_topic');
      expect(r1.bookPageNumber, 8);

      final r2 = await assistant.processQuery(rawQuery: 'open ehmiyat ramzan', settings: settings);
      expect(r2.routeName, 'ahmiyat_ramzan_index');

      final r3 = await assistant.processQuery(rawQuery: 'اہمیت رمضان کھولیں', settings: settings);
      expect(r3.routeName, 'ahmiyat_ramzan_index');
    });

    test('Developer & Launch Date queries', () async {
      final r1 = await assistant.processQuery(rawQuery: 'who is developer', settings: settings);
      expect(r1.routeName, 'about');
      expect(r1.conversationalReply, contains('Dr. Safiullah Kaleem'));
      expect(r1.conversationalReply, contains('July 2026'));

      final r2 = await assistant.processQuery(rawQuery: 'ڈویلپر کون ہے', settings: settings);
      expect(r2.routeName, 'about');

      final r3 = await assistant.processQuery(rawQuery: 'when was it made', settings: settings);
      expect(r3.routeName, 'about');
      expect(r3.conversationalReply, contains('July 2026'));
    });

    test('Hazrat Dr Hafeezullah queries (no mazar, only qabar in Urdu)', () async {
      final r1 = await assistant.processQuery(rawQuery: 'who is dr hafeez ullah', settings: settings);
      expect(r1.routeName, 'about');
      expect(r1.conversationalReply, contains('Jannat-ul-Baqi'));

      final r2 = await assistant.processQuery(rawQuery: 'ڈاکٹر حفیظ اللہ کون ہیں', settings: settings);
      expect(r2.routeName, 'about');
      expect(r2.conversationalReply, contains('آپ کی قبر مبارک'));
      expect(r2.conversationalReply.contains('مزار'), isFalse);
    });

    test('Purpose / Why it is made queries (no ads mentioned)', () async {
      final r1 = await assistant.processQuery(rawQuery: 'why it is made', settings: settings);
      expect(r1.routeName, 'about');
      expect(r1.conversationalReply.toLowerCase().contains('ad free'), isFalse);
      expect(r1.conversationalReply.toLowerCase().contains('no ads'), isFalse);

      final r2 = await assistant.processQuery(rawQuery: 'یہ ایپ کیوں بنائی گئی', settings: settings);
      expect(r2.routeName, 'about');
      expect(r2.conversationalReply.contains('اشتہار'), isFalse);
    });

    test('Instructions / Hidayat queries', () async {
      final r1 = await assistant.processQuery(rawQuery: 'open instructions', settings: settings);
      expect(r1.routeName, 'hidayat');

      final r2 = await assistant.processQuery(rawQuery: 'ہدایات کھولیں', settings: settings);
      expect(r2.routeName, 'hidayat');
    });

    test('Scope: Sukkur vs Whole World queries', () async {
      final r1 = await assistant.processQuery(rawQuery: 'is this app for sukkur', settings: settings);
      expect(r1.routeName, 'city_search');
      expect(r1.conversationalReply, contains('whole world'));

      final r2 = await assistant.processQuery(rawQuery: 'کیا یہ ایپ صرف سکھر کے لیے ہے', settings: settings);
      expect(r2.routeName, 'city_search');
      expect(r2.conversationalReply, contains('پوری دنیا'));
    });

    test('How to add masjid & more information queries', () async {
      final r1 = await assistant.processQuery(rawQuery: 'how to add masjid in this app', settings: settings);
      expect(r1.routeName, 'contact_options');
      expect(r1.conversationalReply, contains('00923317127861'));
      expect(r1.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r1.conversationalReply, contains('Area/Address'));
      expect(r1.conversationalReply.contains('Area/Address in Sukkur'), isFalse);

      final r2 = await assistant.processQuery(rawQuery: 'نئی مسجد کیسے شامل کریں', settings: settings);
      expect(r2.routeName, 'contact_options');
      expect(r2.conversationalReply, contains('00923317127861'));
      expect(r2.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r2.conversationalReply, contains('علاقہ/پتہ'));
      expect(r2.conversationalReply.contains('سکھر میں علاقہ'), isFalse);

      final r3 = await assistant.processQuery(rawQuery: 'more information about app', settings: settings);
      expect(r3.routeName, 'contact_options');
      expect(r3.conversationalReply, contains('00923317127861'));
      expect(r3.conversationalReply, contains('mmsafiullah@yahoo.com'));
    });
  });
}
