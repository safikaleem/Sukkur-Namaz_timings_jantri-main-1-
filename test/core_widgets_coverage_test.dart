import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/clock_screen.dart';
import 'package:sukkur_prayer_timings/screens/islamic_tools_screen.dart';
import 'package:sukkur_prayer_timings/screens/date_time_settings_screen.dart';
import 'package:sukkur_prayer_timings/screens/hidayat_screen.dart';
import 'package:sukkur_prayer_timings/screens/settings_screen.dart';
import 'package:sukkur_prayer_timings/widgets/analog_clock.dart';
import 'package:sukkur_prayer_timings/widgets/pin_icon.dart';
import 'package:sukkur_prayer_timings/widgets/suhoor_iftar_card.dart';
import 'package:sukkur_prayer_timings/widgets/sukkur_header.dart';
import 'package:sukkur_prayer_timings/widgets/tasbeeh_icon.dart';

Widget _wrapWithProvider(SettingsProvider settings, Widget child, {bool dark = false}) {
  return ChangeNotifierProvider<SettingsProvider>.value(
    value: settings,
    child: MaterialApp(
      theme: dark ? ThemeData.dark() : ThemeData.light(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await TimingsData.instance.load();
  });

  group('Core CustomPaint Widgets', () {
    testWidgets('AnalogClockWidget renders every ClockStyle in light and dark modes', (tester) async {
      final now = DateTime(2026, 6, 15, 10, 10, 30);
      for (final style in ClockStyle.values) {
        for (final isDark in [false, true]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: AnalogClockWidget(
                    now: now,
                    isDark: isDark,
                    accentColor: Colors.teal,
                    style: style,
                  ),
                ),
              ),
            ),
          );
          expect(find.byType(AnalogClockWidget), findsOneWidget);
        }
      }
    });

    testWidgets('TasbeehBeadIcon and PinIcon paint in light and dark themes', (tester) async {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: const Scaffold(
              body: Row(
                children: [
                  TasbeehBeadIcon(size: 32, color: Colors.teal),
                  PinIcon(size: 28),
                  PinIcon(size: 28, capColor: Colors.red, needleColor: Colors.blue),
                ],
              ),
            ),
          ),
        );
        expect(find.byType(TasbeehBeadIcon), findsOneWidget);
        expect(find.byType(PinIcon), findsNWidgets(2));
      }
    });
  });

  group('SukkurHeader & SuhoorIftarCard', () {
    testWidgets('SukkurHeader renders across languages', (tester) async {
      final settings = SettingsProvider();
      for (final lang in ['english', 'urdu', 'sindhi', 'arabic', 'hindi', 'bengali', 'turkish', 'french', 'indonesian', 'persian']) {
        settings.setLanguage(lang);
        await tester.pumpWidget(_wrapWithProvider(settings, const SukkurHeader()));
        expect(find.byType(SukkurHeader), findsOneWidget);
        expect(locationLabel(settings), isNotEmpty);
      }
      await tester.pump(const Duration(milliseconds: 200));
    });

    testWidgets('SuhoorIftarCard renders and disposes cleanly', (tester) async {
      final settings = SettingsProvider();
      var dismissed = false;
      await tester.pumpWidget(
        _wrapWithProvider(
          settings,
          SingleChildScrollView(
            child: SuhoorIftarCard(
              isActive: true,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SuhoorIftarCard), findsOneWidget);
      expect(dismissed, isFalse);

      // Unmount cleanly so periodic timer is cancelled
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Core Screens smoke rendering', () {
    testWidgets('ClockScreen renders and unmounts cleanly', (tester) async {
      final settings = SettingsProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: const MaterialApp(home: ClockScreen()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(ClockScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('SettingsScreen, DateTimeSettingsScreen, IslamicToolsScreen, HidayatScreen render', (tester) async {
      final settings = SettingsProvider();
      for (final screen in const <Widget>[
        SettingsScreen(),
        DateTimeSettingsScreen(),
        IslamicToolsScreen(),
        HidayatScreen(),
      ]) {
        await tester.pumpWidget(
          ChangeNotifierProvider<SettingsProvider>.value(
            value: settings,
            child: MaterialApp(home: screen),
          ),
        );
        await tester.pump();
        expect(find.byWidget(screen), findsOneWidget);
      }
    });
  });
}
