import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/services/announcement_service.dart';
import 'package:sukkur_prayer_timings/services/app_activity_service.dart';
import 'package:sukkur_prayer_timings/services/developer_gist_service.dart';
import 'package:sukkur_prayer_timings/services/firebase_owner_auth_service.dart';
import 'package:sukkur_prayer_timings/services/hijri_sync_service.dart';
import 'package:sukkur_prayer_timings/services/imam_notice_service.dart';
import 'package:sukkur_prayer_timings/services/masjid_photo_service.dart';
import 'package:sukkur_prayer_timings/services/masjid_translation_service.dart';
import 'package:sukkur_prayer_timings/services/notification_health.dart';
import 'package:sukkur_prayer_timings/services/update_service.dart';
import 'package:sukkur_prayer_timings/utils/url_helper.dart';

typedef _RouteResponder = ({int status, String body}) Function(Uri uri, String method);

class _RoutedHttpOverrides extends HttpOverrides {
  final _RouteResponder responder;
  _RoutedHttpOverrides(this.responder);

  @override
  HttpClient createHttpClient(SecurityContext? context) => _FakeClient(responder);
}

class _FakeClient implements HttpClient {
  final _RouteResponder responder;
  _FakeClient(this.responder);

  @override
  Duration? connectionTimeout;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _FakeRequest(url, method, responder);
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest implements HttpClientRequest {
  @override
  final Uri uri;
  @override
  final String method;
  final _RouteResponder responder;

  @override
  final HttpHeaders headers = _FakeHeaders();

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  bool persistentConnection = true;

  @override
  int contentLength = -1;

  _FakeRequest(this.uri, this.method, this.responder);

  @override
  void add(List<int> data) {}

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await stream.drain<void>();
  }

  @override
  Future<HttpClientResponse> close() async {
    final res = responder(uri, method);
    return _FakeResponse(res.status, res.body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bytes;
  @override
  final HttpHeaders headers = _FakeHeaders();

  _FakeResponse(this.statusCode, String body) : _bytes = utf8.encode(body);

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

class _FakeHeaders implements HttpHeaders {
  final Map<String, List<String>> _map = {};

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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('HijriSyncService & AnnouncementService & UpdateService', () {
    test('HijriSyncService loadLocalCache and syncFromNetwork', () async {
      SharedPreferences.setMockInitialValues({
        HijriSyncService.prefKeyMonthStarts: jsonEncode({'1448-01': '2026-06-17'}),
      });
      await HijriSyncService.loadLocalCache();

      await HttpOverrides.runZoned(
        () async {
          final ok = await HijriSyncService.syncFromNetwork();
          expect(ok, isA<bool>());
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          if (uri.toString().contains('firestore.googleapis.com')) {
            return (
              status: 200,
              body: jsonEncode({
                'fields': {
                  'json_payload': {
                    'stringValue': jsonEncode({
                      'month_starts': {'1448-01': '2026-06-17', '1448-02': '2026-07-17'},
                    }),
                  },
                },
              }),
            );
          }
          return (
            status: 200,
            body: jsonEncode({
              'month_starts': {'1448-01': '2026-06-17'},
            }),
          );
        }).createHttpClient(null),
      );
    });

    test('AnnouncementService loadLocalCache and resetSessionState', () async {
      SharedPreferences.setMockInitialValues({
        'cached_announcement_json': jsonEncode({
          'id': 'ann_1',
          'active': false,
          'title': 'Test',
          'message': 'Hello',
        }),
      });
      await AnnouncementService.loadLocalCache();
      AnnouncementService.resetSessionState();
    });

    test('UpdateService hasPendingUpdate is readable', () {
      expect(UpdateService.hasPendingUpdate, isA<bool>());
    });
  });

  group('DeveloperGistService & FirebaseOwnerAuthService', () {
    test('DeveloperGistService token and direct fetch', () async {
      final gist = DeveloperGistService.instance;
      await gist.saveGistToken('ghp_test_token_123');
      expect(await gist.getGistToken(), 'ghp_test_token_123');

      await HttpOverrides.runZoned(
        () async {
          final raw = await gist.fetchGistFileDirect('hijri_calendar.json');
          expect(raw, isNotNull);
          final hijri = await gist.fetchHijriCalendar();
          expect(hijri, isNotNull);
          final ann = await gist.fetchAnnouncements();
          expect(ann, isNotNull);
          final jamaat = await gist.fetchJamaatTimesJson();
          expect(jamaat, isNotNull);
          final upd = await gist.fetchUpdateConfig();
          expect(upd, isNotNull);
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          if (uri.toString().contains('api.github.com/gists')) {
            return (
              status: 200,
              body: jsonEncode({
                'files': {
                  'hijri_calendar.json': {
                    'content': jsonEncode({'month_starts': {'1448-01': '2026-06-17'}}),
                  },
                  'announcement.json': {
                    'content': jsonEncode({'active': false, 'announcements': []}),
                  },
                  'jamaat_times.json': {
                    'content': jsonEncode({'masajid': []}),
                  },
                  'update_config.json': {
                    'content': jsonEncode({'latest_version': '1.6.3'}),
                  },
                },
              }),
            );
          }
          return (status: 200, body: '{}');
        }).createHttpClient(null),
      );
    });

    test('FirebaseOwnerAuthService signIn, token, headers, and signOut', () async {
      final auth = FirebaseOwnerAuthService.instance;
      expect(await auth.isSignedIn(), isFalse);
      expect(await auth.getSignedInEmail(), isNull);

      final emptyRes = await auth.signIn(email: '', password: '');
      expect(emptyRes.success, isFalse);

      await HttpOverrides.runZoned(
        () async {
          final okRes = await auth.signIn(email: 'owner@example.com', password: 'secret');
          expect(okRes.success, isTrue);
          expect(await auth.isSignedIn(), isTrue);
          expect(await auth.getSignedInEmail(), 'owner@example.com');
          expect(await auth.getValidIdToken(), 'fake_id_token');
          final hdrs = await auth.authHeaders();
          expect(hdrs['Authorization'], 'Bearer fake_id_token');

          await auth.signOut();
          expect(await auth.isSignedIn(), isFalse);
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          return (
            status: 200,
            body: jsonEncode({
              'idToken': 'fake_id_token',
              'refreshToken': 'fake_refresh_token',
              'expiresIn': '3600',
              'localId': 'uid_123',
            }),
          );
        }).createHttpClient(null),
      );
    });
  });

  group('AppActivityService & ImamNoticeService & MasjidTranslationService & MasjidPhotoService', () {
    test('AppActivityService records and fetches stats with mocked HTTP', () async {
      await HttpOverrides.runZoned(
        () async {
          await AppActivityService.recordAppOpen(
            currentCity: 'Sukkur',
          );
          await AppActivityService.recordImamCheckIn(
            masjidId: 'm1',
            masjidName: 'Masjid Test',
            noticeShown: false,
            noticeType: 'none',
          );
          await AppActivityService.recordImamAction(
            masjidId: 'm1',
            action: 'update_timing',
          );
          final life = await AppActivityService.fetchLifetimeStats();
          expect(life, isNotNull);
          final daily = await AppActivityService.fetchDailyStats();
          expect(daily, isNotNull);
          final beats = await AppActivityService.fetchImamHeartbeats();
          expect(beats, isA<List<ImamHeartbeat>>());
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          return (
            status: 200,
            body: jsonEncode({
              'fields': {
                'total_opens': {'integerValue': '10'},
              },
              'documents': [],
            }),
          );
        }).createHttpClient(null),
      );
    });

    test('ImamNoticeService init, fetchFromFirestore, shouldShowNotice', () async {
      await ImamNoticeService.init();
      await HttpOverrides.runZoned(
        () async {
          await ImamNoticeService.fetchFromFirestore();
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          return (status: 200, body: jsonEncode({'fields': {}}));
        }).createHttpClient(null),
      );
      final show = await ImamNoticeService.shouldShowNotice('m1');
      expect(show, isA<bool>());
    });

    test('MasjidTranslationService API key & fallback translation', () async {
      await MasjidTranslationService.setGeminiApiKey('test_key_123');
      expect(await MasjidTranslationService.getGeminiApiKey(), 'test_key_123');
      await MasjidTranslationService.setGeminiApiKey('');
      expect(await MasjidTranslationService.getGeminiApiKey(), '');

      final empty = await MasjidTranslationService.translateMasjidField(
        englishInput: '',
        urduInput: '',
        targetLanguages: ['sindhi', 'arabic'],
      );
      expect(empty.translations, isEmpty);

      await HttpOverrides.runZoned(
        () async {
          final res = await MasjidTranslationService.translateMasjidField(
            englishInput: 'Masjid Noor',
            urduInput: 'مسجد نور',
            targetLanguages: ['sindhi', 'arabic', 'persian', 'hindi', 'bengali', 'turkish', 'french', 'indonesian'],
          );
          expect(res.translations, isNotEmpty);
        },
        createHttpClient: (_) => _RoutedHttpOverrides((uri, method) {
          if (uri.host.contains('googleapis.com')) {
            return (
              status: 200,
              body: jsonEncode([
                [
                  ['ترجمة', 'Masjid Noor', null, null, 1],
                ],
              ]),
            );
          }
          return (
            status: 200,
            body: jsonEncode({
              'responseStatus': 200,
              'responseData': {'translatedText': 'Masjid Noor'},
            }),
          );
        }).createHttpClient(null),
      );
    });

    test('MasjidPhotoService labels and guideline notes across all languages', () {
      const langs = [
        'english',
        'urdu',
        'sindhi',
        'arabic',
        'persian',
        'turkish',
        'french',
        'hindi',
        'bengali',
        'indonesian',
      ];
      const keys = ['title', 'camera', 'gallery', 'remove', 'no_photo', 'uploading', 'unknown_key'];
      for (final lang in langs) {
        expect(MasjidPhotoService.photoGuidelineNote(lang), isNotEmpty);
        for (final k in keys) {
          MasjidPhotoService.uiLabel(lang, k);
        }
      }
      expect(MasjidPhotoService.instance.hasPhoto('nonexistent'), isFalse);
      expect(MasjidPhotoService.instance.isUploadedByImam('nonexistent'), isFalse);
    });
  });

  group('NotificationHealth & UrlHelper', () {
    test('NotificationHealth equality, blockers, check, fix, and openAutoStart', () async {
      const h1 = NotificationHealth(
        notificationsAllowed: false,
        exactAlarmsAllowed: false,
        batteryUnrestricted: false,
        hasAutoStartScreen: true,
        autoStartConfigured: false,
      );
      const h2 = NotificationHealth(
        notificationsAllowed: false,
        exactAlarmsAllowed: false,
        batteryUnrestricted: false,
        hasAutoStartScreen: true,
        autoStartConfigured: false,
      );
      expect(h1, h2);
      expect(h1.hashCode, h2.hashCode);
      expect(h1.isHealthy, isFalse);
      expect(h1.blockers.length, 4);
      expect(NotificationHealth.unknown.isHealthy, isTrue);

      const channel = MethodChannel('pk.sukkur.salah/native_helper');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'canScheduleExactAlarms') return true;
        if (call.method == 'isIgnoringBatteryOptimizations') return true;
        if (call.method == 'hasAutoStartScreen') return false;
        return true;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final checked = await NotificationHealth.check();
      expect(checked, isA<NotificationHealth>());
      for (final b in NotificationBlocker.values) {
        await NotificationHealth.fix(b);
      }
      await NotificationHealth.openAutoStart();
    });

    test('UrlHelper launches email, Play Store, WhatsApp, and SMS via mocked channel', () async {
      const urlChannel = MethodChannel('plugins.flutter.io/url_launcher');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(urlChannel, (call) async => true);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(urlChannel, null);
      });

      await UrlHelper.safeLaunchEmail(email: 'test@example.com', subject: 'Hi', body: 'Body');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await UrlHelper.safeLaunchPlayStore('pk.sukkur.salah');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await UrlHelper.openStoreListing(appId: 'pk.sukkur.salah');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await UrlHelper.safeLaunchWhatsApp(phoneNumber: '923001234567', message: 'Assalam');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await UrlHelper.safeLaunchSms(phoneNumber: '923001234567', message: 'Assalam');
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await UrlHelper.safeLaunchWhatsAppOrSms(phoneNumber: '923001234567', message: 'Assalam');
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
  });
}
