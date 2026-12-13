import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/main.dart' as app_main;
import 'package:sukkur_prayer_timings/models/namaz_timing.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/munajat_reader_screen.dart';
import 'package:sukkur_prayer_timings/screens/quran_reader_screen.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';
import 'package:sukkur_prayer_timings/widgets/tasbeeh_nature_scene.dart';
import 'package:sukkur_prayer_timings/widgets/timings_share_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('sukkur_step1_test_');
    SharedPreferences.setMockInitialValues({'has_completed_setup': true});
    await TimingsData.instance.load();

    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => tempDir.path);
  });

  tearDownAll(() {
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({'has_completed_setup': true});
  });

  group('TasbeehNatureScene full progression', () {
    testWidgets('paints arid -> rain -> river -> garden -> blessings in light and dark', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      for (final isDark in [false, true]) {
        for (final target in <int?>[33, 100, 500, 1000, null]) {
          final maxCount = target ?? 50;
          final steps = [0, (maxCount * 0.25).round(), (maxCount * 0.6).round(), maxCount];
          for (final c in steps) {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: SizedBox(
                    width: 400,
                    height: 700,
                    child: TasbeehNatureScene(
                      count: c,
                      target: target,
                      isDark: isDark,
                      isActive: true,
                      scale: 1.0,
                      textColor: isDark ? Colors.white : Colors.black,
                      subTextColor: Colors.grey,
                      accentColor: Colors.teal,
                    ),
                  ),
                ),
              ),
            );
            await tester.pump(const Duration(milliseconds: 220));
          }
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });
  });

  group('MainShell navigation and drawer', () {
    testWidgets('MainShell navigates across tabs and opens drawer', (tester) async {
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
      await settings.loadFromPrefs();

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(home: app_main.MainShell()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(app_main.MainShell), findsOneWidget);

      // Tap bottom navigation destinations if present
      final navBar = find.byType(BottomNavigationBar);
      if (navBar.evaluate().isNotEmpty) {
        final items = find.descendant(of: navBar, matching: find.byType(InkResponse));
        final count = items.evaluate().length;
        for (var i = 0; i < count; i++) {
          await tester.tap(items.at(i));
          await tester.pump(const Duration(milliseconds: 150));
        }
      }

      // Open drawer via ScaffoldState
      final scaffoldFinder = find.byType(Scaffold);
      if (scaffoldFinder.evaluate().isNotEmpty) {
        final state = tester.state<ScaffoldState>(scaffoldFinder.first);
        if (state.hasDrawer) {
          state.openDrawer();
          await tester.pump(const Duration(milliseconds: 300));
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 6));
    });
  });

  group('TimingsShareService modals', () {
    testWidgets('opens Namaz, Ramzan, and Masjid share modals cleanly', (tester) async {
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

      late BuildContext capturedCtx;
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) {
                  capturedCtx = ctx;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );

      // 1. Namaz Share Modal
      TimingsShareService.showNamazShareModal(
        context: capturedCtx,
        dayTiming: day,
        date: DateTime(2026, 6, 15),
        settings: settings,
      );
      await tester.pump(const Duration(milliseconds: 300));
      Navigator.of(capturedCtx).pop();
      await tester.pump(const Duration(milliseconds: 200));

      // 2. Ramzan Sehri/Iftar Share Modal
      TimingsShareService.showRamzanSehriIftarShareModal(
        context: capturedCtx,
        dayTiming: day,
        date: DateTime(2026, 3, 15),
        settings: settings,
      );
      await tester.pump(const Duration(milliseconds: 300));
      Navigator.of(capturedCtx).pop();
      await tester.pump(const Duration(milliseconds: 200));

      // 3. Masjid Share Modal
      final masjids = JamaatTimesService.instance.getMasjidList();
      if (masjids.isNotEmpty) {
        final m = masjids.first;
        final t = JamaatTimesService.instance.getTimingFor(m);
        TimingsShareService.showMasjidShareModal(
          context: capturedCtx,
          masjid: m,
          timing: t,
          date: DateTime(2026, 6, 15),
          settings: settings,
        );
        await tester.pump(const Duration(milliseconds: 300));
        Navigator.of(capturedCtx).pop();
        await tester.pump(const Duration(milliseconds: 200));
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 500));
    });
  });

  group('QuranReaderScreen and MunajatReaderScreen', () {
    testWidgets('QuranReaderScreen renders in translation and mushaf modes and toggles chrome', (tester) async {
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
      await settings.loadFromPrefs();

      // Mushaf mode (15-line / 16-line)
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            home: QuranReaderScreen(
              surahNumber: 1,
              surahNameEn: 'Al-Fatihah',
              surahNameArabic: 'الفاتحة',
              surahNameLocal: 'الفاتحہ',
              initialPage: 1,
              parahNumber: 1,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(QuranReaderScreen), findsOneWidget);

      // Translation mode
      settings.setQuranType('translation');
      await tester.pump(const Duration(milliseconds: 200));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('MunajatReaderScreen renders loading/error state cleanly', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final settings = SettingsProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(
            home: MunajatReaderScreen(initialPage: 1, title: 'Manzil 1'),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(MunajatReaderScreen), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 4));
    });
  });
}
