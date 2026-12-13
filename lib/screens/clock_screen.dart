import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../widgets/sukkur_header.dart';
import '../widgets/clock_date_display.dart';
import '../data/timings_data.dart';
import '../models/namaz_timing.dart';
import '../utils/app_theme.dart';
import '../utils/prayer_state.dart';
import '../widgets/analog_clock.dart';
import '../widgets/dr_slogan_footer.dart';
import '../widgets/dr_slogan_header.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/widget_service.dart';

class ClockScreen extends StatefulWidget {
  final bool isActive;
  const ClockScreen({super.key, this.isActive = true});

  @override
  State<ClockScreen> createState() => _ClockScreenState();
}

class _ClockScreenState extends State<ClockScreen> with WidgetsBindingObserver {
  DayTiming? _today;
  PrayerStateResult? _state;
  Timer? _ticker;
  DateTime _now = TimingsData.instance.nowForTimings();
  int _widgetTick = 0;
  String? _lastSettingsSig;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTimings();
    if (widget.isActive) {
      _startTicker();
    }
  }

  void _startTicker() {
    _ticker?.cancel();
    // Poll at 200ms to catch the second boundary promptly, but only rebuild
    // when the displayed second actually changes — repaints the clock face
    // once per second instead of 5x, with no visible difference.
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || !widget.isActive) return;
      final newNow = TimingsData.instance.nowForTimings();
      if (newNow.second == _now.second) return;
      setState(() {
        _now = newNow;
        _computeNextPrayer();
      });
      _widgetTick++;
      if (_widgetTick >= 60) {
        _widgetTick = 0;
        WidgetService.updateWidget(onlyIfActive: true);
      }
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void didUpdateWidget(covariant ClockScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _now = TimingsData.instance.nowForTimings();
      _computeNextPrayer();
      _startTicker();
    } else if (!widget.isActive && oldWidget.isActive) {
      _stopTicker();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.isActive && mounted) {
        setState(() {
          _now = TimingsData.instance.nowForTimings();
          _computeNextPrayer();
        });
        _startTicker();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _stopTicker();
    }
  }

  @override
  void dispose() {
    _stopTicker();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _loadTimings() {
    _today = TimingsData.instance.timingFor(TimingsData.instance.nowForTimings());
    _computeNextPrayer();
  }

  void _computeNextPrayer() {
    // The timings' own clock, not the device's: for a world city read on its
    // own time zone this is the city's current time, so the countdown lands on
    // the same moment the notification does.
    final now = TimingsData.instance.nowForTimings();
    _today = TimingsData.instance.timingFor(now);
    if (_today == null) {
      _state = null;
      return;
    }
    _state = computePrayerState(now, _today!);
  }

  String _formatCountdown(Duration d) {
    final ms = d.inMilliseconds;
    final seconds = ms <= 0 ? 0 : (ms / 1000).ceil();
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    if (h > 0) {
      return '- ${h.toString().padLeft(2, '0')} : ${m.toString().padLeft(2, '0')} : ${s.toString().padLeft(2, '0')}';
    }
    return '- ${m.toString().padLeft(2, '0')} : ${s.toString().padLeft(2, '0')}';
  }

  String _formatElapsed(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) {
      return '+ ${h.toString().padLeft(2, '0')} : ${m.toString().padLeft(2, '0')} : ${s.toString().padLeft(2, '0')}';
    }
    return '+ ${m.toString().padLeft(2, '0')} : ${s.toString().padLeft(2, '0')}';
  }

  DateTime? get _maghribTime {
    return _today?.allTimings
        .where((p) => p.name == 'Maghrib')
        .map((p) => p.toDateTime(date: _now))
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final settingsSig =
        '${settings.locationMode}_${settings.latitude}_${settings.longitude}_${settings.calculationMethod}_${settings.asrMethod}_${settings.worldAlertsFollowDevice}';
    if (_today == null || _lastSettingsSig != settingsSig) {
      _lastSettingsSig = settingsSig;
      _now = TimingsData.instance.nowForTimings();
      _computeNextPrayer();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSukkur = settings.locationMode == LocationMode.sukkur;
    // Clock accent follows the selected display theme (matches the style picker preview).
    final accent = AppTheme.accent;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: settings.getThemeDecoration(isDark),
        child: SafeArea(
          child: Column(
          children: [
            const SizedBox(height: 12),
            if (isSukkur)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Center(child: SukkurHeader()),
                    Align(
                      alignment: settings.isRtl
                          ? Alignment.topLeft
                          : Alignment.topRight,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.36,
                        ),
                        child: ClockDateDisplay(
                          now: _now,
                          maghribTime: _maghribTime,
                          settings: settings,
                          isDark: isDark,
                          isCompact: true,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              const Center(child: SukkurHeader()),
            const SizedBox(height: 8),
            if (isSukkur) const DrSloganHeader(),

            // ── Flexible middle — clock + prayer info ──────────────────
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const clockFactor = 0.52;
                  const clockCap = 260.0;
                  final clockSize = math
                      .min(constraints.maxWidth - 40, constraints.maxHeight * clockFactor)
                      .clamp(130.0, clockCap);

                  return Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      if (!isSukkur)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 4),
                          child: ClockDateDisplay(
                            now: _now,
                            maghribTime: _maghribTime,
                            settings: settings,
                            isDark: isDark,
                            isCompact: false,
                          ),
                        ),

                      // ── Analog clock ─────────────────────────────────
                      AnalogClockWidget(
                        now: _now,
                        isDark: isDark,
                        accentColor: accent,
                        size: clockSize,
                        style: settings.clockStyle,
                      ),

                      // ── Prayer info ───────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _state != null
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _state!.prayer
                                        .localizedName(settings.language),
                                    style: TextStyle(
                                      fontSize: settings.isRtl ? 28 : 24,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                      letterSpacing: 0.5,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_state!.prayer.displayTime} ${_state!.prayer.displayIsPm ? 'PM' : 'AM'}',
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _state!.isElapsed
                                        ? settings.translate(
                                            'Time elapsed',
                                            'گزرا وقت',
                                            'گذريل وقت',
                                            'الوقت المنقضي')
                                        : settings.translate(
                                            'Time remaining',
                                            'باقی وقت',
                                            'باقي وقت',
                                            'الوقت المتبقي'),
                                    style: TextStyle(
                                      fontSize: settings.isRtl ? 14 : 11,
                                      color: isDark
                                          ? Colors.white38
                                          : Colors.black38,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 0.5,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _state!.isElapsed
                                        ? _formatElapsed(_state!.duration)
                                        : _formatCountdown(_state!.duration),
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontSize: 26,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                      letterSpacing: 3,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              )
                            : Text(
                                settings.translate(
                                  'All prayers done for today',
                                  'آج کی نمازیں مکمل ہو گئیں',
                                  'اڄ جون نمازون مڪمل ٿي ويون',
                                ),
                                style: TextStyle(
                                  fontSize: 15,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black54,
                                ),
                                textAlign: TextAlign.center,
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),

            // ── Fixed footer ───────────────────────────────────────────
            const DrSloganFooter(),
          ],
        ),
      ),
     ),
    );
  }
}
