import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upgrader/upgrader.dart';

import 'package:sukkur_prayer_timings/data/hijri_events_data.dart';
import 'package:sukkur_prayer_timings/data/quran_data_15_line.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/services/cloud_ping_service.dart';
import 'package:sukkur_prayer_timings/services/developer_log_service.dart';
import 'package:sukkur_prayer_timings/services/developer_validator_service.dart';
import 'package:sukkur_prayer_timings/services/imam_notice_service.dart';
import 'package:sukkur_prayer_timings/utils/app_theme.dart';
import 'package:sukkur_prayer_timings/utils/custom_upgrader_messages.dart';
import 'package:sukkur_prayer_timings/utils/hijri_converter.dart';
import 'package:sukkur_prayer_timings/utils/urdu_strings.dart';
import 'package:sukkur_prayer_timings/utils/world_location.dart';

class _MockHttpOverrides extends HttpOverrides {
  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final bool shouldThrow;

  _MockHttpOverrides({
    this.statusCode = 200,
    this.body = '{}',
    this.headers = const {},
    this.shouldThrow = false,
  });

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _FakeHttpClient(
      statusCode: statusCode,
      body: body,
      headers: headers,
      shouldThrow: shouldThrow,
    );
  }
}

class _FakeHttpClient implements HttpClient {
  final int statusCode;
  final String body;
  final Map<String, String> headers;
  final bool shouldThrow;

  _FakeHttpClient({
    required this.statusCode,
    required this.body,
    required this.headers,
    required this.shouldThrow,
  });

  @override
  Duration? connectionTimeout;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    if (shouldThrow) throw const SocketException('Mock network failure');
    return _FakeHttpClientRequest(url, statusCode, body, headers);
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientRequest implements HttpClientRequest {
  @override
  final Uri uri;
  final int statusCode;
  final String body;
  final Map<String, String> responseHeaders;

  @override
  final HttpHeaders headers = _FakeHttpHeaders({});

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  int contentLength = -1;

  _FakeHttpClientRequest(this.uri, this.statusCode, this.body, this.responseHeaders);

  @override
  void add(List<int> data) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {}

  @override
  Future<HttpClientResponse> close() async {
    return _FakeHttpClientResponse(statusCode, body, responseHeaders);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpClientResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bytes;
  @override
  final HttpHeaders headers;

  _FakeHttpClientResponse(this.statusCode, String body, Map<String, String> hdrs)
      : _bytes = utf8.encode(body),
        headers = _FakeHttpHeaders(hdrs);

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  bool get isRedirect => false;

  @override
  bool get persistentConnection => false;

  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Error';

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.fromIterable([_bytes]).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _map;
  _FakeHttpHeaders(Map<String, String> initial)
      : _map = initial.map((k, v) => MapEntry(k.toLowerCase(), [v]));

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _map.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }

  @override
  String? value(String name) => _map[name.toLowerCase()]?.first;

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _map.forEach(action);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Quran15LineData', () {
    test('maps pages to parahs, bounds, quarters, and first verse', () {
      expect(Quran15LineData.getParahForPage(1), 1);
      expect(Quran15LineData.getParahForPage(2), 1);
      expect(Quran15LineData.getParahForPage(611), 30);
      expect(Quran15LineData.getParahForPage(9999), 30);

      for (var p = 1; p <= 30; p++) {
        final first = Quran15LineData.parahFirstPage(p);
        final last = Quran15LineData.parahLastPage(p);
        expect(last, greaterThanOrEqualTo(first));
        final q = Quran15LineData.getQuartersForParah(p);
        expect(q.keys, containsAll(['Ruba', 'Nisf', 'Salasa']));
      }

      // Out-of-range fallback branch in getQuartersForParah
      final fallbackQ = Quran15LineData.getQuartersForParah(31);
      expect(fallbackQ.keys, containsAll(['Ruba', 'Nisf', 'Salasa']));

      // getFirstVerseForPage
      expect(Quran15LineData.getFirstVerseForPage(1), (1, 1));
      expect(Quran15LineData.getFirstVerseForPage(2), (1, 1));
      final mid = Quran15LineData.getFirstVerseForPage(50);
      expect(mid.$1, greaterThan(1));
      expect(mid.$2, greaterThanOrEqualTo(1));
      final lastPage = Quran15LineData.getFirstVerseForPage(611);
      expect(lastPage.$1, 114);
    });
  });

  group('HijriEventsData', () {
    test('returns localized month names, titles, and descriptions', () {
      final settings = SettingsProvider();
      for (final lang in ['english', 'urdu', 'sindhi', 'arabic', 'hindi', 'bengali']) {
        settings.setLanguage(lang);
        expect(HijriEventsData.getMonthName(1, settings), isNotEmpty);
        expect(HijriEventsData.getMonthName(9, settings), isNotEmpty);
        expect(HijriEventsData.getMonthName(99, settings), isEmpty);
      }
      final ev = HijriEventsData.events.first;
      expect(ev.getTitle(settings), isNotEmpty);
      expect(ev.getDescription(settings), isNotEmpty);
      settings.setLanguage('urdu');
      expect(ev.getTitle(settings), isNotEmpty);
      expect(ev.getDescription(settings), isNotEmpty);
    });
  });

  group('HijriConverter extended coverage', () {
    test('converts dates inside and outside table range, and formats all languages', () {
      // Outside table range (triggers HijriCalendar fallback)
      final oldDate = HijriConverter.convertDate(DateTime(2015, 5, 10));
      expect(oldDate.hYear, greaterThan(1430));
      expect(oldDate.toString(), contains('/'));

      // In-table and fallback gregorianForHijri
      final g1 = HijriConverter.gregorianForHijri(1447, 9, 1);
      expect(g1.year, greaterThanOrEqualTo(2025));
      final gFallback = HijriConverter.gregorianForHijri(1435, 1, 1);
      expect(gFallback.year, lessThan(2020));

      // hijriForDate across all languages
      final sample = DateTime(2026, 6, 20);
      for (final lang in [
        'english',
        'urdu',
        'sindhi',
        'arabic',
        'persian',
        'bengali',
        'hindi',
        'turkish',
        'french',
        'indonesian',
      ]) {
        expect(HijriConverter.hijriForDate(sample, language: lang), isNotEmpty);
        expect(HijriConverter.formatGregorianDate(sample, lang), isNotEmpty);
        expect(HijriConverter.formatHijriEventDate(10, 1, 1448, lang, 'Muharram'), isNotEmpty);
      }

      // getTodayResult with default currentTime
      final todayRes = HijriConverter.getTodayResult();
      expect(todayRes.hDay, inInclusiveRange(1, 30));

      // applyMonthStarts with empty and non-empty map
      HijriConverter.applyMonthStarts({});
      HijriConverter.applyMonthStarts({'1448-01': '2026-06-17'});
    });
  });

  group('CustomUpgraderMessages & AppTheme & WorldLocation & UrduStrings', () {
    test('CustomUpgraderMessages returns localized strings for all keys & languages', () {
      final settings = SettingsProvider();
      final msgs = CustomUpgraderMessages(settings);
      for (final lang in [
        'english',
        'urdu',
        'sindhi',
        'arabic',
        'bengali',
        'indonesian',
        'turkish',
        'french',
        'hindi',
        'persian',
      ]) {
        settings.setLanguage(lang);
        for (final key in UpgraderMessage.values) {
          msgs.message(key);
        }
        expect(msgs.message(UpgraderMessage.title), isNotEmpty);
        expect(msgs.message(UpgraderMessage.body), contains('{{currentAppStoreVersion}}'));
        expect(msgs.message(UpgraderMessage.buttonTitleUpdate), isNotEmpty);
        expect(msgs.message(UpgraderMessage.buttonTitleLater), isNotEmpty);
      }
    });

    test('AppTheme builds light and dark themes cleanly', () {
      final light = AppTheme.light();
      final dark = AppTheme.dark();
      expect(light.brightness, Brightness.light);
      expect(dark.brightness, Brightness.dark);
    });

    test('WorldLocation cityNameFrom and nowIn work', () {
      expect(cityNameFrom(const Placemark()), isNull);
      expect(cityNameFrom(const Placemark(locality: 'Karachi')), 'Karachi');
      expect(
        cityNameFrom(const Placemark(locality: '  ', subAdministrativeArea: 'London')),
        'London',
      );
      expect(
        cityNameFrom(const Placemark(country: 'Pakistan')),
        'Pakistan',
      );
      expect(WorldLocation.nowIn('Europe/London'), isA<DateTime>());
      expect(WorldLocation.nowIn(null), isA<DateTime>());
    });

    test('UrduStrings helpers return non-empty values', () {
      expect(S.year, isNotEmpty);
      expect(S.todayGregorian('urdu'), isNotEmpty);
      expect(S.todayGregorian('sindhi'), isNotEmpty);
      expect(S.todayGregorian('arabic'), isNotEmpty);
      expect(S.getNextPrayerLabel('english'), isNotEmpty);
      expect(S.getNextPrayerLabel('sindhi'), isNotEmpty);
      expect(S.getNextPrayerLabel('arabic'), isNotEmpty);
      expect(S.isFriday, isA<bool>());
    });
  });

  group('DeveloperLogService', () {
    setUp(() => DeveloperLogService.instance.clear());

    test('records, counts, evicts past maxLogs, and exports text', () {
      final svc = DeveloperLogService.instance;
      expect(svc.exportFormattedText(), 'No logs recorded.');

      svc.info('Started', tag: 'Init');
      svc.warn('Slow network', tag: 'Net', details: '5200ms');
      svc.error('Failed sync', tag: 'Sync');

      expect(svc.totalCount, 3);
      expect(svc.warnCount, 1);
      expect(svc.errorCount, 1);
      expect(svc.logs.first.message, 'Failed sync');
      expect(svc.logs.first.levelLabel, 'ERROR');
      expect(svc.logs[1].levelLabel, 'WARN');
      expect(svc.logs[2].levelLabel, 'INFO');
      expect(svc.logs.first.timeFormatted, matches(RegExp(r'^\d{2}:\d{2}:\d{2}$')));

      final exported = svc.exportFormattedText();
      expect(exported, contains('=== Sukkur Salah Developer Logs ==='));
      expect(exported, contains('Details: 5200ms'));

      for (var i = 0; i < 110; i++) {
        svc.info('Entry $i');
      }
      expect(svc.totalCount, DeveloperLogService.maxLogs);

      svc.clear();
      expect(svc.totalCount, 0);
    });
  });

  group('DeveloperValidatorService', () {
    test('AuditIssue and DataIntegrityReport formatting', () {
      const err = AuditIssue(
        severity: AuditSeverity.error,
        category: 'Jantri',
        target: '01 Jan',
        description: 'Bad time',
      );
      const warn = AuditIssue(
        severity: AuditSeverity.warning,
        category: 'Masjid',
        target: 'M1',
        description: 'Missing phone',
      );
      const info = AuditIssue(
        severity: AuditSeverity.info,
        category: 'Masjid',
        target: 'M1',
        description: 'Note',
      );
      expect(err.severityLabel, 'ERROR');
      expect(warn.severityLabel, 'WARNING');
      expect(info.severityLabel, 'INFO');

      final healthy = DataIntegrityReport(
        timestamp: DateTime(2026, 6, 1),
        daysChecked: 366,
        masajidChecked: 50,
        issues: const [],
      );
      expect(healthy.isHealthy, isTrue);
      expect(healthy.errorCount, 0);
      expect(healthy.warningCount, 0);
      expect(healthy.exportFormattedText(), contains('PASSED (0 Errors)'));

      final failed = DataIntegrityReport(
        timestamp: DateTime(2026, 6, 1),
        daysChecked: 366,
        masajidChecked: 50,
        issues: const [err, warn, info],
      );
      expect(failed.isHealthy, isFalse);
      expect(failed.errorCount, 1);
      expect(failed.warningCount, 1);
      expect(failed.exportFormattedText(), contains('FAILED (1 Errors, 1 Warnings)'));
      expect(failed.exportFormattedText(), contains('[ERROR] [Jantri] [01 Jan] Bad time'));
    });

    test('runFullAudit executes against bundled Jantri and Masajid', () async {
      SharedPreferences.setMockInitialValues({});
      final report = await DeveloperValidatorService.instance.runFullAudit();
      expect(report.daysChecked, greaterThanOrEqualTo(365));
      expect(report.masajidChecked, greaterThan(0));
    });
  });

  group('NoticeSettings (ImamNoticeService)', () {
    test('auto-notice, force-instant, formatting, and JSON round-trip', () {
      final settings = NoticeSettings(
        overdueDays: 14,
        allAutoNoticeEnabled: true,
        forceInstantNoticeAll: false,
        perMasjidCustomMessages: {'m1': 'Custom for {masjid_name}: {days} days'},
        forceInstantMasjids: {'m2'},
        disabledMasjids: {'m3'},
        enabledMasjids: {'m4'},
        updatedAt: DateTime(2026, 6, 1),
      );

      expect(settings.isAutoNoticeEnabled('m3'), isFalse);
      expect(settings.isAutoNoticeEnabled('m4'), isTrue);
      expect(settings.isAutoNoticeEnabled('m99'), isTrue);

      expect(settings.isForceInstant('m2'), isTrue);
      expect(settings.isForceInstant('m1'), isFalse);
      settings.forceInstantNoticeAll = true;
      expect(settings.isForceInstant('m1'), isTrue);

      expect(
        settings.formatNoticeBody('m1', 'Masjid A', 12),
        'Custom for Masjid A: 12 days',
      );
      expect(
        settings.formatNoticeBody('m99', 'Masjid B', 15),
        contains('15'),
      );

      final wa = settings.formatWhatsApp('Masjid A', 'Minara Road', 12, '2026-06-01', timings: 'Fajr 5:00');
      expect(wa, contains('Masjid A'));
      expect(wa, contains('Minara Road'));
      expect(wa, contains('12'));
      expect(wa, contains('Fajr 5:00'));

      final json = settings.toJson();
      final restored = NoticeSettings.fromJson(json);
      expect(restored.overdueDays, 14);
      expect(restored.forceInstantMasjids, contains('m2'));
      expect(restored.disabledMasjids, contains('m3'));
      expect(restored.enabledMasjids, contains('m4'));

      // Empty whatsappTemplate falls back to defaultWhatsappTemplate
      final migrated = NoticeSettings.fromJson({'whatsappTemplate': ''});
      expect(migrated.whatsappTemplate, NoticeSettings.defaultWhatsappTemplate);
    });
  });

  group('CloudPingService', () {
    test('EndpointPingResult rateLimitSummary and CloudHealthSummary', () {
      final withLimit = EndpointPingResult(
        name: 'GitHub API',
        url: 'https://api.github.com',
        latencyMs: 120,
        statusCode: 200,
        isSuccess: true,
        rateLimitLimit: 60,
        rateLimitRemaining: 55,
        rateLimitReset: DateTime.now().add(const Duration(minutes: 30)),
        statusDescription: 'OK',
      );
      expect(withLimit.rateLimitSummary, contains('55 / 60 left'));

      const noLimit = EndpointPingResult(
        name: 'CDN',
        url: 'https://raw.githubusercontent.com',
        latencyMs: 50,
        isSuccess: false,
        statusDescription: 'Timeout',
      );
      expect(noLimit.rateLimitSummary, '');

      final summary = CloudHealthSummary(
        timestamp: DateTime.now(),
        results: [withLimit, noLimit],
      );
      expect(summary.allHealthy, isFalse);
      expect(summary.successfulCount, 1);
    });

    test('pingAll handles 200 OK and network failures via HttpOverrides', () async {
      SharedPreferences.setMockInitialValues({});
      await HttpOverrides.runZoned(
        () async {
          final okSummary = await CloudPingService.instance.pingAll();
          expect(okSummary.results.length, 4);
          expect(okSummary.successfulCount, greaterThanOrEqualTo(3));
        },
        createHttpClient: (_) => _MockHttpOverrides(
          statusCode: 200,
          body: '{"resources":{"core":{"limit":60,"remaining":59}}}',
          headers: {
            'x-ratelimit-limit': '60',
            'x-ratelimit-remaining': '59',
            'x-ratelimit-reset': '${DateTime.now().add(const Duration(minutes: 20)).millisecondsSinceEpoch ~/ 1000}',
          },
        ).createHttpClient(null),
      );

      await HttpOverrides.runZoned(
        () async {
          final failSummary = await CloudPingService.instance.pingAll();
          expect(failSummary.results.length, 4);
          expect(failSummary.allHealthy, isFalse);
        },
        createHttpClient: (_) => _MockHttpOverrides(shouldThrow: true).createHttpClient(null),
      );
    });
  });
}
