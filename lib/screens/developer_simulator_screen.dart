import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/notification_service.dart';
import '../services/widget_service.dart';
import '../utils/app_theme.dart';

/// Developer Screen: Android Home Screen Widgets Lab & Diagnostics
class DeveloperSimulatorScreen extends StatefulWidget {
  const DeveloperSimulatorScreen({super.key});

  @override
  State<DeveloperSimulatorScreen> createState() => _DeveloperSimulatorScreenState();
}

class _DeveloperSimulatorScreenState extends State<DeveloperSimulatorScreen> {
  Map<String, dynamic> _widgetPayload = {};
  bool _isLoadingPayload = false;
  bool _isRefreshingWidgets = false;

  @override
  void initState() {
    super.initState();
    _loadPayload();
  }

  Future<void> _loadPayload() async {
    setState(() => _isLoadingPayload = true);
    final payload = await WidgetService.getWidgetPayloadSnapshot();
    if (mounted) {
      setState(() {
        _widgetPayload = payload;
        _isLoadingPayload = false;
      });
    }
  }

  Future<void> _forceRefreshWidgets() async {
    setState(() => _isRefreshingWidgets = true);
    try {
      await WidgetService.updateWidget();
      await NotificationService.instance.updateLiveCountdownNotification();
      await _loadPayload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All 7 Android widgets & notifications force-refreshed successfully!'),
            backgroundColor: Color(0xFF00897B),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to refresh widgets: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshingWidgets = false);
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
          'Android Widgets Lab',
          style: TextStyle(
            fontFamily: urduFont,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: isDark ? const Color(0xFF141F21) : const Color(0xFF004D40),
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Force Refresh All',
            icon: _isRefreshingWidgets
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.sync_rounded),
            onPressed: _isRefreshingWidgets ? null : _forceRefreshWidgets,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Action Bar: Force Refresh Button
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _isRefreshingWidgets ? null : _forceRefreshWidgets,
                  icon: _isRefreshingWidgets
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.sync_rounded, color: Colors.white),
                  label: const Text(
                    'Force Refresh All Widgets Now',
                    style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00796B),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filledTonal(
                tooltip: 'Copy Payload JSON',
                icon: const Icon(Icons.copy_all_rounded),
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(
                      text: const JsonEncoder.withIndent('  ').convert(_widgetPayload),
                    ),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Widget payload JSON copied to clipboard!'),
                      backgroundColor: Color(0xFF00796B),
                    ),
                  );
                },
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Android Providers List Header
          Text(
            'REGISTERED ANDROID PROVIDERS (7 SIZES)',
            style: TextStyle(
              fontFamily: urduFont,
              fontWeight: FontWeight.bold,
              fontSize: 12,
              letterSpacing: 1.1,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),

          Container(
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
              children: WidgetService.androidProviders.asMap().entries.map((entry) {
                final idx = entry.key;
                final p = entry.value;
                final shortName = p.replaceAll('pk.sukkur.salah.', '');
                final isLast = idx == WidgetService.androidProviders.length - 1;

                return Column(
                  children: [
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.check_circle_outline_rounded,
                        color: Color(0xFF00BFA5),
                        size: 18,
                      ),
                      title: Text(
                        shortName,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                      subtitle: Text(
                        p,
                        style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.white38 : Colors.black45,
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00BFA5).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Active',
                          style: TextStyle(
                            fontSize: 10,
                            color: Color(0xFF00BFA5),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (!isLast) const Divider(height: 1, thickness: 0.5, indent: 48),
                  ],
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 24),

          // Payload Key-Value Inspector Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'LIVE WIDGET PAYLOAD (SHARED PREFS)',
                style: TextStyle(
                  fontFamily: urduFont,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  letterSpacing: 1.1,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 18),
                tooltip: 'Reload payload',
                onPressed: _isLoadingPayload ? null : _loadPayload,
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_isLoadingPayload)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_widgetPayload.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141F21) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
              ),
              child: Text(
                'No widget payload saved yet. Tap "Force Refresh All Widgets Now" to generate payload.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white54 : Colors.black54,
                ),
              ),
            )
          else
            Container(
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
                children: _widgetPayload.entries.toList().asMap().entries.map((entry) {
                  final idx = entry.key;
                  final item = entry.value;
                  final isLast = idx == _widgetPayload.length - 1;

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 4,
                              child: Text(
                                item.key,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFF80CBC4) : const Color(0xFF00796B),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 5,
                              child: Text(
                                '${item.value}',
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isLast) const Divider(height: 1, thickness: 0.5),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
