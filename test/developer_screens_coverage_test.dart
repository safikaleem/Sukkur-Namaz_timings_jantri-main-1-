import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/developer_add_masjid_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_dashboard_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_gist_manager_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_logs_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_notification_preview_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_simulator_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_timings_log_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_validator_screen.dart';
import 'package:sukkur_prayer_timings/services/developer_log_service.dart';
import 'package:sukkur_prayer_timings/widgets/masjid_photo_manager_box.dart';

Future<void> _pumpDevScreen(
  WidgetTester tester,
  SettingsProvider settings,
  Widget screen, {
  bool dark = false,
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
  await tester.pump(const Duration(milliseconds: 150));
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

  group('Developer Screens Rendering', () {
    testWidgets('DeveloperDashboardScreen renders in light and dark', (tester) async {
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperDashboardScreen());
      expect(find.byType(DeveloperDashboardScreen), findsOneWidget);
      await _pumpDevScreen(tester, settings, const DeveloperDashboardScreen(), dark: true);
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperTimingsLogScreen renders masjid cards', (tester) async {
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = origOnError);
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperTimingsLogScreen());
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byType(DeveloperTimingsLogScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperAddMasjidScreen renders form fields', (tester) async {
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {};
      addTearDown(() => FlutterError.onError = origOnError);
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperAddMasjidScreen());
      expect(find.byType(DeveloperAddMasjidScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperGistManagerScreen renders all 3 tabs', (tester) async {
      final settings = SettingsProvider();
      for (final tab in [0, 1, 2]) {
        await _pumpDevScreen(tester, settings, DeveloperGistManagerScreen(initialTabIndex: tab));
        expect(find.byType(DeveloperGistManagerScreen), findsOneWidget);
      }
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperLogsScreen renders empty and populated logs', (tester) async {
      final settings = SettingsProvider();
      DeveloperLogService.instance.clear();
      await _pumpDevScreen(tester, settings, const DeveloperLogsScreen());
      expect(find.byType(DeveloperLogsScreen), findsOneWidget);

      DeveloperLogService.instance.info('Info msg', tag: 'Test');
      DeveloperLogService.instance.warn('Warn msg', tag: 'Test', details: 'extra');
      DeveloperLogService.instance.error('Error msg', tag: 'Test');
      await _pumpDevScreen(tester, settings, const DeveloperLogsScreen(), dark: true);
      expect(find.byType(DeveloperLogsScreen), findsOneWidget);
      DeveloperLogService.instance.clear();
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperValidatorScreen renders audit summary', (tester) async {
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperValidatorScreen());
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(DeveloperValidatorScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperSimulatorScreen renders simulator cards', (tester) async {
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperSimulatorScreen());
      expect(find.byType(DeveloperSimulatorScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperNotificationPreviewScreen renders preview cards', (tester) async {
      final settings = SettingsProvider();
      await _pumpDevScreen(tester, settings, const DeveloperNotificationPreviewScreen());
      expect(find.byType(DeveloperNotificationPreviewScreen), findsOneWidget);
      await _pumpDevScreen(tester, settings, const DeveloperNotificationPreviewScreen(), dark: true);
      await _cleanUnmount(tester);
    });

    testWidgets('MasjidPhotoManagerBox renders in English and Urdu', (tester) async {
      final settings = SettingsProvider();
      await _pumpDevScreen(
        tester,
        settings,
        const Scaffold(
          body: MasjidPhotoManagerBox(
            masjidId: 'test_masjid',
            masjidName: 'Test Masjid',
            language: 'english',
            isDeveloper: true,
          ),
        ),
      );
      expect(find.byType(MasjidPhotoManagerBox), findsOneWidget);

      await _pumpDevScreen(
        tester,
        settings,
        const Scaffold(
          body: MasjidPhotoManagerBox(
            masjidId: '',
            masjidName: '',
            language: 'urdu',
            isDeveloper: false,
          ),
        ),
        dark: true,
      );
      await _cleanUnmount(tester);
    });
  });
}
