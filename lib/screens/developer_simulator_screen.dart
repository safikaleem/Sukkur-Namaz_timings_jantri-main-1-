import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/timings_data.dart';
import '../services/notification_service.dart';
import '../services/widget_service.dart';
import '../utils/app_theme.dart';
import '../utils/prayer_state.dart';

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
  bool _isRebuildingCache = false;
  bool _isSyncingAlarms = false;

  // World City & Timezone Inspector
  String _locMode = 'sukkur';
  String _cityName = 'Sukkur';
  String _cityTimezone = 'Device Local';
  String _alertClock = 'city';
  int? _cacheYear;

  // Time Simulator (minutes since midnight, 0..1439)
  int _simMinutes = 0;

  @override
  void initState() {
    super.initState();
    final nowCity = TimingsData.instance.nowForTimings();
    _simMinutes = nowCity.hour * 60 + nowCity.minute;
    _loadPayload();
  }

  Future<void> _loadPayload() async {
    setState(() => _isLoadingPayload = true);
    final payload = await WidgetService.getWidgetPayloadSnapshot();
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _widgetPayload = payload;
        _locMode = prefs.getString('location_mode') ?? 'sukkur';
        _cityName = prefs.getString('city_name') ?? 'Sukkur';
        _cityTimezone = prefs.getString('city_timezone') ?? 'Device Local';
        _alertClock = prefs.getString(TimingsData.alertTimezoneKey) ?? 'city';
        _cacheYear = prefs.getInt('world_timings_cache_year');
        _isLoadingPayload = false;
      });
    }
  }

  Future<void> _rebuildWorldCache() async {
    setState(() => _isRebuildingCache = true);
    try {
      await TimingsData.instance.syncWorldTimingsToCache();
      await WidgetService.updateWidget();
      await _loadPayload();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('World timings cache rebuilt & widgets updated!'),
            backgroundColor: Color(0xFF00796B),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rebuild failed: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isRebuildingCache = false);
    }
  }

  Future<void> _syncNativeAlarms() async {
    setState(() => _isSyncingAlarms = true);
    try {
      if (!kIsWeb) {
        const channel = MethodChannel('pk.sukkur.salah/native_helper');
        await channel.invokeMethod('syncPrayerAlarms', {'force': true});
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Native PrayerAlarmGuardian synced successfully!'),
            backgroundColor: Color(0xFF00796B),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Native sync failed: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncingAlarms = false);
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
          SnackBar(
            content: Text('All ${WidgetService.androidProviders.length} Android widgets & notifications force-refreshed successfully!'),
            backgroundColor: const Color(0xFF00897B),
            duration: const Duration(seconds: 2),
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

          const SizedBox(height: 16),

          // World City & Timezone Inspector
          Text(
            'WORLD CITY & TIMEZONE INSPECTOR',
            style: TextStyle(
              fontFamily: urduFont,
              fontWeight: FontWeight.bold,
              fontSize: 12,
              letterSpacing: 1.1,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),
          _buildTimezoneInspectorCard(isDark),

          const SizedBox(height: 16),

          // Prayer-State Time Simulator
          Text(
            'PRAYER-STATE TIME SIMULATOR',
            style: TextStyle(
              fontFamily: urduFont,
              fontWeight: FontWeight.bold,
              fontSize: 12,
              letterSpacing: 1.1,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
          const SizedBox(height: 8),
          _buildTimeSimulatorCard(isDark),

          const SizedBox(height: 20),

          // Android Providers List Header
          Text(
            'REGISTERED ANDROID PROVIDERS (${WidgetService.androidProviders.length} WIDGETS)',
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

  Widget _buildTimezoneInspectorCard(bool isDark) {
    final phoneNow = DateTime.now();
    final cityNow = TimingsData.instance.nowForTimings();
    String fmtDt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} '
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kvRow('Location Mode', _locMode.toUpperCase(), isDark),
          _kvRow('Active City', _locMode == 'world' ? _cityName : 'Sukkur (Jantri)', isDark),
          _kvRow('City Timezone', _locMode == 'world' ? _cityTimezone : 'Asia/Karachi (Jantri)', isDark),
          _kvRow('Alert Clock', _alertClock, isDark),
          _kvRow('World Cache Year', '${_cacheYear ?? "Not cached"}', isDark),
          _kvRow('Phone Clock', fmtDt(phoneNow), isDark),
          _kvRow('City Clock', fmtDt(cityNow), isDark),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isRebuildingCache ? null : _rebuildWorldCache,
                  icon: _isRebuildingCache
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cached_rounded, size: 16),
                  label: const Text('Rebuild World Cache', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSyncingAlarms ? null : _syncNativeAlarms,
                  icon: _isSyncingAlarms
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.alarm_on_rounded, size: 16),
                  label: const Text('Sync Native Alarms', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kvRow(String k, String v, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54)),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSimulatorCard(bool isDark) {
    final base = TimingsData.instance.nowForTimings();
    final simDt = DateTime(base.year, base.month, base.day, _simMinutes ~/ 60, _simMinutes % 60);
    final timing = TimingsData.instance.timingFor(simDt);
    final state = timing != null ? computePrayerState(simDt, timing) : null;

    final h = (_simMinutes ~/ 60).toString().padLeft(2, '0');
    final m = (_simMinutes % 60).toString().padLeft(2, '0');
    String stateSummary = 'No timing data';
    if (state != null) {
      final sign = state.isElapsed ? '+' : '−';
      final dh = state.duration.inHours;
      final dm = state.duration.inMinutes.remainder(60);
      final durText = dh > 0 ? '${dh}h ${dm}m' : '${dm}m';
      stateSummary = '${state.prayer.name}  •  $sign$durText  (${state.prayer.displayTime} ${state.prayer.displayIsPm ? "PM" : "AM"})';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF141F21) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Simulated Time: $h:$m',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              TextButton(
                onPressed: () {
                  final n = TimingsData.instance.nowForTimings();
                  setState(() => _simMinutes = n.hour * 60 + n.minute);
                },
                child: const Text('Reset Now', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          Slider(
            value: _simMinutes.toDouble(),
            min: 0,
            max: 1439,
            divisions: 287,
            label: '$h:$m',
            onChanged: (v) => setState(() => _simMinutes = v.round()),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: (state?.isElapsed ?? false)
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.14)
                  : const Color(0xFF10B981).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              stateSummary,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: (state?.isElapsed ?? false)
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF10B981),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
