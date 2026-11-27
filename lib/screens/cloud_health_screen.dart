import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/cloud_ping_service.dart';
import '../utils/app_theme.dart';

class CloudHealthScreen extends StatefulWidget {
  const CloudHealthScreen({super.key});

  @override
  State<CloudHealthScreen> createState() => _CloudHealthScreenState();
}

class _CloudHealthScreenState extends State<CloudHealthScreen> {
  CloudHealthSummary? _summary;
  bool _isPinging = false;

  @override
  void initState() {
    super.initState();
    _pingAll();
  }

  Future<void> _pingAll() async {
    setState(() => _isPinging = true);
    final summary = await CloudPingService.instance.pingAll();
    if (mounted) {
      setState(() {
        _summary = summary;
        _isPinging = false;
      });
    }
  }

  void _copyReport() {
    if (_summary == null) return;
    final buf = StringBuffer();
    buf.writeln('=== Sukkur Salah Cloud & Network Health Diagnostics ===');
    buf.writeln('Ping Timestamp: ${_summary!.timestamp.toIso8601String()}');
    buf.writeln('Overall: ${_summary!.allHealthy ? "ALL OPERATIONAL" : "DEGRADED / ISSUES"}');
    buf.writeln('Success: ${_summary!.successfulCount} / ${_summary!.results.length}\n');
    for (final r in _summary!.results) {
      buf.writeln('[${r.isSuccess ? "PASS" : "FAIL"}] ${r.name} - ${r.latencyMs}ms (${r.statusDescription})');
      if (r.rateLimitSummary.isNotEmpty) {
        buf.writeln('   Rate Limit: ${r.rateLimitSummary}');
      }
      if (r.errorMessage != null) {
        buf.writeln('   Error: ${r.errorMessage}');
      }
    }
    Clipboard.setData(ClipboardData(text: buf.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Network diagnostic report copied to clipboard!'),
        backgroundColor: Color(0xFF00897B),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final urduFont = AppTheme.getFontForLanguage(context, 'urdu');

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D1416) : const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: Text(
          'Cloud & Network Health',
          style: TextStyle(
            fontFamily: urduFont,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: isDark ? const Color(0xFF141F21) : const Color(0xFF004D40),
        elevation: 0,
        actions: [
          if (_summary != null)
            IconButton(
              icon: const Icon(Icons.copy_all_rounded),
              tooltip: 'Copy Diagnostic Report',
              onPressed: _copyReport,
            ),
          IconButton(
            icon: _isPinging
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: 'Ping Endpoints Now',
            onPressed: _isPinging ? null : _pingAll,
          ),
        ],
      ),
      body: _isPinging && _summary == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(color: Color(0xFF00BFA5)),
                  const SizedBox(height: 16),
                  Text(
                    'Pinging Cloud Services & Testing Latency...',
                    style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
                  ),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummaryBanner(isDark, urduFont),
                const SizedBox(height: 20),
                Text(
                  'SYNC & CLOUD ENDPOINTS',
                  style: TextStyle(
                    fontFamily: urduFont,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 1.1,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 10),
                if (_summary != null)
                  ..._summary!.results.map((r) => _buildEndpointCard(r, isDark)),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _isPinging ? null : _pingAll,
                  icon: _isPinging
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.network_ping_rounded, color: Colors.white),
                  label: const Text(
                    'Ping All Endpoints Now',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00796B),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSummaryBanner(bool isDark, String? urduFont) {
    if (_summary == null) return const SizedBox.shrink();

    final allHealthy = _summary!.allHealthy;
    final color = allHealthy ? const Color(0xFF00BFA5) : const Color(0xFFFFA000);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 8,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Icon(
              allHealthy ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
              color: color,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  allHealthy ? 'ALL CLOUD SERVICES OPERATIONAL' : 'SOME SERVICES UNREACHABLE',
                  style: TextStyle(
                    fontFamily: urduFont,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: color,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_summary!.successfulCount} of ${_summary!.results.length} reachable • ${DateFormat('hh:mm:ss a').format(_summary!.timestamp)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEndpointCard(EndpointPingResult r, bool isDark) {
    final color = r.isSuccess ? const Color(0xFF00BFA5) : const Color(0xFFE53935);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  r.name,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${r.latencyMs} ms',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            r.url,
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            r.statusDescription,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: r.isSuccess
                  ? (isDark ? const Color(0xFF80CBC4) : const Color(0xFF00796B))
                  : Colors.redAccent,
            ),
          ),
          if (r.rateLimitSummary.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF004D40).withValues(alpha: 0.4)
                    : const Color(0xFFE0F2F1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF00BFA5).withValues(alpha: isDark ? 0.3 : 0.5),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.speed_rounded, size: 14, color: Color(0xFF00BFA5)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Rate Limit Quota: ${r.rateLimitSummary}',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? const Color(0xFF80CBC4) : const Color(0xFF00695C),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
