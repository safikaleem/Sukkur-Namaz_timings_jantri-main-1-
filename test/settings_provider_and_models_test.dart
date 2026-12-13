import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/models/namaz_timing.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/utils/prayer_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DayTiming & PrayerTime & displayKeyFor', () {
    const sampleDay = DayTiming(
      day: 15,
      subahSadiq: '04:30',
      tuluAftab: '05:55',
      ishraq: '06:15',
      zawalAftab: '12:25',
      mislEAwwal: '03:50',
      asrHanafi: '05:00',
      maghrib: '07:05',
      isha: '08:30',
    );

    test('exposes aliases, prayers list, prayerDateTime, and displayKeyFor', () {
      expect(sampleDay.fajr, '04:30');
      expect(sampleDay.sunrise, '05:55');
      expect(sampleDay.zuhr, '12:25');
      expect(sampleDay.asr, '05:00');
      expect(sampleDay.prayers.length, 5);

      final dt = sampleDay.prayerDateTime('04:30');
      expect(dt.hour, 4);
      expect(dt.minute, 30);
      final badDt = sampleDay.prayerDateTime('invalid');
      expect(badDt.hour, 0);

      expect(displayKeyFor('Asr Hanafi', isCalculated: true), 'Asr');
      expect(displayKeyFor('Asr Hanafi', isCalculated: false), 'Asr Hanafi');
      expect(displayKeyFor('Maghrib', isCalculated: true), 'Maghrib');
    });

    test('PrayerTime localizedName covers all prayers in sindhi, arabic, urdu, english', () {
      for (final p in [...sampleDay.jantriTimings, ...sampleDay.prayers, ...sampleDay.worldTimings]) {
        for (final lang in ['sindhi', 'arabic', 'urdu', 'english', 'french', 'turkish']) {
          expect(p.localizedName(lang), isNotEmpty);
        }
        expect(p.toDateTime(), isA<DateTime>());
        expect(p.displayTime, isNotEmpty);
      }
      const badTime = PrayerTime(name: 'Fajar', urduName: 'فجر', time: 'bad', is24Hour: true);
      expect(badTime.displayTime, 'bad');
      expect(badTime.displayIsPm, isFalse);
      expect(badTime.toDateTime().hour, 0);
    });
  });

  group('computePrayerState full-day transitions', () {
    const jantriDay = DayTiming(
      day: 15,
      subahSadiq: '04:30',
      tuluAftab: '05:55',
      ishraq: '06:15',
      zawalAftab: '12:25',
      mislEAwwal: '03:50',
      asrHanafi: '05:00',
      maghrib: '07:05',
      isha: '08:30',
    );

    const calcDay = DayTiming(
      day: 15,
      subahSadiq: '04:30',
      tuluAftab: '06:00',
      ishraq: '06:20',
      zawalAftab: '12:30',
      mislEAwwal: '15:50',
      asrHanafi: '17:00',
      maghrib: '19:05',
      isha: '20:30',
      isCalculated: true,
    );

    test('walks every time window of a Sukkur Jantri day', () {
      final times = [
        DateTime(2026, 6, 15, 0, 30),  // midnight -> subah
        DateTime(2026, 6, 15, 4, 31),  // subah -> subah+3
        DateTime(2026, 6, 15, 4, 34),  // subah+3 -> fajar
        DateTime(2026, 6, 15, 4, 45),  // fajar -> tulu-40
        DateTime(2026, 6, 15, 5, 30),  // tulu-40 -> tulu
        DateTime(2026, 6, 15, 6, 0),   // tulu -> tulu+7
        DateTime(2026, 6, 15, 6, 10),  // tulu+7 -> ishraq
        DateTime(2026, 6, 15, 7, 30),  // ishraq -> 09:30
        DateTime(2026, 6, 15, 10, 30), // 09:30 -> zawal
        DateTime(2026, 6, 15, 12, 26), // zawal -> zawal+3
        DateTime(2026, 6, 15, 12, 29), // zawal+3 -> zuhar
        DateTime(2026, 6, 15, 13, 30), // zuhar -> misl-30
        DateTime(2026, 6, 15, 15, 35), // misl-30 -> misl
        DateTime(2026, 6, 15, 16, 0),  // misl -> asr-30
        DateTime(2026, 6, 15, 16, 45), // asr-30 -> asr
        DateTime(2026, 6, 15, 17, 30), // asr -> maghrib-40
        DateTime(2026, 6, 15, 18, 45), // maghrib-40 -> maghrib
        DateTime(2026, 6, 15, 19, 20), // maghrib -> isha-40
        DateTime(2026, 6, 15, 20, 10), // isha-40 -> isha
        DateTime(2026, 6, 15, 22, 0),  // isha -> midnight
      ];

      for (final t in times) {
        final res = computePrayerState(t, jantriDay);
        expect(res, isNotNull, reason: 'Failed at $t');
        expect(res!.duration.isNegative, isFalse, reason: 'Negative duration at $t');
      }
    });

    test('walks every time window of a calculated world city day', () {
      final times = [
        DateTime(2026, 6, 15, 2, 0),   // before Fajr
        DateTime(2026, 6, 15, 5, 0),   // after Fajr (>40m before Sunrise)
        DateTime(2026, 6, 15, 5, 40),  // within 40m of Sunrise
        DateTime(2026, 6, 15, 7, 30),  // Sunrise -> before 09:30
        DateTime(2026, 6, 15, 10, 30), // after 09:30 -> Zuhar
        DateTime(2026, 6, 15, 14, 0),  // after Zuhar
        DateTime(2026, 6, 15, 16, 40), // within 40m of Asr
        DateTime(2026, 6, 15, 22, 0),  // past Isha
      ];

      for (final t in times) {
        final res = computePrayerState(t, calcDay);
        expect(res, isNotNull, reason: 'Failed at $t');
      }
    });
  });

  group('SettingsProvider extended coverage', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'language_code': 'urdu',
        'dark_mode': true,
        'display_theme_name': DisplayTheme.emeraldMasjid.name,
        'unified_theme': UnifiedTheme.emeraldMasjid.index,
        'hijri_adjustment': 1,
        'quran_type': '15_line',
        'last_read_page_15': 42,
        'last_read_page_16': 100,
        'favorite_masjid_id': 'm1',
        'jamaat_reminders_enabled': false,
        'notifications_enabled': false,
        'auto_silent_enabled': true,
        'auto_silent_mode': 'vibrate',
        'custom_silent_enabled': true,
        'custom_silent_start_hour': 13,
        'custom_silent_start_minute': 15,
        'custom_silent_end_hour': 14,
        'custom_silent_end_minute': 0,
      });
    });

    test('loadFromPrefs restores saved state and themes/decorations work', () async {
      final sp = SettingsProvider();
      await sp.loadFromPrefs();

      expect(sp.language, 'urdu');
      expect(sp.hijriAdjustment, 1);
      expect(sp.autoSilentEnabled, isTrue);
      expect(sp.autoSilentMode, 'vibrate');
      expect(sp.customSilentEnabled, isTrue);
      expect(sp.customSilentStartHour, 13);
      expect(sp.favoriteMasjidId, 'm1');
      expect(sp.localeIdentifier, 'ur');

      // Exercise all UnifiedTheme and DisplayTheme visual accessors
      for (final theme in UnifiedTheme.values) {
        await sp.setUnifiedTheme(theme);
        expect(sp.getThemeDecoration(false), isA<Decoration>());
        expect(sp.getThemeDecoration(true), isA<Decoration>());
        expect(sp.displayThemeNavBar(false), isA<Color>());
        expect(sp.displayThemeNavBar(true), isA<Color>());
        expect(sp.displayThemeCardBorder(false), isA<Color>());
        expect(sp.displayThemeCardBorder(true), isA<Color>());
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });

    test('Quran reading position, surah progress, parah progress, and book pages', () async {
      final sp = SettingsProvider();
      await sp.loadFromPrefs();

      await sp.updateReadingPosition(pageNumber: 55, quranType: '15_line', parahNumber: 3);
      await sp.updateReadingPosition(pageNumber: 60, quranType: '15_line', surahNumber: 2);
      await sp.updateReadingPosition(pageNumber: 120, quranType: '16_line', parahNumber: 6);
      await sp.updateReadingPosition(pageNumber: 125, quranType: '16_line', surahNumber: 4);

      await sp.updateSurahProgress(2, 50);
      await sp.updateSurahProgress(2, 10); // smaller ayah shouldn't overwrite
      await sp.updateParahProgress(3, 58);

      await sp.updateMunajatReadingPosition(12);
      await sp.updateAhmiyatRamzanReadingPosition(9);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('last_read_page_15'), 58);
      expect(prefs.getInt('last_read_page_16'), 125);
      expect(prefs.getInt('munajat_last_page'), 12);
      expect(prefs.getInt('ahmiyat_ramzan_last_page'), 9);
    });

    test('silent settings, calculation method, and forgetWorldCity', () async {
      final sp = SettingsProvider();
      await sp.loadFromPrefs();

      await sp.setAutoSilentEnabled(false);
      await sp.setAutoSilentMode('silent');
      await sp.setAutoSilentPrayerEnabled('Fajar', true);
      await sp.setAutoSilentOffset('Fajar', 15);
      await sp.setCustomSilentEnabled(false);
      await sp.setCustomSilentTimes(
        startHour: 22,
        startMinute: 30,
        endHour: 23,
        endMinute: 45,
      );
      expect(sp.customSilentStartHour, 22);
      expect(sp.customSilentEndMinute, 45);

      await sp.setCalculationMethod('muslim_world_league');
      expect(sp.calculationMethod, 'muslim_world_league');

      await sp.setWorldAlertsFollowDevice(true);
      expect(sp.worldAlertsFollowDevice, isTrue);

      await sp.forgetWorldCity();
      expect(sp.cityName, isNull);
      expect(sp.locationMode, LocationMode.sukkur);

      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
  });
}
