import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// All-time totals: each device counted once, ever.
class LifetimeStats {
  final int totalDevices;
  final Map<String, int> versionCounts;
  final Map<String, int> cityCounts;
  final Map<String, int> countryCounts;

  LifetimeStats({
    required this.totalDevices,
    required this.versionCounts,
    required this.cityCounts,
    required this.countryCounts,
  });
}

/// Represents daily usage analytics including versions and locations.
class DailyAppStats {
  final int totalOpens; // total launches/sessions
  final int totalUsers; // unique users today
  final Map<String, int> openVersionCounts;
  final Map<String, int> userVersionCounts;
  final Map<String, int> openCityCounts;
  final Map<String, int> userCityCounts;
  final Map<String, int> openCountryCounts;
  final Map<String, int> userCountryCounts;

  DailyAppStats({
    required this.totalOpens,
    required this.totalUsers,
    required this.openVersionCounts,
    required this.userVersionCounts,
    required this.openCityCounts,
    required this.userCityCounts,
    required this.openCountryCounts,
    required this.userCountryCounts,
  });

  // Backward compatibility getters
  Map<String, int> get versionCounts => userVersionCounts.isNotEmpty ? userVersionCounts : openVersionCounts;
  Map<String, int> get cityCounts => userCityCounts.isNotEmpty ? userCityCounts : openCityCounts;
  Map<String, int> get countryCounts => userCountryCounts.isNotEmpty ? userCountryCounts : openCountryCounts;
}

/// Service to track daily user engagement, app versions, cities, countries,
/// and Imam / Muazzin heartbeat status in Cloud Firestore.
class AppActivityService {
  static const String _firestoreProjectId = 'sukkur-salah';
  static const String _prefKeyLastDailyPingDate = 'app_activity_last_daily_ping_date';

  /// Records an app open for the current day along with version, city, and country.
  /// Tracks BOTH total opens (every launch) AND unique users (throttled once per calendar day per device).
  static Future<void> recordAppOpen({
    String? currentCity,
    String? worldCityName,
    String? restoreLocaleIdentifier,
  }) async {
    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      
      final prefs = await SharedPreferences.getInstance();
      final lastPing = prefs.getString(_prefKeyLastDailyPingDate);
      final isFirstOpenToday = (lastPing != todayStr);

      if (isFirstOpenToday) {
        await prefs.setString(_prefKeyLastDailyPingDate, todayStr);
      }

      String versionStr = 'v1.6.4';
      try {
        final pkg = await PackageInfo.fromPlatform();
        versionStr = 'v${pkg.version}';
      } catch (_) {}

      // Fallback place: the city the user picked in the app (Jantri = Pakistan).
      final rawCity = (currentCity ?? 'sukkur').toLowerCase().trim();
      final hasWorldCity = worldCityName != null && worldCityName.trim().isNotEmpty;
      final fallbackCity = hasWorldCity
          ? worldCityName.trim()
          : (rawCity.contains('karachi') ? 'Karachi' : 'Sukkur');
      final fallbackCountry = hasWorldCity ? 'Unknown' : 'Pakistan';

      // Real detected city & country (permission already granted → no popup).
      final place = await _resolvePlace(
        fallbackCity: fallbackCity,
        fallbackCountry: fallbackCountry,
        restoreLocaleIdentifier: restoreLocaleIdentifier,
      );
      final cityKey = _safeKey(place.$1, 'Unknown');
      final countryKey = _safeKey(place.$2, 'Unknown');

      // Atomic increment transforms in Firestore
      final commitUrl = Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents:commit',
      );

      final docPath = 'projects/$_firestoreProjectId/databases/(default)/documents/app_activity_daily/$todayStr';

      // Clean field key for firestore map
      final versionFieldKey = versionStr.replaceAll('.', '_');

      final List<Map<String, dynamic>> transforms = [
        // Always increment total opens / launches & open-wise breakdowns
        {
          'fieldPath': 'total_opens',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'open_versions.$versionFieldKey',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'open_cities.`$cityKey`',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'open_countries.`$countryKey`',
          'increment': {'integerValue': '1'},
        },
        // Fallback for older fields
        {
          'fieldPath': 'versions.$versionFieldKey',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'cities.`$cityKey`',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'countries.`$countryKey`',
          'increment': {'integerValue': '1'},
        },
        {
          'fieldPath': 'last_active_time',
          'setToServerValue': 'REQUEST_TIME',
        },
      ];

      // If this is the device's first open today, also increment unique user counters
      if (isFirstOpenToday) {
        transforms.addAll([
          {
            'fieldPath': 'total_users',
            'increment': {'integerValue': '1'},
          },
          {
            'fieldPath': 'user_versions.$versionFieldKey',
            'increment': {'integerValue': '1'},
          },
          {
            'fieldPath': 'user_cities.`$cityKey`',
            'increment': {'integerValue': '1'},
          },
          {
            'fieldPath': 'user_countries.`$countryKey`',
            'increment': {'integerValue': '1'},
          },
        ]);
      }

      final writes = <Map<String, dynamic>>[
        {
          'transform': {
            'document': docPath,
            'fieldTransforms': transforms,
          },
        },
      ];

      // Lifetime: count this device exactly once, ever (first open of this build).
      final alreadyCounted = prefs.getBool(_prefKeyLifetimeCounted) ?? false;
      if (!alreadyCounted) {
        await prefs.setBool(_prefKeyLifetimeCounted, true);
        writes.add({
          'transform': {
            'document': 'projects/$_firestoreProjectId/databases/(default)/documents/app_activity_lifetime/summary',
            'fieldTransforms': [
              {
                'fieldPath': 'total_devices',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'versions.$versionFieldKey',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'cities.`$cityKey`',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'countries.`$countryKey`',
                'increment': {'integerValue': '1'},
              },
              {
                'fieldPath': 'last_new_device_time',
                'setToServerValue': 'REQUEST_TIME',
              },
            ],
          },
        });
      }

      final body = jsonEncode({'writes': writes});

      unawaited(
        http.post(
          commitUrl,
          headers: {'Content-Type': 'application/json'},
          body: body,
        ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)),
      );
    } catch (e) {
      debugPrint('AppActivityService.recordAppOpen error: $e');
    }
  }

  static const String _kGeoCity = 'app_activity_geo_city';
  static const String _kGeoCountry = 'app_activity_geo_country';
  static const String _kGeoLat = 'app_activity_geo_lat';
  static const String _kGeoLng = 'app_activity_geo_lng';
  static const String _kGeoTime = 'app_activity_geo_time';

  /// Makes a name safe to use as a Firestore map key (letters, digits, spaces only).
  static String _safeKey(String? raw, String fallback) {
    final cleaned = (raw ?? '')
        .replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? fallback : cleaned;
  }

  /// Resolves the user's real (city, country) using the last known position.
  /// Never prompts for permission and never switches the GPS on. Results are
  /// cached; the lookup repeats only after ~24h or a move of more than 20 km.
  /// Falls back to the cached place, then to the supplied fallback.
  static Future<(String, String)> _resolvePlace({
    required String fallbackCity,
    required String fallbackCountry,
    String? restoreLocaleIdentifier,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cachedCity = prefs.getString(_kGeoCity);
    final cachedCountry = prefs.getString(_kGeoCountry);
    final cached = (cachedCity != null && cachedCity.isNotEmpty)
        ? (cachedCity, (cachedCountry == null || cachedCountry.isEmpty) ? 'Unknown' : cachedCountry)
        : null;
    final fallback = cached ?? (fallbackCity, fallbackCountry);

    if (kIsWeb) return fallback;
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.whileInUse && perm != LocationPermission.always) {
        return fallback;
      }
      final pos = await Geolocator.getLastKnownPosition();
      if (pos == null) return fallback;

      // Reuse the cache when still fresh and the user hasn't moved far.
      final lastLat = prefs.getDouble(_kGeoLat);
      final lastLng = prefs.getDouble(_kGeoLng);
      final lastTime = prefs.getInt(_kGeoTime) ?? 0;
      final ageMs = DateTime.now().millisecondsSinceEpoch - lastTime;
      if (cached != null && lastLat != null && lastLng != null && ageMs < 24 * 3600 * 1000) {
        final moved = Geolocator.distanceBetween(lastLat, lastLng, pos.latitude, pos.longitude);
        if (moved < 20000) return cached;
      }

      // English names so the same city is never split across languages.
      await setLocaleIdentifier('en_US');
      List<Placemark> marks = const [];
      try {
        marks = await placemarkFromCoordinates(pos.latitude, pos.longitude)
            .timeout(const Duration(seconds: 6));
      } finally {
        if (restoreLocaleIdentifier != null) {
          try {
            await setLocaleIdentifier(restoreLocaleIdentifier);
          } catch (_) {}
        }
      }
      if (marks.isEmpty) return fallback;

      final p = marks.first;
      String? first(List<String?> options) {
        for (final o in options) {
          final t = o?.trim();
          if (t != null && t.isNotEmpty) return t;
        }
        return null;
      }

      final city = first([p.locality, p.subAdministrativeArea, p.administrativeArea]);
      final country = first([p.country]);
      if (city == null) return fallback;
      final result = (city, country ?? 'Unknown');

      await prefs.setString(_kGeoCity, result.$1);
      await prefs.setString(_kGeoCountry, result.$2);
      await prefs.setDouble(_kGeoLat, pos.latitude);
      await prefs.setDouble(_kGeoLng, pos.longitude);
      await prefs.setInt(_kGeoTime, DateTime.now().millisecondsSinceEpoch);
      return result;
    } catch (e) {
      debugPrint('AppActivityService._resolvePlace error: $e');
      return fallback;
    }
  }

  static String? _cachedAppVersion;

  static Future<String> _getAppVersion() async {
    if (_cachedAppVersion != null) return _cachedAppVersion!;
    String versionStr = 'v1.6.4';
    try {
      final pkg = await PackageInfo.fromPlatform();
      versionStr = 'v${pkg.version}';
    } catch (_) {}
    _cachedAppVersion = versionStr;
    return versionStr;
  }

  /// Records an Imam / Muazzin check-in and whether a popup notice was shown to them.
  /// Uses `updateMask` so normal app opens never overwrite `reminder_status`
  /// ('confirmed' / 'later' / 'updated') from a previous 10-day reminder response.
  static Future<void> recordImamCheckIn({
    required String masjidId,
    required String masjidName,
    required bool noticeShown,
    required String noticeType, // 'instant', 'overdue', 'none'
    String lastAction = 'opened', // 'confirmed', 'later', 'editing', 'updated', 'opened'
    String? activeReminderStatus,
    DateTime? activeReminderAt,
    DateTime? activeSnoozedUntil,
  }) async {
    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final versionStr = await _getAppVersion();

      final fields = <String, dynamic>{
        'masjid_id': {'stringValue': masjidId},
        'masjid_name': {'stringValue': masjidName},
        'last_active_date': {'stringValue': todayStr},
        'last_active_time': {'stringValue': timeStr},
        'last_active_timestamp': {'stringValue': now.toIso8601String()},
        'notice_shown': {'booleanValue': noticeShown},
        'notice_type': {'stringValue': noticeType},
        'last_action': {'stringValue': lastAction},
        'app_version': {'stringValue': versionStr},
      };

      final updateMasks = <String>[
        'updateMask.fieldPaths=masjid_id',
        'updateMask.fieldPaths=masjid_name',
        'updateMask.fieldPaths=last_active_date',
        'updateMask.fieldPaths=last_active_time',
        'updateMask.fieldPaths=last_active_timestamp',
        'updateMask.fieldPaths=notice_shown',
        'updateMask.fieldPaths=notice_type',
        'updateMask.fieldPaths=last_action',
        'updateMask.fieldPaths=app_version',
      ];

      if (noticeShown) {
        fields['last_notice_shown_at'] = {'stringValue': now.toIso8601String()};
        updateMasks.add('updateMask.fieldPaths=last_notice_shown_at');
      }

      // Sync active local reminder response (e.g. if tapped while offline or from previous session)
      if (activeReminderStatus != null && activeReminderStatus.isNotEmpty) {
        fields['reminder_status'] = {'stringValue': activeReminderStatus};
        updateMasks.add('updateMask.fieldPaths=reminder_status');
        if (activeSnoozedUntil != null) {
          fields['reminder_snoozed_until'] = {'stringValue': activeSnoozedUntil.toIso8601String()};
          updateMasks.add('updateMask.fieldPaths=reminder_snoozed_until');
        }
        if (activeReminderAt != null) {
          final rDate = '${activeReminderAt.year}-${activeReminderAt.month.toString().padLeft(2, '0')}-${activeReminderAt.day.toString().padLeft(2, '0')}';
          final rTime = '${activeReminderAt.hour.toString().padLeft(2, '0')}:${activeReminderAt.minute.toString().padLeft(2, '0')}';
          fields['reminder_action_at'] = {'stringValue': activeReminderAt.toIso8601String()};
          fields['reminder_action_date'] = {'stringValue': rDate};
          fields['reminder_action_time'] = {'stringValue': rTime};
          updateMasks.addAll([
            'updateMask.fieldPaths=reminder_action_at',
            'updateMask.fieldPaths=reminder_action_date',
            'updateMask.fieldPaths=reminder_action_time',
          ]);
        }
      }

      final queryParams = updateMasks.join('&');
      // Send to Cloud Firestore document: imam_activity/{masjid_id}
      final docUrl = Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/imam_activity/$masjidId?$queryParams',
      );

      final payload = {'fields': fields};

      unawaited(
        http.patch(
          docUrl,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)),
      );
    } catch (e) {
      debugPrint('AppActivityService.recordImamCheckIn error: $e');
    }
  }

  /// Records when an Imam confirms timings are up to date, snoozes (Later), edits, or updates.
  static Future<void> recordImamAction({
    required String masjidId,
    String? masjidName,
    required String action, // 'confirmed', 'later', 'editing', 'updated'
    DateTime? snoozedUntil,
  }) async {
    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final versionStr = await _getAppVersion();

      final fields = <String, dynamic>{
        'masjid_id': {'stringValue': masjidId},
        'last_action': {'stringValue': action},
        'last_active_date': {'stringValue': todayStr},
        'last_active_time': {'stringValue': timeStr},
        'last_active_timestamp': {'stringValue': now.toIso8601String()},
        'app_version': {'stringValue': versionStr},
      };
      final updateMasks = <String>[
        'updateMask.fieldPaths=masjid_id',
        'updateMask.fieldPaths=last_action',
        'updateMask.fieldPaths=last_active_time',
        'updateMask.fieldPaths=last_active_date',
        'updateMask.fieldPaths=last_active_timestamp',
        'updateMask.fieldPaths=app_version',
      ];
      if (masjidName != null && masjidName.isNotEmpty) {
        fields['masjid_name'] = {'stringValue': masjidName};
        updateMasks.add('updateMask.fieldPaths=masjid_name');
      }

      // Persist explicit 10-day reminder decision in dedicated fields so subsequent
      // app opens ('opened') never wipe out whether Imam tapped Confirmed OK or Remind Later.
      if (action == 'confirmed' || action == 'later' || action == 'updated') {
        fields['reminder_status'] = {'stringValue': action};
        fields['reminder_action_at'] = {'stringValue': now.toIso8601String()};
        fields['reminder_action_date'] = {'stringValue': todayStr};
        fields['reminder_action_time'] = {'stringValue': timeStr};
        fields['reminder_snoozed_until'] = {
          'stringValue': snoozedUntil?.toIso8601String() ?? '',
        };
        fields['notice_shown'] = {'booleanValue': false};
        updateMasks.addAll([
          'updateMask.fieldPaths=reminder_status',
          'updateMask.fieldPaths=reminder_action_at',
          'updateMask.fieldPaths=reminder_action_date',
          'updateMask.fieldPaths=reminder_action_time',
          'updateMask.fieldPaths=reminder_snoozed_until',
          'updateMask.fieldPaths=notice_shown',
        ]);
      }

      final queryParams = updateMasks.join('&');
      final docUrl = Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/imam_activity/$masjidId?$queryParams',
      );

      final payload = {'fields': fields};

      unawaited(
        http.patch(
          docUrl,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 8)).catchError((_) => http.Response('', 500)),
      );
    } catch (e) {
      debugPrint('AppActivityService.recordImamAction error: $e');
    }
  }

  static const String _prefKeyLifetimeCounted = 'app_activity_lifetime_counted';

  /// Fetches all-time unique-device totals (each device counted once, ever).
  static Future<LifetimeStats> fetchLifetimeStats() async {
    int total = 0;
    final versions = <String, int>{};
    final cities = <String, int>{};
    final countries = <String, int>{};
    try {
      final url = Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/app_activity_lifetime/summary',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final fields = (jsonDecode(res.body) as Map<String, dynamic>)['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          total = int.tryParse(fields['total_devices']?['integerValue']?.toString() ?? '0') ?? 0;
          void parse(String name, Map<String, int> target, {bool isVersion = false}) {
            final m = fields[name]?['mapValue']?['fields'] as Map<String, dynamic>?;
            m?.forEach((k, v) {
              target[isVersion ? k.replaceAll('_', '.') : k] =
                  int.tryParse(v['integerValue']?.toString() ?? '0') ?? 0;
            });
          }
          parse('versions', versions, isVersion: true);
          parse('cities', cities);
          parse('countries', countries);
        }
      }
    } catch (e) {
      debugPrint('Error fetching lifetime stats: $e');
    }
    return LifetimeStats(
      totalDevices: total,
      versionCounts: versions,
      cityCounts: cities,
      countryCounts: countries,
    );
  }

  /// Fetches daily stats (opens, unique users, versions, cities, countries) from Firestore.
  static Future<DailyAppStats> fetchDailyStats() async {
    int totalOpens = 0;
    int totalUsers = 0;
    final Map<String, int> openVersions = {};
    final Map<String, int> userVersions = {};
    final Map<String, int> openCities = {};
    final Map<String, int> userCities = {};
    final Map<String, int> openCountries = {};
    final Map<String, int> userCountries = {};

    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final url = Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/app_activity_daily/$todayStr',
      );
      final res = await http.get(url).timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final fields = data['fields'] as Map<String, dynamic>?;
        if (fields != null) {
          if (fields['total_opens'] != null) {
            totalOpens = int.tryParse(fields['total_opens']['integerValue']?.toString() ?? '0') ?? 0;
          }
          if (fields['total_users'] != null) {
            totalUsers = int.tryParse(fields['total_users']['integerValue']?.toString() ?? '0') ?? 0;
          } else {
            // Fallback for older records
            totalUsers = totalOpens;
          }

          void parseMap(String fieldName, Map<String, int> target, {bool isVersion = false}) {
            final m = fields[fieldName]?['mapValue']?['fields'] as Map<String, dynamic>?;
            if (m != null) {
              m.forEach((k, v) {
                final val = int.tryParse(v['integerValue']?.toString() ?? '0') ?? 0;
                // Only version keys use '_' in place of '.'; city/country keep their names.
                target[isVersion ? k.replaceAll('_', '.') : k] = val;
              });
            }
          }

          // Parse open breakdowns
          parseMap('open_versions', openVersions, isVersion: true);
          if (openVersions.isEmpty) parseMap('versions', openVersions, isVersion: true);

          parseMap('open_cities', openCities);
          if (openCities.isEmpty) parseMap('cities', openCities);

          parseMap('open_countries', openCountries);
          if (openCountries.isEmpty) parseMap('countries', openCountries);

          // Parse user breakdowns
          parseMap('user_versions', userVersions, isVersion: true);
          if (userVersions.isEmpty) userVersions.addAll(openVersions);

          parseMap('user_cities', userCities);
          if (userCities.isEmpty) userCities.addAll(openCities);

          parseMap('user_countries', userCountries);
          if (userCountries.isEmpty) userCountries.addAll(openCountries);
        }
      }
    } catch (e) {
      debugPrint('Error fetching daily stats: $e');
    }

    return DailyAppStats(
      totalOpens: totalOpens,
      totalUsers: totalUsers > 0 ? totalUsers : totalOpens,
      openVersionCounts: openVersions,
      userVersionCounts: userVersions,
      openCityCounts: openCities,
      userCityCounts: userCities,
      openCountryCounts: openCountries,
      userCountryCounts: userCountries,
    );
  }

  /// Fetches all active Imam heartbeats from Firestore (with pagination support).
  static Future<List<ImamHeartbeat>> fetchImamHeartbeats() async {
    final list = <ImamHeartbeat>[];
    try {
      String? pageToken;
      for (int page = 0; page < 3; page++) {
        final tokenQuery = (pageToken != null && pageToken.isNotEmpty)
            ? '&pageToken=${Uri.encodeQueryComponent(pageToken)}'
            : '';
        final url = Uri.parse(
          'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/imam_activity?pageSize=300$tokenQuery',
        );
        final res = await http.get(url).timeout(const Duration(seconds: 5));
        if (res.statusCode != 200) break;

        final data = jsonDecode(res.body);
        final docs = data['documents'] as List<dynamic>? ?? [];
        for (final doc in docs) {
          final fields = doc['fields'] as Map<String, dynamic>?;
          if (fields == null) continue;
          final hb = ImamHeartbeat.fromFirestore(fields);
          if (hb.masjidId.isEmpty || hb.masjidId.startsWith('_')) continue;
          list.add(hb);
        }
        final next = data['nextPageToken']?.toString();
        if (next == null || next.isEmpty) break;
        pageToken = next;
      }
      list.sort((a, b) {
        final ta = a.lastActiveTimestamp ?? DateTime(2000);
        final tb = b.lastActiveTimestamp ?? DateTime(2000);
        return tb.compareTo(ta);
      });
    } catch (e) {
      debugPrint('Error fetching imam heartbeats: $e');
    }
    return list;
  }

  /// Clears test analytics (today's daily doc, lifetime summary, and all imam_activity docs)
  /// so the developer can start with a clean slate before publishing a release.
  static Future<bool> resetTestAnalytics() async {
    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final futures = <Future<http.Response>>[
        http.delete(Uri.parse(
          'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/app_activity_daily/$todayStr',
        )).timeout(const Duration(seconds: 6)),
        http.delete(Uri.parse(
          'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/app_activity_lifetime/summary',
        )).timeout(const Duration(seconds: 6)),
      ];

      final heartbeats = await fetchImamHeartbeats();
      for (final hb in heartbeats) {
        if (hb.masjidId.isNotEmpty) {
          futures.add(
            http.delete(Uri.parse(
              'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/imam_activity/${hb.masjidId}',
            )).timeout(const Duration(seconds: 6)),
          );
        }
      }

      await Future.wait(futures.map((f) => f.catchError((_) => http.Response('', 500))));

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyLastDailyPingDate);
      await prefs.remove(_prefKeyLifetimeCounted);
      return true;
    } catch (e) {
      debugPrint('Error resetting test analytics: $e');
      return false;
    }
  }
}

/// Represents an Imam heartbeat record from Firestore.
class ImamHeartbeat {
  final String masjidId;
  final String masjidName;
  final String lastActiveDate;
  final String lastActiveTime;
  final DateTime? lastActiveTimestamp;
  final bool noticeShown;
  final String noticeType;
  final String lastAction; // 'confirmed', 'later', 'editing', 'updated', 'opened'
  final String appVersion;
  final String reminderStatus; // 'confirmed', 'later', 'updated', or ''
  final String reminderActionDate;
  final String reminderActionTime;
  final DateTime? reminderActionAt;
  final DateTime? reminderSnoozedUntil;
  final DateTime? lastNoticeShownAt;

  ImamHeartbeat({
    required this.masjidId,
    required this.masjidName,
    required this.lastActiveDate,
    required this.lastActiveTime,
    required this.lastActiveTimestamp,
    required this.noticeShown,
    required this.noticeType,
    this.lastAction = 'opened',
    this.appVersion = '',
    this.reminderStatus = '',
    this.reminderActionDate = '',
    this.reminderActionTime = '',
    this.reminderActionAt,
    this.reminderSnoozedUntil,
    this.lastNoticeShownAt,
  });

  /// Returns the preserved reminder decision ('confirmed' / 'later' / 'updated')
  /// if available, otherwise falls back to [lastAction].
  String get effectiveAction {
    if (lastAction == 'editing') return 'editing';
    if (reminderStatus == 'confirmed' || reminderStatus == 'later') {
      return reminderStatus;
    }
    if (lastAction == 'updated' || reminderStatus == 'updated') {
      return 'updated';
    }
    return lastAction;
  }

  /// True when the Imam tapped "Timings are Okay" ('confirmed').
  bool get hasConfirmedTimings => reminderStatus == 'confirmed';

  /// True when the 5-day confirmation window is still currently active.
  bool get isConfirmedWindowActive {
    if (reminderStatus != 'confirmed') return false;
    if (reminderSnoozedUntil != null) {
      return DateTime.now().isBefore(reminderSnoozedUntil!);
    }
    if (reminderActionAt != null) {
      return DateTime.now().difference(reminderActionAt!).inDays < 5;
    }
    return true;
  }

  /// True when the Imam tapped "Remind Later" ('later').
  bool get hasSelectedRemindLater => reminderStatus == 'later';

  factory ImamHeartbeat.fromFirestore(Map<String, dynamic> f) {
    DateTime? parseTs(String field) {
      final raw = f[field]?['stringValue']?.toString();
      if (raw == null || raw.isEmpty) return null;
      return DateTime.tryParse(raw);
    }

    final dt = parseTs('last_active_timestamp');
    final rawLastAction = f['last_action']?['stringValue']?.toString() ?? 'opened';
    final rawLastDate = f['last_active_date']?['stringValue']?.toString() ?? '';
    final rawLastTime = f['last_active_time']?['stringValue']?.toString() ?? '';

    String remStatus = f['reminder_status']?['stringValue']?.toString() ?? '';
    String remDate = f['reminder_action_date']?['stringValue']?.toString() ?? '';
    String remTime = f['reminder_action_time']?['stringValue']?.toString() ?? '';
    DateTime? remAt = parseTs('reminder_action_at');
    final DateTime? snoozedUntil = parseTs('reminder_snoozed_until');
    final DateTime? noticeShownAt = parseTs('last_notice_shown_at');

    // Legacy fallback if reminder_status wasn't written yet
    if (remStatus.isEmpty &&
        (rawLastAction == 'confirmed' || rawLastAction == 'later' || rawLastAction == 'updated')) {
      remStatus = rawLastAction;
      remAt ??= dt;
      if (remDate.isEmpty) remDate = rawLastDate;
      if (remTime.isEmpty) remTime = rawLastTime;
    }

    return ImamHeartbeat(
      masjidId: f['masjid_id']?['stringValue']?.toString() ?? '',
      masjidName: f['masjid_name']?['stringValue']?.toString() ?? '',
      lastActiveDate: rawLastDate,
      lastActiveTime: rawLastTime,
      lastActiveTimestamp: dt,
      noticeShown: f['notice_shown']?['booleanValue'] == true,
      noticeType: f['notice_type']?['stringValue']?.toString() ?? 'none',
      lastAction: rawLastAction,
      appVersion: f['app_version']?['stringValue']?.toString() ?? '',
      reminderStatus: remStatus,
      reminderActionDate: remDate,
      reminderActionTime: remTime,
      reminderActionAt: remAt,
      reminderSnoozedUntil: snoozedUntil,
      lastNoticeShownAt: noticeShownAt,
    );
  }
}
