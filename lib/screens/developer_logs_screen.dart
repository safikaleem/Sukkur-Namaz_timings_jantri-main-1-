import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../services/developer_log_service.dart';
import '../utils/app_theme.dart';

class DeveloperLogsScreen extends StatefulWidget {
  const DeveloperLogsScreen({super.key});

  @override
  State<DeveloperLogsScreen> createState() => _DeveloperLogsScreenState();
}

class _DeveloperLogsScreenState extends State<DeveloperLogsScreen> {
  String _searchQuery = '';
  String _selectedFilter = 'all'; // 'all', 'error', 'warn', 'alarm', 'sync'
  final TextEditingController _searchController = TextEditingController();

  bool get _isUrdu => ['urdu', 'sindhi', 'arabic', 'persian'].contains(
        Provider.of<SettingsProvider>(context, listen: false).language,
      );

  String _t(String en, String ur) => _isUrdu ? ur : en;
  String? get _urduFont =>
      _isUrdu ? AppTheme.getFontForLanguage(context, 'urdu') : null;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<DeveloperLogEntry> _getFilteredLogs(List<DeveloperLogEntry> allLogs) {
    return allLogs.where((entry) {
      if (_selectedFilter == 'error' &&
          entry.level != DeveloperLogLevel.error) {
        return false;
      }
      if (_selectedFilter == 'warn' && entry.level != DeveloperLogLevel.warn) {
        return false;
      }
      if (_selectedFilter == 'alarm' &&
          !entry.tag.toLowerCase().contains('alarm') &&
          !entry.tag.toLowerCase().contains('adhan')) {
        return false;
      }
      if (_selectedFilter == 'sync' &&
          !entry.tag.toLowerCase().contains('sync') &&
          !entry.tag.toLowerCase().contains('gist')) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final inMsg = entry.message.toLowerCase().contains(q);
        final inTag = entry.tag.toLowerCase().contains(q);
        final inDetails = entry.details?.toLowerCase().contains(q) ?? false;
        if (!inMsg && !inTag && !inDetails) return false;
      }
      return true;
    }).toList();
  }

  void _copyAllLogs() {
    final text = DeveloperLogService.instance.exportFormattedText();
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _t('Logs copied to clipboard!', 'لاگز کلپ بورڈ پر کاپی ہو گئے!'),
          style: TextStyle(fontFamily: _urduFont),
        ),
        backgroundColor: const Color(0xFF1B4332),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmClearLogs() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          _t('Clear All Logs?', 'تمام لاگز صاف کریں؟'),
          style: TextStyle(fontFamily: _urduFont, fontWeight: FontWeight.bold),
        ),
        content: Text(
          _t(
            'This will clear all in-memory diagnostic events for this session.',
            'اس سے اس سیشن کے تمام لائیو لاگز صاف ہو جائیں گے۔',
          ),
          style: TextStyle(fontFamily: _urduFont, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('Cancel', 'منسوخ'), style: TextStyle(fontFamily: _urduFont)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_t('Clear', 'صاف کریں'), style: TextStyle(fontFamily: _urduFont)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() {
        DeveloperLogService.instance.clear();
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _t('All logs cleared.', 'تمام لاگز صاف کر دیے گئے۔'),
              style: TextStyle(fontFamily: _urduFont),
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allLogs = DeveloperLogService.instance.logs;
    final filteredLogs = _getFilteredLogs(allLogs);
    final errorCount = DeveloperLogService.instance.errorCount;
    final warnCount = DeveloperLogService.instance.warnCount;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0D1416) : const Color(0xFFF4F6F8),
      appBar: AppBar(
        title: Text(
          _t('System & Error Logs', 'سسٹم اور ایرر لاگز'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            fontFamily: _urduFont,
          ),
        ),
        backgroundColor: isDark ? const Color(0xFF141F21) : const Color(0xFF00796B),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: _t('Copy All Logs', 'تمام لاگز کاپی کریں'),
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: allLogs.isNotEmpty ? _copyAllLogs : null,
          ),
          IconButton(
            tooltip: _t('Clear Logs', 'لاگز صاف کریں'),
            icon: const Icon(Icons.delete_sweep_rounded, size: 21),
            onPressed: allLogs.isNotEmpty ? _confirmClearLogs : null,
          ),
          IconButton(
            tooltip: _t('Refresh', 'تازہ کریں'),
            icon: const Icon(Icons.refresh_rounded, size: 21),
            onPressed: () => setState(() {}),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Stats Summary Bar ─────────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: isDark ? const Color(0xFF141F21) : Colors.white,
            child: Row(
              children: [
                _buildStatPill(
                  label: _t('Total', 'کل لاگز'),
                  count: allLogs.length,
                  color: isDark ? Colors.white70 : Colors.black87,
                  bg: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  label: _t('Errors', 'ایرر'),
                  count: errorCount,
                  color: const Color(0xFFE53935),
                  bg: const Color(0xFFE53935).withValues(alpha: 0.12),
                ),
                const SizedBox(width: 8),
                _buildStatPill(
                  label: _t('Warnings', 'وارننگ'),
                  count: warnCount,
                  color: const Color(0xFFD97706),
                  bg: const Color(0xFFD97706).withValues(alpha: 0.12),
                ),
                const Spacer(),
                Text(
                  _t('Max 100 entries', 'زیادہ سے زیادہ 100 لاگز'),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontFamily: _urduFont,
                  ),
                ),
              ],
            ),
          ),

          // ── Search & Filter Row ───────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            color: isDark ? const Color(0xFF10191B) : const Color(0xFFF9FAFB),
            child: Column(
              children: [
                SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(fontSize: 13),
                    decoration: InputDecoration(
                      hintText: _t('Search logs (keyword, tag, code)...', 'لاگز تلاش کریں...'),
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white38 : Colors.black38,
                        fontFamily: _urduFont,
                      ),
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1A2628) : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                      ),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('all', _t('All', 'سب'), allLogs.length),
                      const SizedBox(width: 6),
                      _buildFilterChip('error', _t('Errors', 'ایرر'), errorCount),
                      const SizedBox(width: 6),
                      _buildFilterChip('warn', _t('Warnings', 'وارننگ'), warnCount),
                      const SizedBox(width: 6),
                      _buildFilterChip('alarm', _t('Alarms & Adhan', 'الارم اور اذان')),
                      const SizedBox(width: 6),
                      _buildFilterChip('sync', _t('Sync & Cloud', 'سنک اور کلاؤڈ')),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, thickness: 0.5),

          // ── Log List ──────────────────────────────────────────────────
          Expanded(
            child: filteredLogs.isEmpty
                ? _buildEmptyState(isDark)
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filteredLogs.length,
                    itemBuilder: (ctx, idx) => _LogCard(
                      entry: filteredLogs[idx],
                      isDark: isDark,
                      urduFont: _urduFont,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatPill({
    required String label,
    required int count,
    required Color color,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontFamily: _urduFont,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, [int? count]) {
    final isSelected = _selectedFilter == key;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ChoiceChip(
      label: Text(
        count != null ? '$label ($count)' : label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87),
          fontFamily: _urduFont,
        ),
      ),
      selected: isSelected,
      selectedColor: const Color(0xFF00796B),
      backgroundColor: isDark ? const Color(0xFF182325) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isSelected ? Colors.transparent : (isDark ? Colors.white10 : Colors.black12),
        ),
      ),
      onSelected: (_) => setState(() => _selectedFilter = key),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.task_alt_rounded,
            size: 48,
            color: isDark ? Colors.white24 : Colors.black26,
          ),
          const SizedBox(height: 12),
          Text(
            _t('No logs matching filter', 'کوئی لاگ موجود نہیں ہے'),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white60 : Colors.black54,
              fontFamily: _urduFont,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _t(
              'Runtime events, sync tasks & alarms will record here.',
              'ایپ کے تمام لائیو ایونٹس اور پس منظر کے کام یہاں ریکارڈ ہوں گے۔',
            ),
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? Colors.white38 : Colors.black38,
              fontFamily: _urduFont,
            ),
          ),
        ],
      ),
    );
  }
}

class _LogCard extends StatefulWidget {
  final DeveloperLogEntry entry;
  final bool isDark;
  final String? urduFont;

  const _LogCard({
    required this.entry,
    required this.isDark,
    this.urduFont,
  });

  @override
  State<_LogCard> createState() => _LogCardState();
}

class _LogCardState extends State<_LogCard> {
  bool _expanded = false;

  Color get _levelColor {
    switch (widget.entry.level) {
      case DeveloperLogLevel.info:
        return const Color(0xFF00796B);
      case DeveloperLogLevel.warn:
        return const Color(0xFFD97706);
      case DeveloperLogLevel.error:
        return const Color(0xFFE53935);
    }
  }

  IconData get _levelIcon {
    switch (widget.entry.level) {
      case DeveloperLogLevel.info:
        return Icons.info_outline_rounded;
      case DeveloperLogLevel.warn:
        return Icons.warning_amber_rounded;
      case DeveloperLogLevel.error:
        return Icons.error_outline_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _levelColor;
    final hasDetails =
        widget.entry.details != null && widget.entry.details!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: widget.entry.level == DeveloperLogLevel.error
              ? color.withValues(alpha: 0.4)
              : (widget.isDark ? Colors.white10 : Colors.black12),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: widget.isDark ? 0.15 : 0.03),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: hasDetails ? () => setState(() => _expanded = !_expanded) : null,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top line: Level badge + Tag + Time + Expand arrow
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_levelIcon, size: 12, color: color),
                        const SizedBox(width: 3),
                        Text(
                          widget.entry.levelLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.isDark
                          ? Colors.white10
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      widget.entry.tag,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: widget.isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    widget.entry.timeFormatted,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: widget.isDark ? Colors.white38 : Colors.black45,
                    ),
                  ),
                  if (hasDetails) ...[
                    const SizedBox(width: 4),
                    Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: widget.isDark ? Colors.white38 : Colors.black45,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              // Message
              Text(
                widget.entry.message,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: widget.isDark ? Colors.white : Colors.black87,
                ),
              ),
              // Expandable stack trace or error details
              if (_expanded && hasDetails) ...[
                const Divider(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: widget.isDark
                        ? Colors.black.withValues(alpha: 0.3)
                        : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SelectableText(
                    widget.entry.details!,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: widget.isDark ? Colors.white70 : Colors.black87,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
