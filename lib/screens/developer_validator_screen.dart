import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../services/developer_validator_service.dart';
import '../utils/app_theme.dart';

class DeveloperValidatorScreen extends StatefulWidget {
  const DeveloperValidatorScreen({super.key});

  @override
  State<DeveloperValidatorScreen> createState() => _DeveloperValidatorScreenState();
}

class _DeveloperValidatorScreenState extends State<DeveloperValidatorScreen> {
  DataIntegrityReport? _report;
  bool _isRunning = false;
  String _selectedFilter = 'all'; // 'all', 'error', 'warning', 'jantri', 'masjid'

  @override
  void initState() {
    super.initState();
    _runAudit();
  }

  Future<void> _runAudit() async {
    setState(() => _isRunning = true);
    final report = await DeveloperValidatorService.instance.runFullAudit();
    if (mounted) {
      setState(() {
        _report = report;
        _isRunning = false;
      });
    }
  }

  void _copyReport() {
    if (_report == null) return;
    Clipboard.setData(ClipboardData(text: _report!.exportFormattedText()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Audit Report copied to clipboard!'),
        backgroundColor: Color(0xFF00897B),
        duration: Duration(seconds: 2),
      ),
    );
  }

  List<AuditIssue> get _filteredIssues {
    if (_report == null) return [];
    switch (_selectedFilter) {
      case 'error':
        return _report!.issues.where((i) => i.severity == AuditSeverity.error).toList();
      case 'warning':
        return _report!.issues.where((i) => i.severity == AuditSeverity.warning).toList();
      case 'jantri':
        return _report!.issues.where((i) => i.category.toLowerCase() == 'jantri').toList();
      case 'masjid':
        return _report!.issues.where((i) => i.category.toLowerCase() == 'masjid').toList();
      default:
        return _report!.issues;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final urduFont = AppTheme.getFontForLanguage(context, 'urdu');

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D1416) : const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: Text(
          'Data Integrity & Validator',
          style: TextStyle(
            fontFamily: urduFont,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: isDark ? const Color(0xFF141F21) : const Color(0xFF004D40),
        elevation: 0,
        actions: [
          if (_report != null)
            IconButton(
              icon: const Icon(Icons.copy_all_rounded),
              tooltip: 'Copy Audit Report',
              onPressed: _copyReport,
            ),
          IconButton(
            icon: _isRunning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: 'Re-Run Audit',
            onPressed: _isRunning ? null : _runAudit,
          ),
        ],
      ),
      body: _isRunning && _report == null
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFF00BFA5)),
                  SizedBox(height: 16),
                  Text('Auditing 365 Days of Jantri & Masajid Directory...', style: TextStyle(color: Colors.white70)),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildSummaryCard(isDark, urduFont),
                const SizedBox(height: 16),
                _buildFilterChips(isDark),
                const SizedBox(height: 16),
                _buildIssuesList(isDark),
              ],
            ),
    );
  }

  Widget _buildSummaryCard(bool isDark, String? urduFont) {
    if (_report == null) return const SizedBox.shrink();

    final isHealthy = _report!.isHealthy;
    final errorCount = _report!.errorCount;
    final warningCount = _report!.warningCount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isHealthy ? const Color(0xFF00BFA5) : const Color(0xFFE53935),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isHealthy ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                color: isHealthy ? const Color(0xFF00BFA5) : const Color(0xFFE53935),
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isHealthy ? 'ALL INTEGRITY CHECKS PASSED' : 'DATA INTEGRITY ISSUES FOUND',
                  style: TextStyle(
                    fontFamily: urduFont,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: isHealthy ? const Color(0xFF00BFA5) : const Color(0xFFE53935),
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildMetric('Days Audited', '${_report!.daysChecked}', const Color(0xFF00BFA5), isDark),
              _buildMetric('Masajid', '${_report!.masajidChecked}', const Color(0xFF1976D2), isDark),
              _buildMetric('Errors', '$errorCount', errorCount > 0 ? const Color(0xFFE53935) : (isDark ? Colors.white60 : Colors.black45), isDark),
              _buildMetric('Warnings', '$warningCount', warningCount > 0 ? const Color(0xFFFFA000) : (isDark ? Colors.white60 : Colors.black45), isDark),
            ],
          ),
          const Divider(height: 24, thickness: 0.8),
          Text(
            'Audited at: ${DateFormat('hh:mm:ss a, dd MMM yyyy').format(_report!.timestamp)}',
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white38 : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetric(String label, String value, Color color, bool isDark) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white54 : Colors.black54,
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChips(bool isDark) {
    final chips = [
      {'key': 'all', 'label': 'All (${_report?.issues.length ?? 0})'},
      {'key': 'error', 'label': 'Errors (${_report?.errorCount ?? 0})'},
      {'key': 'warning', 'label': 'Warnings (${_report?.warningCount ?? 0})'},
      {'key': 'jantri', 'label': 'Jantri 365'},
      {'key': 'masjid', 'label': 'Masajid'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: chips.map((c) {
          final isSelected = _selectedFilter == c['key'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(
                c['label']!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
                ),
              ),
              selected: isSelected,
              selectedColor: const Color(0xFF00796B),
              backgroundColor: isDark ? const Color(0xFF141F21) : Colors.white,
              onSelected: (_) {
                setState(() => _selectedFilter = c['key']!);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildIssuesList(bool isDark) {
    final issues = _filteredIssues;
    if (issues.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF141F21) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
        ),
        child: Column(
          children: [
            const Icon(Icons.verified_rounded, size: 52, color: Color(0xFF00BFA5)),
            const SizedBox(height: 12),
            Text(
              '100% Timing & Data Integrity Verified',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'No chronological sequence violations, invalid formats, or broken masjid links found.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white60 : Colors.black54,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: issues.map((issue) {
        final isError = issue.severity == AuditSeverity.error;
        final color = isError ? const Color(0xFFE53935) : const Color(0xFFFFA000);

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF141F21) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.5)),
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
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      issue.severityLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.blueGrey.withValues(alpha: 0.25)
                          : Colors.black.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      issue.category,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      issue.target,
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                issue.description,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white70 : Colors.black87,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
