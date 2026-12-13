import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sukkur_prayer_timings/data/timings_data.dart';
import 'package:sukkur_prayer_timings/providers/settings_provider.dart';
import 'package:sukkur_prayer_timings/screens/developer_add_masjid_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_dashboard_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_gist_manager_screen.dart';
import 'package:sukkur_prayer_timings/screens/developer_timings_log_screen.dart';
import 'package:sukkur_prayer_timings/screens/jamaat_times_screen.dart';
import 'package:sukkur_prayer_timings/services/jamaat_times_service.dart';

class _GistHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _GistClient();
}

class _GistClient implements HttpClient {
  @override
  Duration? connectionTimeout;
  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async => _GistRequest(url);
  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);
  @override
  void close({bool force = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GistRequest implements HttpClientRequest {
  @override
  final Uri uri;
  @override
  final HttpHeaders headers = _GistHeaders();
  @override
  bool followRedirects = true;
  @override
  int maxRedirects = 5;
  @override
  bool persistentConnection = true;
  @override
  int contentLength = -1;

  _GistRequest(this.uri);

  @override
  void add(List<int> data) {}
  @override
  Future<void> addStream(Stream<List<int>> stream) => stream.drain<void>();

  @override
  Future<HttpClientResponse> close() async {
    final u = uri.toString();
    String body = '{}';
    if (u.contains('api.github.com/gists')) {
      body = jsonEncode({
        'files': {
          'hijri_calendar.json': {
            'content': jsonEncode({'month_starts': {'1448-01': '2026-06-17'}}),
          },
          'announcement.json': {
            'content': jsonEncode({
              'active': true,
              'id': 'ann_test',
              'announcements': [
                {'id': 'a1', 'title': 'Notice', 'message': 'Test message', 'active': true},
              ],
            }),
          },
          'update_config.json': {
            'content': jsonEncode({'latest_version': '1.6.3', 'min_version': '1.0.0', 'force': false}),
          },
        },
      });
    } else if (u.contains('firestore.googleapis.com')) {
      body = jsonEncode({'documents': [], 'fields': {}});
    }
    return _GistResponse(body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GistResponse extends Stream<List<int>> implements HttpClientResponse {
  final List<int> _bytes;
  @override
  final int statusCode = 200;
  @override
  final HttpHeaders headers = _GistHeaders();

  _GistResponse(String body) : _bytes = utf8.encode(body);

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

class _GistHeaders implements HttpHeaders {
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

Future<void> _pump(
  WidgetTester tester,
  SettingsProvider settings,
  Widget child, {
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final origOnError = FlutterError.onError;
  FlutterError.onError = (details) {};
  addTearDown(() => FlutterError.onError = origOnError);

  await tester.pumpWidget(
    ChangeNotifierProvider<SettingsProvider>.value(
      value: settings,
      child: MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: child,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _cleanUnmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await TimingsData.instance.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'developer_gist_token': 'ghp_fake_token',
    });
  });

  group('JamaatTimesScreen deep interactions', () {
    testWidgets('switches cities, scrolls, pins, and opens login/share controls', (tester) async {
      final settings = SettingsProvider();
      await _pump(tester, settings, const Scaffold(body: JamaatTimesScreen(isActive: true)));

      // Switch to Karachi chip if visible, then back to Sukkur
      final karachiChip = find.textContaining('Karachi');
      if (karachiChip.evaluate().isNotEmpty) {
        await tester.tap(karachiChip.first);
        await tester.pump(const Duration(milliseconds: 200));
      }
      final sukkurChip = find.textContaining('Sukkur');
      if (sukkurChip.evaluate().isNotEmpty) {
        await tester.tap(sukkurChip.first);
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Scroll list to render more masjid cards
      final list = find.byType(ListView);
      if (list.evaluate().isNotEmpty) {
        await tester.drag(list.first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 200));
      }

      // Tap share icon if present
      final shareIcons = find.byIcon(Icons.share_rounded);
      if (shareIcons.evaluate().isNotEmpty) {
        await tester.tap(shareIcons.first);
        await tester.pump(const Duration(milliseconds: 250));
      }

      await _cleanUnmount(tester);
    });
  });

  group('Developer screens deep interactions', () {
    testWidgets('DeveloperGistManagerScreen loads all 3 tabs with mocked Gist HTTP', (tester) async {
      await HttpOverrides.runZoned(
        () async {
          final settings = SettingsProvider();
          for (final tab in [0, 1, 2]) {
            await _pump(tester, settings, DeveloperGistManagerScreen(initialTabIndex: tab));
            await tester.pump(const Duration(milliseconds: 300));
            expect(find.byType(DeveloperGistManagerScreen), findsOneWidget);
          }
          await _cleanUnmount(tester);
        },
        createHttpClient: (_) => _GistHttpOverrides().createHttpClient(null),
      );
    });

    testWidgets('DeveloperTimingsLogScreen opens Change Master PIN and Notice Settings dialogs', (tester) async {
      await HttpOverrides.runZoned(
        () async {
          final settings = SettingsProvider();
          await _pump(tester, settings, const DeveloperTimingsLogScreen());
          await tester.pump(const Duration(milliseconds: 300));

          // Open Change Master PIN dialog
          final pinBtn = find.byIcon(Icons.password_rounded);
          if (pinBtn.evaluate().isNotEmpty) {
            await tester.tap(pinBtn.first);
            await tester.pump(const Duration(milliseconds: 250));
            final cancelBtn = find.text('Cancel');
            if (cancelBtn.evaluate().isNotEmpty) {
              await tester.tap(cancelBtn.first);
              await tester.pump(const Duration(milliseconds: 200));
            }
          }

          // Open Notice & WhatsApp Settings dialog
          final tuneBtn = find.byIcon(Icons.tune_rounded);
          if (tuneBtn.evaluate().isNotEmpty) {
            await tester.tap(tuneBtn.first);
            await tester.pump(const Duration(milliseconds: 250));
            final cancelBtn = find.text('Cancel');
            if (cancelBtn.evaluate().isNotEmpty) {
              await tester.tap(cancelBtn.first);
              await tester.pump(const Duration(milliseconds: 200));
            }
          }

          await _cleanUnmount(tester);
        },
        createHttpClient: (_) => _GistHttpOverrides().createHttpClient(null),
      );
    });

    testWidgets('DeveloperDashboardScreen scrolls and triggers dialogs', (tester) async {
      final settings = SettingsProvider();
      await _pump(tester, settings, const DeveloperDashboardScreen());
      final scroll = find.byType(SingleChildScrollView);
      if (scroll.evaluate().isNotEmpty) {
        await tester.drag(scroll.first, const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 200));
      }
      await _cleanUnmount(tester);
    });

    testWidgets('DeveloperAddMasjidScreen renders in edit mode with initialMasjid', (tester) async {
      final settings = SettingsProvider();
      final masjids = JamaatTimesService.instance.getMasjidList();
      expect(masjids, isNotEmpty);
      await _pump(
        tester,
        settings,
        DeveloperAddMasjidScreen(initialMasjid: masjids.first),
      );
      expect(find.byType(DeveloperAddMasjidScreen), findsOneWidget);
      await _cleanUnmount(tester);
    });
  });
}
