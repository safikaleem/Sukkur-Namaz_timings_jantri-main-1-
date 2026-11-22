import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/models/namaz_timing.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/utils/prayer_state.dart';
import 'package:sukkur_prayer_timings/widgets/live_prayer_sky_banner.dart';

DayTiming buildSukkurTiming() => const DayTiming(
      day: 21,
      subahSadiq: '05:25',
      tuluAftab: '06:49',
      ishraq: '07:02',
      zawalAftab: '12:10',
      mislEAwwal: '03:11',
      asrHanafi: '03:55',
      maghrib: '05:34',
      isha: '06:53',
      isCalculated: false,
    );

DayTiming buildWorldTiming() => const DayTiming(
      day: 21,
      subahSadiq: '05:30',
      tuluAftab: '06:50',
      ishraq: '07:05',
      zawalAftab: '12:20',
      mislEAwwal: '15:20',
      asrHanafi: '16:00',
      maghrib: '17:40',
      isha: '19:00',
      isCalculated: true,
    );

Widget wrapBanner({
  required DayTiming dayTiming,
  required PrayerStateResult prayerState,
  required SettingsProvider settings,
  DateTime? now,
}) {
  return MaterialApp(
    home: Scaffold(
      body: LivePrayerSkyBanner(
        dayTiming: dayTiming,
        prayerState: prayerState,
        now: now ?? DateTime(2026, 11, 21, 12, 0),
        settings: settings,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LivePrayerSkyBanner - Sukkur Mode Tests', () {
    testWidgets('Fajar shows Start = Fajar (05:31 AM) and End = Tulu Aftab (06:49 AM)',
        (tester) async {
      final timing = buildSukkurTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 10),
        ),
        settings: settings,
      ));

      expect(find.text('05:31 AM'), findsOneWidget);
      expect(find.text('06:49 AM'), findsOneWidget);
    });

    testWidgets('Zawal shows Start = 12:10 PM and End = 12:15 PM', (tester) async {
      final timing = buildSukkurTiming();
      final zawalPrayer = timing.allTimings.firstWhere((p) => p.name == 'Zawal');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: zawalPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 2),
        ),
        settings: settings,
      ));

      expect(find.text('12:10 PM'), findsOneWidget);
      expect(find.text('12:15 PM'), findsOneWidget);
    });

    testWidgets('Zuhar shows Start = 12:15 PM and End = 03:11 PM', (tester) async {
      final timing = buildSukkurTiming();
      final zuharPrayer = timing.allTimings.firstWhere((p) => p.name == 'Zuhar');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: zuharPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 30),
        ),
        settings: settings,
      ));

      expect(find.text('12:15 PM'), findsOneWidget);
      expect(find.text('03:11 PM'), findsOneWidget);
    });

    testWidgets('Misl Awwal shows Start = 03:11 PM and End = 03:55 PM', (tester) async {
      final timing = buildSukkurTiming();
      final mislPrayer = timing.allTimings.firstWhere((p) => p.name == 'Misl Awwal');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: mislPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 10),
        ),
        settings: settings,
      ));

      expect(find.text('03:11 PM'), findsOneWidget);
      expect(find.text('03:55 PM'), findsOneWidget);
    });

    testWidgets('Asr Hanafi shows Start = 03:55 PM and End = 05:34 PM', (tester) async {
      final timing = buildSukkurTiming();
      final asrPrayer = timing.allTimings.firstWhere((p) => p.name == 'Asr Hanafi');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: asrPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 20),
        ),
        settings: settings,
      ));

      expect(find.text('03:55 PM'), findsOneWidget);
      expect(find.text('05:34 PM'), findsOneWidget);
    });

    testWidgets('Maghrib shows Start = 05:34 PM and End = 06:53 PM', (tester) async {
      final timing = buildSukkurTiming();
      final maghribPrayer = timing.allTimings.firstWhere((p) => p.name == 'Maghrib');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: maghribPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 15),
        ),
        settings: settings,
      ));

      expect(find.text('05:34 PM'), findsOneWidget);
      expect(find.text('06:53 PM'), findsOneWidget);
    });

    testWidgets('Isha shows Start = 06:53 PM and End = 05:25 AM (next morning Intiha e Sehar)',
        (tester) async {
      final timing = buildSukkurTiming();
      final ishaPrayer = timing.allTimings.firstWhere((p) => p.name == 'Isha');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: ishaPrayer,
          isElapsed: true,
          duration: const Duration(hours: 2),
        ),
        settings: settings,
      ));

      expect(find.text('06:53 PM'), findsOneWidget);
      expect(find.text('05:25 AM'), findsOneWidget);
    });

    testWidgets('Tulu Aftab shows advisory (Forbidden time for prayer) in Sukkur mode',
        (tester) async {
      final timing = buildSukkurTiming();
      final tuluPrayer = timing.allTimings.firstWhere((p) => p.name == 'Tulu Aftab');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: tuluPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 5),
        ),
        settings: settings,
      ));

      expect(find.text('(Forbidden time for prayer)'), findsOneWidget);
    });

    testWidgets('Before Intiha e Sehar (night countdown), shows Isha start & Intiha e Sehar end without advisory',
        (tester) async {
      final timing = buildSukkurTiming();
      final seharPrayer = timing.allTimings.firstWhere((p) => p.name == 'Intiha e Sehar');
      final settings = SettingsProvider();

      // At 00:20 AM (5 hours before Intiha e Sehar)
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 0, 20),
        prayerState: PrayerStateResult(
          prayer: seharPrayer,
          isElapsed: false, // counting down to Intiha e Sehar
          duration: const Duration(hours: 5, minutes: 5),
        ),
        settings: settings,
      ));

      // Advisory should NOT be shown
      expect(find.text('(Please close your fast / stop eating)'), findsNothing);
      // Instead, Isha start & Intiha e Sehar end times should be shown
      expect(find.text('06:53 PM'), findsOneWidget);
      expect(find.text('05:25 AM'), findsOneWidget);
    });

    testWidgets('During Intiha e Sehar window (05:25 to 05:31), shows advisory (Please close your fast / stop eating)',
        (tester) async {
      final timing = buildSukkurTiming();
      final seharPrayer = timing.allTimings.firstWhere((p) => p.name == 'Intiha e Sehar');
      final settings = SettingsProvider();

      // At 05:27 AM (during Intiha e Sehar window)
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 5, 27),
        prayerState: PrayerStateResult(
          prayer: seharPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 2),
        ),
        settings: settings,
      ));

      expect(find.text('(Please close your fast / stop eating)'), findsOneWidget);
    });
  });

  group('LivePrayerSkyBanner - RTL Mirroring Tests', () {
    testWidgets('In Urdu (RTL), Start time is on the right and End time is on the left',
        (tester) async {
      SharedPreferences.setMockInitialValues({'language_code': 'urdu', 'is_urdu': true});
      final timing = buildSukkurTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 10),
        ),
        settings: settings,
      ));

      final startPos = tester.getTopLeft(find.text('05:31 AM'));
      final endPos = tester.getTopLeft(find.text('06:49 AM'));

      // In RTL: End time is on the left (smaller x) and Start time on the right (larger x)
      expect(startPos.dx, greaterThan(endPos.dx));
    });

    testWidgets('In English (LTR), Start time is on the left and End time is on the right',
        (tester) async {
      SharedPreferences.setMockInitialValues({'language_code': 'english'});
      final timing = buildSukkurTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 10),
        ),
        settings: settings,
      ));

      final startPos = tester.getTopLeft(find.text('05:31 AM'));
      final endPos = tester.getTopLeft(find.text('06:49 AM'));

      // In LTR: Start time on the left (smaller x) and End time on the right (larger x)
      expect(startPos.dx, lessThan(endPos.dx));
    });

    testWidgets('Tulu Aftab advisory in Urdu', (tester) async {
      SharedPreferences.setMockInitialValues({'language_code': 'urdu', 'is_urdu': true});
      final timing = buildSukkurTiming();
      final tuluPrayer = timing.allTimings.firstWhere((p) => p.name == 'Tulu Aftab');
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: tuluPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 5),
        ),
        settings: settings,
      ));

      expect(find.text('(نماز کا ممنوع وقت)'), findsOneWidget);
    });

    testWidgets('Intiha e Sehar advisory in Sindhi', (tester) async {
      SharedPreferences.setMockInitialValues({'language_code': 'sindhi', 'is_sindhi': true});
      final timing = buildSukkurTiming();
      final seharPrayer = timing.allTimings.firstWhere((p) => p.name == 'Intiha e Sehar');
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: seharPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 2),
        ),
        settings: settings,
      ));

      expect(find.text('(روزو بند ڪري وٺو)'), findsOneWidget);
    });
  });

  group('LivePrayerSkyBanner - Other Cities (World Mode) Tests', () {
    testWidgets('World mode after 12 AM (Next: Fajar countdown) shows Isha start and Fajar end',
        (tester) async {
      final timing = buildWorldTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();

      // At 00:26 AM in Multan
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 22, 0, 26),
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: false, // Next: Fajar countdown
          duration: const Duration(hours: 4, minutes: 55),
        ),
        settings: settings,
      ));

      // Should show Isha start (07:00 PM) and Fajar end (05:30 AM)
      expect(find.text('07:00 PM'), findsOneWidget);
      expect(find.text('05:30 AM'), findsOneWidget);
      // Should NOT show Sunrise (06:50 AM)
      expect(find.text('06:50 AM'), findsNothing);
    });

    testWidgets('World mode when Fajar starts shows Fajar start and Sunrise end', (tester) async {
      final timing = buildWorldTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 22, 5, 35),
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: true, // Current: Fajar
          duration: const Duration(minutes: 5),
        ),
        settings: settings,
      ));

      expect(find.text('05:30 AM'), findsOneWidget);
      expect(find.text('06:50 AM'), findsOneWidget);
    });

    testWidgets('World mode shows Zuhar start and end (Asr)', (tester) async {
      final timing = buildWorldTiming();
      final zuharPrayer = timing.allTimings.firstWhere((p) => p.name == 'Zuhar');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        prayerState: PrayerStateResult(
          prayer: zuharPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 10),
        ),
        settings: settings,
      ));

      expect(find.text('12:20 PM'), findsOneWidget);
      expect(find.text('04:00 PM'), findsOneWidget);
    });

    testWidgets('World mode countdown to Maghrib shows current Asr window (not Maghrib to Isha)',
        (tester) async {
      final timing = buildWorldTiming();
      final maghribPrayer = timing.allTimings.firstWhere((p) => p.name == 'Maghrib');
      final settings = SettingsProvider();

      // Countdown to Maghrib
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 17, 20),
        prayerState: PrayerStateResult(
          prayer: maghribPrayer,
          isElapsed: false,
          duration: const Duration(minutes: 20),
        ),
        settings: settings,
      ));

      // Current running Asr times: Start = 04:00 PM, End = 05:40 PM
      expect(find.text('04:00 PM'), findsOneWidget);
      expect(find.text('05:40 PM'), findsOneWidget);
      // Future Isha time must NOT be shown
      expect(find.text('07:00 PM'), findsNothing);
    });

    testWidgets('World mode Sunrise advisory shows during first 12 minutes only',
        (tester) async {
      final timing = buildWorldTiming();
      final tuluPrayer = timing.allTimings.firstWhere((p) => p.name == 'Tulu Aftab');
      final settings = SettingsProvider();

      // Sunrise is at 06:50 AM. At 06:58 AM (8 min after sunrise): advisory is shown
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 6, 58),
        prayerState: PrayerStateResult(
          prayer: tuluPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 8),
        ),
        settings: settings,
      ));

      expect(find.text('(Forbidden time for prayer)'), findsOneWidget);

      // At 07:03 AM (13 min after sunrise, >12 min): advisory disappears
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 7, 3),
        prayerState: PrayerStateResult(
          prayer: tuluPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 13),
        ),
        settings: settings,
      ));

      expect(find.text('(Forbidden time for prayer)'), findsNothing);
    });

    testWidgets('Sukkur mode countdown to Maghrib shows Asr Hanafi start and Maghrib end',
        (tester) async {
      final timing = buildSukkurTiming();
      final maghribPrayer = timing.allTimings.firstWhere((p) => p.name == 'Maghrib');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 17, 10),
        prayerState: PrayerStateResult(
          prayer: maghribPrayer,
          isElapsed: false, // Next: Maghrib countdown
          duration: const Duration(minutes: 24),
        ),
        settings: settings,
      ));

      // Current running Asr Hanafi: Start = 03:55 PM, End = 05:34 PM
      expect(find.text('03:55 PM'), findsOneWidget);
      expect(find.text('05:34 PM'), findsOneWidget);
      // Future Isha time must NOT be shown
      expect(find.text('06:53 PM'), findsNothing);
    });

    testWidgets('Sukkur mode Ishraq shows NO start/end time and NO advisory sentence',
        (tester) async {
      final timing = buildSukkurTiming();
      final ishraqPrayer = timing.allTimings.firstWhere((p) => p.name == 'Ishraq');
      final settings = SettingsProvider();

      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 7, 15),
        prayerState: PrayerStateResult(
          prayer: ishraqPrayer,
          isElapsed: true,
          duration: const Duration(minutes: 13),
        ),
        settings: settings,
      ));

      // No start or end time
      expect(find.text('07:02 AM'), findsNothing);
      expect(find.text('(Forbidden time for prayer)'), findsNothing);
    });

    testWidgets('Other cities (World Mode) NEVER shows Intiha e Sehar note',
        (tester) async {
      final timing = buildWorldTiming();
      final fajarPrayer = timing.allTimings.firstWhere((p) => p.name == 'Fajar');
      final settings = SettingsProvider();

      // At 05:25 AM in World Mode (before Fajr at 05:30)
      await tester.pumpWidget(wrapBanner(
        dayTiming: timing,
        now: DateTime(2026, 11, 21, 5, 25),
        prayerState: PrayerStateResult(
          prayer: fajarPrayer,
          isElapsed: false,
          duration: const Duration(minutes: 5),
        ),
        settings: settings,
      ));

      expect(find.text('(Please close your fast / stop eating)'), findsNothing);
      expect(find.text('(روزہ بند کر لیجیے)'), findsNothing);
    });
  });
}
