import 'package:flutter/foundation.dart' show compute, visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;

import '../data/country_names.dart';
import '../providers/settings_provider.dart' show SukkurLocation;
import 'multilingual_city_aliases.dart';

/// One place the user can pick.
class CityResult {
  final String name;
  final String countryCode;
  final double latitude;
  final double longitude;

  const CityResult({
    required this.name,
    required this.countryCode,
    required this.latitude,
    required this.longitude,
  });

  /// Falls back to the raw code so an unrecognised territory still reads as
  /// something rather than as a blank half of the line.
  String get countryName => countryNames[countryCode] ?? countryCode;

  /// "Karachi, Pakistan"
  String get label => '$name, $countryName';
}

/// Offline city lookup for the World Prayer Timings picker.
///
/// The bundled list is roughly 235,000 populated places, already sorted by
/// population, so a prefix scan can stop at the first [defaultLimit] hits and
/// those are already the ones a user most likely meant - no sorting at
/// keystroke time, and "lon" reaches London before it reaches Lonquimay.
class CitySearch {
  CitySearch._();
  static final CitySearch instance = CitySearch._();

  static const _assetPath = 'assets/data/cities.txt';

  /// Enough to fill several screens; typing one more letter narrows it faster
  /// than anyone scrolls. Drawing all 235,000 would simply hang.
  static const defaultLimit = 50;

  List<CityResult>? _cities;
  List<String>? _namesLower;
  Future<void>? _loadFuture;
  bool _releasePending = false;
  static final Map<String, String> _countryLowerCache = {
    for (final e in countryNames.entries) e.key: e.value.toLowerCase(),
  };

  bool get isLoaded => _cities != null;

  /// Parses the asset once in a background isolate so 235k rows never freeze the UI thread.
  Future<void> load() async {
    _releasePending = false;
    if (_cities != null) return;
    if (_loadFuture != null) return _loadFuture!;
    _loadFuture = _doLoad();
    try {
      await _loadFuture;
    } finally {
      _loadFuture = null;
      if (_releasePending) {
        _releasePending = false;
        _cities = null;
        _namesLower = null;
      }
    }
  }

  Future<void> _doLoad() async {
    final raw = await rootBundle.loadString(_assetPath);
    ({List<CityResult> cities, List<String> namesLower}) parsed;
    try {
      parsed = await compute(_parseRowsWithLower, raw);
    } catch (_) {
      parsed = _parseRowsWithLower(raw);
    }
    _cities = parsed.cities;
    _namesLower = parsed.namesLower;
  }

  static ({List<CityResult> cities, List<String> namesLower})
      _parseRowsWithLower(String raw) {
    final cities = parseRows(raw);
    final namesLower = List<String>.generate(
      cities.length,
      (i) => cities[i].name.toLowerCase(),
      growable: false,
    );
    return (cities: cities, namesLower: namesLower);
  }

  @visibleForTesting
  static List<CityResult> parseRows(String raw) {
    final out = <CityResult>[];
    for (final line in raw.split('\n')) {
      if (line.isEmpty) continue;
      final f = line.split('\t');
      if (f.length < 4) continue;
      final lat = double.tryParse(f[2]);
      final lng = double.tryParse(f[3]);
      if (lat == null || lng == null) continue;
      out.add(CityResult(
        name: f[0],
        countryCode: f[1],
        latitude: lat,
        longitude: lng,
      ));
    }
    return out;
  }

  /// Places whose name or country starts with or contains [query], best matches first.
  /// Supports all 10 app languages: English, Urdu, Sindhi, Arabic, Hindi, Bengali,
  /// Persian, Turkish, French, and Indonesian.
  ///
  /// Sukkur and its neighbours are dropped here rather than refused after the
  /// tap: the Jantri is the only correct source for them, so they must not be
  /// offerable in the first place.
  List<CityResult> search(String query, {int limit = defaultLimit}) {
    final cities = _cities;
    if (cities == null) return const [];
    final rawTrimmed = query.trim();
    if (rawTrimmed.isEmpty) return const [];

    final q = rawTrimmed.toLowerCase();
    final qNorm = MultilingualCityAliases.normalize(rawTrimmed);

    final aliasCities = MultilingualCityAliases.getMatchingEnglishCities(rawTrimmed);
    final aliasTargetSet = aliasCities.map((e) => e.toLowerCase()).toSet();

    final aliasCountries = MultilingualCityAliases.getMatchingCountries(rawTrimmed);
    final countryTargetSet = aliasCountries.map((e) => e.toLowerCase()).toSet();

    final aliasMatches = <CityResult>[];
    final prefixMatches = <CityResult>[];
    final substringMatches = <CityResult>[];
    final countryMatches = <CityResult>[];
    final seen = <String>{};
    final hasAliasTargets = aliasTargetSet.isNotEmpty;
    final hasCountryTargets = countryTargetSet.isNotEmpty;
    final hasQNorm = qNorm.isNotEmpty;

    bool tryAdd(List<CityResult> bucket, CityResult city) {
      if (SukkurLocation.covers(city.latitude, city.longitude, city.name)) {
        return false;
      }
      final key = '${city.name}_${city.countryCode}_${city.latitude}_${city.longitude}';
      if (!seen.add(key)) return false;
      bucket.add(city);
      return true;
    }

    final namesLower = _namesLower;
    for (int i = 0; i < cities.length; i++) {
      final city = cities[i];
      final nameLower = (namesLower != null && i < namesLower.length)
          ? namesLower[i]
          : city.name.toLowerCase();

      if (hasAliasTargets && aliasTargetSet.contains(nameLower)) {
        if (tryAdd(aliasMatches, city) && aliasMatches.length >= limit) break;
        continue;
      }

      if (nameLower.startsWith(q) || (hasQNorm && nameLower.startsWith(qNorm))) {
        if (tryAdd(prefixMatches, city) && !hasAliasTargets && prefixMatches.length >= limit) {
          break;
        }
        continue;
      }

      if (prefixMatches.length >= limit) {
        // Enough higher-priority prefix matches already collected; only keep scanning
        // if multilingual alias matches might still appear later in the list.
        if (!hasAliasTargets) break;
        continue;
      }

      if (nameLower.contains(q) || (hasQNorm && nameLower.contains(qNorm))) {
        if (substringMatches.length < limit) {
          tryAdd(substringMatches, city);
        }
        continue;
      }

      final countryLower = _countryLowerCache[city.countryCode] ?? city.countryCode.toLowerCase();
      if (countryLower.startsWith(q) || (hasQNorm && countryLower.startsWith(qNorm))) {
        if (substringMatches.length < limit) {
          tryAdd(substringMatches, city);
        }
      } else if (hasCountryTargets && countryTargetSet.contains(countryLower)) {
        if (countryMatches.length < limit) {
          tryAdd(countryMatches, city);
        }
      }
    }

    final combined = <CityResult>[];
    combined.addAll(aliasMatches);
    if (combined.length < limit) {
      for (final city in prefixMatches) {
        combined.add(city);
        if (combined.length >= limit) break;
      }
    }
    if (combined.length < limit) {
      for (final city in substringMatches) {
        combined.add(city);
        if (combined.length >= limit) break;
      }
    }
    if (combined.length < limit) {
      for (final city in countryMatches) {
        combined.add(city);
        if (combined.length >= limit) break;
      }
    }

    return combined;
  }

  @visibleForTesting
  void loadForTest(List<CityResult> cities) {
    _cities = cities;
    _namesLower = List<String>.generate(
      cities.length,
      (i) => cities[i].name.toLowerCase(),
      growable: false,
    );
  }

  @visibleForTesting
  void resetForTest() {
    _cities = null;
    _namesLower = null;
    _releasePending = false;
  }

  /// Releases the 235k-city in-memory index when the picker closes.
  void releaseCache() {
    if (_loadFuture != null) {
      _releasePending = true;
      return;
    }
    _cities = null;
    _namesLower = null;
  }
}
