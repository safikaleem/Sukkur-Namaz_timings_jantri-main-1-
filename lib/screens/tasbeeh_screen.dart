import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import '../providers/settings_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/dr_slogan_header.dart';
import '../widgets/tasbeeh_nature_scene.dart';

enum TasbeehThemeMode { defaultTheme, teal }

class TasbeehScreen extends StatefulWidget {
  final bool isActive;
  const TasbeehScreen({super.key, this.isActive = true});

  @override
  State<TasbeehScreen> createState() => _TasbeehScreenState();
}

class _TasbeehScreenState extends State<TasbeehScreen> with WidgetsBindingObserver {
  int _count = 0;
  bool _vibrateOn = false;
  bool _soundOn = false;
  bool _showColorSelector = false;
  bool _isNatureMode = false;
  int? _target;
  int _completedCycles = 0;
  bool? _localIsDark;
  DarkModeOption? _lastDarkModeOption;
  AudioPlayer? _audioPlayer;
  bool _audioInitialized = false;
  Future<void>? _audioInitFuture;
  DateTime _lastClickSoundTime = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _saveDebounce;
  bool _hasUnsavedState = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadVibrateSetting();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _flushCounterState();
    }
  }

  Future<void> _ensureAudioInitialized() async {
    if (_audioInitialized || !mounted) return;
    if (_audioInitFuture != null) return _audioInitFuture!;
    final future = _ensureAudioInitializedCore();
    _audioInitFuture = future;
    try {
      await future;
    } finally {
      if (_audioInitFuture == future) {
        _audioInitFuture = null;
      }
    }
  }

  Future<void> _ensureAudioInitializedCore() async {
    if (_audioInitialized || !mounted) return;
    AudioPlayer? player;
    try {
      player = AudioPlayer();
      await player.setPlayerMode(PlayerMode.lowLatency);
      await player.setSource(AssetSource('tasbeeh_click.wav'));
      if (!mounted) {
        await player.dispose();
        return;
      }
      _audioPlayer = player;
      _audioInitialized = true;
    } catch (_) {
      try {
        await player?.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushCounterState();
    _audioPlayer?.dispose();
    super.dispose();
  }

  Future<void> _loadVibrateSetting() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      // Sound and vibration start OFF by default every time the app/screen opens
      _vibrateOn = false;
      _soundOn = false;
      if (!_hasUnsavedState) {
        _count = prefs.getInt('tasbeeh_count') ?? 0;
        _completedCycles = prefs.getInt('tasbeeh_cycles') ?? 0;
        final savedTarget = prefs.getInt('tasbeeh_target') ?? -1;
        _target = savedTarget > 0 ? savedTarget : null;
      }
      _isNatureMode = prefs.getBool('tasbeeh_nature_mode') ?? false;
    });
  }

  void _saveCounterState() {
    _hasUnsavedState = true;
    _saveDebounce?.cancel();
    _saveDebounce = Timer(const Duration(milliseconds: 350), _flushCounterState);
  }

  Future<void> _flushCounterState() async {
    _saveDebounce?.cancel();
    _saveDebounce = null;
    if (!_hasUnsavedState) return;
    _hasUnsavedState = false;
    final count = _count;
    final cycles = _completedCycles;
    final target = _target ?? -1;
    final nature = _isNatureMode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('tasbeeh_count', count);
      await prefs.setInt('tasbeeh_cycles', cycles);
      await prefs.setInt('tasbeeh_target', target);
      await prefs.setBool('tasbeeh_nature_mode', nature);
    } catch (_) {}
  }

  Future<void> _triggerVibrate() async {
    if (!_vibrateOn) return;
    try {
      await HapticFeedback.selectionClick();
      await HapticFeedback.vibrate();
    } catch (_) {}
  }

  void _playSound() {
    if (!_soundOn) return;
    try {
      SystemSound.play(SystemSoundType.click);
      final now = DateTime.now();
      if (now.difference(_lastClickSoundTime).inMilliseconds > 60) {
        _lastClickSoundTime = now;
        final player = _audioPlayer;
        if (player != null) {
          player.seek(Duration.zero).then((_) => player.resume()).catchError((_) {});
        }
      }
    } catch (_) {}
  }

  void _toggleVibrate() {
    setState(() {
      _vibrateOn = !_vibrateOn;
    });
    _triggerVibrate();
  }

  void _toggleSound() {
    setState(() {
      _soundOn = !_soundOn;
    });
    if (_soundOn) {
      _ensureAudioInitialized();
    }
    _playSound();
  }

  void _increment() {
    _triggerVibrate();
    _playSound();
    setState(() {
      if (_target != null && _count >= _target!) {
        _count = 1;
      } else {
        if (_count < 99999) {
          _count++;
          if (_target != null && _count == _target) {
            _completedCycles++;
            _vibrateTargetReached();
          }
        } else {
          _count = 0;
        }
      }
    });
    _saveCounterState();
  }

  Future<void> _vibrateTargetReached() async {
    if (!_vibrateOn) return;
    for (int i = 0; i < 3; i++) {
      if (!_vibrateOn || !mounted) return;
      try {
        await HapticFeedback.vibrate();
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 150));
    }
  }

  void _decrement() {
    _triggerVibrate();
    _playSound();
    setState(() {
      if (_count > 0) {
        if (_target != null && _count == _target) {
          if (_completedCycles > 0) {
            _completedCycles--;
          }
        }
        _count--;
      }
    });
    _saveCounterState();
  }

  void _reset() {
    _triggerVibrate();
    _playSound();
    setState(() {
      _count = 0;
      _completedCycles = 0;
    });
    _saveCounterState();
  }

  _TasbeehStyle _getStyle(bool isDark, TasbeehThemeMode mode) {
    if (mode == TasbeehThemeMode.teal) {
      return const _TasbeehStyle(
        screenBg: Color(0xFF09292B),
        dialBg: Color(0xFF061E20),
        ringTrack: Color(0xFF0F3B3E),
        ringFill: Color(0xFFF5AD27),
        digitActive: Color(0xFFF5AD27),
        digitInactive: Color(0x1AF5AD27),
        badgeBg: Color(0xFFF5AD27),
        badgeText: Color(0xFF061E20),
        textColor: Colors.white,
        subTextColor: Colors.white70,
        pillBg: Color(0xFF061E20),
        pillBorder: Color(0xFF0F3B3E),
      );
    }

    // Default Theme (Adapts to app light / dark mode)
    return _TasbeehStyle(
      screenBg: isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF4F6F8),
      dialBg: isDark ? const Color(0xFF252632) : Colors.white,
      ringTrack: isDark ? const Color(0xFF323444) : const Color(0xFFE2E8F0),
      ringFill: AppTheme.accent,
      digitActive: isDark ? Colors.white : const Color(0xFF1A202C),
      digitInactive: isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.06),
      badgeBg: AppTheme.accent,
      badgeText: Colors.white,
      textColor: isDark ? Colors.white : const Color(0xFF1A202C),
      subTextColor: isDark ? Colors.white60 : const Color(0xFF718096),
      pillBg: isDark ? const Color(0xFF252632) : Colors.white,
      pillBorder: isDark ? const Color(0xFF323444) : const Color(0xFFE2E8F0),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isRtl = settings.isRtl;
    final globalBrightness = Theme.of(context).brightness;
    final currentOption = settings.darkModeOption;

    if (_lastDarkModeOption != null && _lastDarkModeOption != currentOption) {
      _localIsDark = null;
    }
    _lastDarkModeOption = currentOption;
    final isDark = _localIsDark ?? (globalBrightness == Brightness.dark);

    final themeIdx = settings.tasbeehThemeIndex.clamp(0, 1);
    final themeMode = TasbeehThemeMode.values[themeIdx];
    final style = _getStyle(isDark, themeMode);

    final screenH = MediaQuery.of(context).size.height;
    final scale = (screenH / 760.0).clamp(0.70, 1.15);

    double progress = 0.0;
    if (_target != null && _target! > 0) {
      progress = (_count / _target!).clamp(0.0, 1.0);
    } else {
      progress = (_count % 100) / 100.0;
    }

    final digitsStr = _count.toString();
    final showNature = _isNatureMode;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: style.screenBg,
      body: Stack(
        children: [
          if (showNature)
            Positioned.fill(
              child: TasbeehNatureScene(
                count: _count,
                target: _target,
                isDark: isDark || themeMode == TasbeehThemeMode.teal,
                isActive: widget.isActive,
                scale: scale,
                topOffset: topPad + 146 * scale,
                textColor: style.textColor,
                subTextColor: style.subTextColor,
                accentColor: style.ringFill,
              ),
            ),
          SafeArea(
            child: Stack(
              children: [
            // ── Hamburger Menu Button ──────────────────────────────────
            Positioned(
              top: 12 * scale,
              left: isRtl ? null : 16 * scale,
              right: isRtl ? 16 * scale : null,
              child: GestureDetector(
                onTap: () => Scaffold.of(context).openDrawer(),
                child: Container(
                  width: 36 * scale,
                  height: 36 * scale,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(8 * scale),
                  ),
                  child: Icon(
                    Icons.menu_rounded,
                    size: 22 * scale,
                    color: style.textColor,
                  ),
                ),
              ),
            ),

            // ── Top Header Title ──────────────────────────────────────
            Positioned(
              top: 12 * scale,
              left: 0,
              right: 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 40 * scale,
                    child: Center(
                      child: Text(
                        settings.translate('Tasbeeh', 'تسبیح', 'تسبیح', 'التسبيح'),
                        style: TextStyle(
                          fontSize: isRtl ? 26 * scale : 22 * scale,
                          fontWeight: FontWeight.bold,
                          color: style.textColor,
                          fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  DrSloganHeader(
                    textColor: style.textColor,
                    subColor: style.subTextColor,
                  ),
                ],
              ),
            ),

            // ── Center Dial Counter & Controls Layout ─────────────────
            Positioned.fill(
              top: 110 * scale,
              bottom: 84 * scale,
              child: Column(
                children: [
                  if (showNature) ...[
                    SizedBox(height: 126 * scale),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _increment,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ] else ...[
                    const Spacer(),

                    // Circular Progress Dial (Tappable strictly inside the circle)
                    ClipOval(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _increment,
                        child: SizedBox(
                          width: 260 * scale,
                          height: 260 * scale,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Dial Background & Ring Painter
                              CustomPaint(
                                size: Size(260 * scale, 260 * scale),
                                painter: _DialProgressPainter(
                                  progress: progress,
                                  dialBg: style.dialBg,
                                  ringTrack: style.ringTrack,
                                  ringFill: style.ringFill,
                                  badgeBg: style.badgeBg,
                                  badgeText: style.badgeText,
                                  hasTarget: _target != null,
                                ),
                              ),

                              // Center 7-Segment Digital Number Display (Always LTR English style)
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: digitsStr.split('').map((char) {
                                    final digitVal = int.tryParse(char) ?? 0;
                                    return Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 2.5 * scale),
                                      child: SevenSegmentDigit(
                                        digit: digitVal,
                                        activeColor: style.digitActive,
                                        inactiveColor: style.digitInactive,
                                        size: 68 * scale,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const Spacer(),
                  ],

                  // Target Selector Row (None | 33 | 100 | 500 | 1000)
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: 16 * scale),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildTargetPillOption(null, settings.translate('None', 'لا محدود', 'لامحدود', 'بلا'), scale, style),
                        SizedBox(width: 8 * scale),
                        _buildTargetPillOption(33, '33', scale, style),
                        SizedBox(width: 8 * scale),
                        _buildTargetPillOption(100, '100', scale, style),
                        SizedBox(width: 8 * scale),
                        _buildTargetPillOption(500, '500', scale, style),
                        SizedBox(width: 8 * scale),
                        _buildTargetPillOption(1000, '1000', scale, style),
                      ],
                    ),
                  ),

                  SizedBox(height: 10 * scale),

                  // Stats & Mode Row: Rounds (Left) | Simple/Nature (Center) | Count (Right)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14 * scale),
                    child: Row(
                      children: [
                        // Rounds Stat
                        Expanded(
                          child: Text(
                            '${settings.translate("Rounds", "تسبیح", "تسبيح", "الدورات")}: ${_translateNum(_completedCycles, settings)}',
                            textAlign: isRtl ? TextAlign.right : TextAlign.left,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13 * scale,
                              fontWeight: FontWeight.w600,
                              color: style.textColor,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                          ),
                        ),
                        SizedBox(width: 6 * scale),
                        // Separate Simple / Nature Mode Toggle Pill
                        Container(
                          padding: EdgeInsets.all(2.5 * scale),
                          decoration: BoxDecoration(
                            color: style.pillBg.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(18 * scale),
                            border: Border.all(color: style.pillBorder, width: 1.2),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildModePillOption(
                                label: settings.translate('Simple', 'سادہ', 'سادو', 'بسيط'),
                                isSelected: !_isNatureMode,
                                onTap: () {
                                  setState(() => _isNatureMode = false);
                                  _saveCounterState();
                                },
                                scale: scale,
                                style: style,
                              ),
                              SizedBox(width: 2 * scale),
                              _buildModePillOption(
                                label: settings.translate('Nature', 'قدرتی', 'قدرتي', 'طبيعة'),
                                isSelected: _isNatureMode,
                                onTap: () {
                                  setState(() {
                                    _isNatureMode = true;
                                    if (_target == null && _count == 0) {
                                      _target = 100;
                                    }
                                  });
                                  _saveCounterState();
                                },
                                scale: scale,
                                style: style,
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: 6 * scale),
                        // Count Stat
                        Expanded(
                          child: Text(
                            _target != null
                                ? '${settings.translate("Count", "شمار", "شمار", "العدد")}: ${_translateNum(_count, settings)} / ${_translateNum(_target!, settings)}'
                                : '${settings.translate("Count", "شمار", "شمار", "العدد")}: ${_translateNum(_count, settings)}',
                            textAlign: isRtl ? TextAlign.left : TextAlign.right,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13 * scale,
                              fontWeight: FontWeight.bold,
                              color: style.ringFill,
                              fontFamily: AppTheme.getFontForLanguage(context, settings.language),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  SizedBox(height: 6 * scale),
                ],
              ),
            ),

            // ── Color Theme Switcher Overlay ─────────────────────────
            if (_showColorSelector)
              Positioned(
                bottom: 85 * scale,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 10 * scale),
                    decoration: BoxDecoration(
                      color: style.pillBg,
                      borderRadius: BorderRadius.circular(25 * scale),
                      border: Border.all(color: style.pillBorder, width: 1.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 10 * scale,
                          offset: Offset(0, 4 * scale),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Option 0: Default App Theme
                        _buildColorCircleOption(
                          label: settings.translate('Default', 'ڈیفالٹ', 'ڊيفالٽ', 'افتراضي'),
                          color: isDark ? const Color(0xFF1E1E2E) : const Color(0xFFF4F6F8),
                          borderColor: AppTheme.accent,
                          isActive: themeMode == TasbeehThemeMode.defaultTheme,
                          onTap: () {
                            settings.setTasbeehThemeIndex(0);
                            setState(() => _showColorSelector = false);
                          },
                          scale: scale,
                          style: style,
                        ),
                        SizedBox(width: 16 * scale),
                        // Option 1: Dark Teal Theme
                        _buildColorCircleOption(
                          label: settings.translate('Teal', 'ٹیل', 'ٽيل', 'أزرق داكن'),
                          color: const Color(0xFF09292B),
                          borderColor: const Color(0xFFF5AD27),
                          isActive: themeMode == TasbeehThemeMode.teal,
                          onTap: () {
                            settings.setTasbeehThemeIndex(1);
                            setState(() => _showColorSelector = false);
                          },
                          scale: scale,
                          style: style,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // ── Bottom Control Pill Bar ───────────────────────────────
            Positioned(
              bottom: 20 * scale,
              left: 12 * scale,
              right: 12 * scale,
              child: Center(
                child: Container(
                  height: 52 * scale,
                  padding: EdgeInsets.symmetric(horizontal: 8 * scale),
                  decoration: BoxDecoration(
                    color: style.pillBg,
                    borderRadius: BorderRadius.circular(30 * scale),
                    border: Border.all(color: style.pillBorder, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 12 * scale,
                        offset: Offset(0, 4 * scale),
                      ),
                    ],
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Decrement Button (Position #1)
                        _buildPillActionIcon(
                          icon: Icons.remove_rounded,
                          onTap: _decrement,
                          style: style,
                          scale: scale,
                          tooltip: settings.translate('Minus', 'منہا', 'گهٽايو', 'طرح'),
                        ),

                        // Reset Button (Position #2)
                        _buildPillActionIcon(
                          icon: Icons.refresh_rounded,
                          onTap: _reset,
                          style: style,
                          scale: scale,
                          tooltip: settings.translate('Reset', 'ری سیٹ', 'ريسيٽ', 'إعادة تعيين'),
                        ),

                        // Theme Palette Button (Between Minus and Sound!)
                        _buildPillActionIcon(
                          icon: Icons.palette_outlined,
                          onTap: () {
                            setState(() {
                              _showColorSelector = !_showColorSelector;
                            });
                          },
                          style: style,
                          scale: scale,
                          isActive: _showColorSelector,
                          tooltip: settings.translate('Theme', 'تھیم', 'ٿيم', 'المظهر'),
                        ),

                        // Sound Animated Sliding Switch
                        _buildSlidingSwitch(
                          isActive: _soundOn,
                          activeIcon: Icons.volume_up_rounded,
                          inactiveIcon: Icons.volume_off_rounded,
                          onTap: _toggleSound,
                          style: style,
                          scale: scale,
                          isDarkTheme: isDark || themeMode == TasbeehThemeMode.teal,
                          tooltip: settings.translate('Sound', 'صدا', 'صدا', 'الصوت'),
                        ),

                        // Vibration Animated Sliding Switch
                        _buildSlidingSwitch(
                          isActive: _vibrateOn,
                          activeIcon: Icons.vibration_rounded,
                          inactiveIcon: Icons.vibration_outlined,
                          onTap: _toggleVibrate,
                          style: style,
                          scale: scale,
                          isDarkTheme: isDark || themeMode == TasbeehThemeMode.teal,
                          tooltip: settings.translate('Vibrate', 'وائبریشن', 'وائبريشن', 'اهتزاز'),
                        ),

                        // Dark/Light Mode Animated Sliding Switch (At the end)
                        _buildThemeSlidingToggle(
                          isDark: isDark,
                          onTap: () {
                            setState(() {
                              _localIsDark = !isDark;
                            });
                          },
                          style: style,
                          scale: scale,
                          isTealTheme: themeMode == TasbeehThemeMode.teal,
                          tooltip: settings.translate('Dark/Light Mode', 'ڈارک/لائٹ موڈ', 'ڊارڪ/لائيٽ موڊ', 'الوضع الداكن/الفاتح'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }

  Widget _buildModePillOption({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required double scale,
    required _TasbeehStyle style,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 4 * scale),
        decoration: BoxDecoration(
          color: isSelected ? style.ringFill : Colors.transparent,
          borderRadius: BorderRadius.circular(14 * scale),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10.5 * scale,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? style.badgeText : style.textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildSlidingSwitch({
    required bool isActive,
    required IconData activeIcon,
    required IconData inactiveIcon,
    required VoidCallback onTap,
    required _TasbeehStyle style,
    required double scale,
    required String tooltip,
    required bool isDarkTheme,
  }) {
    final width = 42.0 * scale;
    final height = 30.0 * scale;
    final thumbSize = 22.0 * scale;

    final trackBg = isDarkTheme
        ? (style.screenBg == const Color(0xFF09292B) ? const Color(0xFF041517) : const Color(0xFF14151F))
        : const Color(0xFFE2E8F0);

    final offThumbBg = isDarkTheme
        ? style.ringTrack
        : Colors.white;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: width,
            height: height,
            padding: EdgeInsets.all(3.0 * scale),
            decoration: BoxDecoration(
              color: trackBg,
              borderRadius: BorderRadius.circular(18 * scale),
              border: Border.all(
                color: isActive ? style.ringFill.withValues(alpha: 0.6) : style.ringTrack,
                width: 1.2,
              ),
            ),
            child: Stack(
              children: [
                // Background track icons (always fixed LTR order)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(left: 2.0 * scale),
                      child: Icon(
                        inactiveIcon,
                        size: 11 * scale,
                        color: !isActive ? Colors.transparent : style.textColor.withValues(alpha: 0.4),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(right: 2.0 * scale),
                      child: Icon(
                        activeIcon,
                        size: 11 * scale,
                        color: isActive ? Colors.transparent : style.textColor.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ),

                // Sliding Thumb Circle (OFF = Left / Inactive, ON = Right / Active)
                AnimatedAlign(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  alignment: isActive ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      color: isActive ? style.ringFill : offThumbBg,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (isActive ? style.ringFill : Colors.black).withValues(alpha: isActive ? 0.35 : 0.3),
                          blurRadius: 4 * scale,
                          spreadRadius: 1 * scale,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Icon(
                      isActive ? activeIcon : inactiveIcon,
                      size: 12 * scale,
                      color: isActive ? style.badgeText : style.textColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeSlidingToggle({
    required bool isDark,
    required VoidCallback onTap,
    required _TasbeehStyle style,
    required double scale,
    required String tooltip,
    bool isTealTheme = false,
  }) {
    final width = 42.0 * scale;
    final height = 30.0 * scale;
    final thumbSize = 22.0 * scale;

    final effectiveDark = isDark || isTealTheme;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Tooltip(
        message: tooltip,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: width,
            height: height,
            padding: EdgeInsets.all(3.0 * scale),
            decoration: BoxDecoration(
              color: effectiveDark
                  ? (isTealTheme ? const Color(0xFF041517) : const Color(0xFF14151F))
                  : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(18 * scale),
              border: Border.all(
                color: style.ringTrack,
                width: 1.2,
              ),
            ),
            child: Stack(
              children: [
                // Icons track (Sun on left, Moon on right)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(left: 2.0 * scale),
                      child: Icon(
                        Icons.wb_sunny_rounded,
                        size: 11 * scale,
                        color: isDark ? Colors.amber.withValues(alpha: 0.5) : Colors.transparent,
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(right: 2.0 * scale),
                      child: Icon(
                        Icons.nights_stay_rounded,
                        size: 11 * scale,
                        color: isDark ? Colors.transparent : Colors.indigo.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),

                // Sliding Thumb Circle
                AnimatedAlign(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  alignment: isDark ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: thumbSize,
                    height: thumbSize,
                    decoration: BoxDecoration(
                      color: isDark ? style.ringFill : Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (isDark ? style.ringFill : Colors.black).withValues(alpha: 0.3),
                          blurRadius: 4 * scale,
                          spreadRadius: 1 * scale,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Icon(
                      isDark ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                      size: 12 * scale,
                      color: isDark ? style.badgeText : const Color(0xFFE5A100),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPillActionIcon({
    required IconData icon,
    required VoidCallback onTap,
    required _TasbeehStyle style,
    required double scale,
    required String tooltip,
    bool isActive = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 40 * scale,
          height: 40 * scale,
          decoration: BoxDecoration(
            color: isActive ? style.ringFill : Colors.transparent,
            shape: BoxShape.circle,
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: style.ringFill.withValues(alpha: 0.4),
                      blurRadius: 8 * scale,
                      spreadRadius: 1 * scale,
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: 22 * scale,
            color: isActive ? style.badgeText : style.textColor.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }

  Widget _buildTargetPillOption(int? targetVal, String label, double scale, _TasbeehStyle style) {
    final isSelected = _target == targetVal;
    return GestureDetector(
      onTap: () {
        setState(() {
          _target = targetVal;
          _count = 0;
          _completedCycles = 0;
        });
        _saveCounterState();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: EdgeInsets.symmetric(horizontal: 16 * scale, vertical: 7 * scale),
        decoration: BoxDecoration(
          color: isSelected ? style.ringFill : style.ringTrack.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16 * scale),
          border: Border.all(
            color: isSelected ? style.ringFill : style.ringTrack,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5 * scale,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? style.badgeText : style.textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildColorCircleOption({
    required String label,
    required Color color,
    required Color borderColor,
    required bool isActive,
    required VoidCallback onTap,
    required double scale,
    required _TasbeehStyle style,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32 * scale,
            height: 32 * scale,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: isActive ? borderColor : Colors.grey,
                width: isActive ? 2.5 * scale : 1.0,
              ),
            ),
          ),
          SizedBox(height: 4 * scale),
          Text(
            label,
            style: TextStyle(
              fontSize: 10 * scale,
              fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              color: style.textColor,
            ),
          ),
        ],
      ),
    );
  }

  String _translateNum(int num, SettingsProvider settings) {
    final str = num.toString();
    if (!settings.isRtl) return str;
    const englishDigits = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const urduDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    var result = str;
    for (int i = 0; i < englishDigits.length; i++) {
      result = result.replaceAll(englishDigits[i], urduDigits[i]);
    }
    return result;
  }
}

/// Style data holder for Tasbeeh theme
class _TasbeehStyle {
  final Color screenBg;
  final Color dialBg;
  final Color ringTrack;
  final Color ringFill;
  final Color digitActive;
  final Color digitInactive;
  final Color badgeBg;
  final Color badgeText;
  final Color textColor;
  final Color subTextColor;
  final Color pillBg;
  final Color pillBorder;

  const _TasbeehStyle({
    required this.screenBg,
    required this.dialBg,
    required this.ringTrack,
    required this.ringFill,
    required this.digitActive,
    required this.digitInactive,
    required this.badgeBg,
    required this.badgeText,
    required this.textColor,
    required this.subTextColor,
    required this.pillBg,
    required this.pillBorder,
  });
}

/// Custom painter to draw circular dial background, progress ring, and percentage pill badge
class _DialProgressPainter extends CustomPainter {
  final double progress; // 0.0 to 1.0
  final Color dialBg;
  final Color ringTrack;
  final Color ringFill;
  final Color badgeBg;
  final Color badgeText;
  final bool hasTarget;

  _DialProgressPainter({
    required this.progress,
    required this.dialBg,
    required this.ringTrack,
    required this.ringFill,
    required this.badgeBg,
    required this.badgeText,
    required this.hasTarget,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 20.0;

    // Fill Dial Background
    final bgPaint = Paint()
      ..color = dialBg
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius, bgPaint);

    // Track Ring
    final trackPaint = Paint()
      ..color = ringTrack
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    canvas.drawCircle(center, radius, trackPaint);

    // Fill Progress Arc
    const startAngle = -math.pi / 2;
    final sweepAngle = progress * 2 * math.pi;

    if (sweepAngle > 0) {
      final fillPaint = Paint()
        ..color = ringFill
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4.5;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        fillPaint,
      );
    }

    // Percentage Pill Badge running along the progress tip
    final tipAngle = startAngle + sweepAngle;
    final tipX = center.dx + radius * math.cos(tipAngle);
    final tipY = center.dy + radius * math.sin(tipAngle);

    final badgeCenter = Offset(tipX, tipY);
    final badgePaint = Paint()
      ..color = badgeBg
      ..style = PaintingStyle.fill;

    canvas.drawCircle(badgeCenter, 13.5, badgePaint);

    // Text inside Badge (0%, 6%, 51%, 100%)
    final pctText = '${(progress * 100).toInt()}%';
    final textPainter = TextPainter(
      text: TextSpan(
        text: pctText,
        style: TextStyle(
          color: badgeText,
          fontSize: 9.5,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    textPainter.paint(
      canvas,
      Offset(
        badgeCenter.dx - textPainter.width / 2,
        badgeCenter.dy - textPainter.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _DialProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.dialBg != dialBg ||
        oldDelegate.ringFill != ringFill ||
        oldDelegate.hasTarget != hasTarget;
  }
}

/// 7-Segment Digital LCD Display Digit Widget
class SevenSegmentDigit extends StatelessWidget {
  final int digit;
  final Color activeColor;
  final Color inactiveColor;
  final double size;

  const SevenSegmentDigit({
    super.key,
    required this.digit,
    required this.activeColor,
    required this.inactiveColor,
    this.size = 60,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size * 0.52, size),
      painter: _SevenSegmentPainter(
        digit: digit,
        activeColor: activeColor,
        inactiveColor: inactiveColor,
      ),
    );
  }
}

class _SevenSegmentPainter extends CustomPainter {
  final int digit;
  final Color activeColor;
  final Color inactiveColor;

  _SevenSegmentPainter({
    required this.digit,
    required this.activeColor,
    required this.inactiveColor,
  });

  // 7 Segments boolean map for digits 0..9
  static const Map<int, List<bool>> _segments = {
    0: [true, true, true, true, true, true, false],
    1: [false, true, true, false, false, false, false],
    2: [true, true, false, true, true, false, true],
    3: [true, true, true, true, false, false, true],
    4: [false, true, true, false, false, true, true],
    5: [true, false, true, true, false, true, true],
    6: [true, false, true, true, true, true, true],
    7: [true, true, true, false, false, false, false],
    8: [true, true, true, true, true, true, true],
    9: [true, true, true, true, false, true, true],
  };

  @override
  void paint(Canvas canvas, Size size) {
    final active = _segments[digit] ?? _segments[0]!;
    final w = size.width;
    final h = size.height;
    final stroke = math.max(3.5, w * 0.16);
    final pad = stroke * 0.6;

    Paint segPaint(bool isOn) => Paint()
      ..color = isOn ? activeColor : inactiveColor
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;

    // Segment a (top horizontal)
    _drawHorizontalSegment(canvas, Offset(pad, pad), w - 2 * pad, stroke, segPaint(active[0]));
    // Segment b (top-right vertical)
    _drawVerticalSegment(canvas, Offset(w - pad, pad), h / 2 - pad, stroke, segPaint(active[1]));
    // Segment c (bottom-right vertical)
    _drawVerticalSegment(canvas, Offset(w - pad, h / 2), h / 2 - pad, stroke, segPaint(active[2]));
    // Segment d (bottom horizontal)
    _drawHorizontalSegment(canvas, Offset(pad, h - pad), w - 2 * pad, stroke, segPaint(active[3]));
    // Segment e (bottom-left vertical)
    _drawVerticalSegment(canvas, Offset(pad, h / 2), h / 2 - pad, stroke, segPaint(active[4]));
    // Segment f (top-left vertical)
    _drawVerticalSegment(canvas, Offset(pad, pad), h / 2 - pad, stroke, segPaint(active[5]));
    // Segment g (middle horizontal)
    _drawHorizontalSegment(canvas, Offset(pad, h / 2), w - 2 * pad, stroke, segPaint(active[6]));
  }

  void _drawHorizontalSegment(Canvas canvas, Offset start, double length, double thickness, Paint paint) {
    final path = Path()
      ..moveTo(start.dx + thickness / 2, start.dy)
      ..lineTo(start.dx + length - thickness / 2, start.dy)
      ..lineTo(start.dx + length, start.dy + thickness / 2)
      ..lineTo(start.dx + length - thickness / 2, start.dy + thickness)
      ..lineTo(start.dx + thickness / 2, start.dy + thickness)
      ..lineTo(start.dx, start.dy + thickness / 2)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _drawVerticalSegment(Canvas canvas, Offset start, double length, double thickness, Paint paint) {
    final path = Path()
      ..moveTo(start.dx, start.dy + thickness / 2)
      ..lineTo(start.dx + thickness / 2, start.dy)
      ..lineTo(start.dx + thickness, start.dy + thickness / 2)
      ..lineTo(start.dx + thickness, start.dy + length - thickness / 2)
      ..lineTo(start.dx + thickness / 2, start.dy + length)
      ..lineTo(start.dx, start.dy + length - thickness / 2)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _SevenSegmentPainter oldDelegate) {
    return oldDelegate.digit != digit ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor;
  }
}
