import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../data/timings_data.dart';
import '../models/namaz_timing.dart';
import '../l10n/world_translations.dart';
import '../providers/settings_provider.dart';
import '../utils/prayer_state.dart';

/// Represents the 5 visual sky phases across the Islamic day.
enum PrayerSkyPhase {
  fajr,      // Dawn: deep indigo to soft horizon amber + subtle stars
  daylight,  // Ishraq / Zuhr: crisp sky blue + soft radiant sun
  asr,       // Afternoon: warm golden amber tones
  maghrib,   // Sunset: rich sunset amber & twilight purple
  isha,      // Night / Tahajjud: calm midnight navy + crescent moon & stars
}

/// Live Prayer Sky / Dynamic Time-of-Day Header Banner for the Today screen.
/// Automatically shifts its gradient and custom-painted celestial illustration
/// based on the current prayer window (works for Sukkur Jantri & all World cities).
class LivePrayerSkyBanner extends StatelessWidget {
  final DayTiming dayTiming;
  final PrayerStateResult prayerState;
  final DateTime now;
  final SettingsProvider settings;

  const LivePrayerSkyBanner({
    super.key,
    required this.dayTiming,
    required this.prayerState,
    required this.now,
    required this.settings,
  });

  /// Determines the current [PrayerSkyPhase] using today's actual prayer timings.
  static PrayerSkyPhase resolveSkyPhase(DateTime now, DayTiming timing) {
    final list = timing.allTimings;
    DateTime? timeOf(List<String> names) {
      for (final p in list) {
        if (names.contains(p.name)) {
          return p.toDateTime(date: now);
        }
      }
      return null;
    }

    final fajrStart = timeOf(['Intiha e Sehar', 'Fajar']) ??
        DateTime(now.year, now.month, now.day, 5, 0);
    final sunrise = timeOf(['Tulu Aftab']) ??
        DateTime(now.year, now.month, now.day, 6, 30);
    final asrStart = timeOf(['Asr Hanafi', 'Asr']) ??
        DateTime(now.year, now.month, now.day, 15, 45);
    final maghribStart = timeOf(['Maghrib']) ??
        DateTime(now.year, now.month, now.day, 18, 0);
    final ishaStart = timeOf(['Isha']) ??
        DateTime(now.year, now.month, now.day, 19, 20);

    if (!now.isBefore(ishaStart) || now.isBefore(fajrStart)) {
      return PrayerSkyPhase.isha;
    }
    if (!now.isBefore(maghribStart)) {
      return PrayerSkyPhase.maghrib;
    }
    if (!now.isBefore(asrStart)) {
      return PrayerSkyPhase.asr;
    }
    if (!now.isBefore(sunrise)) {
      return PrayerSkyPhase.daylight;
    }
    return PrayerSkyPhase.fajr;
  }

  List<Color> _gradientColors(PrayerSkyPhase phase) {
    switch (phase) {
      case PrayerSkyPhase.fajr:
        return const [
          Color(0xFF141E46),
          Color(0xFF333C75),
          Color(0xFFC97B53),
        ];
      case PrayerSkyPhase.daylight:
        return const [
          Color(0xFF1664A3),
          Color(0xFF2D8AC9),
          Color(0xFF63B4E3),
        ];
      case PrayerSkyPhase.asr:
        return const [
          Color(0xFF9F5B16),
          Color(0xFFD1862C),
          Color(0xFFE9B15E),
        ];
      case PrayerSkyPhase.maghrib:
        return const [
          Color(0xFF2B184B),
          Color(0xFF8A3356),
          Color(0xFFDC7440),
        ];
      case PrayerSkyPhase.isha:
        return const [
          Color(0xFF0A1128),
          Color(0xFF162447),
          Color(0xFF22396B),
        ];
    }
  }

  Color _borderColor(PrayerSkyPhase phase) {
    switch (phase) {
      case PrayerSkyPhase.fajr:
        return const Color(0xFFE5A47D).withValues(alpha: 0.40);
      case PrayerSkyPhase.daylight:
        return const Color(0xFFAADAF7).withValues(alpha: 0.45);
      case PrayerSkyPhase.asr:
        return const Color(0xFFFFD891).withValues(alpha: 0.45);
      case PrayerSkyPhase.maghrib:
        return const Color(0xFFF4A27E).withValues(alpha: 0.40);
      case PrayerSkyPhase.isha:
        return const Color(0xFF7FA6E8).withValues(alpha: 0.35);
    }
  }

  IconData _phaseIcon(PrayerSkyPhase phase) {
    switch (phase) {
      case PrayerSkyPhase.fajr:
        return Icons.wb_twilight_rounded;
      case PrayerSkyPhase.daylight:
        return Icons.wb_sunny_rounded;
      case PrayerSkyPhase.asr:
        return Icons.light_mode_rounded;
      case PrayerSkyPhase.maghrib:
        return Icons.nights_stay_outlined;
      case PrayerSkyPhase.isha:
        return Icons.dark_mode_rounded;
    }
  }

  double _computeProgress() {
    final prayer = prayerState.prayer;
    final isElapsed = prayerState.isElapsed;
    final allTimings = dayTiming.allTimings;
    final currentIndex = allTimings.indexWhere((p) => p.name == prayer.name);
    if (currentIndex == -1) return 0.0;

    final currentDt = prayer.toDateTime(date: now);
    if (!isElapsed) {
      final prevDt = currentIndex > 0
          ? allTimings[currentIndex - 1].toDateTime(date: now)
          : DateTime(now.year, now.month, now.day, 0, 0, 0);
      final totalMs = currentDt.difference(prevDt).inMilliseconds;
      final elapsedMs = now.difference(prevDt).inMilliseconds;
      if (totalMs > 0) return (elapsedMs / totalMs).clamp(0.0, 1.0);
    } else {
      final nextDt = currentIndex < allTimings.length - 1
          ? allTimings[currentIndex + 1].toDateTime(date: now)
          : DateTime(now.year, now.month, now.day, 23, 59, 59);
      final totalMs = nextDt.difference(currentDt).inMilliseconds;
      final elapsedMs = now.difference(currentDt).inMilliseconds;
      if (totalMs > 0) return (elapsedMs / totalMs).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  /// Resolves bottom info under the progress line:
  /// - An advisory text in brackets for Sukkur mode (Tulu Aftab or Intiha e Sehar in all 10 languages).
  /// - Or (startTime, endTime) for the current prayer window.
  (String? advisory, String? startTime, String? endTime) _resolveBottomInfo() {
    final prayer = prayerState.prayer;
    final isSukkur = !dayTiming.isCalculated;
    final lang = settings.language;

    // Helper to format prayer time with AM/PM
    String formatPt(PrayerTime? pt) {
      if (pt == null) return '';
      return '${pt.displayTime} ${pt.displayIsPm ? 'PM' : 'AM'}';
    }

    PrayerTime? findPrayer(String name) {
      for (final p in dayTiming.allTimings) {
        if (p.name == name) return p;
      }
      return null;
    }

    DateTime? timeOf(String name) {
      for (final p in dayTiming.allTimings) {
        if (p.name == name) return p.toDateTime(date: now);
      }
      return null;
    }

    final subahDt = timeOf('Intiha e Sehar');
    final fajarDt = timeOf('Fajar');
    final tuluDt = timeOf('Tulu Aftab');
    final ishraqDt = timeOf('Ishraq');

    // 1. Advisories in all 10 languages
    // Intiha e Sehar advisory in Sukkur mode ONLY from start of Intiha e Sehar until start of Fajar time
    final isDuringIntihaSehar = isSukkur &&
        ((subahDt != null && fajarDt != null && !now.isBefore(subahDt) && now.isBefore(fajarDt)) ||
            (prayer.name == 'Intiha e Sehar' && prayerState.isElapsed));

      if (isDuringIntihaSehar) {
        final advisory = switch (lang) {
          'urdu' => '(روزہ بند کر لیجیے)',
          'sindhi' => '(روزو بند ڪري وٺو)',
          'arabic' => '(أمسكوا عن الطعام وبدء الصيام)',
          'persian' => '(روزه را آغاز کرده و از خوردن دست بکشید)',
          'hindi' => '(रोज़ा बंद कर लीजिए)',
          'bengali' => '(রোজা শুরু করুন / সেহরি বন্ধ করুন)',
          'turkish' => '(Oruca başlayınız / yemeyi kesiniz)',
          'indonesian' => '(Hentikan makan / mulailah berpuasa)',
          'french' => '(Arrêtez de manger / fermez le jeûne)',
          _ => '(Please close your fast / stop eating)',
        };
        return (advisory, null, null);
      }

    // Tulu Aftab advisory:
    // - In Sukkur mode: from Tulu Aftab until Ishraq
    // - In World mode: exactly 12 minutes from start of sunrise
    final isDuringTuluAftab = isSukkur
        ? ((tuluDt != null && ishraqDt != null && !now.isBefore(tuluDt) && now.isBefore(ishraqDt)) ||
            (prayer.name == 'Tulu Aftab' && prayerState.isElapsed))
        : (tuluDt != null && !now.isBefore(tuluDt) && now.isBefore(tuluDt.add(const Duration(minutes: 12))));

      if (isDuringTuluAftab) {
        final advisory = switch (lang) {
          'urdu' => '(نماز کا ممنوع وقت)',
          'sindhi' => '(نماز جو ممنوع وقت)',
          'arabic' => '(الوقت الممنوع للصلاة)',
          'persian' => '(زمان ممنوع برای نماز)',
          'hindi' => '(नमाज़ का मना किया गया समय)',
          'bengali' => '(নামাযের নিষিদ্ধ সময়)',
          'turkish' => '(Namaz için mekruh vakit)',
          'indonesian' => '(Waktu terlarang untuk shalat)',
          'french' => '(Temps interdit pour la prière)',
          _ => '(Forbidden time for prayer)',
        };
        return (advisory, null, null);
      }

    // Ishraq in Sukkur: no start/end time and no advisory sentence
    if (isSukkur && prayer.name == 'Ishraq') {
      return (null, null, null);
    }

    String? startStr;
    String? endStr;

    if (isSukkur) {
      // If we are before Intiha e Sehar (night time / Isha countdown to Intiha e Sehar)
      if (prayer.name == 'Intiha e Sehar' && !prayerState.isElapsed) {
        startStr = formatPt(findPrayer('Isha'));
        endStr = formatPt(findPrayer('Intiha e Sehar'));
      } else {
        switch (prayer.name) {
          case 'Fajar':
            if (!prayerState.isElapsed) {
              startStr = formatPt(findPrayer('Isha'));
              endStr = formatPt(findPrayer('Intiha e Sehar'));
            } else {
              startStr = formatPt(findPrayer('Fajar'));
              endStr = formatPt(findPrayer('Tulu Aftab'));
            }
            break;
          case 'Tulu Aftab':
            if (!prayerState.isElapsed) {
              // Counting down to Tulu Aftab: active prayer is still Fajar
              startStr = formatPt(findPrayer('Fajar'));
              endStr = formatPt(findPrayer('Tulu Aftab'));
            }
            // If elapsed: advisory shown above, no start/end times
            break;
          case 'Zawal':
            if (prayerState.isElapsed) {
              startStr = formatPt(findPrayer('Zawal'));
              endStr = formatPt(findPrayer('Zuhar'));
            }
            break;
          case 'Zuhar':
            if (!prayerState.isElapsed) {
              // Counting down to Zuhar (after Zawal): Zawal was active
              startStr = formatPt(findPrayer('Zawal'));
              endStr = formatPt(findPrayer('Zuhar'));
            } else {
              startStr = formatPt(findPrayer('Zuhar'));
              endStr = formatPt(findPrayer('Misl Awwal'));
            }
            break;
          case 'Misl Awwal':
            if (!prayerState.isElapsed) {
              // Counting down to Misl Awwal: active prayer is still Zuhar
              startStr = formatPt(findPrayer('Zuhar'));
              endStr = formatPt(findPrayer('Misl Awwal'));
            } else {
              startStr = formatPt(findPrayer('Misl Awwal'));
              endStr = formatPt(findPrayer('Asr Hanafi'));
            }
            break;
          case 'Asr Hanafi':
            if (!prayerState.isElapsed) {
              // Counting down to Asr Hanafi: active prayer is still Misl Awwal
              startStr = formatPt(findPrayer('Misl Awwal'));
              endStr = formatPt(findPrayer('Asr Hanafi'));
            } else {
              startStr = formatPt(findPrayer('Asr Hanafi'));
              endStr = formatPt(findPrayer('Maghrib'));
            }
            break;
          case 'Maghrib':
            if (!prayerState.isElapsed) {
              // Counting down to Maghrib: active prayer is still Asr Hanafi
              startStr = formatPt(findPrayer('Asr Hanafi'));
              endStr = formatPt(findPrayer('Maghrib'));
            } else {
              startStr = formatPt(findPrayer('Maghrib'));
              endStr = formatPt(findPrayer('Isha'));
            }
            break;
          case 'Isha':
            if (!prayerState.isElapsed) {
              // Counting down to Isha: active prayer is still Maghrib
              startStr = formatPt(findPrayer('Maghrib'));
              endStr = formatPt(findPrayer('Isha'));
            } else {
              startStr = formatPt(findPrayer('Isha'));
              // End time is tomorrow's Intiha e Sehar
              final tomorrowTiming = TimingsData.instance.timingFor(now.add(const Duration(days: 1)));
              PrayerTime? tomorrowSubah;
              if (tomorrowTiming != null) {
                for (final p in tomorrowTiming.allTimings) {
                  if (p.name == 'Intiha e Sehar') {
                    tomorrowSubah = p;
                    break;
                  }
                }
              }
              endStr = formatPt(tomorrowSubah ?? findPrayer('Intiha e Sehar'));
            }
            break;
        }
      }
    } else {
      // Other Cities (World Mode)
      switch (prayer.name) {
        case 'Fajar':
          if (!prayerState.isElapsed) {
            // Night time countdown to Fajar (still Isha period)
            startStr = formatPt(findPrayer('Isha'));
            endStr = formatPt(findPrayer('Fajar'));
          } else {
            // Fajar has arrived
            startStr = formatPt(findPrayer('Fajar'));
            endStr = formatPt(findPrayer('Tulu Aftab'));
          }
          break;
        case 'Tulu Aftab':
          if (!prayerState.isElapsed) {
            // Counting down to Sunrise: active prayer is still Fajar
            startStr = formatPt(findPrayer('Fajar'));
            endStr = formatPt(findPrayer('Tulu Aftab'));
          }
          // If elapsed: no start/end times (advisory handles first 12 min)
          break;
        case 'Zuhar':
          if (prayerState.isElapsed) {
            startStr = formatPt(findPrayer('Zuhar'));
            endStr = formatPt(findPrayer('Asr Hanafi') ?? findPrayer('Asr'));
          }
          // If !isElapsed (counting down to Zuhar in the morning): no prayer active, so null/null
          break;
        case 'Asr Hanafi':
        case 'Asr':
          if (!prayerState.isElapsed) {
            // Counting down to Asr: active prayer is still Zuhar
            startStr = formatPt(findPrayer('Zuhar'));
            endStr = formatPt(findPrayer('Asr Hanafi') ?? findPrayer('Asr'));
          } else {
            startStr = formatPt(findPrayer('Asr Hanafi') ?? findPrayer('Asr'));
            endStr = formatPt(findPrayer('Maghrib'));
          }
          break;
        case 'Maghrib':
          if (!prayerState.isElapsed) {
            // Counting down to Maghrib: active prayer is still Asr
            startStr = formatPt(findPrayer('Asr Hanafi') ?? findPrayer('Asr'));
            endStr = formatPt(findPrayer('Maghrib'));
          } else {
            startStr = formatPt(findPrayer('Maghrib'));
            endStr = formatPt(findPrayer('Isha'));
          }
          break;
        case 'Isha':
          if (!prayerState.isElapsed) {
            // Counting down to Isha: active prayer is still Maghrib
            startStr = formatPt(findPrayer('Maghrib'));
            endStr = formatPt(findPrayer('Isha'));
          } else {
            startStr = formatPt(findPrayer('Isha'));
            final tomorrowTiming = TimingsData.instance.timingFor(now.add(const Duration(days: 1)));
            PrayerTime? tomorrowFajr;
            if (tomorrowTiming != null) {
              for (final p in tomorrowTiming.allTimings) {
                if (p.name == 'Fajar') {
                  tomorrowFajr = p;
                  break;
                }
              }
            }
            endStr = formatPt(tomorrowFajr ?? findPrayer('Fajar'));
          }
          break;
      }
    }

    if (startStr != null && endStr != null && startStr.isNotEmpty && endStr.isNotEmpty) {
      return (null, startStr, endStr);
    }
    return (null, null, null);
  }

  @override
  Widget build(BuildContext context) {
    final phase = resolveSkyPhase(now, dayTiming);
    final colors = _gradientColors(phase);
    final progress = _computeProgress();

    final prayer = prayerState.prayer;
    final isElapsed = prayerState.isElapsed;
    final ms = prayerState.duration.inMilliseconds;
    final secCount = !isElapsed && ms > 0 ? (ms / 1000).ceil() : (ms / 1000).floor();
    final d = Duration(seconds: secCount < 0 ? 0 : secCount);

    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60);
    final seconds = d.inSeconds.remainder(60);

    final String timeStr = hours > 0
        ? '${hours.toString().padLeft(2, '0')}h ${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s'
        : '${minutes.toString().padLeft(2, '0')}m ${seconds.toString().padLeft(2, '0')}s';

    final prayerDisplayName = prayer.localizedName(settings.language);
    final statusPrefix = getTimingHeader(
      language: settings.language,
      isElapsed: isElapsed,
      prayerName: prayer.name,
    );
    final (advisory, startTime, endTime) = _resolveBottomInfo();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeInOut,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _borderColor(phase), width: 1),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.28),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              // ── Celestial Sky & Subtle Mosque Silhouette ────────────
              Positioned.fill(
                child: CustomPaint(
                  painter: _PrayerSkyPainter(
                    phase: phase,
                    isRtl: settings.isRtl,
                  ),
                ),
              ),

              // ── Foreground Content ──────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.25),
                              width: 0.8,
                            ),
                          ),
                          child: Icon(
                            _phaseIcon(phase),
                            size: 15,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            '$statusPrefix: $prayerDisplayName',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: settings.isRtl ? 14.5 : 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              shadows: const [
                                Shadow(
                                  color: Colors.black26,
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            '${isElapsed ? "+" : "−"}$timeStr',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              fontFamily: 'sans-serif',
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Directionality(
                      textDirection: settings.isRtl ? TextDirection.rtl : TextDirection.ltr,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: Colors.white.withValues(alpha: 0.20),
                          valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ),
                    if (advisory != null || (startTime != null && endTime != null)) ...[
                      const SizedBox(height: 3.5),
                      if (advisory != null)
                        Center(
                          child: Text(
                            advisory,
                            textAlign: TextAlign.center,
                            textDirection: settings.isRtl ? TextDirection.rtl : TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.95),
                              shadows: const [
                                Shadow(
                                  color: Colors.black45,
                                  blurRadius: 4,
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (startTime != null && endTime != null)
                        Row(
                          textDirection: TextDirection.ltr,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              settings.isRtl ? endTime : startTime,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.88),
                                fontFamily: 'sans-serif',
                                letterSpacing: 0.2,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black45,
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              settings.isRtl ? startTime : endTime,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.88),
                                fontFamily: 'sans-serif',
                                letterSpacing: 0.2,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black45,
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrayerSkyPainter extends CustomPainter {
  final PrayerSkyPhase phase;
  final bool isRtl;

  const _PrayerSkyPainter({
    required this.phase,
    required this.isRtl,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Anchor celestial body toward trailing side so it never clutters the title
    final celestialX = isRtl ? w * 0.18 : w * 0.82;

    switch (phase) {
      case PrayerSkyPhase.fajr:
        _drawStars(canvas, size, opacity: 0.55);
        _drawHorizonGlow(canvas, Offset(celestialX, h * 0.95), w * 0.42, const Color(0xFFFFC085));
        break;
      case PrayerSkyPhase.daylight:
        _drawSun(canvas, Offset(celestialX, h * 0.28), 16, const Color(0xFFFFF4C2));
        _drawSoftClouds(canvas, size);
        break;
      case PrayerSkyPhase.asr:
        _drawSun(canvas, Offset(celestialX, h * 0.56), 19, const Color(0xFFFFE199));
        _drawHorizonGlow(canvas, Offset(celestialX, h * 0.92), w * 0.45, const Color(0xFFFFD27D));
        break;
      case PrayerSkyPhase.maghrib:
        _drawStars(canvas, size, opacity: 0.30);
        _drawHorizonGlow(canvas, Offset(celestialX, h * 0.95), w * 0.48, const Color(0xFFFF9A62));
        _drawSun(canvas, Offset(celestialX, h * 0.88), 20, const Color(0xFFFFB27A));
        break;
      case PrayerSkyPhase.isha:
        _drawStars(canvas, size, opacity: 0.72);
        _drawCrescentMoon(canvas, Offset(celestialX, h * 0.34), 13.5);
        break;
    }

    _drawMosqueSilhouette(canvas, size);
  }

  void _drawSun(Canvas canvas, Offset center, double radius, Color color) {
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.55),
          color.withValues(alpha: 0.18),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 3.0));
    canvas.drawCircle(center, radius * 3.0, glowPaint);

    final corePaint = Paint()..color = color.withValues(alpha: 0.85);
    canvas.drawCircle(center, radius * 0.62, corePaint);
  }

  void _drawHorizonGlow(Canvas canvas, Offset center, double radius, Color color) {
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.42),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawCircle(center, radius, paint);
  }

  void _drawCrescentMoon(Canvas canvas, Offset center, double radius) {
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFDCEBFF).withValues(alpha: 0.35),
          const Color(0xFFDCEBFF).withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 2.5));
    canvas.drawCircle(center, radius * 2.5, haloPaint);

    final moonPath = Path()..addOval(Rect.fromCircle(center: center, radius: radius));
    final cutoutCenter = Offset(center.dx + radius * 0.42, center.dy - radius * 0.22);
    final cutoutPath = Path()..addOval(Rect.fromCircle(center: cutoutCenter, radius: radius * 0.86));
    final crescent = Path.combine(PathOperation.difference, moonPath, cutoutPath);

    final moonPaint = Paint()..color = const Color(0xFFF6F9FF).withValues(alpha: 0.90);
    canvas.drawPath(crescent, moonPaint);
  }

  void _drawStars(Canvas canvas, Size size, {required double opacity}) {
    const coords = [
      [0.08, 0.22, 1.3],
      [0.16, 0.48, 0.9],
      [0.26, 0.18, 1.1],
      [0.37, 0.34, 0.85],
      [0.48, 0.16, 1.2],
      [0.58, 0.42, 0.9],
      [0.67, 0.20, 1.4],
      [0.74, 0.52, 0.95],
      [0.89, 0.18, 1.1],
      [0.94, 0.45, 0.85],
    ];
    final paint = Paint()..color = Colors.white.withValues(alpha: opacity);
    for (final c in coords) {
      canvas.drawCircle(
        Offset(size.width * c[0], size.height * c[1]),
        c[2],
        paint,
      );
    }
  }

  void _drawSoftClouds(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.10);
    final w = size.width;
    final h = size.height;
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.30, h * 0.72), width: 70, height: 22), paint);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.38, h * 0.66), width: 48, height: 20), paint);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * 0.64, h * 0.30), width: 58, height: 16), paint);
  }

  void _drawMosqueSilhouette(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.13);
    final w = size.width;
    final h = size.height;
    final baseX = isRtl ? w * 0.04 : w * 0.70;

    final path = Path();
    // Main central dome
    final domeCenter = Offset(baseX + 44, h);
    path.addArc(
      Rect.fromCenter(center: domeCenter, width: 42, height: 34),
      math.pi,
      math.pi,
    );
    // Smaller side dome
    path.addArc(
      Rect.fromCenter(center: Offset(baseX + 70, h), width: 22, height: 20),
      math.pi,
      math.pi,
    );
    // Slender minaret
    path.addRect(Rect.fromLTWH(baseX + 14, h - 30, 5.5, 30));
    path.moveTo(baseX + 14, h - 30);
    path.lineTo(baseX + 16.75, h - 38);
    path.lineTo(baseX + 19.5, h - 30);
    path.close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PrayerSkyPainter oldDelegate) {
    return oldDelegate.phase != phase || oldDelegate.isRtl != isRtl;
  }
}
