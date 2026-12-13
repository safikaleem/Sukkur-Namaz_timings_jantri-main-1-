import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> notifCalls = [];
  final List<MethodCall> nativeCalls = [];

  setUp(() {
    TimingsData.resetForTest();
    notifCalls.clear();
    nativeCalls.clear();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'home_widget',
      'flutter.baseflow.com/geocoding',
    ]) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        notifCalls.add(call);
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return true;
        if (call.method == 'canScheduleExactNotifications') return true;
        if (call.method == 'pendingNotificationRequests') return <Map<String, dynamic>>[];
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('pk.sukkur.salah/native_helper'),
      (call) async {
        nativeCalls.add(call);
        return true;
      },
    );
  });

  test('Setting city updates location_mode, coordinates, cache, and widgets immediately without delay', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    await settings.loadFromPrefs();

    // Change to Karachi
    final result = await settings.setLocation(24.8607, 67.0011, 'Karachi');
    expect(result, isTrue);
    expect(settings.locationMode, LocationMode.world);
    expect(settings.cityName, 'Karachi');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('location_mode'), 'world');
    expect(prefs.getString('city_name'), 'Karachi');
    expect(prefs.getString('world_timings_cache'), isNotNull);
    expect(prefs.getString('location_string'), 'Karachi');
  });

  test('Switching back to Sukkur Jantri clears cache and updates widgets immediately', () async {
    SharedPreferences.setMockInitialValues({
      'location_mode': 'world',
      'city_name': 'Karachi',
      'latitude': 24.8607,
      'longitude': 67.0011,
      'world_timings_cache': '{}',
      'location_string': 'Karachi',
    });
    final settings = SettingsProvider();
    await settings.loadFromPrefs();

    await settings.useSukkurJantri();
    expect(settings.locationMode, LocationMode.sukkur);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('location_mode'), 'sukkur');
    expect(prefs.getString('world_timings_cache'), isNull);
    expect(prefs.getString('location_string'), 'Sukkur');
  });

  test('useKarachiCity applies Karachi settings and schedules in a single batch', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsProvider();
    await settings.loadFromPrefs();

    final ok = await settings.useKarachiCity();
    expect(ok, isTrue);
    expect(settings.locationMode, LocationMode.world);
    expect(settings.cityName, 'Karachi');
    expect(settings.calculationMethod, 'Karachi');
    expect(settings.asrMethod, 'Hanafi');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('world_timings_cache'), isNotNull);

    // Day-0 immediate sync + final batch sync = 2 syncPrayerAlarms calls for 1 batch
    // (previously 3 full batches = 3-6+ calls).
    final syncCalls =
        nativeCalls.where((c) => c.method == 'syncPrayerAlarms').length;
    expect(syncCalls, lessThanOrEqualTo(2));
  });

  test('clearElapsed cancels old-city elapsed/unrewritten IDs while normal refresh preserves them', () async {
    final todaySlot = NotificationService.dateSlotFor(DateTime.now());
    final todaySubahId = 100 + todaySlot;
    const stalePrayerId = 899;

    // 1) Normal same-city refresh (clearElapsed: false) preserves today's elapsed Subah ID
    SharedPreferences.setMockInitialValues({
      'notifications_enabled': true,
      'scheduled_notification_ids': [
        '$todaySubahId',
        '$stalePrayerId',
      ],
    });
    await NotificationService.instance.init();
    notifCalls.clear();

    await NotificationService.instance
        .scheduleWeeklyNotifications(immediate: true, clearElapsed: false);

    final normalCancelledIds = notifCalls
        .where((c) => c.method == 'cancel')
        .map((c) => c.arguments is Map ? c.arguments['id'] : c.arguments)
        .toSet();
    if (DateTime.now().hour >= 6) {
      expect(normalCancelledIds.contains(todaySubahId), isFalse);
    }
    expect(normalCancelledIds.contains(stalePrayerId), isTrue);

    // 2) City change (clearElapsed: true) cancels unrewritten old-city IDs including elapsed ones
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('scheduled_notification_ids', [
      '$todaySubahId',
      '$stalePrayerId',
    ]);
    notifCalls.clear();

    await NotificationService.instance
        .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);

    final cityChangeCancelledIds = notifCalls
        .where((c) => c.method == 'cancel')
        .map((c) => c.arguments is Map ? c.arguments['id'] : c.arguments)
        .toSet();
    if (DateTime.now().hour >= 6) {
      expect(cityChangeCancelledIds.contains(todaySubahId), isTrue);
    }
    expect(cityChangeCancelledIds.contains(stalePrayerId), isTrue);
  });
}
