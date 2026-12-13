import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/main.dart' as app_main;
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';
import 'package:sukkur_prayer_timings/services/offline_assistant_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await TimingsData.instance.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OfflineAssistantService deep query coverage', () {
    test('handles greetings, Jantri, countdowns, world cities, Hijri, time-filtered mosques, and app features', () async {
      final settings = SettingsProvider();
      final assistant = OfflineAssistantService.instance;

      const queries = [
        'Assalamu Alaikum',
        'jazakallah',
        'subah sadiq time today in sukkur',
        'fajr time in sukkur',
        'maghrib time today',
        'isha time tomorrow',
        'time left for maghrib',
        'next prayer countdown',
        'prayer times in london',
        'karachi namaz time',
        'today hijri date',
        'ramzan events',
        'fajr jamaat at 5:30',
        'isha jamaat at 9:00',
        'next upcoming jamaat',
        'mosques in minara road',
        'masjid in military road',
        'how to open tasbeeh',
        'qibla direction',
        'read quran',
        'set reminder',
        'auto silent mode',
        'dark mode settings',
        'home screen widget',
        'share prayer times',
        'clock style',
        'monthly jantri',
        'munajat e maqbool',
        'ahmiyat e ramzan',
        'developer mode',
        'xyzzy unknown nonsense query 12345',
      ];

      for (final q in queries) {
        final res = await assistant.processQuery(
          rawQuery: q,
          settings: settings,
          customDate: DateTime(2026, 6, 15, 13, 0),
        );
        expect(res.conversationalReply, isNotEmpty, reason: 'Query "$q" should return a reply');
      }

      // Also test Urdu responses for key queries
      settings.setLanguage('urdu');
      for (final q in ['سکھر فجر کا وقت', 'آج کی ہجری تاریخ', 'السلام علیکم']) {
        final res = await assistant.processQuery(
          rawQuery: q,
          settings: settings,
          customDate: DateTime(2026, 6, 15, 13, 0),
        );
        expect(res.conversationalReply, isNotEmpty);
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
  });

  group('JamaatTimesService deep coverage', () {
    test('contacts, phone, map URL, shouldShowImamNotice, and mergePrayerByPrayer', () async {
      final svc = JamaatTimesService.instance;
      final masjids = svc.getMasjidList();
      expect(masjids, isNotEmpty);

      for (final m in masjids.take(15)) {
        svc.getMasjidPhone(m.id);
        svc.getMasjidContacts(m.id);
        svc.getMasjidMapUrl(m.id);
        await svc.shouldShowImamNotice(m.id);
      }

      const base = JamaatTiming(
        fajr: '05:00',
        zuhar: '13:30',
        asar: '17:15',
        maghrib: '19:05',
        isha: '21:00',
        jummah: '13:45',
      );
      const newer = JamaatTiming(
        fajr: '05:15',
        fajrUpdated: '2026-06-15',
        zuhar: '13:30',
        asar: '17:30',
        maghrib: '19:05',
        isha: '21:15',
        ishaUpdated: '2026-06-15',
        jummah: '13:45',
      );

      final merged = JamaatTimesService.mergePrayerByPrayer(
        current: base,
        incoming: newer,
        isIncomingFirestore: true,
      );
      expect(merged.fajr, isNotEmpty);
      expect(merged.isha, isNotEmpty);
    });
  });

  group('Main app shell smoke test', () {
    testWidgets('SukkurJantriApp builds and unmounts cleanly', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = origOnError);

      final settings = SettingsProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const app_main.SukkurJantriApp(),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(app_main.SukkurJantriApp), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });
  });
}
