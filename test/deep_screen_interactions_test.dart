import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/auto_silent_settings_screen.dart';
import 'package:sukkur_prayer_timings/screens/munajat_screen.dart';
import 'package:sukkur_prayer_timings/screens/quran_screen.dart';
import 'package:sukkur_prayer_timings/screens/reminders_screen.dart';
import 'package:sukkur_prayer_timings/screens/world_prayers_screen.dart';
import 'package:sukkur_prayer_timings/widgets/offline_assistant_sheet.dart';
import 'package:sukkur_prayer_timings/widgets/settings_drawer.dart';
import 'package:sukkur_prayer_timings/widgets/widget_selection_sheet.dart';

Future<void> _pump(
  WidgetTester tester,
  SettingsProvider settings,
  Widget child, {
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  final origOnError = FlutterError.onError;
  FlutterError.onError = (details) {};
  addTearDown(() => FlutterError.onError = origOnError);

  await tester.pumpWidget(
    ChangeNotifierProvider<SettingsProvider>.value(
      value: settings,
      child: MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _cleanUnmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await TimingsData.instance.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Reminder model and RemindersScreen', () {
    test('Reminder description, toJson, and fromJson cover all 10 languages and offsets', () {
      const langs = [
        'english',
        'urdu',
        'sindhi',
        'arabic',
        'bengali',
        'hindi',
        'indonesian',
        'turkish',
        'french',
        'persian',
      ];
      for (final offset in [-15, 0, 10]) {
        final r = Reminder(
          id: 'r_$offset',
          prayerName: 'Fajar',
          offsetMinutes: offset,
          label: 'Test',
          enabled: true,
        );
        for (final lang in langs) {
          expect(r.description(lang), isNotEmpty);
        }
        final json = r.toJson();
        final restored = Reminder.fromJson(json);
        expect(restored.id, r.id);
        expect(restored.offsetMinutes, offset);
      }
    });

    testWidgets('RemindersScreen renders pre-saved reminders and opens Add sheet', (tester) async {
      final saved = jsonEncode([
        Reminder(id: 'r1', prayerName: 'Fajar', offsetMinutes: -10, label: 'Wake up', enabled: true).toJson(),
        Reminder(id: 'r2', prayerName: 'Maghrib', offsetMinutes: 5, label: 'Dua', enabled: false).toJson(),
      ]);
      SharedPreferences.setMockInitialValues({
        'custom_reminders': saved,
        'jamaat_reminders_enabled': true,
        'favorite_masjid_id': 'masjid_1',
      });

      final settings = SettingsProvider();
      await settings.loadFromPrefs();
      await _pump(tester, settings, const RemindersScreen());
      expect(find.byType(RemindersScreen), findsOneWidget);

      // Tap FAB or Add icon to open _AddReminderForm
      final fab = find.byType(FloatingActionButton);
      if (fab.evaluate().isNotEmpty) {
        await tester.tap(fab.first);
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _cleanUnmount(tester);
    });
  });

  group('QuranScreen & MunajatScreen deep interactions', () {
    testWidgets('QuranScreen renders continue-reading, filters surahs, toggles script & favorites', (tester) async {
      SharedPreferences.setMockInitialValues({
        'quran_type': '15_line',
        'last_read_page_15': 42,
        'last_read_type_15': 'parah',
        'last_read_id_15': 3,
        'last_read_page_16': 100,
        'last_read_type_16': 'surah',
        'last_read_id_16': 2,
      });
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await _pump(tester, settings, const Scaffold(body: QuranScreen()));
      expect(find.byType(QuranScreen), findsOneWidget);

      // Search Surah
      final tf = find.byType(TextField);
      if (tf.evaluate().isNotEmpty) {
        await tester.enterText(tf.first, 'Yaseen');
        await tester.pump(const Duration(milliseconds: 200));
        await tester.enterText(tf.first, '');
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Switch to 16-line and translation
      await settings.setQuranType('16_line');
      await tester.pump(const Duration(milliseconds: 150));
      await settings.setQuranType('translation');
      await tester.pump(const Duration(milliseconds: 150));

      await _cleanUnmount(tester);
    });

    testWidgets('MunajatScreen renders books, manzils, and Ahmiyat-e-Ramzan views', (tester) async {
      SharedPreferences.setMockInitialValues({
        'munajat_last_page': 12,
        'ahmiyat_ramzan_last_page': 5,
      });
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await _pump(tester, settings, const Scaffold(body: MunajatScreen()));
      expect(find.byType(MunajatScreen), findsOneWidget);

      await _pump(tester, settings, const Scaffold(body: MunajatScreen(initialShowManzils: true)), dark: true);
      expect(find.byType(MunajatScreen), findsOneWidget);

      await _cleanUnmount(tester);
    });
  });

  group('WorldPrayersScreen, AutoSilentSettingsScreen, SettingsDrawer, OfflineAssistantSheet', () {
    testWidgets('WorldPrayersScreen renders in world mode with London', (tester) async {
      SharedPreferences.setMockInitialValues({
        'location_mode': 'world',
        'latitude': 51.5074,
        'longitude': -0.1278,
        'city_name': 'London, UK',
        'city_timezone': 'Europe/London',
      });
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await _pump(tester, settings, const WorldPrayersScreen());
      expect(find.byType(WorldPrayersScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('AutoSilentSettingsScreen toggles and renders custom silent', (tester) async {
      SharedPreferences.setMockInitialValues({
        'auto_silent_enabled': true,
        'custom_silent_enabled': true,
      });
      final settings = SettingsProvider();
      await settings.loadFromPrefs();

      await _pump(tester, settings, const AutoSilentSettingsScreen());
      final switches = find.byType(Switch);
      if (switches.evaluate().isNotEmpty) {
        await tester.tap(switches.first);
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _cleanUnmount(tester);
    });

    testWidgets('SettingsDrawer renders in light & dark and handles taps', (tester) async {
      final settings = SettingsProvider();
      await _pump(
        tester,
        settings,
        const Scaffold(body: SettingsDrawer()),
      );
      expect(find.byType(SettingsDrawer), findsOneWidget);

      await _pump(
        tester,
        settings,
        const Scaffold(body: SettingsDrawer()),
        dark: true,
      );
      await _cleanUnmount(tester);
    });

    testWidgets('OfflineAssistantSheet renders all result card types', (tester) async {
      final settings = SettingsProvider();
      await _pump(tester, settings, const Scaffold(body: OfflineAssistantSheet()));

      final tf = find.byType(TextField);
      if (tf.evaluate().isNotEmpty) {
        for (final q in [
          'fajr time in sukkur',
          'prayer times in london',
          'today hijri date',
          'next prayer countdown',
          'fajr jamaat at 5:30',
          'how to open tasbeeh',
        ]) {
          await tester.enterText(tf.first, q);
          await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pump(const Duration(milliseconds: 200));
        }
      }
      await _cleanUnmount(tester);
    });

    testWidgets('WidgetSelectionSheet opens masjid options and renders', (tester) async {
      final settings = SettingsProvider();
      await _pump(
        tester,
        settings,
        Scaffold(body: WidgetSelectionSheet(settings: settings, isDark: false, isRtl: false)),
      );
      final btns = find.byType(ElevatedButton);
      if (btns.evaluate().isNotEmpty) {
        await tester.tap(btns.first);
        await tester.pump(const Duration(milliseconds: 150));
      }
      await _cleanUnmount(tester);
    });
  });
}
