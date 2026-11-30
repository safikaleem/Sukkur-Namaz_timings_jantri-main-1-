import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import 'hijri_calendar_screen.dart';
import 'mosque_finder_screen.dart';

class IslamicToolsScreen extends StatelessWidget {
  const IslamicToolsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = settings.unifiedTheme == UnifiedTheme.defaultLight
        ? const Color(0xFF1B4332)
        : theme.colorScheme.primary;
    final onPrimary =
        ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
            ? Colors.white
            : Colors.black;

    final tools = [
      _ToolEntry(
        icon: Icons.calendar_month_rounded,
        color: primary,
        title: settings.translate(
          'Islamic Hijri Calendar',
          'اسلامی ہجری تقویم و ایام',
          'اسلامي هجري تقويم ۽ ڏينهن',
          'التقويم والأحداث الهجرية',
        ),
        subtitle: settings.translate(
          'View Hijri dates, Islamic months & important events',
          'ہجری تاریخیں، اسلامی مہینے اور اہم ایام دیکھیں',
          'هجري تاريخون، اسلامي مهينا ۽ اهم ڏينهن ڏسو',
          'عرض التواريخ والشهور والمناسبات الهجرية',
        ),
        destination: const HijriCalendarScreen(),
      ),
      _ToolEntry(
        icon: Icons.mosque_rounded,
        color: primary,
        title: settings.translate(
          'Nearby Masjid Finder',
          'قریب ترین مساجد',
          'ويجهيون مسجدون',
          'مساجد قريبة',
        ),
        subtitle: settings.translate(
          'Find mosques near your current location on maps',
          'نقشے پر اپنے مقام کے قریب مساجد تلاش کریں',
          'نقشي تي پنهنجي جاءِ ويجهو مسجدون ڳوليو',
          'ابحث عن المساجد القريبة من موقعك على الخريطة',
        ),
        destination: const MosqueFinderScreen(),
      ),
    ];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          settings.translate(
            'Islamic Tools',
            'اسلامی ٹولز',
            'اسلامي اوزار',
            'الأدوات الإسلامية',
          ),
        ),
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14, left: 4, right: 4),
              child: Text(
                settings.translate(
                  'Daily Islamic utilities and calculators',
                  'روزمرہ کے اسلامی ٹولز اور کیلکولیٹرز',
                  'روزانه جا اسلامي اوزار ۽ ڪيلڪيوليٽر',
                  'أدوات وحاسبات إسلامية يومية',
                ),
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
            ...tools.map(
              (tool) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _ToolCard(tool: tool, isDark: isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolEntry {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget destination;

  const _ToolEntry({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.destination,
  });
}

class _ToolCard extends StatelessWidget {
  final _ToolEntry tool;
  final bool isDark;

  const _ToolCard({required this.tool, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cardColor = theme.cardColor;
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => tool.destination),
          );
        },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: tool.color.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(tool.icon, color: tool.color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tool.subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: isDark ? Colors.white54 : Colors.black45,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
