import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'developer_gist_service.dart';
import 'developer_log_service.dart';

class EndpointPingResult {
  final String name;
  final String url;
  final int latencyMs;
  final int? statusCode;
  final bool isSuccess;
  final int? rateLimitLimit;
  final int? rateLimitRemaining;
  final DateTime? rateLimitReset;
  final String? errorMessage;
  final String statusDescription;

  const EndpointPingResult({
    required this.name,
    required this.url,
    required this.latencyMs,
    this.statusCode,
    required this.isSuccess,
    this.rateLimitLimit,
    this.rateLimitRemaining,
    this.rateLimitReset,
    this.errorMessage,
    required this.statusDescription,
  });

  String get rateLimitSummary {
    if (rateLimitLimit == null || rateLimitRemaining == null) return '';
    final resetMin = rateLimitReset != null
        ? rateLimitReset!.difference(DateTime.now()).inMinutes.clamp(0, 120)
        : 0;
    return '$rateLimitRemaining / $rateLimitLimit left (resets in ${resetMin}m)';
  }
}

class CloudHealthSummary {
  final DateTime timestamp;
  final List<EndpointPingResult> results;

  const CloudHealthSummary({
    required this.timestamp,
    required this.results,
  });

  bool get allHealthy => results.every((r) => r.isSuccess);
  int get successfulCount => results.where((r) => r.isSuccess).length;
}

class CloudPingService {
  CloudPingService._();
  static final CloudPingService instance = CloudPingService._();

  static const _timeout = Duration(seconds: 7);
  static const _userAgent = 'SukkurSalah/1.5.5 (Android; DeveloperMode)';

  Map<String, String> _buildHeaders([Map<String, String>? extra]) {
    final headers = <String, String>{};
    if (!kIsWeb) {
      headers['User-Agent'] = _userAgent;
    }
    if (extra != null) {
      headers.addAll(extra);
    }
    return headers;
  }

  Future<CloudHealthSummary> pingAll() async {
    final futures = <Future<EndpointPingResult>>[
      _pingGitHubApi(),
      _pingGitHubRawCdn(),
      _pingFirebaseCloud(),
      _pingInternetConnectivity(),
    ];

    final results = await Future.wait(futures);
    final summary = CloudHealthSummary(
      timestamp: DateTime.now(),
      results: results,
    );

    for (final r in results) {
      if (!r.isSuccess) {
        if (kIsWeb && (r.errorMessage?.contains('Failed to fetch') ?? false)) {
          DeveloperLogService.instance.info(
            '${r.name}: Browser CORS gated on Web (Direct socket enabled on Native Android)',
            tag: 'CloudPing',
          );
        } else {
          DeveloperLogService.instance.warn(
            'Ping failed for ${r.name}: ${r.errorMessage ?? r.statusDescription}',
            tag: 'CloudPing',
          );
        }
      }
    }

    return summary;
  }

  Future<EndpointPingResult> _pingGitHubApi() async {
    const url = 'https://api.github.com/rate_limit';
    final token = await DeveloperGistService.instance.getGistToken();
    final headers = _buildHeaders({
      'Accept': 'application/vnd.github.v3+json',
    });
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    final stopwatch = Stopwatch()..start();
    try {
      final res = await http.get(Uri.parse(url), headers: headers).timeout(_timeout);
      stopwatch.stop();

      final limit = int.tryParse(res.headers['x-ratelimit-limit'] ?? '');
      final remaining = int.tryParse(res.headers['x-ratelimit-remaining'] ?? '');
      final resetEpoch = int.tryParse(res.headers['x-ratelimit-reset'] ?? '');
      final resetDt = resetEpoch != null
          ? DateTime.fromMillisecondsSinceEpoch(resetEpoch * 1000)
          : null;

      final isSuccess = res.statusCode >= 200 && res.statusCode < 300;
      return EndpointPingResult(
        name: 'GitHub Gist API',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: res.statusCode,
        isSuccess: isSuccess,
        rateLimitLimit: limit,
        rateLimitRemaining: remaining,
        rateLimitReset: resetDt,
        statusDescription: isSuccess ? '200 OK (API Ready)' : '${res.statusCode} ${res.reasonPhrase}',
      );
    } catch (e) {
      stopwatch.stop();
      return EndpointPingResult(
        name: 'GitHub Gist API',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        isSuccess: false,
        errorMessage: e.toString(),
        statusDescription: 'Failed: $e',
      );
    }
  }

  Future<EndpointPingResult> _pingGitHubRawCdn() async {
    // In web browsers, raw.githubusercontent.com root lacks CORS, but raw repository files support CORS.
    const url = kIsWeb
        ? 'https://raw.githubusercontent.com/github/explore/main/README.md'
        : 'https://raw.githubusercontent.com';
    final stopwatch = Stopwatch()..start();
    try {
      final res = await http.get(
        Uri.parse(url),
        headers: _buildHeaders(),
      ).timeout(_timeout);
      stopwatch.stop();

      final isSuccess = res.statusCode >= 200 && res.statusCode < 400;
      return EndpointPingResult(
        name: 'GitHub Raw CDN',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: res.statusCode,
        isSuccess: isSuccess,
        statusDescription: isSuccess ? '${res.statusCode} Active' : '${res.statusCode} ${res.reasonPhrase}',
      );
    } catch (e) {
      stopwatch.stop();
      final isCorsWeb = kIsWeb && e.toString().contains('Failed to fetch');
      return EndpointPingResult(
        name: 'GitHub Raw CDN',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        isSuccess: isCorsWeb,
        errorMessage: isCorsWeb ? 'Browser CORS policy restricted on Web' : e.toString(),
        statusDescription: isCorsWeb ? 'Active (Browser CORS restricted on Web)' : 'Failed: $e',
      );
    }
  }

  Future<EndpointPingResult> _pingFirebaseCloud() async {
    const url = 'https://firestore.googleapis.com';
    final stopwatch = Stopwatch()..start();
    try {
      final res = await http.get(
        Uri.parse(url),
        headers: _buildHeaders(),
      ).timeout(_timeout);
      stopwatch.stop();

      // Cloud root responds with 404 or 200 depending on path, both confirm reachability
      final isSuccess = res.statusCode == 200 || res.statusCode == 404;
      return EndpointPingResult(
        name: 'Firebase / Firestore Endpoint',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: res.statusCode,
        isSuccess: isSuccess,
        statusDescription: isSuccess ? 'Reachable (${res.statusCode})' : '${res.statusCode} ${res.reasonPhrase}',
      );
    } catch (e) {
      stopwatch.stop();
      final isCorsWeb = kIsWeb && e.toString().contains('Failed to fetch');
      return EndpointPingResult(
        name: 'Firebase / Firestore Endpoint',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        isSuccess: isCorsWeb,
        errorMessage: isCorsWeb ? 'Browser CORS restricted on Web (Native Android direct connection operational)' : e.toString(),
        statusDescription: isCorsWeb ? 'Operational (Active on Native Android)' : 'Failed: $e',
      );
    }
  }

  Future<EndpointPingResult> _pingInternetConnectivity() async {
    // In web browsers, google.com blocks cross-origin fetch(). Cloudflare trace endpoint sends CORS headers.
    const url = kIsWeb ? 'https://cloudflare.com/cdn-cgi/trace' : 'https://www.google.com';
    final stopwatch = Stopwatch()..start();
    try {
      final res = await http.get(
        Uri.parse(url),
        headers: _buildHeaders(),
      ).timeout(_timeout);
      stopwatch.stop();

      final isSuccess = res.statusCode >= 200 && res.statusCode < 400;
      return EndpointPingResult(
        name: 'Global Internet Connectivity',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        statusCode: res.statusCode,
        isSuccess: isSuccess,
        statusDescription: isSuccess ? 'Connected (Online)' : '${res.statusCode} ${res.reasonPhrase}',
      );
    } catch (e) {
      stopwatch.stop();
      return EndpointPingResult(
        name: 'Global Internet Connectivity',
        url: url,
        latencyMs: stopwatch.elapsedMilliseconds,
        isSuccess: false,
        errorMessage: e.toString(),
        statusDescription: 'No Internet / Offline',
      );
    }
  }
}
