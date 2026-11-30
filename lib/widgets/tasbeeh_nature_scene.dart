import 'dart:math' as math;
import 'package:flutter/material.dart';

class _DropAnimation {
  final int startMs;
  _DropAnimation(this.startMs);
}

class _ButterflySeed {
  final double baseX;
  final double baseY;
  final double phase;
  final double speed;
  final Color color;
  final double threshold;

  const _ButterflySeed({
    required this.baseX,
    required this.baseY,
    required this.phase,
    required this.speed,
    required this.color,
    required this.threshold,
  });
}

class _FlowerSeed {
  final double x;
  final double y;
  final Color color;
  final double threshold;
  final double size;

  const _FlowerSeed({
    required this.x,
    required this.y,
    required this.color,
    required this.threshold,
    required this.size,
  });
}

class _GrassSeed {
  final double x;
  final double y;
  final double threshold;
  final double height;

  const _GrassSeed({
    required this.x,
    required this.y,
    required this.threshold,
    required this.height,
  });
}

/// Progressive nature-transformation Tasbeeh scene for 33, 100, 500, and 1000 targets.
/// Transitions smoothly from arid desert -> rain -> rivers -> gardens -> blessings
/// without audio or dhikr text/translation.
class TasbeehNatureScene extends StatefulWidget {
  final int count;
  final int? target;
  final bool isDark;
  final bool isActive;
  final double scale;
  final double topOffset;
  final Color textColor;
  final Color subTextColor;
  final Color accentColor;

  const TasbeehNatureScene({
    super.key,
    required this.count,
    required this.target,
    required this.isDark,
    this.isActive = true,
    required this.scale,
    this.topOffset = 136,
    required this.textColor,
    required this.subTextColor,
    required this.accentColor,
  });

  @override
  State<TasbeehNatureScene> createState() => _TasbeehNatureSceneState();
}

class _TasbeehNatureSceneState extends State<TasbeehNatureScene>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _ticker;
  final List<_DropAnimation> _drops = [];
  int _lastCount = 0;

  static final List<_ButterflySeed> _butterflies = [
    const _ButterflySeed(baseX: 0.22, baseY: 0.62, phase: 0.0, speed: 1.1, color: Color(0xFFFF8A3D), threshold: 0.60),
    const _ButterflySeed(baseX: 0.76, baseY: 0.58, phase: 1.7, speed: 1.3, color: Color(0xFFFFD54F), threshold: 0.63),
    const _ButterflySeed(baseX: 0.35, baseY: 0.72, phase: 2.9, speed: 0.9, color: Color(0xFFFF7EB6), threshold: 0.68),
    const _ButterflySeed(baseX: 0.64, baseY: 0.68, phase: 4.1, speed: 1.2, color: Color(0xFF81D4FA), threshold: 0.72),
    const _ButterflySeed(baseX: 0.16, baseY: 0.76, phase: 5.0, speed: 1.0, color: Color(0xFFFFB74D), threshold: 0.76),
    const _ButterflySeed(baseX: 0.84, baseY: 0.74, phase: 0.8, speed: 1.4, color: Color(0xFFF48FB1), threshold: 0.80),
    const _ButterflySeed(baseX: 0.48, baseY: 0.56, phase: 3.4, speed: 1.1, color: Color(0xFFFFF176), threshold: 0.84),
    const _ButterflySeed(baseX: 0.28, baseY: 0.82, phase: 2.2, speed: 1.25, color: Color(0xFFFF7043), threshold: 0.88),
    const _ButterflySeed(baseX: 0.72, baseY: 0.83, phase: 4.8, speed: 1.05, color: Color(0xFFCE93D8), threshold: 0.92),
    const _ButterflySeed(baseX: 0.54, baseY: 0.79, phase: 1.2, speed: 1.35, color: Color(0xFFFFCA28), threshold: 0.95),
  ];

  static final List<_FlowerSeed> _flowers = _generateFlowers();
  static final List<_GrassSeed> _grasses = _generateGrasses();

  static List<_FlowerSeed> _generateFlowers() {
    final rng = math.Random(42);
    const colors = [
      Color(0xFFFFFFFF),
      Color(0xFFFFE066),
      Color(0xFFFF9EBB),
      Color(0xFFFFB5A7),
      Color(0xFFBDE0FE),
    ];
    final list = <_FlowerSeed>[];
    for (int i = 0; i < 42; i++) {
      final x = 0.05 + rng.nextDouble() * 0.90;
      final y = 0.60 + rng.nextDouble() * 0.36;
      // Avoid placing flowers directly inside the center pond
      final dx = (x - 0.50) / 0.21;
      final dy = (y - 0.71) / 0.09;
      if (dx * dx + dy * dy < 1.15) continue;
      list.add(_FlowerSeed(
        x: x,
        y: y,
        color: colors[i % colors.length],
        threshold: 0.48 + (i / 42.0) * 0.48,
        size: 2.6 + rng.nextDouble() * 2.2,
      ));
    }
    return list;
  }

  static List<_GrassSeed> _generateGrasses() {
    final rng = math.Random(99);
    final list = <_GrassSeed>[];
    for (int i = 0; i < 45; i++) {
      final x = 0.04 + rng.nextDouble() * 0.92;
      final y = 0.58 + rng.nextDouble() * 0.38;
      final dx = (x - 0.50) / 0.21;
      final dy = (y - 0.71) / 0.09;
      if (dx * dx + dy * dy < 1.1) continue;
      list.add(_GrassSeed(
        x: x,
        y: y,
        threshold: 0.24 + (i / 45.0) * 0.45,
        height: 6.0 + rng.nextDouble() * 6.0,
      ));
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastCount = widget.count;
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    if (widget.isActive) {
      _ticker.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant TasbeehNatureScene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        if (!_ticker.isAnimating) _ticker.repeat();
      } else {
        if (_ticker.isAnimating) _ticker.stop();
      }
    }
    if (widget.count > _lastCount) {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      _drops.add(_DropAnimation(nowMs));
      // Prune finished drop/ripple animations (> 1.4s old)
      _drops.removeWhere((d) => nowMs - d.startMs > 1400);
    }
    _lastCount = widget.count;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (widget.isActive && !_ticker.isAnimating) {
        _ticker.repeat();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_ticker.isAnimating) {
        _ticker.stop();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUnlimited = widget.target == null || widget.target! <= 0;
    final effectiveTarget = isUnlimited ? 500 : widget.target!;
    final cycleCount = isUnlimited
        ? (widget.count == 0
            ? 0
            : (widget.count % effectiveTarget == 0
                ? effectiveTarget
                : widget.count % effectiveTarget))
        : widget.count;
    final progress = (cycleCount / effectiveTarget).clamp(0.0, 1.0);
    final scale = widget.scale;

    final m1 = (effectiveTarget * 0.25).round();
    final m2 = (effectiveTarget * 0.50).round();
    final m3 = (effectiveTarget * 0.75).round();
    final m4 = effectiveTarget;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: progress),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, animProgress, _) {
          return AnimatedBuilder(
            animation: _ticker,
            builder: (context, _) {
              final nowMs = DateTime.now().millisecondsSinceEpoch;
              return Stack(
                children: [
                  // Full-Screen Nature Scene Canvas
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _NatureScenePainter(
                        progress: animProgress,
                        isDark: widget.isDark,
                        nowMs: nowMs,
                        drops: _drops,
                        butterflies: _butterflies,
                        flowers: _flowers,
                        grasses: _grasses,
                      ),
                    ),
                  ),

                  // Counter & 4-Stage Milestone Progress Bar (safely below header)
                  Positioned(
                    top: widget.topOffset,
                    left: 24 * scale,
                    right: 24 * scale,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Rolling Count / Target Display
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 180),
                                transitionBuilder: (child, anim) {
                                  return SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, 0.35),
                                      end: Offset.zero,
                                    ).animate(anim),
                                    child: FadeTransition(
                                      opacity: anim,
                                      child: child,
                                    ),
                                  );
                                },
                                child: Text(
                                  '${widget.count}',
                                  key: ValueKey<int>(widget.count),
                                  style: TextStyle(
                                    fontSize: 42 * scale,
                                    fontWeight: FontWeight.w500,
                                    height: 1.0,
                                    color: widget.isDark
                                        ? Colors.white.withValues(alpha: 0.94)
                                        : const Color(0xFF2B2520),
                                  ),
                                ),
                              ),
                              if (!isUnlimited) ...[
                                SizedBox(width: 4 * scale),
                                Text(
                                  '/ $effectiveTarget',
                                  style: TextStyle(
                                    fontSize: 16 * scale,
                                    fontWeight: FontWeight.w500,
                                    color: widget.isDark
                                        ? Colors.white.withValues(alpha: 0.6)
                                        : const Color(0xFF6B5E52),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),

                        SizedBox(height: 12 * scale),

                        // Milestone Progress Bar (RAIN, RIVERS, GARDENS, BLESSINGS)
                        _buildMilestoneBar(
                          progress: animProgress,
                          count: cycleCount,
                          m1: m1,
                          m2: m2,
                          m3: m3,
                          m4: m4,
                          scale: scale,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
  }

  Widget _buildMilestoneBar({
    required double progress,
    required int count,
    required int m1,
    required int m2,
    required int m3,
    required int m4,
    required double scale,
  }) {
    final trackColor = widget.isDark
        ? Colors.white.withValues(alpha: 0.18)
        : const Color(0xFF8C7A68).withValues(alpha: 0.25);
    const fillColor = Color(0xFF3E9FD8);

    final stages = [
      ('RAIN', count >= m1),
      ('RIVERS', count >= m2),
      ('GARDENS', count >= m3),
      ('BLESSINGS', count >= m4),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 12 * scale,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              return Stack(
                alignment: Alignment.centerLeft,
                children: [
                  Container(
                    height: 2.5 * scale,
                    width: w,
                    decoration: BoxDecoration(
                      color: trackColor,
                      borderRadius: BorderRadius.circular(2 * scale),
                    ),
                  ),
                  Container(
                    height: 2.5 * scale,
                    width: w * progress,
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(2 * scale),
                    ),
                  ),
                  // Milestone dots at 25%, 50%, 75%, 100%
                  for (int i = 0; i < 4; i++)
                    Positioned(
                      left: (w * ((i + 1) * 0.25) - 4 * scale).clamp(0.0, w - 8 * scale),
                      child: Container(
                        width: 8 * scale,
                        height: 8 * scale,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: stages[i].$2
                              ? fillColor
                              : (widget.isDark
                                  ? const Color(0xFF2C353D)
                                  : const Color(0xFFE5DACB)),
                          border: Border.all(
                            color: stages[i].$2
                                ? Colors.white
                                : trackColor,
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        SizedBox(height: 5 * scale),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(width: 6 * scale),
            for (int i = 0; i < stages.length; i++)
              Expanded(
                child: Text(
                  stages[i].$1,
                  textAlign: i == 3 ? TextAlign.right : TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 8.5 * scale,
                    letterSpacing: 0.7,
                    fontWeight: stages[i].$2 ? FontWeight.w700 : FontWeight.w500,
                    color: stages[i].$2
                        ? (widget.isDark
                            ? const Color(0xFF7FD1FF)
                            : const Color(0xFF1F78AD))
                        : (widget.isDark
                            ? Colors.white.withValues(alpha: 0.45)
                            : const Color(0xFF7A6A58).withValues(alpha: 0.75)),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _NatureScenePainter extends CustomPainter {
  final double progress;
  final bool isDark;
  final int nowMs;
  final List<_DropAnimation> drops;
  final List<_ButterflySeed> butterflies;
  final List<_FlowerSeed> flowers;
  final List<_GrassSeed> grasses;

  _NatureScenePainter({
    required this.progress,
    required this.isDark,
    required this.nowMs,
    required this.drops,
    required this.butterflies,
    required this.flowers,
    required this.grasses,
  });

  double _seg(double start, double end) {
    if (progress <= start) return 0.0;
    if (progress >= end) return 1.0;
    return (progress - start) / (end - start);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = (nowMs % 60000) / 1000.0;

    // 1. Sky Background
    _paintSky(canvas, w, h);

    // 2. Sunbeams (Gardens -> Blessings)
    final beamAmt = _seg(0.62, 1.0);
    if (beamAmt > 0) {
      _paintSunbeams(canvas, w, h, beamAmt);
    }

    // 3. Clouds
    _paintClouds(canvas, w, h, t);

    // 4. Distant Hills
    _paintHills(canvas, w, h);

    // 5. Ground Plane
    _paintGround(canvas, w, h);

    // 6. River flowing from pond to bottom-left
    final riverAmt = _seg(0.16, 0.48);
    if (riverAmt > 0) {
      _paintRiver(canvas, w, h, riverAmt, t);
    }

    // 7. Pond & Stones & Ripples
    _paintPond(canvas, w, h, t);

    // 8. Trees (Left & Right)
    _paintTrees(canvas, w, h);

    // 9. Grass Tufts
    _paintGrass(canvas, w, h, t);

    // 10. Flowers
    _paintFlowers(canvas, w, h);

    // 11. Rain Streaks
    final rainIn = _seg(0.08, 0.22);
    final rainOut = 1.0 - _seg(0.62, 0.80);
    final rainAmt = (rainIn * rainOut).clamp(0.0, 1.0);
    if (rainAmt > 0.02) {
      _paintRain(canvas, w, h, rainAmt, t);
    }

    // 12. Butterflies
    if (progress >= 0.60) {
      _paintButterflies(canvas, w, h, t);
    }

    // 13. Falling Water Droplets from taps
    _paintDroplets(canvas, w, h);
  }

  void _paintSky(Canvas canvas, double w, double h) {
    final rainTint = _seg(0.08, 0.25) * (1.0 - _seg(0.55, 0.78));
    final lushTint = _seg(0.45, 0.95);

    Color topColor;
    Color bottomColor;
    if (isDark) {
      final baseTop = Color.lerp(const Color(0xFF1F1A16), const Color(0xFF18222B), rainTint)!;
      final baseBot = Color.lerp(const Color(0xFF2B231C), const Color(0xFF222E38), rainTint)!;
      topColor = Color.lerp(baseTop, const Color(0xFF162C24), lushTint)!;
      bottomColor = Color.lerp(baseBot, const Color(0xFF1F3D2D), lushTint)!;
    } else {
      final baseTop = Color.lerp(const Color(0xFFF5EDE1), const Color(0xFFD6DDE3), rainTint)!;
      final baseBot = Color.lerp(const Color(0xFFEADBC4), const Color(0xFFDDE3E7), rainTint)!;
      topColor = Color.lerp(baseTop, const Color(0xFFD8F2F0), lushTint)!;
      bottomColor = Color.lerp(baseBot, const Color(0xFFEBF7E3), lushTint)!;
    }

    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [topColor, bottomColor],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.62));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.62), skyPaint);
  }

  void _paintSunbeams(Canvas canvas, double w, double h, double amt) {
    final rayPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          (isDark ? const Color(0xFFFFF3B0) : Colors.white).withValues(alpha: 0.28 * amt),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, w, h * 0.75));

    for (int i = -2; i <= 2; i++) {
      final path = Path()
        ..moveTo(w * 0.5 + i * w * 0.04, 0)
        ..lineTo(w * 0.5 + i * w * 0.22 - w * 0.06, h * 0.72)
        ..lineTo(w * 0.5 + i * w * 0.22 + w * 0.06, h * 0.72)
        ..close();
      canvas.drawPath(path, rayPaint);
    }
  }

  void _paintClouds(Canvas canvas, double w, double h, double t) {
    final darkCloud = _seg(0.08, 0.22) * (1.0 - _seg(0.62, 0.85));
    final lightCol = isDark ? const Color(0xFF475461) : Colors.white;
    final stormCol = isDark ? const Color(0xFF2D3741) : const Color(0xFF8C97A2);
    final cloudColor = Color.lerp(lightCol, stormCol, darkCloud)!.withValues(alpha: 0.92);

    final paint = Paint()..color = cloudColor;
    final drift = math.sin(t * 0.25) * w * 0.015;

    void drawCloud(double cx, double cy, double s) {
      canvas.drawCircle(Offset(cx + drift, cy), 18 * s, paint);
      canvas.drawCircle(Offset(cx - 16 * s + drift, cy + 5 * s), 13 * s, paint);
      canvas.drawCircle(Offset(cx + 17 * s + drift, cy + 4 * s), 14 * s, paint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx + drift, cy + 9 * s),
            width: 50 * s,
            height: 16 * s,
          ),
          Radius.circular(8 * s),
        ),
        paint,
      );
    }

    drawCloud(w * 0.16, h * 0.43, w / 360);
    drawCloud(w * 0.48, h * 0.39, (w / 360) * 1.15);
    drawCloud(w * 0.83, h * 0.43, (w / 360) * 0.95);
  }

  void _paintHills(Canvas canvas, double w, double h) {
    final greenAmt = _seg(0.24, 0.60);
    final backDesert = isDark ? const Color(0xFF4A3D31) : const Color(0xFFC2A88B);
    final backGreen = isDark ? const Color(0xFF265334) : const Color(0xFF69B068);
    final frontDesert = isDark ? const Color(0xFF3D3127) : const Color(0xFFB19578);
    final frontGreen = isDark ? const Color(0xFF1F472B) : const Color(0xFF549C55);

    final backHill = Path()
      ..moveTo(0, h * 0.56)
      ..quadraticBezierTo(w * 0.22, h * 0.46, w * 0.48, h * 0.54)
      ..quadraticBezierTo(w * 0.76, h * 0.44, w, h * 0.55)
      ..lineTo(w, h * 0.65)
      ..lineTo(0, h * 0.65)
      ..close();
    canvas.drawPath(backHill, Paint()..color = Color.lerp(backDesert, backGreen, greenAmt)!);

    final frontHill = Path()
      ..moveTo(0, h * 0.58)
      ..quadraticBezierTo(w * 0.30, h * 0.51, w * 0.60, h * 0.57)
      ..quadraticBezierTo(w * 0.85, h * 0.50, w, h * 0.57)
      ..lineTo(w, h * 0.65)
      ..lineTo(0, h * 0.65)
      ..close();
    canvas.drawPath(frontHill, Paint()..color = Color.lerp(frontDesert, frontGreen, greenAmt)!);
  }

  void _paintGround(Canvas canvas, double w, double h) {
    final greenAmt = _seg(0.24, 0.58);
    final desertTop = isDark ? const Color(0xFF3A2F24) : const Color(0xFFDDC5A2);
    final desertBot = isDark ? const Color(0xFF2B221A) : const Color(0xFFCDB088);
    final greenTop = isDark ? const Color(0xFF234D2E) : const Color(0xFF83CA6C);
    final greenBot = isDark ? const Color(0xFF193922) : const Color(0xFF68B656);

    final top = Color.lerp(desertTop, greenTop, greenAmt)!;
    final bot = Color.lerp(desertBot, greenBot, greenAmt)!;

    final rect = Rect.fromLTWH(0, h * 0.56, w, h * 0.44);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [top, bot],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  void _paintRiver(Canvas canvas, double w, double h, double riverAmt, double t) {
    final start = Offset(w * 0.47, h * 0.70);
    final c1 = Offset(w * 0.43, h * 0.81);
    final c2 = Offset(w * 0.31, h * 0.89);
    final end = Offset(w * 0.25, h * 1.02);

    final fullPath = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);

    final metrics = fullPath.computeMetrics().first;
    final drawnPath = metrics.extractPath(0, metrics.length * riverAmt);

    final riverPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (6.0 + 14.0 * riverAmt) * (w / 360)
      ..color = isDark ? const Color(0xFF2377AD) : const Color(0xFF3D9FE0);
    canvas.drawPath(drawnPath, riverPaint);

    // Subtle water highlight
    final shimmerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (2.0 + 4.0 * riverAmt) * (w / 360)
      ..color = Colors.white.withValues(alpha: 0.30 + 0.12 * math.sin(t * 3.0));
    canvas.drawPath(drawnPath, shimmerPaint);
  }

  void _paintPond(Canvas canvas, double w, double h, double t) {
    final center = Offset(w * 0.50, h * 0.65);
    final rx = w * 0.19;
    final ry = h * 0.068;
    final pondRect = Rect.fromCenter(center: center, width: rx * 2, height: ry * 2);

    // Stone rim around pond
    final stonePaint = Paint()
      ..color = isDark ? const Color(0xFF555E66) : const Color(0xFFACA39A);
    for (int i = 0; i < 18; i++) {
      final a = (i / 18) * math.pi * 2;
      final sx = center.dx + math.cos(a) * (rx + 3.5);
      final sy = center.dy + math.sin(a) * (ry + 2.5);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(sx, sy), width: 10, height: 6),
        stonePaint,
      );
    }

    // Dry bed -> Water fill
    final waterAmt = _seg(0.04, 0.25);
    final dryBed = isDark ? const Color(0xFF241D17) : const Color(0xFF4A3D31);
    final waterCol = isDark ? const Color(0xFF2377AD) : const Color(0xFF47AAE3);
    canvas.drawOval(pondRect, Paint()..color = Color.lerp(dryBed, waterCol, waterAmt)!);

    // Ambient shimmer rings when filled
    if (waterAmt > 0.2) {
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.25 * waterAmt);
      final pulse = (t * 0.5) % 1.0;
      canvas.drawOval(
        Rect.fromCenter(
          center: center,
          width: rx * (0.6 + 0.7 * pulse),
          height: ry * (0.6 + 0.7 * pulse),
        ),
        ringPaint,
      );
    }

    // Tap splash ripples
    for (final d in drops) {
      final elapsed = nowMs - d.startMs;
      if (elapsed >= 280 && elapsed <= 1200) {
        final rp = (elapsed - 280) / 920.0;
        final ripplePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0 * (1.0 - rp)
          ..color = Colors.white.withValues(alpha: 0.75 * (1.0 - rp));
        canvas.drawOval(
          Rect.fromCenter(
            center: center,
            width: rx * 1.6 * rp,
            height: ry * 1.6 * rp,
          ),
          ripplePaint,
        );
      }
    }
  }

  void _paintTrees(Canvas canvas, double w, double h) {
    final leafAmt = _seg(0.24, 0.56);
    final fruitAmt = _seg(0.72, 0.96);

    void drawTree(double x, double y, double s) {
      final trunkPaint = Paint()
        ..color = isDark ? const Color(0xFF4B3729) : const Color(0xFF6B4C35)
        ..strokeWidth = 5.5 * s
        ..strokeCap = StrokeCap.round;

      // Trunk & branches
      canvas.drawLine(Offset(x, y), Offset(x, y - 34 * s), trunkPaint);
      trunkPaint.strokeWidth = 3.0 * s;
      canvas.drawLine(Offset(x, y - 20 * s), Offset(x - 13 * s, y - 33 * s), trunkPaint);
      canvas.drawLine(Offset(x, y - 24 * s), Offset(x + 12 * s, y - 36 * s), trunkPaint);

      // Leafy canopy
      if (leafAmt > 0.01) {
        final canopyColor = isDark ? const Color(0xFF2E7D44) : const Color(0xFF4CA64C);
        final canopyLight = isDark ? const Color(0xFF3B9A56) : const Color(0xFF6BC25E);
        final p1 = Paint()..color = canopyColor.withValues(alpha: leafAmt);
        final p2 = Paint()..color = canopyLight.withValues(alpha: leafAmt);

        canvas.drawCircle(Offset(x - 11 * s, y - 35 * s), 14 * s * leafAmt, p1);
        canvas.drawCircle(Offset(x + 11 * s, y - 35 * s), 13 * s * leafAmt, p1);
        canvas.drawCircle(Offset(x, y - 44 * s), 16 * s * leafAmt, p2);

        if (fruitAmt > 0.01) {
          final fruitPaint = Paint()
            ..color = const Color(0xFFFF6B4A).withValues(alpha: fruitAmt);
          canvas.drawCircle(Offset(x - 9 * s, y - 37 * s), 2.8 * s * fruitAmt, fruitPaint);
          canvas.drawCircle(Offset(x + 8 * s, y - 33 * s), 2.8 * s * fruitAmt, fruitPaint);
          canvas.drawCircle(Offset(x + 1 * s, y - 46 * s), 2.8 * s * fruitAmt, fruitPaint);
        }
      }
    }

    final s = w / 360;
    drawTree(w * 0.13, h * 0.62, 1.05 * s);
    drawTree(w * 0.28, h * 0.59, 0.72 * s);
    drawTree(w * 0.73, h * 0.59, 0.74 * s);
    drawTree(w * 0.87, h * 0.62, 1.08 * s);
  }

  void _paintGrass(Canvas canvas, double w, double h, double t) {
    final grassPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (final g in grasses) {
      if (progress < g.threshold) continue;
      final grow = ((progress - g.threshold) / 0.15).clamp(0.0, 1.0);
      grassPaint.color = (isDark ? const Color(0xFF3E944E) : const Color(0xFF4DA84B))
          .withValues(alpha: grow);
      final gx = g.x * w;
      final gy = g.y * h;
      final sway = math.sin(t * 2.0 + g.x * 10) * 1.5 * grow;
      canvas.drawLine(Offset(gx, gy), Offset(gx - 2.5 + sway, gy - g.height * grow), grassPaint);
      canvas.drawLine(Offset(gx, gy), Offset(gx + 2.5 + sway, gy - g.height * 0.85 * grow), grassPaint);
    }
  }

  void _paintFlowers(Canvas canvas, double w, double h) {
    for (final f in flowers) {
      if (progress < f.threshold) continue;
      final bloom = ((progress - f.threshold) / 0.12).clamp(0.0, 1.0);
      final fx = f.x * w;
      final fy = f.y * h;
      canvas.drawCircle(
        Offset(fx, fy),
        f.size * bloom,
        Paint()..color = f.color.withValues(alpha: bloom),
      );
      canvas.drawCircle(
        Offset(fx, fy),
        f.size * 0.35 * bloom,
        Paint()..color = const Color(0xFFFFB703).withValues(alpha: bloom),
      );
    }
  }

  void _paintRain(Canvas canvas, double w, double h, double rainAmt, double t) {
    final rainPaint = Paint()
      ..color = (isDark ? const Color(0xFFB8DCF2) : const Color(0xFFFFFFFF))
          .withValues(alpha: 0.45 * rainAmt)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    const count = 34;
    for (int i = 0; i < count; i++) {
      final seed = (i * 73) % 100 / 100.0;
      final rx = ((seed + t * 0.08) % 1.0) * w;
      final ry = (((i * 0.19) + t * 1.45) % 1.0) * h * 0.88;
      canvas.drawLine(Offset(rx, ry), Offset(rx - 3, ry + 11), rainPaint);
    }
  }

  void _paintButterflies(Canvas canvas, double w, double h, double t) {
    for (final b in butterflies) {
      if (progress < b.threshold) continue;
      final appear = ((progress - b.threshold) / 0.08).clamp(0.0, 1.0);
      final bx = b.baseX * w + math.sin(t * b.speed + b.phase) * 18;
      final by = b.baseY * h + math.cos(t * b.speed * 1.4 + b.phase) * 10;
      final flap = 0.4 + 0.6 * math.sin(t * 10.0 + b.phase).abs();

      final wingPaint = Paint()..color = b.color.withValues(alpha: 0.92 * appear);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(bx - 3.5 * flap, by), width: 6 * flap, height: 8),
        wingPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(bx + 3.5 * flap, by), width: 6 * flap, height: 8),
        wingPaint,
      );
    }
  }

  void _paintDroplets(Canvas canvas, double w, double h) {
    final pondCenter = Offset(w * 0.50, h * 0.65);
    final startY = h * 0.34;

    for (final d in drops) {
      final elapsed = nowMs - d.startMs;
      if (elapsed >= 0 && elapsed < 300) {
        final p = elapsed / 300.0;
        final eased = p * p; // Gravity acceleration
        final dy = startY + (pondCenter.dy - startY) * eased;
        final dx = pondCenter.dx;

        final dropPath = Path()
          ..moveTo(dx, dy - 10)
          ..quadraticBezierTo(dx + 6, dy + 2, dx, dy + 6)
          ..quadraticBezierTo(dx - 6, dy + 2, dx, dy - 10)
          ..close();
        canvas.drawPath(
          dropPath,
          Paint()..color = const Color(0xFF47AAE3),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _NatureScenePainter oldDelegate) => true;
}
