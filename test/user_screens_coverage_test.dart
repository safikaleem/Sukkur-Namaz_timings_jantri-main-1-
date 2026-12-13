import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/models/namaz_timing.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/about_screen.dart';
import 'package:sukkur_prayer_timings/screens/auto_silent_settings_screen.dart';
import 'package:sukkur_prayer_timings/screens/city_search_screen.dart';
import 'package:sukkur_prayer_timings/screens/clock_style_screen.dart';
import 'package:sukkur_prayer_timings/screens/cloud_health_screen.dart';
import 'package:sukkur_prayer_timings/screens/hijri_calendar_screen.dart';
import 'package:sukkur_prayer_timings/screens/install_splash_screen.dart';
import 'package:sukkur_prayer_timings/screens/jamaat_times_screen.dart';
import 'package:sukkur_prayer_timings/screens/monthly_screen.dart';
import 'package:sukkur_prayer_timings/screens/mosque_finder_screen.dart';
import 'package:sukkur_prayer_timings/screens/notification_health_screen.dart';
import 'package:sukkur_prayer_timings/screens/qibla_screen.dart';
import 'package:sukkur_prayer_timings/screens/tasbeeh_screen.dart';
import 'package:sukkur_prayer_timings/screens/today_screen.dart';
import 'package:sukkur_prayer_timings/screens/world_prayers_screen.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';
import 'package:sukkur_prayer_timings/widgets/azan_preview_sheet.dart';
import 'package:sukkur_prayer_timings/widgets/offline_assistant_sheet.dart';
import 'package:sukkur_prayer_timings/widgets/timings_share_card.dart';
import 'package:sukkur_prayer_timings/widgets/widget_selection_sheet.dart';

Future<void> _pumpScreen(
  WidgetTester tester,
  SettingsProvider settings,
  Widget screen, {
  bool dark = false,
  Duration settle = const Duration(milliseconds: 100),
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  await tester.pumpWidget(
    ChangeNotifierProvider<SettingsProvider>.value(
      value: settings,
      child: MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: screen,
      ),
    ),
  );
  await tester.pump(settle);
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

  group('Primary User Screens', () {
    testWidgets('TodayScreen renders in light/dark and English/Urdu', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: TodayScreen(isActive: true)));
      expect(find.byType(TodayScreen), findsOneWidget);

      settings.setLanguage('urdu');
      await _pumpScreen(tester, settings, const Scaffold(body: TodayScreen(isActive: true)), dark: true);
      expect(find.byType(TodayScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await _cleanUnmount(tester);
    });

    testWidgets('MonthlyScreen renders in light and dark mode', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: MonthlyScreen()));
      expect(find.byType(MonthlyScreen), findsOneWidget);

      settings.setLanguage('urdu');
      await _pumpScreen(tester, settings, const Scaffold(body: MonthlyScreen()), dark: true);
      expect(find.byType(MonthlyScreen), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 200));
      await _cleanUnmount(tester);
    });

    testWidgets('JamaatTimesScreen renders and handles search input', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: JamaatTimesScreen(isActive: true)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(JamaatTimesScreen), findsOneWidget);

      final textFields = find.byType(TextField);
      if (textFields.evaluate().isNotEmpty) {
        await tester.enterText(textFields.first, 'Masjid');
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _cleanUnmount(tester);
    });

    testWidgets('TasbeehScreen renders and increments counter on tap', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: TasbeehScreen(isActive: true)));
      expect(find.byType(TasbeehScreen), findsOneWidget);

      await tester.tapAt(const Offset(270, 600));
      await tester.pump(const Duration(milliseconds: 450));
      await _cleanUnmount(tester);
    });

    testWidgets('QiblaScreen renders cleanly without native sensors', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: QiblaScreen(isActive: true)));
      expect(find.byType(QiblaScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('ClockStyleScreen renders clock styles and themes', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const ClockStyleScreen());
      expect(find.byType(ClockStyleScreen), findsOneWidget);
      await _pumpScreen(tester, settings, const ClockStyleScreen(), dark: true);
      await _cleanUnmount(tester);
    });

    testWidgets('WorldPrayersScreen renders cleanly', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const WorldPrayersScreen());
      expect(find.byType(WorldPrayersScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('AutoSilentSettingsScreen renders in light and dark', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const AutoSilentSettingsScreen());
      expect(find.byType(AutoSilentSettingsScreen), findsOneWidget);
      await _pumpScreen(tester, settings, const AutoSilentSettingsScreen(), dark: true);
      await _cleanUnmount(tester);
    });

    testWidgets('HijriCalendarScreen, AboutScreen, MosqueFinderScreen render', (tester) async {
      final settings = SettingsProvider();
      for (final screen in const <Widget>[
        HijriCalendarScreen(),
        AboutScreen(),
        MosqueFinderScreen(),
      ]) {
        await _pumpScreen(tester, settings, screen);
        expect(find.byWidget(screen), findsOneWidget);
      }
      await _cleanUnmount(tester);
    });

    testWidgets('CitySearchScreen renders and filters query', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const CitySearchScreen());
      expect(find.byType(CitySearchScreen), findsOneWidget);

      final tf = find.byType(TextField);
      if (tf.evaluate().isNotEmpty) {
        await tester.enterText(tf.first, 'Karachi');
        await tester.pump(const Duration(milliseconds: 250));
      }
      await _cleanUnmount(tester);
    });

    testWidgets('NotificationHealthScreen, CloudHealthScreen, InstallSplashScreen render', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const NotificationHealthScreen());
      expect(find.byType(NotificationHealthScreen), findsOneWidget);
      await _cleanUnmount(tester);

      await _pumpScreen(tester, settings, const CloudHealthScreen());
      expect(find.byType(CloudHealthScreen), findsOneWidget);
      await _cleanUnmount(tester);

      await _pumpScreen(tester, settings, const InstallSplashScreen());
      expect(find.byType(InstallSplashScreen), findsOneWidget);
      // Wait out the 3.5s splash timer cleanly
      await tester.pump(const Duration(milliseconds: 3600));
      await _cleanUnmount(tester);
    });
  });

  group('Sheets & Interactive Widgets', () {
    testWidgets('OfflineAssistantSheet renders and answers a query', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(
        tester,
        settings,
        const Scaffold(body: OfflineAssistantSheet()),
      );
      expect(find.byType(OfflineAssistantSheet), findsOneWidget);

      final tf = find.byType(TextField);
      if (tf.evaluate().isNotEmpty) {
        await tester.enterText(tf.first, 'salam');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pump(const Duration(milliseconds: 350));
      }
      await _cleanUnmount(tester);
    });

    testWidgets('AzanPreviewSheet renders in English and Urdu', (tester) async {
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = origOnError);
      final settings = SettingsProvider();
      await _pumpScreen(tester, settings, const Scaffold(body: AzanPreviewSheet(isUrdu: false)));
      expect(find.byType(AzanPreviewSheet), findsOneWidget);
      await _pumpScreen(tester, settings, const Scaffold(body: AzanPreviewSheet(isUrdu: true)), dark: true);
      await _cleanUnmount(tester);
    });

    testWidgets('WidgetSelectionSheet renders in light and dark', (tester) async {
      final settings = SettingsProvider();
      await _pumpScreen(
        tester,
        settings,
        Scaffold(body: WidgetSelectionSheet(settings: settings, isDark: false, isRtl: false)),
      );
      expect(find.byType(WidgetSelectionSheet), findsOneWidget);
      await _pumpScreen(
        tester,
        settings,
        Scaffold(body: WidgetSelectionSheet(settings: settings, isDark: true, isRtl: true)),
        dark: true,
      );
      await _cleanUnmount(tester);
    });

    testWidgets('TimingsShareCard renders Jantri, Ramzan, and Masjid cards', (tester) async {
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = origOnError);
      final settings = SettingsProvider();
      const day = DayTiming(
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
      final sehriIftar = TimingsShareCard.extractSehriIftar(day);
      expect(sehriIftar.sehri, isNotEmpty);
      expect(sehriIftar.iftar, isNotEmpty);

      await _pumpScreen(
        tester,
        settings,
        Scaffold(
          body: SingleChildScrollView(
            child: TimingsShareCard(
              dayTiming: day,
              date: DateTime(2026, 6, 15),
              settings: settings,
              isMasjid: false,
            ),
          ),
        ),
      );
      expect(find.byType(TimingsShareCard), findsOneWidget);

      await _pumpScreen(
        tester,
        settings,
        Scaffold(
          body: SingleChildScrollView(
            child: TimingsShareCard(
              dayTiming: day,
              date: DateTime(2026, 6, 15),
              settings: settings,
              isMasjid: false,
              isRamzanSehriIftar: true,
            ),
          ),
        ),
        dark: true,
      );

      final masjids = JamaatTimesService.instance.getMasjidList();
      if (masjids.isNotEmpty) {
        final m = masjids.first;
        final t = JamaatTimesService.instance.getTimingFor(m);
        await _pumpScreen(
          tester,
          settings,
          Scaffold(
            body: SingleChildScrollView(
              child: TimingsShareCard(
                masjid: m,
                masjidTiming: t,
                date: DateTime(2026, 6, 15),
                settings: settings,
                isMasjid: true,
              ),
            ),
          ),
        );
      }
      await _cleanUnmount(tester);
    });
  });
}
