import '../data/timings_data.dart';
import '../services/jamaat_times_service.dart';

enum AuditSeverity { error, warning, info }

class AuditIssue {
  final AuditSeverity severity;
  final String category; // 'Jantri' or 'Masjid'
  final String target;   // e.g. '15 Jul' or 'Masjid Babul Islam'
  final String description;

  const AuditIssue({
    required this.severity,
    required this.category,
    required this.target,
    required this.description,
  });

  String get severityLabel {
    switch (severity) {
      case AuditSeverity.error:
        return 'ERROR';
      case AuditSeverity.warning:
        return 'WARNING';
      case AuditSeverity.info:
        return 'INFO';
    }
  }
}

class DataIntegrityReport {
  final DateTime timestamp;
  final int daysChecked;
  final int masajidChecked;
  final List<AuditIssue> issues;

  const DataIntegrityReport({
    required this.timestamp,
    required this.daysChecked,
    required this.masajidChecked,
    required this.issues,
  });

  int get errorCount => issues.where((i) => i.severity == AuditSeverity.error).length;
  int get warningCount => issues.where((i) => i.severity == AuditSeverity.warning).length;
  bool get isHealthy => errorCount == 0;

  String exportFormattedText() {
    final buf = StringBuffer();
    buf.writeln('=== Sukkur Salah Data Integrity & Timing Audit Report ===');
    buf.writeln('Audit Run: ${timestamp.toIso8601String()}');
    buf.writeln('Days Checked: $daysChecked | Masajid Checked: $masajidChecked');
    buf.writeln('Status: ${isHealthy ? "PASSED (0 Errors)" : "FAILED ($errorCount Errors, $warningCount Warnings)"}\n');

    if (issues.isEmpty) {
      buf.writeln('✅ All 365 days of Jantri timings and all registered masajid are chronologically valid and intact.');
    } else {
      for (final i in issues) {
        buf.writeln('[${i.severityLabel}] [${i.category}] [${i.target}] ${i.description}');
      }
    }
    return buf.toString();
  }
}

class DeveloperValidatorService {
  DeveloperValidatorService._();
  static final DeveloperValidatorService instance = DeveloperValidatorService._();

  Future<DataIntegrityReport> runFullAudit() async {
    final issues = <AuditIssue>[];
    int daysChecked = 0;

    // ── 1. Audit Jantri 365 Days ──────────────────────────────────────────
    await TimingsData.instance.load();
    final months = TimingsData.instance.allMonths;

    for (final month in months) {
      for (final day in month.days) {
        daysChecked++;
        final dayStr = '${day.day.toString().padLeft(2, '0')} ${month.name}';
        final timings = day.allTimings;

        // Verify time string formats
        for (final p in timings) {
          final parts = p.time.split(':');
          if (parts.length != 2) {
            issues.add(
              AuditIssue(
                severity: AuditSeverity.error,
                category: 'Jantri',
                target: dayStr,
                description: 'Corrupt time string for ${p.name}: "${p.time}"',
              ),
            );
            continue;
          }
          final h = int.tryParse(parts[0]);
          final m = int.tryParse(parts[1]);
          if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
            issues.add(
              AuditIssue(
                severity: AuditSeverity.error,
                category: 'Jantri',
                target: dayStr,
                description: 'Invalid hour/minute for ${p.name}: "${p.time}"',
              ),
            );
          }
        }

        // Verify strict chronological order
        // Intiha-e-Sehar < Fajar < Tulu < Ishraq < Zawal < Zuhar < Misl Awwal < Asr < Maghrib < Isha
        final base = DateTime(2026, month.monthNumber, day.day);
        DateTime? prevTime;
        String? prevName;

        for (final p in timings) {
          final currTime = p.toDateTime(date: base);
          if (prevTime != null && prevName != null) {
            if (currTime.isBefore(prevTime) || currTime.isAtSameMomentAs(prevTime)) {
              issues.add(
                AuditIssue(
                  severity: AuditSeverity.error,
                  category: 'Jantri',
                  target: dayStr,
                  description:
                      'Chronological violation: ${p.name} ($currTime) is not after $prevName ($prevTime)',
                ),
              );
            } else {
              // Reasonable bounds check
              final diffMinutes = currTime.difference(prevTime).inMinutes;
              if (prevName == 'Fajar' && p.name == 'Tulu Aftab' && (diffMinutes < 40 || diffMinutes > 120)) {
                issues.add(
                  AuditIssue(
                    severity: AuditSeverity.warning,
                    category: 'Jantri',
                    target: dayStr,
                    description: 'Unusual Fajr to Sunrise duration: $diffMinutes mins (expected 50-100m)',
                  ),
                );
              }
            }
          }
          prevTime = currTime;
          prevName = p.name;
        }
      }
    }

    // ── 2. Audit Masajid Directory (Sukkur & Karachi) ────────────────────
    final masajid = JamaatTimesService.instance.getMasjidList(city: 'all', includeHidden: true);
    final seenIds = <String>{};
    final seenNamesPerCity = <String, Set<String>>{'sukkur': {}, 'karachi': {}};

    for (final m in masajid) {
      final cityKey = m.city.toLowerCase().trim();
      final target = '${m.nameKey} (${m.city.toUpperCase()})';

      // 1. Duplicate ID check
      if (seenIds.contains(m.id)) {
        issues.add(
          AuditIssue(
            severity: AuditSeverity.error,
            category: 'Masjid',
            target: target,
            description: 'Duplicate masjid ID detected: "${m.id}"',
          ),
        );
      } else {
        seenIds.add(m.id);
      }

      // 2. Duplicate Name in same city check
      final cleanName = m.nameKey.trim().toLowerCase();
      if (!seenNamesPerCity.containsKey(cityKey)) {
        seenNamesPerCity[cityKey] = {};
      }
      if (seenNamesPerCity[cityKey]!.contains(cleanName)) {
        issues.add(
          AuditIssue(
            severity: AuditSeverity.warning,
            category: 'Masjid',
            target: target,
            description: 'Duplicate masjid name in $cityKey: "${m.nameKey}"',
          ),
        );
      } else {
        seenNamesPerCity[cityKey]!.add(cleanName);
      }

      // 3. Timings format validation
      final t = m.defaultTimings;
      final timingsMap = {
        'Fajr': t.fajr,
        'Zuhr': t.zuhar,
        'Asr': t.asar,
        'Maghrib': t.maghrib,
        'Isha': t.isha,
        'Jummah': t.jummah,
      };

      for (final entry in timingsMap.entries) {
        final val = entry.value.trim();
        if (val.isEmpty) {
          issues.add(
            AuditIssue(
              severity: AuditSeverity.error,
              category: 'Masjid',
              target: target,
              description: 'Missing jamaat timing for ${entry.key}',
            ),
          );
        } else if (entry.key == 'Maghrib' && (val.toLowerCase().contains('sunset') || val.contains('غروب'))) {
          // Valid dynamic maghrib
          continue;
        } else {
          // Check standard format (e.g. 05:30 AM or 01:30 PM)
          final regex = RegExp(r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$', caseSensitive: false);
          if (!regex.hasMatch(val)) {
            issues.add(
              AuditIssue(
                severity: AuditSeverity.warning,
                category: 'Masjid',
                target: target,
                description: 'Unusual jamaat time format for ${entry.key}: "$val"',
              ),
            );
          }
        }
      }
    }

    return DataIntegrityReport(
      timestamp: DateTime.now(),
      daysChecked: daysChecked,
      masajidChecked: masajid.length,
      issues: issues,
    );
  }
}
