import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/reminders_screen.dart';

void main() {
  testWidgets('RemindersScreen Masjid picker selects masjid without framework errors',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'location_mode': 'sukkur',
      'language_code': 'english',
      'jamaat_reminders_enabled': false,
      'favorite_masjid_id': '',
    });

    final settings = SettingsProvider();
    await settings.loadFromPrefs();

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingsProvider>.value(
        value: settings,
        child: const MaterialApp(
          home: RemindersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Selector pill shows prompt when no masjid is selected
    expect(find.text('Select Masjid for Reminder'), findsOneWidget);
    expect(find.text('Select'), findsOneWidget);

    // Tap the selector pill to open the searchable bottom sheet
    await tester.tap(find.text('Select Masjid for Reminder'));
    await tester.pumpAndSettle();

    // Search for Hafeezullah
    await tester.enterText(find.byType(TextField), 'Hafeezullah');
    await tester.pumpAndSettle();

    expect(
      find.text('Masjid Hazrat Dr Hafeezullah Sahib Rahimahullah'),
      findsOneWidget,
    );

    // Tap the masjid row to select it and close the sheet
    await tester.tap(find.text('Masjid Hazrat Dr Hafeezullah Sahib Rahimahullah'));
    await tester.pumpAndSettle();

    expect(settings.favoriteMasjidId, equals('masjid_dr_hafeezullah'));
    expect(settings.jamaatRemindersEnabled, isTrue);
    expect(find.text('Change'), findsOneWidget);
  });
}
