import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/services/offline_assistant_service.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('Wrong timing report', () {
    final assistant = OfflineAssistantService.instance;
    final settings = SettingsProvider();

    const queries = [
      'how to report wrong timings',
      'wrong jamat timings',
      'wrong prayer time',
      'incorrect jamat time',
      'how to correct wrong timing',
      'incorrect timing',
      'wrong darul islam asr time',
      'incorrect bab e rehmat fajar time',
      'jamat ka time galat hai',
      'وقت غلط ہے',
    ];

    for (final q in queries) {
      test('"$q" -> contact developer', () async {
        final r = await assistant.processQuery(rawQuery: q, settings: settings);
        expect(r.conversationalReply,
            contains(OfflineAssistantService.developerWhatsApp));
        expect(r.conversationalReply,
            contains(OfflineAssistantService.developerEmail));
        expect(r.conversationalReply.toLowerCase(),
            contains('pin'));
        expect(r.conversationalReply.toLowerCase(),
            contains('committee login'));
      });
    }

    test('change jamat time queries guide user to ask PIN and enter in committee login', () async {
      final r1 = await assistant.processQuery(rawQuery: 'how to change jamat time', settings: settings);
      expect(r1.conversationalReply, contains('00923317127861'));
      expect(r1.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r1.conversationalReply, contains('Masjid Committee Login'));
      expect(r1.conversationalReply, contains('PIN'));

      final r2 = await assistant.processQuery(rawQuery: 'change jamat time', settings: settings);
      expect(r2.conversationalReply, contains('00923317127861'));
      expect(r2.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r2.conversationalReply, contains('Masjid Committee Login'));
      expect(r2.conversationalReply, contains('PIN'));

      final r3 = await assistant.processQuery(rawQuery: 'جماعت کا وقت کیسے تبدیل کریں', settings: settings);
      expect(r3.conversationalReply, contains('00923317127861'));
      expect(r3.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r3.conversationalReply, contains('مسجد کمیٹی لاگ ان'));

      // Roman Urdu query
      final r4 = await assistant.processQuery(rawQuery: 'jamat time kaise change kare', settings: settings);
      expect(r4.conversationalReply, contains('00923317127861'));
      expect(r4.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r4.conversationalReply, contains('Masjid Committee Login'));
      expect(r4.conversationalReply, contains('PIN'));
      expect(r4.conversationalReply, contains('Apni masjid ke auqat-e-jamat tabdeel'));

      // Roman Urdu wrong time query
      final r5 = await assistant.processQuery(rawQuery: 'jamat ka time galat hai theek kaise kare', settings: settings);
      expect(r5.conversationalReply, contains('+92 331 7127861'));
      expect(r5.conversationalReply, contains('mmsafiullah@yahoo.com'));
      expect(r5.conversationalReply, contains('Masjid Committee Login'));
      expect(r5.conversationalReply, contains('PIN'));
      expect(r5.conversationalReply, contains('Masjid ke galat auqat-e-jamat durust'));
    });

    test('normal masjid query is not treated as a report', () async {
      final r = await assistant.processQuery(
          rawQuery: 'darul islam asr time', settings: settings);
      expect(r.conversationalReply,
          isNot(contains(OfflineAssistantService.developerEmail)));
    });
  });
}
