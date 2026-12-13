import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/services/ahmiyat_ramzan_download_service.dart';
import 'package:sukkur_prayer_timings/services/announcement_service.dart';
import 'package:sukkur_prayer_timings/services/developer_gist_service.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';
import 'package:sukkur_prayer_timings/services/masjid_photo_service.dart';
import 'package:sukkur_prayer_timings/services/munajat_download_service.dart';
import 'package:sukkur_prayer_timings/services/notification_service.dart';
import 'package:sukkur_prayer_timings/services/quran_download_service.dart';
import 'package:sukkur_prayer_timings/services/update_service.dart';

class _ServiceHttpOverrides extends HttpOverrides {
  final bool returnPdf;
  _ServiceHttpOverrides({this.returnPdf = false});

  @override
  HttpClient createHttpClient(SecurityContext? context) => _SvcClient(returnPdf: returnPdf);
}

class _SvcClient implements HttpClient {
  final bool returnPdf;
  _SvcClient({required this.returnPdf});

  @override
  Duration? connectionTimeout;
  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _SvcRequest(url, method, returnPdf: returnPdf);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SvcRequest implements HttpClientRequest {
  @override
  final Uri uri;
  @override
  final String method;
  final bool returnPdf;
  @override
  final HttpHeaders headers = _SvcHeaders();
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;
  @override
  int contentLength = -1;

  _SvcRequest(this.uri, this.method, {required this.returnPdf});

  @override
  void add(List<int> data) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<HttpClientResponse> close() async {
    if (returnPdf || uri.path.endsWith('.pdf')) {
      final pdfBytes = utf8.encode('%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n');
      return _SvcResponse(200, pdfBytes);
    }

    final u = uri.toString();
    if (u.contains('announcement')) {
      return _SvcResponse(
        200,
        utf8.encode(jsonEncode({
          'active': true,
          'id': 'ann_deep_1',
          'title': 'Ramzan Notice',
          'message': 'Timings updated for all Sukkur Masajid.',
          'show_once': false,
        })),
      );
    }
    if (u.contains('update_config')) {
      return _SvcResponse(
        200,
        utf8.encode(jsonEncode({
          'latest_version': '9.9.9',
          'min_version': '1.0.0',
          'force': false,
          'release_notes': 'Bug fixes and performance improvements.',
        })),
      );
    }
    if (u.contains('firestore.googleapis.com')) {
      return _SvcResponse(
        200,
        utf8.encode(jsonEncode({
          'documents': [],
          'fields': {},
        })),
      );
    }
    return _SvcResponse(200, utf8.encode(jsonEncode({'ok': true})));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SvcResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  final int statusCode;
  final List<int> _bytes;
  @override
  final HttpHeaders headers = _SvcHeaders();

  _SvcResponse(this.statusCode, this._bytes);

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
  String get reasonPhrase => 'OK';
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

class _SvcHeaders implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  String? value(String name) => null;
  @override
  void forEach(void Function(String name, List<String> values) action) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    tempDir = Directory.systemTemp.createTempSync('sukkur_deep_svc_');
    SharedPreferences.setMockInitialValues({});
    await TimingsData.instance.load();

    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, (call) async => tempDir.path);

    const notifChannel = MethodChannel('dexterous.com/flutter/local_notifications');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notifChannel, (call) async {
      if (call.method == 'pendingNotificationRequests') return <Map<String, dynamic>>[];
      return true;
    });

    const nativeChannel = MethodChannel('pk.sukkur.salah/native_helper');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(nativeChannel, (call) async => true);

    const pkgChannel = MethodChannel('dev.fluttercommunity.plus/package_info');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pkgChannel, (call) async => {
              'appName': 'Sukkur Salah',
              'packageName': 'pk.sukkur.salah',
              'version': '1.6.3',
              'buildNumber': '73',
            });

    const tzChannel = MethodChannel('flutter_timezone');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(tzChannel, (call) async => 'Asia/Karachi');
  });

  tearDownAll(() {
    for (final ch in [
      'plugins.flutter.io/path_provider',
      'dexterous.com/flutter/local_notifications',
      'pk.sukkur.salah/native_helper',
      'dev.fluttercommunity.plus/package_info',
      'flutter_timezone',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), null);
    }
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'notifications_enabled': true,
      'live_countdown_enabled': true,
      'jamaat_reminders_enabled': true,
      'favorite_masjid_id': JamaatTimesService.instance.getMasjidList().first.id,
    });
  });

  group('NotificationService deep scheduling', () {
    test('init, weekly schedule, jamaat reminders, countdown, and test notifications', () async {
      final ns = NotificationService.instance;
      await ns.init(isBackgroundWorker: true);
      await ns.scheduleWeeklyNotifications(immediate: true);
      await ns.scheduleJamaatReminders(syncNative: false);
      await ns.updateLiveCountdownNotification();
      await ns.showTestNotification();
      await ns.showImamOverdueNotification(
        masjidName: 'Masjid Test',
        masjidAddress: 'Minara Road',
        language: 'urdu',
      );
      await ns.cancelJamaatReminders();
    });
  });

  group('Download Services (Quran, Munajat, Ahmiyat)', () {
    test('QuranDownloadService, MunajatDownloadService, AhmiyatRamzanDownloadService', () async {
      await HttpOverrides.runZoned(
        () async {
          final qSvc = QuranDownloadService.instance;
          await qSvc.is16LineQuranAvailable();
          final qFile = await qSvc.downloadPdf(
            fileName: 'parah_1.pdf',
            onProgress: (d, t, p) {},
          );
          expect(qFile, isNotNull);

          final mSvc = MunajatDownloadService.instance;
          await mSvc.isMunajatAvailable();
          final mBytes = await mSvc.downloadMunajat(onProgress: (d, t, p) {});
          expect(mBytes, isNotNull);
          expect(mSvc.isDownloading, isFalse);

          final aSvc = AhmiyatRamzanDownloadService.instance;
          await aSvc.isPdfAvailable();
          final aBytes = await aSvc.downloadPdf(onProgress: (d, t, p) {});
          expect(aBytes, isNotNull);
          expect(aSvc.isDownloading, isFalse);
        },
        createHttpClient: (_) => _ServiceHttpOverrides(returnPdf: true).createHttpClient(null),
      );
    });
  });

  group('JamaatTimesService & MasjidPhotoService & DeveloperGistService HTTP', () {
    test('fetchFirestoreTimings, fetchAllRemote, and Firestore sync calls', () async {
      await HttpOverrides.runZoned(
        () async {
          await JamaatTimesService.instance.fetchFirestoreTimings();
          await MasjidPhotoService.instance.loadLocalCache();
          await MasjidPhotoService.instance.fetchAllRemote(force: true);

          final gist = DeveloperGistService.instance;
          await gist.syncHijriCalendarToFirestore({'1448-01': '2026-06-17'});
          await gist.syncAnnouncementsToFirestore({'active': false});
          await gist.syncUpdateConfigToFirestore({'latest_version': '1.6.3'});
        },
        createHttpClient: (_) => _ServiceHttpOverrides().createHttpClient(null),
      );
    });
  });

  group('AnnouncementService & UpdateService dialogs', () {
    testWidgets('checkForAnnouncement and manualCheckForUpdate execute safely', (tester) async {
      late BuildContext ctx;
      final settings = SettingsProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<SettingsProvider>.value(
          value: settings,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) {
                  ctx = c;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      );

      await HttpOverrides.runZoned(
        () async {
          unawaited(AnnouncementService.checkForAnnouncement(ctx));
          await tester.pump(const Duration(milliseconds: 300));
          Navigator.of(ctx, rootNavigator: true).maybePop();
          await tester.pump(const Duration(milliseconds: 200));

          unawaited(UpdateService.checkForUpdate(ctx));
          await tester.pump(const Duration(milliseconds: 300));
          Navigator.of(ctx, rootNavigator: true).maybePop();
          await tester.pump(const Duration(milliseconds: 200));

          unawaited(UpdateService.manualCheckForUpdate(ctx));
          await tester.pump(const Duration(seconds: 5));
          Navigator.of(ctx, rootNavigator: true).maybePop();
          await tester.pump(const Duration(milliseconds: 200));
        },
        createHttpClient: (_) => _ServiceHttpOverrides().createHttpClient(null),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
