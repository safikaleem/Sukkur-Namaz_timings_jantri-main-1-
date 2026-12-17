import 'dart:async';

import 'package:device_frame/device_frame.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'data/timings_data.dart';
import 'providers/settings_provider.dart' show SettingsProvider, DarkModeOption;
import 'services/notification_health.dart';
import 'services/notification_service.dart';
import 'services/widget_service.dart';
import 'screens/notification_health_screen.dart';
import 'screens/today_screen.dart';
import 'screens/clock_screen.dart';
import 'screens/monthly_screen.dart';
import 'screens/reminders_screen.dart';
import 'screens/qibla_screen.dart';
import 'screens/tasbeeh_screen.dart';
import 'screens/jamaat_times_screen.dart';
import 'services/jamaat_times_service.dart';
import 'screens/quran_screen.dart';
import 'screens/munajat_screen.dart';
import 'screens/install_splash_screen.dart';
import 'widgets/translation_reader.dart' show purgeLegacySurahCache;
import 'widgets/tasbeeh_icon.dart';
import 'utils/app_theme.dart';
import 'widgets/settings_drawer.dart';
import 'widgets/widget_selection_sheet.dart';
import 'widgets/offline_assistant_sheet.dart';
import 'widgets/dr_slogan_footer.dart' show DrSloganFooter;
import 'package:workmanager/workmanager.dart';
import 'services/announcement_service.dart';
import 'services/shortcut_service.dart';
import 'services/app_activity_service.dart';
import 'services/update_service.dart';
import 'services/imam_notice_service.dart';
import 'services/developer_log_service.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      await TimingsData.instance.load();
      await NotificationService.instance.init(isBackgroundWorker: true);
      final settings = SettingsProvider();
      await settings.loadFromPrefs(awaitWorldCache: true);
      await JamaatTimesService.instance.loadLocalCache();
      try {
        await Future.wait<dynamic>([
          settings.syncHijriCalendar(),
          JamaatTimesService.instance.fetchRemoteGistTimings(),
        ]).timeout(const Duration(seconds: 12));
      } catch (_) {}
      if (settings.notificationsEnabled) {
        await NotificationService.instance.scheduleWeeklyNotificationsIfNeeded();
      } else if (settings.autoSilentEnabled || settings.customSilentEnabled) {
        await NotificationService.instance.scheduleAutoSilentOnly();
      }
      if (settings.jamaatRemindersEnabled) {
        await NotificationService.instance.scheduleJamaatReminders();
      }
      if (settings.liveCountdownEnabled) {
        await NotificationService.instance.updateLiveCountdownNotification();
      } else {
        await NotificationService.instance.cancelLiveCountdown();
      }
      await WidgetService.updateWidget();
      // Allow native MainApplication's SharedPreferences listener coroutine to
      // finish arming PrayerAlarmReceiver before WorkManager terminates the isolate.
      await Future.delayed(const Duration(milliseconds: 600));
    } catch (e, s) {
      debugPrint('WorkManager task failed: $e\n$s');
    }
    return Future.value(true);
  });
}

void main() {
  // runZonedGuarded + FlutterError.onError ensure that a failure during
  // startup (bad timezone id, malformed data, a plugin PlatformException)
  // never becomes a permanent white screen — each step is non-fatal and the
  // app still renders. WidgetsFlutterBinding must be initialised inside the
  // same zone as runApp(), so everything lives inside the guarded body.
  runZonedGuarded<Future<void>>(() async {
    WidgetsFlutterBinding.ensureInitialized();



    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      _reportError(details.exception, details.stack);
    };

    if (!kIsWeb) {
      SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarIconBrightness: Brightness.light,
      ));
    }

    final settings = SettingsProvider();

    // Load TimingsData first so _prefs is ready before SettingsProvider.loadFromPrefs()
    // queries TimingsData.instance.nowForTimings().
    DeveloperLogService.instance.info('Sukkur Salah initialized (v1.6.4)', tag: 'System');
    await TimingsData.instance.load().catchError((e, s) => _reportError(e, s));
    await settings.loadFromPrefs().catchError((e, s) => _reportError(e, s));
    runApp(
      ChangeNotifierProvider.value(
        value: settings,
        child: kIsWeb ? const _WebPhoneFrame() : const SukkurJantriApp(),
      ),
    );
  }, (Object error, StackTrace stack) {
    _reportError(error, stack);
  });
}

/// Central crash hook. Errors are logged in debug; wire a crash reporter
/// (Firebase Crashlytics / Sentry) here to capture them in production.
void _reportError(Object error, StackTrace? stack) {
  debugPrint('Uncaught error: $error\n$stack');
  final isLayoutWarning = error.toString().contains('RenderFlex overflowed') ||
      error.toString().contains('A RenderFlex overflowed');
  if (isLayoutWarning) {
    DeveloperLogService.instance.warn(
      error.toString(),
      tag: 'Layout',
      details: stack?.toString(),
    );
  } else {
    DeveloperLogService.instance.error(
      error.toString(),
      tag: 'Crash',
      details: stack?.toString(),
    );
  }
}

class _WebPhoneFrame extends StatelessWidget {
  const _WebPhoneFrame();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF121212),
        body: Center(
          child: DeviceFrame(
            device: Devices.ios.iPhone13,
            isFrameVisible: true,
            screen: const SukkurJantriApp(),
          ),
        ),
      ),
    );
  }
}

class SukkurJantriApp extends StatelessWidget {
  const SukkurJantriApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    final appFont = AppTheme.getFontForLanguage(context, settings.language);
    final accent = settings.displayThemeAccent();
    return MaterialApp(
      title: 'Sukkur Salah',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => Directionality(
        textDirection: settings.isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: child!,
      ),
      theme: AppTheme.light(
        fontFamily: appFont,
        seed: accent,
        scaffoldBg: settings.displayThemeBg(false),
      ),
      darkTheme: AppTheme.dark(
        fontFamily: appFont,
        seed: accent,
        scaffoldBg: settings.displayThemeBg(true),
      ),
      themeMode: settings.darkModeOption == DarkModeOption.on
          ? ThemeMode.dark
          : settings.darkModeOption == DarkModeOption.off
              ? ThemeMode.light
              : ThemeMode.system,
      home: settings.hasCompletedSetup ? const MainShell() : const InstallSplashScreen(),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}


class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static bool _workmanagerInitialized = false;
  int _currentIndex = 0;
  final Set<int> _visitedIndices = {0};
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  DateTime? _lastScheduled;
  DateTime? _lastSyncTime;
  NotificationHealth? _notifHealth;
  StreamSubscription<String>? _shortcutSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ShortcutService.instance.init();
    _shortcutSub = ShortcutService.instance.onShortcutTriggered.listen((action) {
      _navigateToShortcut(action);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initStartupServices();
    });
  }

  Future<void> _initStartupServices() async {
    if (kIsWeb) return;
    try {
      // Only check launch shortcut immediately so deep links feel instant.
      ShortcutService.instance.getInitialShortcut().then((action) {
        if (action != null && mounted) {
          _navigateToShortcut(action);
        }
      });

      // Defer notification init, local cache JSON decoding, network sync, widget,
      // shortcut & WorkManager init past initial frame draw so warm/cold starts on
      // ARM Cortex-A75 and 3-4 GB RAM devices render with zero main-thread contention.
      Future.delayed(const Duration(milliseconds: 1100), () async {
        if (!mounted) return;
        final sp = Provider.of<SettingsProvider>(context, listen: false);
        await Future.wait([
          NotificationService.instance.init().catchError((e, s) => _reportError(e, s)),
          JamaatTimesService.instance.loadLocalCache().catchError((e, s) => _reportError(e, s)),
          AnnouncementService.loadLocalCache().catchError((e, s) => _reportError(e, s)),
        ]);
        if (!mounted) return;
        sp.syncHijriCalendar();
        AppActivityService.recordAppOpen(
          currentCity: sp.currentCity,
          worldCityName: sp.cityName,
          restoreLocaleIdentifier: sp.localeIdentifier,
        );
        AnnouncementService.checkForAnnouncement(context);
        UpdateService.checkForUpdate(context);
        ImamNoticeService.checkAndShowImamNotice(
          context,
          onOpenEditor: () => _navigateToShortcut('jamaat'),
        );
        JamaatTimesService.instance.fetchRemoteGistTimings();

        if (sp.notificationsEnabled) {
          _lastScheduled = DateTime.now();
          NotificationService.instance.scheduleWeeklyNotificationsIfNeeded();
        } else {
          if (sp.autoSilentEnabled || sp.customSilentEnabled) {
            NotificationService.instance.scheduleAutoSilentOnly();
          }
          if (sp.jamaatRemindersEnabled) {
            NotificationService.instance.scheduleJamaatReminders();
          }
        }
        WidgetService.updateWidget();
        unawaited(ShortcutService.instance.syncDynamicShortcuts(sp.language));

        if (!_workmanagerInitialized) {
          _workmanagerInitialized = true;
          Workmanager().initialize(
            callbackDispatcher,
          );
          Workmanager().registerPeriodicTask(
            'prayer_notification_reschedule',
            'reschedule_weekly_notifications',
            frequency: const Duration(hours: 6),
            existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
            constraints: Constraints(
              networkType: NetworkType.notRequired,
              requiresBatteryNotLow: false,
              requiresCharging: false,
              requiresDeviceIdle: false,
              requiresStorageNotLow: false,
            ),
          );
        }
      });
      // Defer cache purge so Cold Start TTID is not delayed
      Future.delayed(const Duration(seconds: 5), () {
        if (!mounted) return;
        purgeLegacySurahCache()
            .catchError((Object e, StackTrace s) => _reportError(e, s));
      });
    } catch (e, s) {
      _reportError(e, s);
    } finally {
      if (mounted) {
        Future.delayed(const Duration(milliseconds: 1400), () {
          if (mounted) _refreshNotificationHealth();
        });
      }
    }
  }

  /// Re-reads whether the OS will actually deliver prayer alerts on time.
  ///
  /// Checked on every launch and every resume, not just at onboarding: the
  /// notification permission, the exact-alarm permission and the battery
  /// exemption are all routinely revoked afterwards - by an OS upgrade, or by
  /// an OEM battery manager resetting itself on update. The app used to absorb
  /// that silently and simply start arriving late, which is indistinguishable
  /// from working until someone misses a prayer.
  Future<void> _refreshNotificationHealth() async {
    if (kIsWeb) return;
    final health = await NotificationHealth.check();
    if (!mounted) return;
    if (_notifHealth != health) {
      setState(() => _notifHealth = health);
    }
  }

  @override
  void dispose() {
    _shortcutSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _navigateToShortcut(String action) {
    int? targetIndex;
    switch (action) {
      case 'qibla':
        targetIndex = 7;
        break;
      case 'quran':
        targetIndex = 4;
        break;
      case 'tasbeeh':
        targetIndex = 6;
        break;
      case 'munajat':
        targetIndex = 5;
        break;
      case 'jamaat':
        if (mounted && Provider.of<SettingsProvider>(context, listen: false).hasJamaatModule) {
          targetIndex = 8;
        }
        break;
      case 'jamaat_picker':
        if (mounted && Provider.of<SettingsProvider>(context, listen: false).hasJamaatModule) {
          targetIndex = 8;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final sp = Provider.of<SettingsProvider>(context, listen: false);
            if (sp.hasJamaatModule) {
              WidgetSelectionSheet.showDirectMasjidPicker(context, sp);
            }
          });
        }
        break;
      case 'today':
        targetIndex = 1;
        break;
    }
    if (targetIndex != null && mounted) {
      setState(() {
        _visitedIndices.add(targetIndex!);
        _currentIndex = targetIndex;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The notification schedule is only ever rebuilt from main(), a settings
    // change, or the background job. Rescheduling on resume keeps azan and
    // reminders firing for users who leave the app open for a long stretch
    // without changing anything. No new dependencies; safe no-op on web.
    //
    // Reschedule on resume if the calendar date changed or >= 12 hours have passed,
    // ensuring upcoming prayer alarms are always fresh even if WorkManager was delayed by OEM battery managers.
    if (state == AppLifecycleState.resumed && !kIsWeb) {
      // Defer all non-visual resume work past the resumed frame draw so warm start
      // TTID stays fast on Cortex-A75 and 3-4 GB RAM devices.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Future.delayed(const Duration(milliseconds: 1000), () {
          if (!mounted) return;
          NotificationService.instance.dismissDeliveredNotifications();
          final now = DateTime.now();
          final lastSched = _lastScheduled;
          if (lastSched == null ||
              now.day != lastSched.day ||
              now.difference(lastSched).inHours >= 6) {
            _lastScheduled = now;
            NotificationService.instance.scheduleWeeklyNotificationsIfNeeded();
          }
          _refreshNotificationHealth();

          // Cooldown-gated: refresh remote Firestore/Gist sync & update/announcement
          // popups if at least 2 minutes passed, ensuring near-instant delivery on
          // resume while avoiding duplicate bursts on rapid app switching.
          final lastSync = _lastSyncTime;
          if (lastSync == null || now.difference(lastSync).inMinutes >= 2) {
            _lastSyncTime = now;
            try {
              final settings = Provider.of<SettingsProvider>(context, listen: false);
              settings.syncHijriCalendar();
              JamaatTimesService.instance.fetchRemoteGistTimings();
              AnnouncementService.checkForAnnouncement(context);
              UpdateService.checkForUpdate(context);
              ImamNoticeService.checkAndShowImamNotice(
                context,
                onOpenEditor: () => _navigateToShortcut('jamaat'),
              );
            } catch (e, s) {
              _reportError(e, s);
            }
          }
        });
      });
    }
  }

  void _openDrawer(bool isRtl) {
    _scaffoldKey.currentState?.openDrawer();
  }

  /// In-memory custom drag offsets per screen index (resets to defaults on app restart).
  final Map<int, Offset> _tabCustomOffsets = {};

  final GlobalKey _askAiKey = GlobalKey();
  final GlobalKey _askAiStackKey = GlobalKey();

  /// Default anchor for the Ask AI button per tab, measured from the
  /// user's marked screenshots. Anchored to the edge (right in LTR, left in
  /// RTL) and to either the top or the bottom of the body, so the button's
  /// own width never matters.
  ({double edge, double? top, double? bottom}) _askAiDefaultFor(
    int tabIndex,
    bool hasWarningBar,
    double footerHeight,
  ) {
    final double warning = hasWarningBar ? 42.0 : 0.0;
    // Real footer height (measured), with a sensible fallback before the first
    // measurement. The gap above the footer line is the same in every language.
    final double footer = footerHeight > 0 ? footerHeight : 52.0;
    const double gapAboveFooter = 10.0;
    switch (tabIndex) {
      case 1: // Today: top, level with the title, opposite the hamburger
        return (edge: 20.0, top: 14.0, bottom: null);
      case 6: // Tasbeeh: top, level with the title, opposite the hamburger
        return (edge: 18.0, top: 14.0, bottom: null);
      case 0: // Times: just above the footer note
      case 2: // Monthly: just above the footer note
      case 3: // Reminders: just above the footer note
        return (edge: 14.0, top: null, bottom: footer + gapAboveFooter + warning);
      case 4: // Quran
      case 5: // Books
      case 7: // Qibla
      case 8: // Jama'at
      default: // just above the bottom navigation bar
        return (edge: 14.0, top: null, bottom: 14.0 + warning);
    }
  }


  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();
    final isRtl = settings.isRtl;
    final screens = [
      ClockScreen(isActive: _currentIndex == 0), // 0 - Clock (1)
      TodayScreen(isActive: _currentIndex == 1), // 1 - Today (2)
      const MonthlyScreen(),    // 2 - Monthly (3)
      const RemindersScreen(),  // 3 - Reminders (4)
      const QuranScreen(),      // 4 - Quran (5)
      const MunajatScreen(),    // 5 - Munajat (6)
      TasbeehScreen(isActive: _currentIndex == 6), // 6 - Tasbeeh (7)
      // Qibla requests location + runs the compass only while it's the active
      // tab, so a fresh install doesn't prompt for location at launch.
      QiblaScreen(isActive: _currentIndex == 7), // 7 - Qibla (8)
      // Hidayat belongs to the Jantri, so it follows the timings actually in
      // use rather than the radio button.
      if (settings.hasJamaatModule)
        JamaatTimesScreen(isActive: _currentIndex == 8), // 8 - Jama'at Times (9)
    ];

    int safeIndex = _currentIndex;
    if (safeIndex >= screens.length) {
      safeIndex = screens.length - 1;
    }
    _visitedIndices.add(safeIndex);

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: settings.displayThemeBg(isDark),
      drawer: SettingsDrawer(
        // The side bar is the only way into the Jantri, so it has to do the
        // full switch: setLocationMode alone leaves the last world month in
        // world_timings_cache and the home-screen widget goes on serving that
        // city. The city itself stays on file for the World screen to offer
        // back.
        onTapSukkur: () {
          Navigator.pop(context);
          settings.useSukkurJantri();
          setState(() {
            _visitedIndices.add(0);
            _currentIndex = 0;
          });
        },
        onTapKarachi: () async {
          Navigator.pop(context);
          await settings.useKarachiCity();
          if (!mounted) return;
          setState(() {
            _visitedIndices.add(0);
            _currentIndex = 0;
          });
        },
        // Picking a world city lands on that city's timings, same as Sukkur.
        onWorldCitySelected: () {
          if (mounted) {
            setState(() {
              _visitedIndices.add(0);
              _currentIndex = 0;
            });
          }
        },
      ),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final hasWarningBar = settings.notificationsEnabled &&
                _notifHealth != null &&
                !_notifHealth!.isHealthy;
            final customOffset = _tabCustomOffsets[safeIndex];

            return Stack(
              key: _askAiStackKey,
              children: [
                // All screens (lazy-instantiated: unvisited tabs use SizedBox.shrink to save memory)
                IndexedStack(
                  index: safeIndex,
                  children: List.generate(screens.length, (index) {
                    return _visitedIndices.contains(index)
                        ? screens[index]
                        : const SizedBox.shrink();
                  }),
                ),

                // Persistent hamburger overlay on screens that don't have one
                if (screens[safeIndex] is! TasbeehScreen && screens[safeIndex] is! MunajatScreen)
                  Positioned(
                    top: 12,
                    left: isRtl ? null : 16,
                    right: isRtl ? 16 : null,
                    child: GestureDetector(
                      onTap: () => _openDrawer(isRtl),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : Colors.black.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.menu_rounded,
                              size: 22,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          ValueListenableBuilder<bool>(
                            valueListenable:
                                UpdateService.hasPendingUpdateNotifier,
                            builder: (context, hasUpdate, _) {
                              if (!hasUpdate) return const SizedBox.shrink();
                              return Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE53935),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF1E1E2E)
                                          : Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),

                // Floating & Movable Ask AI Button (screen-specific default, draggable by user)
                ValueListenableBuilder<double>(
                  valueListenable: DrSloganFooter.heightNotifier,
                  builder: (context, footerHeight, _) {
                    final askAiDefault = _askAiDefaultFor(
                      safeIndex,
                      hasWarningBar,
                      footerHeight,
                    );
                    return Positioned(
                  left: customOffset != null
                      ? customOffset.dx
                      : (isRtl ? askAiDefault.edge : null),
                  right: customOffset == null && !isRtl ? askAiDefault.edge : null,
                  top: customOffset != null ? customOffset.dy : askAiDefault.top,
                  bottom: customOffset == null ? askAiDefault.bottom : null,
                  child: GestureDetector(
                    key: _askAiKey,
                    onPanUpdate: (details) {
                      final box = _askAiKey.currentContext?.findRenderObject() as RenderBox?;
                      final stackBox = _askAiStackKey.currentContext?.findRenderObject() as RenderBox?;
                      final size = box?.size ?? const Size(98, 40);
                      Offset current;
                      if (customOffset != null) {
                        current = customOffset;
                      } else if (box != null && stackBox != null) {
                        current = stackBox.globalToLocal(box.localToGlobal(Offset.zero));
                      } else {
                        return;
                      }
                      setState(() {
                        final newX = (current.dx + details.delta.dx).clamp(
                          8.0,
                          (constraints.maxWidth - size.width - 8.0).clamp(8.0, double.infinity),
                        );
                        final newY = (current.dy + details.delta.dy).clamp(
                          8.0,
                          (constraints.maxHeight - size.height - 8.0).clamp(8.0, double.infinity),
                        );
                        _tabCustomOffsets[safeIndex] = Offset(newX, newY);
                      });
                    },
                    onTap: () {
                      OfflineAssistantSheet.show(
                        context,
                        onSelectTab: (idx) {
                          setState(() {
                            _visitedIndices.add(idx);
                            _currentIndex = idx;
                          });
                        },
                        onOpenDrawer: () => _openDrawer(isRtl),
                      );
                    },
                    child: Material(
                      elevation: 5,
                      shadowColor: Colors.black45,
                      borderRadius: BorderRadius.circular(24),
                      color: settings.displayThemeAccent(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.auto_awesome,
                              size: 18,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              switch (settings.language) {
                                'urdu' => 'سوال پوچھیں',
                                'sindhi' => 'سوال پڇو',
                                'arabic' => 'اسأل الذكاء',
                                'hindi' => 'सवाल पूछें',
                                'bengali' => 'প্রশ্ন করুন',
                                'turkish' => 'Soru Sor',
                                'indonesian' => 'Tanya AI',
                                'french' => 'Demander',
                                'persian' => 'پرسش از هوش مصنوعی',
                                _ => 'Ask AI',
                              },
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                    );
                  },
                ),

                // Sits at the foot of the body rather than the top, where the
                // hamburger already lives. Shown only while something is actually
                // wrong, so it disappears by itself once the user fixes it.
                if (settings.notificationsEnabled &&
                    _notifHealth != null &&
                    !_notifHealth!.isHealthy)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _NotificationWarningBar(
                      health: _notifHealth!,
                      settings: settings,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const NotificationHealthScreen(),
                          ),
                        );
                        _refreshNotificationHealth();
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      bottomNavigationBar: _SukkurNavBar(
        currentIndex: safeIndex,
        onTap: (i) => setState(() {
          _visitedIndices.add(i);
          _currentIndex = i;
        }),
      ),
    );
  }
}

/// A slim, tappable strip saying prayer alerts will not arrive properly.
///
/// Deliberately not dismissible: the condition it reports is not cosmetic, and
/// it removes itself the moment the underlying permission is granted.
class _NotificationWarningBar extends StatelessWidget {
  final NotificationHealth health;
  final SettingsProvider settings;
  final VoidCallback onTap;

  const _NotificationWarningBar({
    required this.health,
    required this.settings,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // Silenced is a stronger claim than late, and warrants a stronger colour.
    final Color background =
        health.isSilenced ? const Color(0xFFB3261E) : const Color(0xFFB26A00);
    final String message = health.isSilenced
        ? settings.translate(
            'Prayer alerts are off. Tap to fix',
            'نماز کی اطلاعات بند ہیں۔ ٹھیک کرنے کے لیے دبائیں',
            'نماز جون اطلاعون بند آهن. درست ڪرڻ لاءِ دٻايو',
            'تنبيهات الصلاة متوقفة. اضغط للإصلاح',
          )
        : settings.translate(
            'Prayer alerts may be late. Tap to fix',
            'نماز کی اطلاعات دیر سے آ سکتی ہیں۔ ٹھیک کرنے کے لیے دبائیں',
            'نماز جون اطلاعون دير سان اچي سگهن ٿيون. درست ڪرڻ لاءِ دٻايو',
            'قد تتأخر تنبيهات الصلاة. اضغط للإصلاح',
          );

    return Material(
      color: background,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SukkurNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _SukkurNavBar({required this.currentIndex, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final settings = context.watch<SettingsProvider>();
    final isRtl = settings.isRtl;

    final items = [
      _NavItem(icon: Icons.access_time_rounded,           label: settings.translate('Times', 'اوقات', 'وقت', 'الأوقات')),       // 0
      _NavItem(icon: Icons.today_rounded,                 label: settings.translate('Today', 'آج', 'اڄ', 'اليوم')),           // 1
      _NavItem(icon: Icons.view_list_rounded,             label: settings.translate('Monthly', 'ماہانہ', 'مهينو', 'شهري')),    // 2
      _NavItem(icon: Icons.notifications_active_rounded,  label: settings.translate('Reminders', 'اطلاعات', 'اطلاعون', 'تنبيهات')), // 3
      _NavItem(icon: Icons.menu_book,                     label: settings.translate('Quran', 'قرآن', 'قرآن', 'القرآن')),         // 4
      _NavItem(icon: Icons.auto_stories_outlined,         label: settings.translate('Books', 'کتب', 'ڪتاب', 'الكتب')),   // 5
      _NavItem(
        customIconBuilder: (color) => TasbeehBeadIcon(color: color, size: 23),
        label: settings.translate('Tasbeeh', 'تسبیح', 'تسبیح', 'التسبيح'),
      ), // 6
      _NavItem(icon: Icons.explore_rounded,               label: settings.translate('Qibla', 'قبلہ', 'قبلو', 'القبلة')),        // 7
      if (settings.hasJamaatModule)
        _NavItem(icon: Icons.mosque_rounded,               label: settings.translate('Jama\'at', 'جماعت', 'جماعت', 'الجماعة')),     // 8
    ];

    return Container(
      decoration: BoxDecoration(
        color: settings.displayThemeNavBar(isDark),
        border: Border(
          top: BorderSide(color: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black12, width: 0.5),
        ),
        boxShadow: isDark ? null : [
          BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -2))
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          child: Row(
            children: items.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              final isSelected = i == currentIndex;
              final isBookIcon = item.icon == Icons.menu_book || item.icon == Icons.menu_book_rounded;
              final itemColor = isSelected
                  ? (isBookIcon
                      ? const Color(0xFFD4A574)
                      : settings.displayThemeAccent())
                  : (isDark ? Colors.white38 : Colors.black45);

              return Expanded(
                child: InkWell(
                  onTap: () => onTap(i),
                  borderRadius: BorderRadius.circular(8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      item.customIconBuilder != null
                          ? item.customIconBuilder!(itemColor)
                          : Icon(
                              item.icon,
                              size: isBookIcon ? 22 : 24,
                              color: itemColor,
                            ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.0),
                          child: Text(
                            item.label,
                            style: TextStyle(
                              fontSize: isRtl ? 12 : 10,
                              color: isSelected
                                  ? (isBookIcon
                                      ? const Color(0xFFD4A574)
                                      : settings.displayThemeAccent())
                                  : (isDark ? Colors.white : Colors.black),
                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _NavItem {
  final IconData? icon;
  final Widget Function(Color color)? customIconBuilder;
  final String label;
  const _NavItem({this.icon, this.customIconBuilder, required this.label});
}
