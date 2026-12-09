import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/masjid_photo_service.dart';
import '../utils/app_theme.dart';

/// Reusable Masjid Exterior Photo upload / preview / remove box
/// used by both Imams (after PIN verification) and Developer Mode.
class MasjidPhotoManagerBox extends StatefulWidget {
  final String masjidId;
  final String masjidName;
  final String language;
  final bool isDeveloper;
  final VoidCallback? onChanged;

  const MasjidPhotoManagerBox({
    super.key,
    required this.masjidId,
    required this.masjidName,
    required this.language,
    required this.isDeveloper,
    this.onChanged,
  });

  @override
  State<MasjidPhotoManagerBox> createState() => _MasjidPhotoManagerBoxState();
}

class _MasjidPhotoManagerBoxState extends State<MasjidPhotoManagerBox> {
  bool _busy = false;

  Future<void> _pick(ImageSource source) async {
    if (widget.masjidId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter Masjid name/ID first.')),
      );
      return;
    }
    setState(() => _busy = true);
    final res = await MasjidPhotoService.instance.pickAndUploadPhoto(
      masjidId: widget.masjidId,
      masjidName: widget.masjidName,
      source: source,
      isDeveloper: widget.isDeveloper,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.message != 'cancelled') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message),
          backgroundColor: res.success ? const Color(0xFF1B4332) : Colors.red.shade700,
        ),
      );
      if (res.success) widget.onChanged?.call();
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    final res = await MasjidPhotoService.instance.removePhoto(
      masjidId: widget.masjidId,
      masjidName: widget.masjidName,
      isDeveloper: widget.isDeveloper,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.success ? const Color(0xFF1B4332) : Colors.red.shade700,
      ),
    );
    if (res.success) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lang = widget.language;
    final isRtl = lang == 'urdu' || lang == 'sindhi' || lang == 'arabic' || lang == 'persian';
    final font = AppTheme.getFontForLanguage(context, lang);
    final record = MasjidPhotoService.instance.getPhoto(widget.masjidId);
    final hasPhoto = record != null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.photo_camera_rounded, size: 18, color: Color(0xFF10B981)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  MasjidPhotoService.uiLabel(lang, 'title'),
                  style: TextStyle(
                    fontSize: lang == 'urdu' ? 16 : 13.5,
                    fontWeight: FontWeight.bold,
                    fontFamily: font,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),
              if (hasPhoto && record.uploadedBy == 'imam')
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Imam',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (hasPhoto)
            GestureDetector(
              onTap: () => MasjidPhotoService.showFullPhotoDialog(context, record.bytes, widget.masjidName),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  children: [
                    Image.memory(
                      record.bytes,
                      height: 130,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      cacheWidth: 640,
                      gaplessPlayback: true,
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          MasjidPhotoService.uiLabel(lang, 'tap_zoom'),
                          style: TextStyle(color: Colors.white, fontSize: 10, fontFamily: font),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (hasPhoto) const SizedBox(height: 10),
          // 10-language exterior photo & no living beings reminder
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFFF59E0B).withValues(alpha: 0.12)
                  : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFFD97706)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    MasjidPhotoService.photoGuidelineNote(lang),
                    textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
                    style: TextStyle(
                      fontSize: lang == 'urdu' ? 14.5 : 11.5,
                      height: lang == 'urdu' ? 1.45 : 1.35,
                      fontFamily: font,
                      color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_busy)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _pick(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_rounded, size: 16),
                  label: Text(
                    MasjidPhotoService.uiLabel(lang, 'camera'),
                    style: TextStyle(fontSize: lang == 'urdu' ? 14 : 12, fontFamily: font),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: () => _pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_rounded, size: 16),
                  label: Text(
                    MasjidPhotoService.uiLabel(lang, 'gallery'),
                    style: TextStyle(fontSize: lang == 'urdu' ? 14 : 12, fontFamily: font),
                  ),
                ),
                if (hasPhoto)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade600,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                    onPressed: _remove,
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: Text(
                      MasjidPhotoService.uiLabel(lang, 'remove'),
                      style: TextStyle(fontSize: lang == 'urdu' ? 14 : 12, fontFamily: font),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
