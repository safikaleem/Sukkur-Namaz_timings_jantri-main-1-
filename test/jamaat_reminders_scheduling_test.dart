import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';
import 'package:sukkur_prayer_timings/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final List<MethodCall> notifCalls = [];
  final List<MethodCall> nativeCalls = [];
  List<Map<String, dynamic>> pendingQueue = [];

  setUp(() {
    TimingsData.resetForTest();
    JamaatTimesService.instance.resetForTest();
    JamaatTimesService.instance.skipNetworkSyncForTest = true;
    notifCalls.clear();
    nativeCalls.clear();
    pendingQueue = [];

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in const [
      'home_widget',
      'flutter.baseflow.com/geocoding',
    ]) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => null);
    }
    messenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        notifCalls.add(call);
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return true;
        if (call.method == 'canScheduleExactNotifications') return true;
        if (call.method == 'pendingNotificationRequests') return pendingQueue;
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

  group('JamaatReminders 14-day scheduling', () {
    test('getTimingFor resolves dynamic Sunset and Sunset + N per date',
        () async {
      SharedPreferences.setMockInitialValues({});
      await TimingsData.instance.load();

      const sunsetMasjid = JamaatMasjidInfo(
        id: 'test_sunset_masjid',
        nameKey: 'Test Sunset Masjid',
        addressKey: 'Sukkur',
        defaultTimings: JamaatTiming(
          fajr: '05:45 AM',
          zuhar: '01:15 PM',
          asar: '04:30 PM',
          maghrib: 'Sunset',
          isha: '08:00 PM',
          jummah: '01:45 PM',
        ),
      );
      const plus5Masjid = JamaatMasjidInfo(
        id: 'test_plus5_masjid',
        nameKey: 'Test Plus 5 Masjid',
        addressKey: 'Sukkur',
        defaultTimings: JamaatTiming(
          fajr: '05:45 AM',
          zuhar: '01:15 PM',
          asar: '04:30 PM',
          maghrib: 'Sunset + 5',
          isha: '08:00 PM',
          jummah: '01:45 PM',
        ),
      );

      final mar1 = DateTime(2026, 3, 1);
      final mar14 = DateTime(2026, 3, 14);
      final tMar1 = JamaatTimesService.instance.getTimingFor(sunsetMasjid, date: mar1);
      final tMar14 = JamaatTimesService.instance.getTimingFor(sunsetMasjid, date: mar14);
      expect(tMar1.maghrib, isNot(equals(tMar14.maghrib)));

      final pMar1 = JamaatTimesService.instance.getTimingFor(plus5Masjid, date: mar1);
      final pMar14 = JamaatTimesService.instance.getTimingFor(plus5Masjid, date: mar14);
      expect(pMar1.maghrib, isNot(equals(pMar14.maghrib)));
      expect(pMar1.maghrib, isNot(equals(tMar1.maghrib)));
    });

    test(
        'schedules 14-day one-shot alarms with Friday Jummah (not Zuhar) and per-day Maghrib',
        () async {
      final masjid = JamaatTimesService.instance.getMasjidList().first;
      SharedPreferences.setMockInitialValues({
        'jamaat_reminders_enabled': true,
        'favorite_masjid_id': masjid.id,
        'jamaat_reminder_offset_mins': 15,
        'language_code': 'english',
      });

      await NotificationService.instance.init();
      notifCalls.clear();

      await NotificationService.instance.scheduleJamaatReminders(syncNative: false);

      final zonedCalls =
          notifCalls.where((c) => c.method == 'zonedSchedule').toList();
      expect(zonedCalls, isNotEmpty);

      // Every Jama'at reminder must be one-shot (no matchDateTimeComponents),
      // so Friday Jummah and daily shifting Sunset Maghrib never repeat blindly.
      for (final call in zonedCalls) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        expect(args['matchDateTimeComponents'], isNull,
            reason: 'Jamaat reminder ${args['id']} must be one-shot');
      }

      // Check midday slot (prayerSlot == 1) for every scheduled day in the 14-day horizon:
      // Fridays must contain "Jummah" and the Jummah time; Sat-Thu must contain "Zuhar".
      final karachiNow = tz.TZDateTime.now(tz.getLocation('Asia/Karachi'));
      final startDay = DateTime(karachiNow.year, karachiNow.month, karachiNow.day);
      final middayCallsById = <int, Map<String, dynamic>>{};
      final maghribCallsById = <int, Map<String, dynamic>>{};
      for (final call in zonedCalls) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        final id = args['id'] as int;
        if (id >= NotificationService.jamaatNotificationId(1, 0) &&
            id < NotificationService.jamaatNotificationId(2, 0)) {
          middayCallsById[id] = args;
        }
        if (id >= NotificationService.jamaatNotificationId(3, 0) &&
            id < NotificationService.jamaatNotificationId(4, 0)) {
          maghribCallsById[id] = args;
        }
      }

      int fridayCount = 0;
      int nonFridayCount = 0;
      for (int dayOffset = 1;
          dayOffset < NotificationService.scheduleHorizonDays;
          dayOffset++) {
        final date =
            DateTime(startDay.year, startDay.month, startDay.day + dayOffset);
        final slot = NotificationService.dateSlotFor(date);
        final expectedTiming =
            JamaatTimesService.instance.getTimingFor(masjid, date: date);

        final middayArgs =
            middayCallsById[NotificationService.jamaatNotificationId(1, slot)];
        expect(middayArgs, isNotNull,
            reason: 'Missing midday Jamaat on dayOffset $dayOffset');
        final body = middayArgs!['body'] as String;
        if (date.weekday == DateTime.friday &&
            expectedTiming.jummah.trim().isNotEmpty) {
          fridayCount++;
          expect(body, contains('Jummah'));
          expect(body, contains(expectedTiming.jummah));
        } else {
          nonFridayCount++;
          expect(body, contains('Zuhar'));
          expect(body, contains(expectedTiming.zuhar));
        }

        final maghribArgs =
            maghribCallsById[NotificationService.jamaatNotificationId(3, slot)];
        expect(maghribArgs, isNotNull,
            reason: 'Missing Maghrib Jamaat on dayOffset $dayOffset');
        expect(maghribArgs!['body'] as String, contains(expectedTiming.maghrib));
      }

      expect(fridayCount, greaterThanOrEqualTo(1));
      expect(nonFridayCount, greaterThanOrEqualTo(1));

      // Legacy repeating IDs 70000..70009 should be cancelled on migration.
      final cancelledIds = notifCalls
          .where((c) => c.method == 'cancel')
          .map((c) => c.arguments is Map ? c.arguments['id'] : c.arguments)
          .toSet();
      for (int legacyId = 70000; legacyId < 70010; legacyId++) {
        expect(cancelledIds.contains(legacyId), isTrue);
      }
    });

    test(
        'turning OFF general prayer notifications preserves Jamaat reminders when enabled',
        () async {
      final masjid = JamaatTimesService.instance.getMasjidList().first;
      final futureJamaatId = NotificationService.jamaatNotificationId(3, 5);
      const prayerId = 205;
      const reminderId = 9005;

      pendingQueue = [
        {'id': prayerId, 'title': 'Fajar', 'body': ''},
        {'id': reminderId, 'title': 'Reminder', 'body': ''},
        {'id': 8000, 'title': 'Jummah', 'body': ''},
        {'id': NotificationService.liveCountdownId, 'title': 'Countdown', 'body': ''},
        {'id': futureJamaatId, 'title': 'Jamaat', 'body': ''},
      ];

      SharedPreferences.setMockInitialValues({
        'notifications_enabled': true,
        'jamaat_reminders_enabled': true,
        'favorite_masjid_id': masjid.id,
        'scheduled_notification_ids': ['$prayerId', '$reminderId', '8000'],
      });

      await NotificationService.instance.init();
      notifCalls.clear();

      await NotificationService.instance.setGlobalEnabled(false);

      expect(notifCalls.any((c) => c.method == 'cancelAll'), isFalse);
      final cancelledIds = notifCalls
          .where((c) => c.method == 'cancel')
          .map((c) => c.arguments is Map ? c.arguments['id'] : c.arguments)
          .toSet();
      expect(cancelledIds.contains(prayerId), isTrue);
      expect(cancelledIds.contains(reminderId), isTrue);
      expect(cancelledIds.contains(8000), isTrue);
      expect(cancelledIds.contains(futureJamaatId), isFalse);
      expect(cancelledIds.contains(NotificationService.liveCountdownId), isFalse);

      // Also verify scheduleWeeklyNotifications with notifications_enabled=false
      // preserves and refreshes Jama'at reminders.
      notifCalls.clear();
      await NotificationService.instance.scheduleWeeklyNotifications(immediate: true);

      expect(notifCalls.any((c) => c.method == 'cancelAll'), isFalse);
      final rescheduledJamaatIds = notifCalls
          .where((c) => c.method == 'zonedSchedule')
          .map((c) => (c.arguments as Map)['id'] as int)
          .where(NotificationService.isJamaatNotificationId)
          .toSet();
      expect(rescheduledJamaatIds, isNotEmpty);
    });

    test('cancelJamaatReminders cancels tracked and legacy Jamaat IDs and clears prefs',
        () async {
      final masjid = JamaatTimesService.instance.getMasjidList().first;
      SharedPreferences.setMockInitialValues({
        'jamaat_reminders_enabled': true,
        'favorite_masjid_id': masjid.id,
      });

      await NotificationService.instance.init();
      await NotificationService.instance.scheduleJamaatReminders(syncNative: false);

      final prefs = await SharedPreferences.getInstance();
      final scheduledBefore =
          prefs.getStringList('scheduled_jamaat_notification_ids') ?? [];
      expect(scheduledBefore, isNotEmpty);

      notifCalls.clear();
      await NotificationService.instance.cancelJamaatReminders();

      final cancelledIds = notifCalls
          .where((c) => c.method == 'cancel')
          .map((c) => c.arguments is Map ? c.arguments['id'] : c.arguments)
          .toSet();
      for (final raw in scheduledBefore) {
        expect(cancelledIds.contains(int.parse(raw)), isTrue);
      }
      expect(prefs.getStringList('scheduled_jamaat_notification_ids'), isNull);
    });

    test(
        'resolves Sunset Maghrib by masjid city regardless of app location_mode and pins Jamaat zone to Asia/Karachi',
        () async {
      const sukkurSunsetMasjid = JamaatMasjidInfo(
        id: 'test_sukkur_sunset',
        nameKey: 'Sukkur Sunset Masjid',
        addressKey: 'Sukkur',
        city: 'sukkur',
        defaultTimings: JamaatTiming(
          fajr: '05:45 AM',
          zuhar: '01:15 PM',
          asar: '04:30 PM',
          maghrib: 'Sunset',
          isha: '08:00 PM',
          jummah: '01:45 PM',
        ),
      );
      const karachiSunsetMasjid = JamaatMasjidInfo(
        id: 'test_karachi_sunset',
        nameKey: 'Karachi Sunset Masjid',
        addressKey: 'Karachi',
        city: 'karachi',
        defaultTimings: JamaatTiming(
          fajr: '05:45 AM',
          zuhar: '01:30 PM',
          asar: '04:45 PM',
          maghrib: 'Sunset',
          isha: '08:15 PM',
          jummah: '01:45 PM',
        ),
      );

      final testDate = DateTime(2026, 6, 21);

      // 1) App is in London (world mode): Sukkur masjid must still use Sukkur Jantri sunset.
      SharedPreferences.setMockInitialValues({
        'location_mode': 'world',
        'latitude': 51.5074,
        'longitude': -0.1278,
        'city_name': 'London',
        'city_timezone': 'Europe/London',
      });
      await TimingsData.instance.load();
      final sukkurExpected = JamaatTimesService.format12HourEnglish(
        TimingsData.instance.sukkurTimingFor(testDate)!.maghrib,
        defaultPm: true,
      );
      final londonTiming =
          TimingsData.instance.timingFor(testDate)!; // London ~9:21 PM in June
      final sukkurWhileInLondon = JamaatTimesService.instance
          .getTimingFor(sukkurSunsetMasjid, date: testDate);
      expect(sukkurWhileInLondon.maghrib, equals(sukkurExpected));
      expect(sukkurWhileInLondon.maghrib,
          isNot(equals(JamaatTimesService.format12HourEnglish(londonTiming.maghrib, defaultPm: true))));

      // 2) App is in Sukkur mode: Karachi masjid must still use Karachi sunset (differs from Sukkur).
      TimingsData.resetForTest();
      SharedPreferences.setMockInitialValues({'location_mode': 'sukkur'});
      await TimingsData.instance.load();
      final karachiExpected = JamaatTimesService.format12HourEnglish(
        TimingsData.instance.karachiTimingFor(testDate)!.maghrib,
        defaultPm: true,
      );
      final karachiWhileInSukkur = JamaatTimesService.instance
          .getTimingFor(karachiSunsetMasjid, date: testDate);
      expect(karachiWhileInSukkur.maghrib, equals(karachiExpected));
      expect(karachiWhileInSukkur.maghrib, isNot(equals(sukkurExpected)));

      // 3) Verify Jamaat zonedSchedule calls are pinned to Asia/Karachi.
      final masjid = JamaatTimesService.instance.getMasjidList().first;
      SharedPreferences.setMockInitialValues({
        'location_mode': 'world',
        'latitude': 51.5074,
        'longitude': -0.1278,
        'city_name': 'London',
        'city_timezone': 'Europe/London',
        'jamaat_reminders_enabled': true,
        'favorite_masjid_id': masjid.id,
      });
      await NotificationService.instance.init();
      notifCalls.clear();
      await NotificationService.instance.scheduleJamaatReminders(syncNative: false);

      final zoned = notifCalls.where((c) => c.method == 'zonedSchedule').toList();
      expect(zoned, isNotEmpty);
      for (final call in zoned) {
        final args = Map<String, dynamic>.from(call.arguments as Map);
        expect(args['timeZoneName'], equals('Asia/Karachi'));
      }
    });

    test('Auto-Silent schedules 14 days using watched city timezone in world mode',
        () async {
      SharedPreferences.setMockInitialValues({
        'notifications_enabled': true,
        'location_mode': 'world',
        'latitude': 51.5074,
        'longitude': -0.1278,
        'city_name': 'London',
        'city_timezone': 'Europe/London',
        'world_alert_timezone': 'city',
        'auto_silent_enabled': true,
        'auto_silent_enabled_Fajar': true,
        'auto_silent_offset_Fajar': 15,
        'auto_silent_duration_Fajar': 20,
      });

      await NotificationService.instance.init();
      nativeCalls.clear();
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true);

      final autoSilentCall = nativeCalls.lastWhere(
        (c) => c.method == 'scheduleAutoSilent',
      );
      final alarms = ((autoSilentCall.arguments as Map)['alarms'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

      // Should cover 14 days (start + restore for Fajar => at least 26 alarms)
      expect(alarms.length, greaterThanOrEqualTo(26));

      // Verify dayOffset=1 Fajar start alarm matches Europe/London wall clock
      final londonLoc = tz.getLocation('Europe/London');
      final londonTomorrow =
          tz.TZDateTime.now(londonLoc).add(const Duration(days: 1));
      final londonTiming = TimingsData.instance.timingFor(londonTomorrow)!;
      final fajarPrayer =
          londonTiming.allTimings.firstWhere((p) => p.name == 'Fajar');
      final fajarDt = fajarPrayer.toDateTime(date: londonTomorrow);
      final expectedStartMs = tz.TZDateTime(
        londonLoc,
        fajarDt.year,
        fajarDt.month,
        fajarDt.day,
        fajarDt.hour,
        fajarDt.minute,
      ).add(const Duration(minutes: 15)).millisecondsSinceEpoch;

      final day1Start = alarms.firstWhere((a) => a['id'] == 1001);
      expect(day1Start['triggerTimeMillis'], equals(expectedStartMs));
    });
  });
}
