import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/timings_data.dart';
import '../providers/settings_provider.dart' show KarachiLocation, SukkurLocation;
import '../utils/prayer_state.dart';
import '../l10n/world_translations.dart';
import '../l10n/world_translations_extra.dart';
import 'developer_log_service.dart';
import 'jamaat_times_service.dart';

class WidgetService {
  static const _appGroupId = 'group.pk.sukkur.salah';
  static const _iOSWidgetName = 'PrayerWidget';

  static const _androidProviders = [
    'pk.sukkur.salah.PrayerWidgetMediumProvider',
    'pk.sukkur.salah.PrayerWidgetLargeProvider',
    'pk.sukkur.salah.PrayerWidgetSlimProvider',
    'pk.sukkur.salah.PrayerWidgetCircleProvider',
    'pk.sukkur.salah.PrayerWidgetVerticalProvider',
    'pk.sukkur.salah.PrayerWidgetSunArcProvider',
    'pk.sukkur.salah.PrayerWidgetTasbeehProvider',
    'pk.sukkur.salah.PrayerWidgetSehriIftarProvider',
    'pk.sukkur.salah.PrayerWidgetMinimalClockProvider',
    'pk.sukkur.salah.PrayerWidgetJamaatAllProvider',
    'pk.sukkur.salah.PrayerWidgetJamaatDockProvider',
  ];

  static String localizedMasjidName(JamaatMasjidInfo masjid, String language) {
    final lang = language.toLowerCase();
    final dynamicName = masjid.getNameFor(lang);
    if (dynamicName.isNotEmpty && dynamicName != masjid.nameKey) {
      return dynamicName;
    }
    final extraMap = additionalTranslations[lang];
    if (extraMap != null && (extraMap[masjid.nameKey]?.isNotEmpty ?? false)) {
      return extraMap[masjid.nameKey]!;
    }
    final worldMap = worldTranslations[lang];
    if (worldMap != null && (worldMap[masjid.nameKey]?.isNotEmpty ?? false)) {
      return worldMap[masjid.nameKey]!;
    }
    if (lang == 'sindhi' || lang == 'arabic' || lang == 'persian') {
      final urExtra = additionalTranslations['urdu']?[masjid.nameKey];
      if (urExtra != null && urExtra.isNotEmpty) return urExtra;
      final urWorld = worldTranslations['urdu']?[masjid.nameKey];
      if (urWorld != null && urWorld.isNotEmpty) return urWorld;
      final urDyn = masjid.getNameFor('urdu');
      if (urDyn.isNotEmpty && urDyn != masjid.nameKey) return urDyn;
    }
    return dynamicName.isNotEmpty ? dynamicName : masjid.nameKey;
  }

  static String? resolveActiveJamaatCity(SharedPreferences prefs) {
    final locMode = prefs.getString('location_mode');
    if (locMode != 'world') return 'sukkur';
    final lat = prefs.getDouble('latitude');
    final lng = prefs.getDouble('longitude');
    final cityName = prefs.getString('city_name');
    if (KarachiLocation.covers(lat, lng, cityName)) {
      return 'karachi';
    }
    if (SukkurLocation.matchesName(cityName) ||
        (lat != null && lng != null && SukkurLocation.isNear(lat, lng))) {
      return 'sukkur';
    }
    return null;
  }

  static Future<void> setSelectedWidgetMasjid(String city, String masjidId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('widget_selected_masjid_${city.toLowerCase()}', masjidId);
    await updateWidget();
  }

  static List<String> get androidProviders => _androidProviders;

  static Future<void>? _inFlightUpdate;
  static bool _rerunRequested = false;
  static bool _rerunOnlyIfActive = true;

  static Future<bool> _hasActiveAndroidWidgets() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      const nativeChannel = MethodChannel('pk.sukkur.salah/native_helper');
      final active = await nativeChannel.invokeMethod<bool>('hasActiveWidgets');
      return active ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> updateWidget({bool onlyIfActive = false}) async {
    if (_inFlightUpdate != null) {
      _rerunRequested = true;
      _rerunOnlyIfActive = _rerunOnlyIfActive && onlyIfActive;
      return _inFlightUpdate!;
    }

    final completer = _runUpdateLoop(initialOnlyIfActive: onlyIfActive);
    _inFlightUpdate = completer;
    try {
      await completer;
    } finally {
      _inFlightUpdate = null;
    }
  }

  static Future<void> _runUpdateLoop({required bool initialOnlyIfActive}) async {
    bool currentOnlyIfActive = initialOnlyIfActive;
    while (true) {
      _rerunRequested = false;
      _rerunOnlyIfActive = true;
      await _updateWidgetCore(onlyIfActive: currentOnlyIfActive);
      if (!_rerunRequested) break;
      currentOnlyIfActive = _rerunOnlyIfActive;
    }
  }

  static Future<void> _updateWidgetCore({required bool onlyIfActive}) async {
    if (kIsWeb) {
      DeveloperLogService.instance.info(
        'Widget update simulated for Web (Android AppWidget channels active on physical device)',
        tag: 'WidgetService',
      );
      return;
    }
    if (onlyIfActive && !(await _hasActiveAndroidWidgets())) {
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

      // Save city-filtered masjid Jama'at timings for Masjid Jama'at All-6 & Jama'at Dock widgets
      try {
        final activeCity = resolveActiveJamaatCity(prefs);
        if (activeCity == null) {
          await HomeWidget.saveWidgetData('jamaat_has_masjid', false);
          await HomeWidget.saveWidgetData('jamaat_active_city', '');
          await HomeWidget.saveWidgetData('jamaat_cycle_list', '[]');
        } else {
          final jamaatService = JamaatTimesService.instance;
          await jamaatService.loadLocalCache();
          final masjids = jamaatService.getMasjidList(city: activeCity);
          if (masjids.isNotEmpty) {
            final explicitId = prefs.getString('widget_selected_masjid_$activeCity');
            final pinnedIds = prefs.getStringList('pinned_jamaat_masjid_ids_$activeCity') ??
                (activeCity == 'sukkur'
                    ? (prefs.getStringList('pinned_jamaat_masjid_ids') ?? const <String>[])
                    : const <String>[]);
            final preferredId = (explicitId != null && explicitId.isNotEmpty)
                ? explicitId
                : (pinnedIds.isNotEmpty ? pinnedIds.first : null);

            JamaatMasjidInfo selectedMasjid = masjids.first;
            if (preferredId != null) {
              for (final m in masjids) {
                if (m.id == preferredId) {
                  selectedMasjid = m;
                  break;
                }
              }
            }
            final timing = jamaatService.getTimingFor(selectedMasjid);
            final masjidName = localizedMasjidName(selectedMasjid, language);
            final widgetMaghrib = jamaatService.isDynamicSunsetMaghrib(selectedMasjid)
                ? 'Sunset'
                : timing.maghrib;

            // Build cycle list for instant home-screen switching (pinned masajid if >=2, else all city masajid)
            final masjidById = {for (final m in masjids) m.id: m};
            final pinnedMasjids = <JamaatMasjidInfo>[];
            for (final pid in pinnedIds) {
              final found = masjidById[pid];
              if (found != null) pinnedMasjids.add(found);
            }
            final cycleSource = pinnedMasjids.length >= 2 ? pinnedMasjids : masjids;
            final cyclePayload = cycleSource.map((m) {
              final t = jamaatService.getTimingFor(m);
              final mag = jamaatService.isDynamicSunsetMaghrib(m) ? 'Sunset' : t.maghrib;
              return {
                'id': m.id,
                'name': localizedMasjidName(m, language),
                'fajr': t.fajr,
                'zuhar': t.zuhar,
                'asar': t.asar,
                'maghrib': mag,
                'isha': t.isha,
                'jummah': t.jummah,
              };
            }).toList();

            await HomeWidget.saveWidgetData('jamaat_has_masjid', true);
            await HomeWidget.saveWidgetData('jamaat_active_city', activeCity);
            await HomeWidget.saveWidgetData('jamaat_masjid_id', selectedMasjid.id);
            await HomeWidget.saveWidgetData('jamaat_masjid_name', masjidName);
            await HomeWidget.saveWidgetData('jamaat_fajr', timing.fajr);
            await HomeWidget.saveWidgetData('jamaat_zuhar', timing.zuhar);
            await HomeWidget.saveWidgetData('jamaat_asar', timing.asar);
            await HomeWidget.saveWidgetData('jamaat_maghrib', widgetMaghrib);
            await HomeWidget.saveWidgetData('jamaat_isha', timing.isha);
            await HomeWidget.saveWidgetData('jamaat_jummah', timing.jummah);
            await HomeWidget.saveWidgetData('jamaat_cycle_list', jsonEncode(cyclePayload));
          } else {
            await HomeWidget.saveWidgetData('jamaat_has_masjid', false);
            await HomeWidget.saveWidgetData('jamaat_active_city', '');
            await HomeWidget.saveWidgetData('jamaat_cycle_list', '[]');
          }
        }
      } catch (_) {}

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
        'providers': '11 Providers registered in AndroidManifest.xml',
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
