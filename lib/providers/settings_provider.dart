import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sukkur_prayer_timings/l10n/world_translations.dart';
import '../services/hijri_sync_service.dart';
import '../services/jamaat_times_service.dart';
import '../services/notification_service.dart';
import '../services/shortcut_service.dart';
import '../services/widget_service.dart';
import '../utils/alert_mode.dart';
import '../utils/app_theme.dart';
import '../utils/world_location.dart';
import '../data/timings_data.dart';

enum TimeFormat { system, h12, h24 }

enum DarkModeOption { on, off, auto }

enum ClockStyle {
  classic, minimal, sketch, dusk, linen, rose, sage, carbon, ocean,
  ivory, lavender, coral, mint, peach, champagne
}

enum DisplayTheme {
  defaultLight,
  pearlEmerald,
  ivoryMarble,
  alabasterTeal,
  porcelainSapphire,
  skyGlow,
  softOcean,
  emeraldMasjid,
  slateTealWhite,
  emeraldMasjidWhite,
}

enum UnifiedTheme {
  defaultLight,
  pearlEmerald,
  ivoryMarble,
  alabasterTeal,
  porcelainSapphire,
  skyGlow,
  softOcean,
  emeraldMasjid,
  slateTealWhite,
  emeraldMasjidWhite,
}

enum LocationMode { sukkur, world }

enum QuranTranslationMode { urdu, english, both }

/// Sukkur has its own Jantri, which is more accurate than anything the world
/// calculation can produce, so Sukkur must never be stored as a world city -
/// not under its own name, and not by coordinates. This lives here rather than
/// on the world screen because every entry point has to honour it: the city
/// search, "Get Current Location", the onboarding GPS step, and prefs written
/// by older builds that had no such check.
class SukkurLocation {
  static const lat = 27.7052;
  static const lng = 68.8574;

  /// 20 km covers Sukkur, New Sukkur and Rohri across the river, while leaving
  /// genuinely separate cities like Khairpur (~22 km) free to be selected.
  static const radiusMetres = 20000.0;

  static const _names = [
    'sukkur', 'sukur', 'sukkar', 'sakkhar', 'سکھر', 'سکر', 'سكر',
  ];

  static bool matchesName(String? name) {
    if (name == null) return false;
    final words = name
        .toLowerCase()
        .split(RegExp(r'[\s,\-/()]+'))
        .where((w) => w.isNotEmpty);
    return words.any((w) => _names.contains(w));
  }

  /// Shortest prefix that is unambiguous enough to be worth answering. Two
  /// letters would fire on half of Sindh; three is where "suk" stops being a
  /// coincidence.
  static const _minLookingForLength = 3;

  /// True when someone typing [query] is plainly heading for Sukkur - either
  /// they have written one of its names, or what they have so far is the start
  /// of one.
  ///
  /// The search list withholds Sukkur outright, which left the user staring at
  /// a result that never came. This is what lets the picker say why instead.
  static bool looksLikeSearchFor(String query) {
    final q = query.trim().toLowerCase();
    if (q.length < _minLookingForLength) return false;
    return _names.any((n) => q.contains(n) || n.startsWith(q));
  }

  static bool isNear(double latitude, double longitude) =>
      _distanceMetres(latitude, longitude, lat, lng) <= radiusMetres;

  /// True when this place should be served by the Jantri instead of the world
  /// calculation - either it is named Sukkur or it sits right beside it.
  static bool covers(double latitude, double longitude, String? city) =>
      matchesName(city) || isNear(latitude, longitude);

  /// Haversine. Kept local so the provider stays free of plugin imports; at a
  /// 20 km threshold the choice of earth model makes no practical difference.
  static double _distanceMetres(
      double lat1, double lng1, double lat2, double lng2) {
    const earthRadius = 6371000.0;
    double toRad(double d) => d * math.pi / 180.0;
    final dLat = toRad(lat2 - lat1);
    final dLng = toRad(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(toRad(lat1)) *
            math.cos(toRad(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    return earthRadius * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}

class KarachiLocation {
  static const lat = 24.8608;
  static const lng = 67.0104;

  /// 60 km covers Karachi division and adjoining metropolitan areas.
  static const radiusMetres = 60000.0;

  static const _names = [
    'karachi', 'کراچی', 'ڪراچي', 'كراتشي',
  ];

  static bool matchesName(String? name) {
    if (name == null) return false;
    final n = name.trim().toLowerCase();
    final words = n.split(RegExp(r'[\s,._\-/]+'));
    return words.any((w) => _names.contains(w));
  }

  static bool isNear(double latitude, double longitude) =>
      SukkurLocation._distanceMetres(latitude, longitude, lat, lng) <= radiusMetres;

  static bool covers(double? latitude, double? longitude, String? city) {
    if (latitude != null && longitude != null) {
      return isNear(latitude, longitude);
    }
    return matchesName(city);
  }
}

class SettingsProvider extends ChangeNotifier {
  DarkModeOption _darkModeOption = DarkModeOption.auto;
  String _language = 'english';
  bool _notificationsEnabled = true;
  bool _liveCountdownEnabled = false;
  bool _hasCompletedSetup = false;
  int _hijriAdjustment = 0;
  int _selectedAzanIndex = 3; // Default: Hayya Alas Salah (index 3)
  TimeFormat _timeFormat = TimeFormat.system;
  ClockStyle _clockStyle = ClockStyle.classic;
  DisplayTheme _displayTheme = DisplayTheme.defaultLight;
  UnifiedTheme _unifiedTheme = UnifiedTheme.defaultLight;
  int _tasbeehThemeIndex = 0; // default is 0 (gray)
  String _circleWidgetStyle = 'digital';
  String _quranType = '16_line';
  QuranTranslationMode? _quranTranslationMode;

  LocationMode _locationMode = LocationMode.sukkur;
  double? _latitude;
  double? _longitude;
  String? _cityName;
  /// IANA zone for the stored city, e.g. 'Europe/London'. Null only when the
  /// lookup could not place the coordinates.
  String? _cityTimezone;
  String _calculationMethod = 'Karachi';
  /// True once the user has picked a method themselves, which stops a newly
  /// selected city from applying its regional default over the top.
  bool _calculationMethodManual = false;
  bool _worldAlertsFollowDevice = false;
  String _asrMethod = 'Hanafi';

  bool _autoSilentEnabled = false;
  String _autoSilentMode = 'vibrate';

  bool _customSilentEnabled = false;
  int _customSilentStartHour = 13;
  int _customSilentStartMinute = 30;
  int _customSilentEndHour = 14;
  int _customSilentEndMinute = 0;

  bool _jamaatRemindersEnabled = false;
  String _favoriteMasjidId = '';
  int _jamaatReminderOffsetMins = 15;

  final Map<String, int> _autoSilentOffsets = {
    'Fajar': 15,
    'Zuhar': 15,
    'Misl Awwal': 15,
    'Asr Hanafi': 15,
    'Maghrib': 5,
    'Isha': 15,
  };

  final Map<String, int> _autoSilentDurations = {
    'Fajar': 20,
    'Zuhar': 20,
    'Misl Awwal': 20,
    'Asr Hanafi': 20,
    'Maghrib': 15,
    'Isha': 20,
  };

  final Map<String, bool> _autoSilentPrayerToggles = {
    'Fajar': false,
    'Zuhar': false,
    'Misl Awwal': false,
    'Asr Hanafi': false,
    'Maghrib': false,
    'Isha': false,
  };

  final Map<String, bool> _prayerToggles = {
    'Intiha e Sehar': true,
    'Fajar': true,
    'Tulu Aftab': true,
    'Ishraq': true,
    'Zawal': true,
    'Zuhar': true,
    'Misl Awwal': true,
    'Asr Hanafi': true,
    'Maghrib': true,
    'Isha': true,
  };

  final Map<String, AlertMode> _alertModes = {
    'Intiha e Sehar': AlertMode.loud,
    'Fajar': AlertMode.loud,
    'Tulu Aftab': AlertMode.loud,
    'Ishraq': AlertMode.loud,
    'Zawal': AlertMode.loud,
    'Zuhar': AlertMode.loud,
    'Misl Awwal': AlertMode.loud,
    'Asr Hanafi': AlertMode.loud,
    'Maghrib': AlertMode.loud,
    'Isha': AlertMode.loud,
  };

  // Must match NotificationService._prefKeys exactly to avoid key mismatch.
  static const _notifyPrefKeys = {
    'Intiha e Sehar': 'notify_subah_sadiq',
    'Fajar': 'notify_fajar',
    'Tulu Aftab': 'notify_tulu_aftab',
    'Ishraq': 'notify_ishraq',
    'Zawal': 'notify_zawal',
    'Zuhar': 'notify_zuhar',
    'Misl Awwal': 'notify_misl_awwal',
    'Asr Hanafi': 'notify_asr_hanafi',
    'Maghrib': 'notify_maghrib',
    'Isha': 'notify_isha',
  };

  static const _alertModePrefKeys = {
    'Intiha e Sehar': 'alert_mode_subah_sadiq',
    'Fajar': 'alert_mode_fajar',
    'Tulu Aftab': 'alert_mode_tulu_aftab',
    'Ishraq': 'alert_mode_ishraq',
    'Zawal': 'alert_mode_zawal',
    'Zuhar': 'alert_mode_zuhar',
    'Misl Awwal': 'alert_mode_misl_awwal',
    'Asr Hanafi': 'alert_mode_asr_hanafi',
    'Maghrib': 'alert_mode_maghrib',
    'Isha': 'alert_mode_isha',
  };

  DarkModeOption get darkModeOption => _darkModeOption;
  bool get darkMode => _darkModeOption == DarkModeOption.on;
  String get language => _language;
  bool get isUrdu => _language == 'urdu';
  bool get isSindhi => _language == 'sindhi';
  bool get isArabic => _language == 'arabic';
  bool get isRtl => rtlLanguages.contains(_language);

  /// Every selectable language mapped to its own native name. The picker must
  /// read the selected language's name from here, never through [translate],
  /// which resolves against the *currently selected* language and so would
  /// fall back to 'English' for every world language.
  static const Map<String, String> languageNames = languageNamesMap;

  /// Native name of the language currently in use.
  String get languageName => languageNames[_language] ?? 'English';

  String translate(String en, String ur, String sd, [String? ar]) =>
      translateFor(_language, en, ur, sd, ar);

  bool get notificationsEnabled => _notificationsEnabled;
  bool get liveCountdownEnabled => _liveCountdownEnabled;
  bool get hasCompletedSetup => _hasCompletedSetup;
  int get hijriAdjustment => _hijriAdjustment;
  int get selectedAzanIndex => _selectedAzanIndex;
  TimeFormat get timeFormat => _timeFormat;
  ClockStyle get clockStyle => _clockStyle;
  DisplayTheme get displayTheme => _displayTheme;
  UnifiedTheme get unifiedTheme => _unifiedTheme;
  int get tasbeehThemeIndex => _tasbeehThemeIndex;
  String get circleWidgetStyle => _circleWidgetStyle;
  String get quranType => _quranType;
  QuranTranslationMode get quranTranslationMode =>
      _quranTranslationMode ??
      (_language == 'english'
          ? QuranTranslationMode.english
          : QuranTranslationMode.urdu);

  /// The mode the app is *actually* running in, which is not the same as the
  /// stored one. World mode with no city behind it resolves to Sukkur, because
  /// that is what the data layer already serves: TimingsData falls back to the
  /// Jantri when there are no coordinates. Sukkur mode with a city remembered
  /// behind it likewise resolves to Sukkur - the city is on file, not in use.
  ///
  /// Every screen that decides which prayer set to draw must use this, or it
  /// renders the six-prayer world layout over eleven-field Jantri data and the
  /// columns silently shift.
  LocationMode get locationMode =>
      usesCalculatedTimings ? LocationMode.world : LocationMode.sukkur;

  bool get isKarachi =>
      _locationMode == LocationMode.world &&
      KarachiLocation.covers(_latitude, _longitude, _cityName);

  bool get isSukkur =>
      _locationMode == LocationMode.sukkur || !usesCalculatedTimings;

  bool get hasJamaatModule =>
      !usesCalculatedTimings || isKarachi;

  String get currentCity => isKarachi ? 'karachi' : 'sukkur';

  Future<bool> useKarachiCity() async {
    _latitude = KarachiLocation.lat;
    _longitude = KarachiLocation.lng;
    _cityName = 'Karachi';
    _locationMode = LocationMode.world;
    _cityTimezone =
        WorldLocation.timezoneNameFor(KarachiLocation.lat, KarachiLocation.lng);
    _calculationMethod = 'Karachi';
    _asrMethod = 'Hanafi';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('location_mode', LocationMode.world.name);
    await prefs.setDouble('latitude', KarachiLocation.lat);
    await prefs.setDouble('longitude', KarachiLocation.lng);
    await prefs.setString('city_name', 'Karachi');
    await prefs.setString('calculation_method', 'Karachi');
    await prefs.setString('asr_method', 'Hanafi');
    final zone = _cityTimezone;
    if (zone != null) {
      await prefs.setString('city_timezone', zone);
    } else {
      await prefs.remove('city_timezone');
    }
    notifyListeners();

    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await TimingsData.instance.syncWorldTimingsToCache();
    await WidgetService.updateWidget();
    notifyListeners();
    return true;
  }

  double? get latitude => _latitude;
  double? get longitude => _longitude;
  String? get cityName => _cityName;
  String? get cityTimezone => _cityTimezone;

  /// True when a watched city's alerts should land on the phone's clock rather
  /// than the city's. Only observable when the two differ - i.e. when the user
  /// is not actually in the city they picked.
  bool get worldAlertsFollowDevice => _worldAlertsFollowDevice;

  Future<void> setWorldAlertsFollowDevice(bool value) async {
    if (_worldAlertsFollowDevice == value) return;
    _worldAlertsFollowDevice = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        TimingsData.alertTimezoneKey, value ? 'device' : 'city');
    notifyListeners();
    // The whole schedule is pinned to one clock or the other, so it all has to
    // be rewritten - as does the widget, which reads the same preference.
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await TimingsData.instance.syncWorldTimingsToCache();
    await WidgetService.updateWidget();
    notifyListeners();
  }

  /// BCP-47 code for the current app language, for asking the platform
  /// geocoder to return place names in the user's own script.
  String get localeIdentifier => const {
        'urdu': 'ur',
        'sindhi': 'sd',
        'arabic': 'ar',
        'bengali': 'bn',
        'indonesian': 'id',
        'turkish': 'tr',
        'french': 'fr',
        'hindi': 'hi',
        'persian': 'fa',
      }[_language] ??
      'en';
  String get calculationMethod => _calculationMethod;
  String get asrMethod => _asrMethod;

  bool get autoSilentEnabled => _autoSilentEnabled;
  String get autoSilentMode => _autoSilentMode;

  bool get customSilentEnabled => _customSilentEnabled;
  int get customSilentStartHour => _customSilentStartHour;
  int get customSilentStartMinute => _customSilentStartMinute;
  int get customSilentEndHour => _customSilentEndHour;
  int get customSilentEndMinute => _customSilentEndMinute;

  bool get jamaatRemindersEnabled => _jamaatRemindersEnabled;
  String get favoriteMasjidId => _favoriteMasjidId;
  int get jamaatReminderOffsetMins => _jamaatReminderOffsetMins;

  Future<void> setJamaatRemindersEnabled(bool value) async {
    _jamaatRemindersEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('jamaat_reminders_enabled', value);
    if (value) {
      await NotificationService.instance.scheduleJamaatReminders();
    } else {
      await NotificationService.instance.cancelJamaatReminders(syncNative: true);
    }
  }

  Future<void> setFavoriteMasjidId(String id) async {
    if (_favoriteMasjidId == id) {
      _favoriteMasjidId = '';
    } else {
      _favoriteMasjidId = id;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('favorite_masjid_id', _favoriteMasjidId);
    unawaited(WidgetService.updateWidget());
    if (_jamaatRemindersEnabled) {
      await NotificationService.instance.scheduleJamaatReminders();
    }
    if (_favoriteMasjidId.isNotEmpty) {
      // Refresh live Firestore/Gist timings in the background; any updated
      // timings automatically reschedule Pre-Jama'at reminders and widgets.
      unawaited(JamaatTimesService.instance.fetchRemoteGistTimings(force: true));
    }
  }

  /// Explicitly selects a masjid as the active favorite/reminder masjid
  /// without toggling it off if already selected.
  Future<void> selectFavoriteMasjid(String id, {bool enableReminders = false}) async {
    _favoriteMasjidId = id;
    if (enableReminders) {
      _jamaatRemindersEnabled = true;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('favorite_masjid_id', _favoriteMasjidId);
    if (enableReminders) {
      await prefs.setBool('jamaat_reminders_enabled', true);
    }
    unawaited(WidgetService.updateWidget());
    if (_jamaatRemindersEnabled) {
      await NotificationService.instance.scheduleJamaatReminders();
    }
    if (_favoriteMasjidId.isNotEmpty) {
      // Refresh live Firestore/Gist timings in the background; any updated
      // timings automatically reschedule Pre-Jama'at reminders and widgets.
      unawaited(JamaatTimesService.instance.fetchRemoteGistTimings(force: true));
    }
  }

  Future<void> setJamaatReminderOffsetMins(int mins) async {
    _jamaatReminderOffsetMins = mins;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('jamaat_reminder_offset_mins', mins);
    if (_jamaatRemindersEnabled) {
      await NotificationService.instance.scheduleJamaatReminders();
    }
  }

  int getAutoSilentOffset(String prayer) => _autoSilentOffsets[prayer] ?? 15;
  int getAutoSilentDuration(String prayer) => _autoSilentDurations[prayer] ?? 20;
  bool isAutoSilentPrayerEnabled(String prayer) => _autoSilentPrayerToggles[prayer] ?? false;

  Future<void> setLocationMode(LocationMode mode) async {
    if (_locationMode == mode) return;
    _locationMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('location_mode', mode.name);
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    if (mode == LocationMode.world) {
      await TimingsData.instance.syncWorldTimingsToCache();
    } else {
      await prefs.remove('world_timings_cache');
    }
    await WidgetService.updateWidget();
    notifyListeners();
  }

  /// True once world mode actually has a city to calculate for. Both halves
  /// matter: coordinates with the mode set to Sukkur mean a city the user has
  /// parked behind the Jantri, and world mode without coordinates means a
  /// mode nothing backs. Either way the Jantri is what gets drawn.
  bool get usesCalculatedTimings =>
      _locationMode == LocationMode.world &&
      _latitude != null &&
      _longitude != null;

  /// A world city is on file, whether or not it is the one currently driving
  /// the timings. The World screen offers it back as "last selected".
  bool get hasStoredWorldCity =>
      _cityName != null && _latitude != null && _longitude != null;

  /// Switches to the Jantri while *keeping* the last world city on file, so
  /// the World screen can offer it back with one tap. The city stays inert:
  /// [usesCalculatedTimings] is false in Sukkur mode regardless of coordinates.
  ///
  /// Use [forgetWorldCity] instead when the stored city itself is the problem.
  Future<void> useSukkurJantri() async {
    _locationMode = LocationMode.sukkur;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('location_mode', LocationMode.sukkur.name);
    // Otherwise the home-screen widget would keep serving the last calculated
    // month; with no cache it falls back to the bundled Jantri asset.
    await prefs.remove('world_timings_cache');
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await WidgetService.updateWidget();
    notifyListeners();
  }

  /// Erases the stored world city outright and returns to the Jantri. For
  /// places that must never be offered again - Sukkur smuggled in by an older
  /// build - rather than the ordinary "show me the Jantri for now" switch.
  Future<void> forgetWorldCity() async {
    _latitude = null;
    _longitude = null;
    _cityName = null;
    _cityTimezone = null;
    _locationMode = LocationMode.sukkur;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('location_mode', LocationMode.sukkur.name);
    await prefs.remove('latitude');
    await prefs.remove('longitude');
    await prefs.remove('city_name');
    await prefs.remove('city_timezone');
    await prefs.remove('world_timings_cache');
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await WidgetService.updateWidget();
    notifyListeners();
  }

  /// Puts the remembered city back in charge. Returns false when there is
  /// nothing to restore, or when what is on file turns out to be Sukkur - in
  /// which case it is erased rather than resurrected, and the Jantri stands.
  Future<bool> useLastWorldCity() async {
    final lat = _latitude, lng = _longitude;
    if (lat == null || lng == null) return false;
    if (SukkurLocation.covers(lat, lng, _cityName)) {
      await forgetWorldCity();
      return false;
    }
    await setLocationMode(LocationMode.world);
    return true;
  }

  /// World mode is only meaningful with a real, non-Sukkur city behind it.
  /// Anything else falls back to the Jantri.
  Future<void> ensureWorldLocationValid() async {
    if (_locationMode != LocationMode.world) return;
    final lat = _latitude, lng = _longitude;
    if (lat == null || lng == null || SukkurLocation.covers(lat, lng, _cityName)) {
      await forgetWorldCity();
    }
  }

  /// Returns false when the place is Sukkur (or right beside it). Nothing is
  /// stored and nothing else changes - the caller just tells the user to pick
  /// the Jantri from the side bar. With no Sukkur coordinates on file, every
  /// screen keeps falling back to the Jantri's own timings.
  Future<bool> setLocation(double lat, double lng, String city) async {
    if (SukkurLocation.covers(lat, lng, city)) return false;
    _latitude = lat;
    _longitude = lng;
    _cityName = city;
    _locationMode = LocationMode.world;
    // Both are pure lookups on the coordinates, so they can be resolved now and
    // are on file before anything asks for a timing.
    _cityTimezone = WorldLocation.timezoneNameFor(lat, lng);
    // A city the user has never overridden the method for gets its own region's
    // convention - London on Karachi angles was simply wrong. Touching the
    // dropdown once pins the choice and this stops reaching for it.
    if (!_calculationMethodManual) {
      _calculationMethod =
          WorldLocation.defaultCalculationMethod(_cityTimezone, lat, lng);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('location_mode', LocationMode.world.name);
    await prefs.setDouble('latitude', lat);
    await prefs.setDouble('longitude', lng);
    await prefs.setString('city_name', city);
    await prefs.setString('calculation_method', _calculationMethod);
    // Written before notifyListeners and sync below, so TimingsData immediately
    // reads the new city and timezone without flashing stale timings.
    final zone = _cityTimezone;
    if (zone != null) {
      await prefs.setString('city_timezone', zone);
    } else {
      await prefs.remove('city_timezone');
    }
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await TimingsData.instance.syncWorldTimingsToCache();
    await WidgetService.updateWidget();
    notifyListeners();
    return true;
  }

  Future<void> setCalculationMethod(String method) async {
    if (_calculationMethod == method) return;
    _calculationMethod = method;
    // From here on this is the user's choice, not a regional default, so
    // picking another city must not quietly overwrite it.
    _calculationMethodManual = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('calculation_method', method);
    await prefs.setBool('calculation_method_manual', true);
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await TimingsData.instance.syncWorldTimingsToCache();
    await WidgetService.updateWidget();
    notifyListeners();
  }

  Future<void> setAsrMethod(String method) async {
    if (_asrMethod == method) return;
    _asrMethod = method;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('asr_method', method);
    notifyListeners();
    if (_notificationsEnabled) {
      await NotificationService.instance
          .scheduleWeeklyNotifications(immediate: true, clearElapsed: true);
    } else {
      await NotificationService.instance.updateLiveCountdownNotification();
    }
    await TimingsData.instance.syncWorldTimingsToCache();
    await WidgetService.updateWidget();
    notifyListeners();
  }

  Future<void> _rescheduleAfterAutoSilentChange() async {
    if (_notificationsEnabled) {
      await NotificationService.instance.scheduleWeeklyNotifications();
    } else {
      await NotificationService.instance.scheduleAutoSilentOnly();
    }
  }

  Future<void> setAutoSilentPrayerEnabled(String prayer, bool value) async {
    if (_autoSilentPrayerToggles[prayer] == value) return;
    _autoSilentPrayerToggles[prayer] = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('auto_silent_enabled_$prayer', value);
      await _rescheduleAfterAutoSilentChange();
    });
  }


  Future<void> setAutoSilentEnabled(bool value) async {
    if (_autoSilentEnabled == value) return;
    _autoSilentEnabled = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('auto_silent_enabled', value);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Future<void> setAutoSilentMode(String mode) async {
    if (_autoSilentMode == mode) return;
    _autoSilentMode = mode;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auto_silent_mode', mode);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Future<void> setCustomSilentEnabled(bool value) async {
    if (_customSilentEnabled == value) return;
    _customSilentEnabled = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('custom_silent_enabled', value);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Future<void> setCustomSilentTimes({
    required int startHour,
    required int startMinute,
    required int endHour,
    required int endMinute,
  }) async {
    _customSilentStartHour = startHour;
    _customSilentStartMinute = startMinute;
    _customSilentEndHour = endHour;
    _customSilentEndMinute = endMinute;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('custom_silent_start_hour', startHour);
      await prefs.setInt('custom_silent_start_minute', startMinute);
      await prefs.setInt('custom_silent_end_hour', endHour);
      await prefs.setInt('custom_silent_end_minute', endMinute);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Future<void> setAutoSilentOffset(String prayer, int offset) async {
    if (_autoSilentOffsets[prayer] == offset) return;
    _autoSilentOffsets[prayer] = offset;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('auto_silent_offset_$prayer', offset);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Future<void> setAutoSilentDuration(String prayer, int duration) async {
    if (_autoSilentDurations[prayer] == duration) return;
    _autoSilentDurations[prayer] = duration;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('auto_silent_duration_$prayer', duration);
      await _rescheduleAfterAutoSilentChange();
    });
  }

  Decoration getThemeDecoration(bool isDark) {
    switch (_displayTheme) {
      case DisplayTheme.defaultLight:
        return BoxDecoration(
          color: isDark ? const Color(0xFF0F0F1E) : const Color(0xFFF5F5F5),
        );
      case DisplayTheme.pearlEmerald:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF0B1612), const Color(0xFF10211B)]
                : [const Color(0xFFFAFDFB), const Color(0xFFF3F7F5)],
          ),
        );
      case DisplayTheme.ivoryMarble:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF171411), const Color(0xFF211C17)]
                : [const Color(0xFFFDFCFA), const Color(0xFFF6F2E9)],
          ),
        );
      case DisplayTheme.alabasterTeal:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF0B1618), const Color(0xFF112226)]
                : [const Color(0xFFFAFDFD), const Color(0xFFEFF5F5)],
          ),
        );
      case DisplayTheme.porcelainSapphire:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF0D1420), const Color(0xFF131D2E)]
                : [const Color(0xFFFAFCFF), const Color(0xFFF2F6FB)],
          ),
        );
      case DisplayTheme.skyGlow:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF121920), const Color(0xFF1A232C)]
                : [const Color(0xFFF0F4F5), const Color(0xFFE2E9EC)],
          ),
        );
      case DisplayTheme.softOcean:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF0F151B), const Color(0xFF182028)]
                : [const Color(0xFFECEFF2), const Color(0xFFD9E2E8)],
          ),
        );
      case DisplayTheme.emeraldMasjid:
        return BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [const Color(0xFF091612), const Color(0xFF122C24)]
                : [const Color(0xFFF2F6F1), const Color(0xFFE4ECE2)],
          ),
        );
      case DisplayTheme.slateTealWhite:
        return BoxDecoration(
          color: isDark ? const Color(0xFF121920) : Colors.white,
        );
      case DisplayTheme.emeraldMasjidWhite:
        return BoxDecoration(
          color: isDark ? const Color(0xFF091612) : Colors.white,
        );
    }
  }

  Color displayThemeBg(bool isDark) {
    switch (_displayTheme) {
      case DisplayTheme.defaultLight:
        return isDark ? const Color(0xFF0F0F1E) : const Color(0xFFF5F5F5);
      case DisplayTheme.pearlEmerald:
        return isDark ? const Color(0xFF0D1915) : const Color(0xFFF8FAF9);
      case DisplayTheme.ivoryMarble:
        return isDark ? const Color(0xFF191612) : const Color(0xFFFCFBF8);
      case DisplayTheme.alabasterTeal:
        return isDark ? const Color(0xFF0D191B) : const Color(0xFFF7FAFA);
      case DisplayTheme.porcelainSapphire:
        return isDark ? const Color(0xFF0F1623) : const Color(0xFFF8FAFD);
      case DisplayTheme.skyGlow:
        return isDark ? const Color(0xFF121920) : const Color(0xFFF0F4F5);
      case DisplayTheme.softOcean:
        return isDark ? const Color(0xFF0F151B) : const Color(0xFFECEFF2);
      case DisplayTheme.emeraldMasjid:
        return isDark ? const Color(0xFF091612) : const Color(0xFFF2F6F1);
      case DisplayTheme.slateTealWhite:
        return isDark ? const Color(0xFF121920) : Colors.white;
      case DisplayTheme.emeraldMasjidWhite:
        return isDark ? const Color(0xFF091612) : Colors.white;
    }
  }

  Color displayThemeAccent() {
    switch (_displayTheme) {
      case DisplayTheme.defaultLight:
        return const Color(0xFF1E88E5);
      case DisplayTheme.pearlEmerald:
        return const Color(0xFF0E6B4F);
      case DisplayTheme.ivoryMarble:
        return const Color(0xFF9A6B2F);
      case DisplayTheme.alabasterTeal:
        return const Color(0xFF0F5C63);
      case DisplayTheme.porcelainSapphire:
        return const Color(0xFF1B4F8A);
      case DisplayTheme.skyGlow:
        return const Color(0xFF1F4D5B);
      case DisplayTheme.softOcean:
        return const Color(0xFF1E3F50);
      case DisplayTheme.emeraldMasjid:
        return const Color(0xFF0B4F36);
      case DisplayTheme.slateTealWhite:
        return const Color(0xFF1F4D5B);
      case DisplayTheme.emeraldMasjidWhite:
        return const Color(0xFF0B4F36);
    }
  }

  Color displayThemeNavBar(bool isDark) {
    if (isDark) return const Color(0xFF12122A);
    switch (_displayTheme) {
      case DisplayTheme.defaultLight:
      case DisplayTheme.pearlEmerald:
      case DisplayTheme.ivoryMarble:
      case DisplayTheme.alabasterTeal:
      case DisplayTheme.porcelainSapphire:
        return Colors.white;
      case DisplayTheme.skyGlow:
        return const Color(0xFFE2E9EC);
      case DisplayTheme.softOcean:
        return const Color(0xFFD9E2E8);
      case DisplayTheme.emeraldMasjid:
        return const Color(0xFFE3ECE1);
      case DisplayTheme.slateTealWhite:
        return Colors.white;
      case DisplayTheme.emeraldMasjidWhite:
        return Colors.white;
    }
  }

  /// Card / surface colour that sits on top of [displayThemeBg].
  Color displayThemeCard(bool isDark) {
    return isDark ? const Color(0xFF1E1E2E) : Colors.white;
  }

  Color displayThemeCardBorder(bool isDark) {
    if (isDark) return Colors.white10;
    switch (_displayTheme) {
      case DisplayTheme.pearlEmerald:
        return const Color(0xFF0E6B4F).withValues(alpha: 0.10);
      case DisplayTheme.ivoryMarble:
        return const Color(0xFF9A6B2F).withValues(alpha: 0.13);
      case DisplayTheme.alabasterTeal:
        return const Color(0xFF0F5C63).withValues(alpha: 0.10);
      case DisplayTheme.porcelainSapphire:
        return const Color(0xFF1B4F8A).withValues(alpha: 0.10);
      default:
        return Colors.black.withValues(alpha: 0.06);
    }
  }

  /// Keeps the global [AppTheme.accent] in sync with the selected theme so
  /// every screen that reads it re-themes on the next rebuild.
  void _syncAccent() {
    AppTheme.accent = displayThemeAccent();
  }

  bool isPrayerEnabled(String prayer) => _prayerToggles[prayer] ?? true;
  bool get isAnyPrayerEnabled => _prayerToggles.values.any((v) => v);
  AlertMode getAlertMode(String prayer) {
    final mode = _alertModes[prayer] ?? AlertMode.loud;
    if ((prayer == 'Intiha e Sehar' || prayer == 'Zawal') && mode == AlertMode.azan) {
      return AlertMode.loud;
    }
    return mode;
  }

  /// Formats a "HH:MM" string according to the selected time format.
  String formatTime(String timeStr, {bool systemUse24h = false}) {
    final parts = timeStr.split(':');
    if (parts.length != 2) return timeStr;
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = int.tryParse(parts[1]) ?? 0;
    final use12h = _timeFormat == TimeFormat.h12 ||
        (_timeFormat == TimeFormat.system && !systemUse24h);
    if (use12h) {
      final period = hour >= 12 ? 'PM' : 'AM';
      final h = hour % 12 == 0 ? 12 : hour % 12;
      return '$h:${minute.toString().padLeft(2, '0')} $period';
    }
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  Future<void> loadFromPrefs({bool awaitWorldCache = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final dmRaw = prefs.getString('dark_mode_option');
    _darkModeOption = DarkModeOption.values.firstWhere(
      (e) => e.name == dmRaw,
      orElse: () {
        // migrate old bool pref
        final oldBool = prefs.getBool('dark_mode');
        if (oldBool == true) return DarkModeOption.on;
        if (oldBool == false) return DarkModeOption.off;
        return DarkModeOption.auto;
      },
    );
    final langRaw = prefs.getString('language_code');
    if (langRaw != null) {
      _language = langRaw;
    } else {
      if (prefs.getBool('is_sindhi') == true) {
        _language = 'sindhi';
      } else if (prefs.getBool('is_urdu') == true) {
        _language = 'urdu';
      } else if (prefs.getBool('is_arabic') == true) {
        _language = 'arabic';
      } else {
        _language = 'english';
      }
    }
    _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
    if (!(prefs.getBool('live_countdown_off_v4') ?? false)) {
      await prefs.setBool('live_countdown_off_v4', true);
      await prefs.setBool('live_countdown_enabled', false);
    }
    _liveCountdownEnabled = prefs.getBool('live_countdown_enabled') ?? false;
    _hasCompletedSetup = prefs.getBool('has_completed_setup') ?? false;
    _hijriAdjustment = prefs.getInt('hijri_adjustment') ?? 0;
    await HijriSyncService.loadLocalCache();
    _selectedAzanIndex = prefs.getInt('selected_azan_index') ?? prefs.getInt('selected_azan') ?? 3;
    _tasbeehThemeIndex = prefs.getInt('tasbeeh_theme') ?? 0;
    _circleWidgetStyle = prefs.getString('circle_widget_style') ?? 'digital';
    final tf = prefs.getInt('time_format') ?? 0;
    _timeFormat = TimeFormat.values[tf.clamp(0, 2)];
    _clockStyle = ClockStyle.values[(prefs.getInt('clock_style') ?? 0).clamp(0, ClockStyle.values.length - 1)];
    final dtName = prefs.getString('display_theme_name');
    if (dtName != null) {
      _displayTheme = DisplayTheme.values.firstWhere(
        (e) => e.name == dtName,
        orElse: () => DisplayTheme.defaultLight,
      );
    } else {
      // Legacy index migration (before linenStone removal and new white themes)
      const legacyDisplayMap = <int, DisplayTheme>{
        0: DisplayTheme.defaultLight,
        1: DisplayTheme.skyGlow,
        2: DisplayTheme.defaultLight, // removed linenStone -> fallback to default
        3: DisplayTheme.softOcean,
        4: DisplayTheme.emeraldMasjid,
        5: DisplayTheme.slateTealWhite,
        6: DisplayTheme.emeraldMasjidWhite,
      };
      _displayTheme = legacyDisplayMap[prefs.getInt('display_theme') ?? 0] ?? DisplayTheme.defaultLight;
    }
    final utName = prefs.getString('unified_theme_name');
    if (utName != null) {
      _unifiedTheme = UnifiedTheme.values.firstWhere(
        (e) => e.name == utName,
        orElse: () => UnifiedTheme.defaultLight,
      );
    } else {
      const legacyUnifiedMap = <int, UnifiedTheme>{
        0: UnifiedTheme.defaultLight,
        1: UnifiedTheme.skyGlow,
        2: UnifiedTheme.defaultLight, // removed linenStone -> fallback to default
        3: UnifiedTheme.softOcean,
        4: UnifiedTheme.emeraldMasjid,
        5: UnifiedTheme.slateTealWhite,
        6: UnifiedTheme.emeraldMasjidWhite,
      };
      _unifiedTheme = legacyUnifiedMap[prefs.getInt('unified_theme') ?? 0] ?? UnifiedTheme.defaultLight;
    }
    _tasbeehThemeIndex =
        prefs.getInt('tasbeeh_theme_index') ?? prefs.getInt('tasbeeh_theme') ?? 0;
    _autoSilentEnabled = prefs.getBool('auto_silent_enabled') ?? false;
    _autoSilentMode = prefs.getString('auto_silent_mode') ?? 'vibrate';
    _customSilentEnabled = prefs.getBool('custom_silent_enabled') ?? false;
    _customSilentStartHour = prefs.getInt('custom_silent_start_hour') ?? 13;
    _customSilentStartMinute = prefs.getInt('custom_silent_start_minute') ?? 30;
    _customSilentEndHour = prefs.getInt('custom_silent_end_hour') ?? 14;
    _customSilentEndMinute = prefs.getInt('custom_silent_end_minute') ?? 0;
    _quranType = prefs.getString('quran_type') ?? '16_line';
    final transModeRaw = prefs.getString('quran_translation_mode');
    if (transModeRaw != null) {
      _quranTranslationMode = QuranTranslationMode.values.cast<QuranTranslationMode?>().firstWhere(
        (e) => e?.name == transModeRaw,
        orElse: () => null,
      );
    }

    final locRaw = prefs.getString('location_mode');
    if (locRaw != null) {
      _locationMode = LocationMode.values.firstWhere(
        (e) => e.name == locRaw,
        orElse: () => LocationMode.sukkur,
      );
    }
    _latitude = prefs.getDouble('latitude');
    _longitude = prefs.getDouble('longitude');
    _cityName = prefs.getString('city_name');

    // Older builds - and the onboarding GPS step for anyone actually standing
    // in Sukkur - could leave Sukkur itself on file as a world city. In world
    // mode that served calculated timings in place of the Jantri across Times,
    // Today and Monthly; now that a stored city outlives a switch back to the
    // Jantri, it would also resurface as "last selected". Erase it on launch,
    // whichever mode it was left in.
    final storedLat = _latitude, storedLng = _longitude;
    if (storedLat != null &&
        storedLng != null &&
        SukkurLocation.covers(storedLat, storedLng, _cityName)) {
      _locationMode = LocationMode.sukkur;
      _latitude = null;
      _longitude = null;
      _cityName = null;
      await prefs.setString('location_mode', LocationMode.sukkur.name);
      await prefs.remove('latitude');
      await prefs.remove('longitude');
      await prefs.remove('city_name');
      await prefs.remove('world_timings_cache');
    } else if (_locationMode == LocationMode.world &&
        (storedLat == null || storedLng == null)) {
      // World mode with nothing behind it. There is no city to erase - just
      // stop claiming a mode the data layer cannot honour.
      _locationMode = LocationMode.sukkur;
      await prefs.setString('location_mode', LocationMode.sukkur.name);
      await prefs.remove('world_timings_cache');
    }

    _calculationMethod = prefs.getString('calculation_method') ?? 'Karachi';
    _calculationMethodManual =
        prefs.getBool('calculation_method_manual') ?? false;
    _cityTimezone = prefs.getString('city_timezone');
    _worldAlertsFollowDevice =
        (prefs.getString(TimingsData.alertTimezoneKey) ?? 'city') == 'device';
    // A city stored by a build that predates timezone support has no zone on
    // file. Resolve it from the coordinates rather than leaving that city
    // calculating on the phone's clock until it is picked again. Reads the
    // fields, not the prefs, so a city the Sukkur check just erased above stays
    // erased.
    final lat = _latitude, lng = _longitude;
    if (_cityTimezone == null && lat != null && lng != null) {
      _cityTimezone = WorldLocation.timezoneNameFor(lat, lng);
      if (_cityTimezone != null) {
        await prefs.setString('city_timezone', _cityTimezone!);
      }
    }
    _asrMethod = prefs.getString('asr_method') ?? 'Hanafi';
    _jamaatRemindersEnabled = prefs.getBool('jamaat_reminders_enabled') ?? false;
    _favoriteMasjidId = prefs.getString('favorite_masjid_id') ?? '';
    _jamaatReminderOffsetMins = prefs.getInt('jamaat_reminder_offset_mins') ?? 15;

    for (final key in _autoSilentOffsets.keys) {
      _autoSilentOffsets[key] = prefs.getInt('auto_silent_offset_$key') ?? _autoSilentOffsets[key]!;
      _autoSilentDurations[key] = prefs.getInt('auto_silent_duration_$key') ?? _autoSilentDurations[key]!;
    }
    for (final key in _autoSilentPrayerToggles.keys) {
      _autoSilentPrayerToggles[key] = prefs.getBool('auto_silent_enabled_$key') ?? false;
    }
    _syncAccent();

    for (final key in _prayerToggles.keys) {
      final prefKey = _notifyPrefKeys[key];
      if (prefKey != null) {
        _prayerToggles[key] = prefs.getBool(prefKey) ?? true;
      }
    }

    for (final entry in _alertModePrefKeys.entries) {
      final raw = prefs.getString(entry.value);
      if (raw != null) {
        _alertModes[entry.key] = AlertMode.values.firstWhere(
          (m) => m.name == raw,
          orElse: () => AlertMode.loud,
        );
      }
    }

    // Load per-type Quran Progress
    _lastReadType15 = prefs.getString('last_read_type_15');
    _lastReadType16 = prefs.getString('last_read_type_16');
    _lastReadId15 = prefs.getInt('last_read_id_15');
    _lastReadId16 = prefs.getInt('last_read_id_16');
    _lastReadPage15 = prefs.getInt('last_read_page_15');
    _lastReadPage16 = prefs.getInt('last_read_page_16');
    _munajatLastPage = prefs.getInt('munajat_last_page');
    _ahmiyatRamzanLastPage = prefs.getInt('ahmiyat_ramzan_last_page');

    // Migration: copy old shared keys to 16-line if per-type keys don't exist
    _lastReadType16 ??= prefs.getString('last_read_type');
    _lastReadId16 ??= prefs.getInt('last_read_id');

    for (final key in prefs.getKeys()) {
      if (key.startsWith('surah_progress_15_')) {
        final id = int.tryParse(key.replaceFirst('surah_progress_15_', ''));
        if (id != null) _surahProgress15[id] = prefs.getInt(key) ?? 0;
      } else if (key.startsWith('surah_progress_16_')) {
        final id = int.tryParse(key.replaceFirst('surah_progress_16_', ''));
        if (id != null) _surahProgress16[id] = prefs.getInt(key) ?? 0;
      } else if (key.startsWith('surah_progress_')) {
        // Migration: old shared key → 16-line
        final id = int.tryParse(key.replaceFirst('surah_progress_', ''));
        if (id != null && !_surahProgress16.containsKey(id)) {
          _surahProgress16[id] = prefs.getInt(key) ?? 0;
        }
      } else if (key.startsWith('parah_progress_15_')) {
        final id = int.tryParse(key.replaceFirst('parah_progress_15_', ''));
        if (id != null) _parahProgress15[id] = prefs.getInt(key) ?? 0;
      } else if (key.startsWith('parah_progress_16_')) {
        final id = int.tryParse(key.replaceFirst('parah_progress_16_', ''));
        if (id != null) _parahProgress16[id] = prefs.getInt(key) ?? 0;
      } else if (key.startsWith('parah_progress_')) {
        // Migration: old shared key → 16-line
        final id = int.tryParse(key.replaceFirst('parah_progress_', ''));
        if (id != null && !_parahProgress16.containsKey(id)) {
          _parahProgress16[id] = prefs.getInt(key) ?? 0;
        }
      }
    }

    notifyListeners();

    // Background sync from GitHub Gist for Pakistan Ruet-e-Hilal Hijri month dates
    HijriSyncService.syncFromNetwork().then((updated) {
      if (updated) notifyListeners();
    });

    if (_locationMode == LocationMode.world && _latitude != null && _longitude != null) {
      final cachedYear = prefs.getInt('world_timings_cache_year');
      final currentYear = TimingsData.instance.nowForTimings().year;
      if (prefs.getString('world_timings_cache') == null || cachedYear != currentYear) {
        if (awaitWorldCache) {
          await TimingsData.instance.syncWorldTimingsToCache();
          await WidgetService.updateWidget();
        } else {
          TimingsData.instance.syncWorldTimingsToCache().then((_) {
            WidgetService.updateWidget();
          });
        }
      }
    }
  }

  // --- Quran Progress Tracking (per Quran type) ---
  final Map<int, int> _surahProgress15 = {};
  final Map<int, int> _surahProgress16 = {};
  final Map<int, int> _parahProgress15 = {};
  final Map<int, int> _parahProgress16 = {};
  String? _lastReadType15; // 'surah' or 'parah' for 15-line
  String? _lastReadType16; // 'surah' or 'parah' for 16-line
  int? _lastReadId15;
  int? _lastReadId16;
  int? _lastReadPage15;
  int? _lastReadPage16;
  int? _munajatLastPage;
  int? _ahmiyatRamzanLastPage;

  Map<int, int> get surahProgress => _quranType == '15_line' ? _surahProgress15 : _surahProgress16;
  Map<int, int> get parahProgress => _quranType == '15_line' ? _parahProgress15 : _parahProgress16;
  String? get lastReadType => _quranType == '15_line' ? _lastReadType15 : _lastReadType16;
  int? get lastReadId => _quranType == '15_line' ? _lastReadId15 : _lastReadId16;
  int? get lastReadPage15 => _lastReadPage15;
  int? get lastReadPage16 => _lastReadPage16;
  int? get munajatLastPage => _munajatLastPage;
  int? get ahmiyatRamzanLastPage => _ahmiyatRamzanLastPage;

  Future<void> updateMunajatReadingPosition(int pageNumber) async {
    if (_munajatLastPage == pageNumber) return;
    _munajatLastPage = pageNumber;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('munajat_last_page', pageNumber);
  }

  Future<void> updateAhmiyatRamzanReadingPosition(int pageNumber) async {
    if (_ahmiyatRamzanLastPage == pageNumber) return;
    _ahmiyatRamzanLastPage = pageNumber;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('ahmiyat_ramzan_last_page', pageNumber);
  }

  Future<void> updateReadingPosition({
    required int pageNumber,
    required String quranType,
    int? parahNumber,
    int? surahNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final suffix = quranType == '15_line' ? '15' : '16';

    if (quranType == '15_line') {
      _lastReadPage15 = pageNumber;
      await prefs.setInt('last_read_page_15', pageNumber);
    } else {
      _lastReadPage16 = pageNumber;
      await prefs.setInt('last_read_page_16', pageNumber);
    }

    if (parahNumber != null) {
      if (quranType == '15_line') {
        _lastReadType15 = 'parah';
        _lastReadId15 = parahNumber;
        _parahProgress15[parahNumber] = pageNumber;
      } else {
        _lastReadType16 = 'parah';
        _lastReadId16 = parahNumber;
        _parahProgress16[parahNumber] = pageNumber;
      }
      await prefs.setString('last_read_type_$suffix', 'parah');
      await prefs.setInt('last_read_id_$suffix', parahNumber);
      await prefs.setInt('parah_progress_${suffix}_$parahNumber', pageNumber);
    } else if (surahNumber != null) {
      if (quranType == '15_line') {
        _lastReadType15 = 'surah';
        _lastReadId15 = surahNumber;
      } else {
        _lastReadType16 = 'surah';
        _lastReadId16 = surahNumber;
      }
      await prefs.setString('last_read_type_$suffix', 'surah');
      await prefs.setInt('last_read_id_$suffix', surahNumber);
    }
  }

  Future<void> updateSurahProgress(int surahNumber, int ayahNumber) async {
    final suffix = _quranType == '15_line' ? '15' : '16';
    if (_quranType == '15_line') {
      _lastReadType15 = 'surah';
      _lastReadId15 = surahNumber;
    } else {
      _lastReadType16 = 'surah';
      _lastReadId16 = surahNumber;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('last_read_type_$suffix', 'surah');
    await prefs.setInt('last_read_id_$suffix', surahNumber);

    final progressMap = _quranType == '15_line' ? _surahProgress15 : _surahProgress16;
    final current = progressMap[surahNumber] ?? 0;
    if (ayahNumber > current) {
      progressMap[surahNumber] = ayahNumber;
      await prefs.setInt('surah_progress_${suffix}_$surahNumber', ayahNumber);
      // We do not call notifyListeners() here to avoid excessive rebuilds during scrolling.
      // Progress will be visible when user returns to Quran screen.
    }
  }

  Future<void> updateParahProgress(int parahNumber, int pageNumber) async {
    await updateReadingPosition(
      pageNumber: pageNumber,
      quranType: _quranType,
      parahNumber: parahNumber,
    );
  }

  Future<void> setDarkModeOption(DarkModeOption option) async {
    if (_darkModeOption == option) return;
    _darkModeOption = option;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('dark_mode_option', option.name);
    });
  }

  Future<void> setDarkMode(bool value) async {
    await setDarkModeOption(value ? DarkModeOption.on : DarkModeOption.off);
  }

  Future<void> setLanguage(String langCode) async {
    if (_language == langCode) return;
    _language = langCode;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language_code', langCode);
      await prefs.setBool('is_urdu', langCode == 'urdu');
      await prefs.setBool('is_sindhi', langCode == 'sindhi');
      await prefs.setBool('is_arabic', langCode == 'arabic');
      // A world city was geocoded in the previous language, so re-resolve it
      // before refreshing the widgets - otherwise it stays in the old script.
      await _relocaliseCityName();
      WidgetService.updateWidget();
      unawaited(ShortcutService.instance.syncDynamicShortcuts(langCode));
      await NotificationService.instance.updateLiveCountdownNotification();
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
      if (_jamaatRemindersEnabled) {
        await NotificationService.instance.scheduleJamaatReminders();
      }
    });
  }

  /// Re-geocodes the saved world coordinates so the stored city name follows
  /// the current app language. Runs whenever a city is on file, not only while
  /// it is in charge - a city remembered behind the Jantri is still shown on
  /// the World screen. Keeps the existing name if the device geocoder has no
  /// localised entry or fails.
  Future<void> _relocaliseCityName() async {
    final lat = _latitude, lng = _longitude;
    if (lat == null || lng == null) return;
    try {
      await setLocaleIdentifier(localeIdentifier);
      final placemarks = await placemarkFromCoordinates(lat, lng)
          .timeout(const Duration(seconds: 8));
      if (placemarks.isEmpty) return;
      final city = cityNameFrom(placemarks.first);
      if (city == null || city == _cityName) return;
      _cityName = city;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('city_name', city);
      notifyListeners();
    } catch (_) {
      // Geocoder unavailable - leave the previous name in place.
    }
  }

  Future<void> setIsUrdu(bool value) async {
    await setLanguage(value ? 'urdu' : 'english');
  }

  Future<void> completeSetup() async {
    _hasCompletedSetup = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_completed_setup', true);
  }

  Future<void> setTasbeehThemeIndex(int index) async {
    if (_tasbeehThemeIndex != index) {
      _tasbeehThemeIndex = index;
      notifyListeners();
      Future.delayed(const Duration(milliseconds: 150), () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('tasbeeh_theme_index', index);
      });
    }
  }

  void setCircleWidgetStyle(String style) {
    if (_circleWidgetStyle != style) {
      _circleWidgetStyle = style;
      notifyListeners();
      Future.delayed(const Duration(milliseconds: 150), () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('circle_widget_style', style);
        WidgetService.updateWidget();
      });
    }
  }

  Future<void> setNotificationsEnabled(bool value) async {
    if (_notificationsEnabled == value) return;
    _notificationsEnabled = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('notifications_enabled', value);
      await NotificationService.instance.setGlobalEnabled(value);
    });
  }

  Future<void> setLiveCountdownEnabled(bool value) async {
    if (_liveCountdownEnabled == value) return;
    _liveCountdownEnabled = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('live_countdown_enabled', value);
      if (value) {
        NotificationService.instance.startLiveCountdownTimer();
        await NotificationService.instance.updateLiveCountdownNotification();
      } else {
        NotificationService.instance.stopLiveCountdownTimer();
        await NotificationService.instance.cancelLiveCountdown();
      }
    });
  }

  Future<void> setHijriAdjustment(int value) async {
    if (_hijriAdjustment == value.clamp(-2, 2)) return;
    _hijriAdjustment = value.clamp(-2, 2);
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('hijri_adjustment', _hijriAdjustment);
      WidgetService.updateWidget();
    });
  }

  /// Syncs online Pakistan Ruet-e-Hilal calendar data.
  Future<bool> syncHijriCalendar() async {
    final updated = await HijriSyncService.syncFromNetwork();
    if (updated) {
      WidgetService.updateWidget();
      notifyListeners();
    }
    return updated;
  }

  Future<void> setSelectedAzanIndex(int value) async {
    if (_selectedAzanIndex == value) return;
    _selectedAzanIndex = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('selected_azan_index', value);
      await prefs.setInt('selected_azan', value);
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
    });
  }

  Future<void> setQuranType(String value) async {
    if (_quranType == value) return;
    _quranType = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('quran_type', value);
  }

  Future<void> setQuranTranslationMode(QuranTranslationMode mode) async {
    if (_quranTranslationMode == mode) return;
    _quranTranslationMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('quran_translation_mode', mode.name);
  }

  Future<void> setPrayerEnabled(String prayer, bool value) async {
    if (_prayerToggles[prayer] == value) return;
    _prayerToggles[prayer] = value;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      await NotificationService.instance.setPrayerEnabled(prayer, value);
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
    });
  }

  Future<void> setAllPrayersEnabled(bool value) async {
    for (final prayer in _prayerToggles.keys) {
      _prayerToggles[prayer] = value;
    }
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      for (final prayer in _prayerToggles.keys) {
        await NotificationService.instance.setPrayerEnabled(prayer, value);
      }
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
    });
  }

  Future<void> setTimeFormat(TimeFormat format) async {
    if (_timeFormat == format) return;
    _timeFormat = format;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('time_format', format.index);
      await WidgetService.updateWidget();
    });
  }

  Future<void> setClockStyle(ClockStyle style) async {
    if (_clockStyle == style) return;
    _clockStyle = style;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('clock_style', style.index);
    });
  }

  Future<void> setDisplayTheme(DisplayTheme theme) async {
    if (_displayTheme == theme) return;
    _displayTheme = theme;
    _syncAccent();
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('display_theme', theme.index);
      await prefs.setString('display_theme_name', theme.name);
    });
  }

  Future<void> setUnifiedTheme(UnifiedTheme theme) async {
    _unifiedTheme = theme;
    // Map unified theme to display theme
    switch (theme) {
      case UnifiedTheme.defaultLight:
        _displayTheme = DisplayTheme.defaultLight;
        break;
      case UnifiedTheme.pearlEmerald:
        _displayTheme = DisplayTheme.pearlEmerald;
        break;
      case UnifiedTheme.ivoryMarble:
        _displayTheme = DisplayTheme.ivoryMarble;
        break;
      case UnifiedTheme.alabasterTeal:
        _displayTheme = DisplayTheme.alabasterTeal;
        break;
      case UnifiedTheme.porcelainSapphire:
        _displayTheme = DisplayTheme.porcelainSapphire;
        break;
      case UnifiedTheme.skyGlow:
        _displayTheme = DisplayTheme.skyGlow;
        break;
      case UnifiedTheme.softOcean:
        _displayTheme = DisplayTheme.softOcean;
        break;
      case UnifiedTheme.emeraldMasjid:
        _displayTheme = DisplayTheme.emeraldMasjid;
        break;
      case UnifiedTheme.slateTealWhite:
        _displayTheme = DisplayTheme.slateTealWhite;
        break;
      case UnifiedTheme.emeraldMasjidWhite:
        _displayTheme = DisplayTheme.emeraldMasjidWhite;
        break;
    }
    _syncAccent();
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('unified_theme', theme.index);
      await prefs.setString('unified_theme_name', theme.name);
      await prefs.setInt('display_theme', _displayTheme.index);
      await prefs.setString('display_theme_name', _displayTheme.name);
      await prefs.setInt('clock_style', _clockStyle.index);
    });
  }



  void applyClockAndTheme(ClockStyle style, DisplayTheme theme) {
    _clockStyle = style;
    _displayTheme = theme;
    _syncAccent();
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () {
      _persistClockAndTheme(style, theme);
    });
  }

  Future<void> _persistClockAndTheme(ClockStyle style, DisplayTheme theme) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('clock_style', style.index);
    await prefs.setInt('display_theme', theme.index);
    await prefs.setString('display_theme_name', theme.name);
  }

  Future<void> setAlertMode(String prayer, AlertMode mode) async {
    if (_alertModes[prayer] == mode) return;
    _alertModes[prayer] = mode;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      final key = _alertModePrefKeys[prayer];
      if (key != null) await prefs.setString(key, mode.name);
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
    });
  }

  Future<void> resetToDefaults() async {
    _notificationsEnabled = true;
    _hasCompletedSetup = false;
    _language = 'english';
    _darkModeOption = DarkModeOption.auto;
    _clockStyle = ClockStyle.classic;
    _displayTheme = DisplayTheme.defaultLight;
    _unifiedTheme = UnifiedTheme.defaultLight;
    _tasbeehThemeIndex = 0;
    _locationMode = LocationMode.sukkur;
    _latitude = null;
    _longitude = null;
    _cityName = null;
    _cityTimezone = null;
    _calculationMethod = 'Karachi';
    _calculationMethodManual = false;
    _asrMethod = 'Hanafi';
    _worldAlertsFollowDevice = false;
    _syncAccent();
    _hijriAdjustment = 0;
    _selectedAzanIndex = 3;
    _timeFormat = TimeFormat.system;
    
    for (final key in _prayerToggles.keys) {
      _prayerToggles[key] = true;
    }
    for (final key in _alertModes.keys) {
      _alertModes[key] = AlertMode.loud;
    }
    
    _autoSilentEnabled = false;
    _autoSilentMode = 'vibrate';
    _customSilentEnabled = false;
    _customSilentStartHour = 13;
    _customSilentStartMinute = 30;
    _customSilentEndHour = 14;
    _customSilentEndMinute = 0;
    _jamaatRemindersEnabled = false;
    _favoriteMasjidId = '';
    _jamaatReminderOffsetMins = 15;
    _liveCountdownEnabled = false;
    _quranTranslationMode = null;

    final defaultOffsets = {'Fajar': 15, 'Zuhar': 15, 'Misl Awwal': 15, 'Asr Hanafi': 15, 'Maghrib': 5, 'Isha': 15};
    final defaultDurations = {'Fajar': 20, 'Zuhar': 20, 'Misl Awwal': 20, 'Asr Hanafi': 20, 'Maghrib': 15, 'Isha': 20};
    for (final key in defaultOffsets.keys) {
      _autoSilentOffsets[key] = defaultOffsets[key]!;
      _autoSilentDurations[key] = defaultDurations[key]!;
    }
    for (final key in _autoSilentPrayerToggles.keys) {
      _autoSilentPrayerToggles[key] = false;
    }
    _selectedAzanIndex = 3;

    notifyListeners();

    Future.delayed(const Duration(milliseconds: 150), () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('notifications_enabled', true);
      await prefs.setBool('has_completed_setup', false);
      await prefs.setString('language_code', 'english');
      await prefs.setBool('is_urdu', false);
      await prefs.setBool('is_sindhi', false);
      await prefs.setBool('is_arabic', false);
      await prefs.setString('dark_mode_option', DarkModeOption.auto.name);
      await prefs.setInt('clock_style', ClockStyle.classic.index);
      await prefs.setInt('display_theme', DisplayTheme.defaultLight.index);
      await prefs.setString('display_theme_name', DisplayTheme.defaultLight.name);
      await prefs.setInt('unified_theme', UnifiedTheme.defaultLight.index);
      await prefs.setString('unified_theme_name', UnifiedTheme.defaultLight.name);
      await prefs.setInt('tasbeeh_theme_index', 0);
      await prefs.setInt('hijri_adjustment', _hijriAdjustment);
      await prefs.setInt('selected_azan_index', _selectedAzanIndex);
      await prefs.setInt('selected_azan', _selectedAzanIndex);
      await prefs.setInt('tasbeeh_theme', _tasbeehThemeIndex);
      await prefs.setString('circle_widget_style', _circleWidgetStyle);
      await prefs.setInt('time_format', TimeFormat.system.index);
      await prefs.setString('location_mode', LocationMode.sukkur.name);
      await prefs.remove('latitude');
      await prefs.remove('longitude');
      await prefs.remove('city_name');
      await prefs.remove('city_timezone');
      await prefs.remove('world_timings_cache');
      await prefs.remove('world_timings_cache_year');
      await prefs.remove('calculation_method_manual');
      await prefs.remove(TimingsData.alertTimezoneKey);
      await prefs.setString('calculation_method', 'Karachi');
      await prefs.setString('asr_method', 'Hanafi');
      await prefs.remove('quran_translation_mode');
      await prefs.setBool('custom_silent_enabled', false);
      await prefs.setInt('custom_silent_start_hour', 13);
      await prefs.setInt('custom_silent_start_minute', 30);
      await prefs.setInt('custom_silent_end_hour', 14);
      await prefs.setInt('custom_silent_end_minute', 0);
      await prefs.setBool('jamaat_reminders_enabled', false);
      await prefs.remove('favorite_masjid_id');
      await prefs.setInt('jamaat_reminder_offset_mins', 15);
      await NotificationService.instance.cancelJamaatReminders(syncNative: true);

      for (final key in _prayerToggles.keys) {
        final prefKey = _notifyPrefKeys[key];
        if (prefKey != null) {
          await prefs.setBool(prefKey, true);
        }
        await NotificationService.instance.setPrayerEnabled(key, true);
      }

      for (final key in _alertModes.keys) {
        final prefKey = _alertModePrefKeys[key];
        if (prefKey != null) {
          await prefs.setString(prefKey, AlertMode.loud.name);
        }
      }

      await prefs.setBool('auto_silent_enabled', false);
      await prefs.setString('auto_silent_mode', 'vibrate');

      for (final key in defaultOffsets.keys) {
        await prefs.setInt('auto_silent_offset_$key', defaultOffsets[key]!);
        await prefs.setInt('auto_silent_duration_$key', defaultDurations[key]!);
      }
      for (final key in _autoSilentPrayerToggles.keys) {
        _autoSilentPrayerToggles[key] = false;
        await prefs.setBool('auto_silent_enabled_$key', false);
      }

      await prefs.setBool('live_countdown_enabled', false);
      NotificationService.instance.stopLiveCountdownTimer();
      await NotificationService.instance.cancelLiveCountdown();

      WidgetService.updateWidget();
      if (_notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotifications();
      }
    });
  }
}
