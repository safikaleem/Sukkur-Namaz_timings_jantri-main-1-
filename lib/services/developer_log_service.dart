import 'dart:collection';

enum DeveloperLogLevel {
  info,
  warn,
  error,
}

class DeveloperLogEntry {
  final DateTime timestamp;
  final DeveloperLogLevel level;
  final String tag;
  final String message;
  final String? details;

  DeveloperLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.details,
  });

  String get timeFormatted {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String get levelLabel {
    switch (level) {
      case DeveloperLogLevel.info:
        return 'INFO';
      case DeveloperLogLevel.warn:
        return 'WARN';
      case DeveloperLogLevel.error:
        return 'ERROR';
    }
  }
}

class DeveloperLogService {
  DeveloperLogService._();
  static final DeveloperLogService instance = DeveloperLogService._();

  static const int maxLogs = 100;
  final ListQueue<DeveloperLogEntry> _logs = ListQueue<DeveloperLogEntry>(maxLogs);

  List<DeveloperLogEntry> get logs => List.unmodifiable(_logs.toList().reversed);

  int get totalCount => _logs.length;

  int get errorCount =>
      _logs.where((l) => l.level == DeveloperLogLevel.error).length;

  int get warnCount =>
      _logs.where((l) => l.level == DeveloperLogLevel.warn).length;

  void log(
    String message, {
    String tag = 'App',
    DeveloperLogLevel level = DeveloperLogLevel.info,
    String? details,
  }) {
    if (_logs.length >= maxLogs) {
      _logs.removeFirst();
    }
    _logs.addLast(
      DeveloperLogEntry(
        timestamp: DateTime.now(),
        level: level,
        tag: tag,
        message: message,
        details: details,
      ),
    );
  }

  void info(String message, {String tag = 'App', String? details}) {
    log(message, tag: tag, level: DeveloperLogLevel.info, details: details);
  }

  void warn(String message, {String tag = 'App', String? details}) {
    log(message, tag: tag, level: DeveloperLogLevel.warn, details: details);
  }

  void error(String message, {String tag = 'App', String? details}) {
    log(message, tag: tag, level: DeveloperLogLevel.error, details: details);
  }

  void clear() {
    _logs.clear();
  }

  String exportFormattedText() {
    if (_logs.isEmpty) return 'No logs recorded.';
    final buffer = StringBuffer();
    buffer.writeln('=== Sukkur Salah Developer Logs ===');
    buffer.writeln('Exported: ${DateTime.now().toIso8601String()}');
    buffer.writeln('Total: ${_logs.length} | Errors: $errorCount | Warnings: $warnCount\n');
    for (final l in _logs) {
      buffer.writeln('[${l.timeFormatted}] [${l.levelLabel}] [${l.tag}] ${l.message}');
      if (l.details != null && l.details!.isNotEmpty) {
        buffer.writeln('  Details: ${l.details}');
      }
    }
    return buffer.toString();
  }
}
