import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/timings_data.dart';
import '../utils/prayer_state.dart';
import '../l10n/world_translations.dart';
import 'developer_log_service.dart';

class WidgetService {
  static const _appGroupId = 'group.pk.sukkur.salah';
  static const _iOSWidgetName = 'PrayerWidget';

  static const _androidProviders = [
    'pk.sukkur.salah.PrayerWidgetSmallProvider',
    'pk.sukkur.salah.PrayerWidgetMediumProvider',
    'pk.sukkur.salah.PrayerWidgetLargeProvider',
    'pk.sukkur.salah.PrayerWidgetTinyProvider',
    'pk.sukkur.salah.PrayerWidgetSlimProvider',
    'pk.sukkur.salah.PrayerWidgetCircleProvider',
    'pk.sukkur.salah.PrayerWidgetVerticalProvider',
  ];

  static List<String> get androidProviders => _androidProviders;

  static Future<void> updateWidget() async {
    if (kIsWeb) {
      DeveloperLogService.instance.info(
        'Widget update simulated for Web (Android AppWidget channels active on physical device)',
        tag: 'WidgetService',
      );
      return;
    }
    try {
      await HomeWidget.setAppGroupId(_appGroupId);
      
      // Load current settings from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      
      // Get language code
      final langRaw = prefs.getString('language_code');
      String language = 'english';
      if (langRaw != null) {
        language = langRaw;
      } else {
        if (prefs.getBool('is_sindhi') == true) {
          language = 'sindhi';
        } else if (prefs.getBool('is_urdu') == true) {
          language = 'urdu';
        }
      }
      
      // Save it to HomeWidget immediately
      await HomeWidget.saveWidgetData('language_code', language);
      
      // Get time format
      final tf = prefs.getInt('time_format') ?? 0;
      await HomeWidget.saveWidgetData('time_format', tf);

      // Compute and save location_string for Kotlin widget
      // Just the city - the widgets are small, and "Sindh, Pakistan" only
      // crowded the line (and overlapped the clock on the smallest ones).
      final locMode = prefs.getString('location_mode');
      String locationStr = 'Sukkur';

      if (locMode == 'world' && prefs.getString('city_name') != null) {
        locationStr = prefs.getString('city_name')!;
      } else {
        if (language == 'urdu') {
          locationStr = 'سکھر';
        } else if (language == 'sindhi') {
          locationStr = 'سکر';
        } else if (language == 'arabic') {
          locationStr = 'سكر';
        } else {
          locationStr = worldTranslations[language]?['Sukkur'] ?? 'Sukkur';
        }
      }
      await prefs.setString('location_string', locationStr);
      await HomeWidget.saveWidgetData('location_string', locationStr);


      // Ensure TimingsData is loaded (crucial for background task)
      await TimingsData.instance.load();

      // The timings' own clock, so the widget's countdown agrees with the app
      // and the notification rather than reading a world city on device time.
      final now = TimingsData.instance.nowForTimings();
      final today = TimingsData.instance.timingFor(now);
      if (today == null) return;

      final state = computePrayerState(now, today);

      await HomeWidget.saveWidgetData('prayer_name', state?.prayer.name ?? 'Fajr');
      final prayerTimeStr = state != null
          ? '${state.prayer.displayTime} ${state.prayer.displayIsPm ? 'PM' : 'AM'}'
          : '';
      await HomeWidget.saveWidgetData('prayer_time', prayerTimeStr);
      await HomeWidget.saveWidgetData('is_elapsed', state?.isElapsed ?? false);

      Duration duration = state?.duration ?? Duration.zero;
      if (state != null && !state.isElapsed) {
        final ms = duration.inMilliseconds;
        final seconds = ms <= 0 ? 0 : (ms / 1000).ceil();
        duration = Duration(seconds: seconds);
      }
      final h = duration.inHours;
      final m = duration.inMinutes.remainder(60);
      final s = duration.inSeconds.remainder(60);

      final sign = state?.isElapsed == true ? '+' : '−';
      final timeStr = h > 0
          ? '$sign${h.toString().padLeft(2, '0')}h ${m.toString().padLeft(2, '0')}m ${s.toString().padLeft(2, '0')}s'
          : '$sign${m.toString().padLeft(2, '0')}m ${s.toString().padLeft(2, '0')}s';

      final countdown = state == null ? '--:--' : timeStr;

      await HomeWidget.saveWidgetData('countdown', countdown);

      // Save all prayer times with AM/PM
      for (final p in today.allTimings) {
        final val = '${p.displayTime} ${p.displayIsPm ? 'PM' : 'AM'}';
        final key = p.name.replaceAll(' ', '_');
        await HomeWidget.saveWidgetData('time_$key', val);
        if (p.name == 'Asr Hanafi' || p.name == 'Asr') {
          await HomeWidget.saveWidgetData('time_Asr', val);
          await HomeWidget.saveWidgetData('time_Asr_Hanafi', val);
        }
      }

      // Notify every registered widget provider
      for (final provider in _androidProviders) {
        await HomeWidget.updateWidget(
          qualifiedAndroidName: provider,
          iOSName: _iOSWidgetName,
        );
      }
      DeveloperLogService.instance.info(
        'Updated ${_androidProviders.length} widget providers (Prayer: ${state?.prayer.name}, Countdown: $countdown)',
        tag: 'WidgetService',
      );
    } catch (e, st) {
      DeveloperLogService.instance.error(
        'Failed to update widgets: $e',
        tag: 'WidgetService',
        details: '$st',
      );
    }
  }

  /// Reads current SharedPreferences payload pushed to HomeWidget.
  static Future<Map<String, dynamic>> getWidgetPayloadSnapshot() async {
    if (kIsWeb) {
      return {
        'status': 'Active in Android APK (Ready for device install)',
        'platform': 'Web Browser Preview',
        'note': 'Android AppWidgets & iOS WidgetKit run on physical devices.',
        'providers': '7 Providers registered in AndroidManifest.xml',
      };
    }
    try {
      await HomeWidget.setAppGroupId(_appGroupId);
      final keys = [
        'language_code',
        'time_format',
        'location_string',
        'prayer_name',
        'prayer_time',
        'is_elapsed',
        'countdown',
        'time_Intiha_e_Sehar',
        'time_Fajar',
        'time_Tulu_Aftab',
        'time_Tulu_e_Aftab',
        'time_Ishraq',
        'time_Zawal',
        'time_Zuhar',
        'time_Asr',
        'time_Asr_Hanafi',
        'time_Maghrib',
        'time_Isha',
      ];
      final snapshot = <String, dynamic>{};
      for (final key in keys) {
        final val = await HomeWidget.getWidgetData(key);
        if (val != null) {
          snapshot[key] = val;
        }
      }
      return snapshot;
    } catch (e) {
      return {'error': e.toString()};
    }
  }
}
