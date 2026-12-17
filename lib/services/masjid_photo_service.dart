import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_activity_service.dart';

// ── Background isolate helpers (keep heavy JSON/base64 work off the UI thread) ──

String _str(dynamic fields, String key, String def) {
  if (fields is! Map) return def;
  final v = fields[key];
  if (v is Map && v['stringValue'] != null) return v['stringValue'].toString();
  return def;
}

/// Parses the lightweight metadata list (no photo data) from Firestore.
List<Map<String, String>> _parsePhotoIndexIsolate(String body) {
  final out = <Map<String, String>>[];
  final data = json.decode(body);
  if (data is! Map || data['documents'] is! List) return out;
  for (final doc in data['documents'] as List) {
    if (doc is! Map) continue;
    final name = (doc['name'] ?? '').toString();
    if (name.isEmpty) continue;
    final fields = doc['fields'];
    out.add({
      'id': Uri.decodeComponent(name.split('/').last),
      'uploaded_by': _str(fields, 'uploaded_by', 'developer'),
      'updated_at': _str(fields, 'updated_at', ''),
      'masjid_name': _str(fields, 'masjid_name', ''),
    });
  }
  return out;
}

/// Parses a single photo document and decodes its image bytes.
Map<String, dynamic>? _parsePhotoDocIsolate(String body) {
  final doc = json.decode(body);
  if (doc is! Map) return null;
  final fields = doc['fields'];
  final b64 = _str(fields, 'photo_b64', '');
  if (b64.isEmpty) return {'empty': true};
  return {
    'bytes': base64Decode(b64),
    'uploaded_by': _str(fields, 'uploaded_by', 'developer'),
    'updated_at': _str(fields, 'updated_at', ''),
    'masjid_name': _str(fields, 'masjid_name', ''),
  };
}

/// Migrates the old single-string SharedPreferences cache (v1).
Map<String, Map<String, dynamic>> _parseLegacyCacheIsolate(String raw) {
  final out = <String, Map<String, dynamic>>{};
  final map = json.decode(raw);
  if (map is! Map) return out;
  for (final entry in map.entries) {
    final v = entry.value;
    if (v is! Map) continue;
    final b64 = (v['photo_b64'] ?? '').toString();
    if (b64.isEmpty) continue;
    try {
      out[entry.key.toString()] = {
        'bytes': base64Decode(b64),
        'uploaded_by': (v['uploaded_by'] ?? 'developer').toString(),
        'updated_at': (v['updated_at'] ?? '').toString(),
        'masjid_name': (v['masjid_name'] ?? '').toString(),
      };
    } catch (_) {}
  }
  return out;
}

String _encodeBase64Isolate(Uint8List bytes) => base64Encode(bytes);

class MasjidPhotoRecord {
  final String masjidId;
  final Uint8List bytes;
  final String uploadedBy; // 'imam' or 'developer'
  final String updatedAt;
  final String masjidName;

  const MasjidPhotoRecord({
    required this.masjidId,
    required this.bytes,
    required this.uploadedBy,
    required this.updatedAt,
    this.masjidName = '',
  });

  DateTime? get updatedAtLocal {
    if (updatedAt.isEmpty) return null;
    return DateTime.tryParse(updatedAt)?.toLocal();
  }

  /// Categorizes photo upload date for daily-wise grouping: 'today', 'yesterday', 'week', or 'older'.
  String get dayGroupKey {
    final dt = updatedAtLocal;
    if (dt == null) return 'older';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final photoDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(photoDay).inDays;
    if (diff <= 0) return 'today';
    if (diff == 1) return 'yesterday';
    if (diff <= 7) return 'week';
    return 'older';
  }

  /// Human-readable "Today • 04:10 PM" / "Yesterday • 08:30 PM" / "15 Dec 2026 • 02:15 PM".
  String formatWhenLabel({bool useUrdu = false}) {
    final dt = updatedAtLocal;
    if (dt == null) return updatedAt.isEmpty ? (useUrdu ? 'نامعلوم وقت' : 'Unknown time') : updatedAt;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final amPm = dt.hour >= 12 ? 'PM' : 'AM';
    final mm = dt.minute.toString().padLeft(2, '0');
    final timePart = '$h12:$mm $amPm';

    switch (dayGroupKey) {
      case 'today':
        return useUrdu ? 'آج • $timePart' : 'Today • $timePart';
      case 'yesterday':
        return useUrdu ? 'کل • $timePart' : 'Yesterday • $timePart';
      default:
        return '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.year} • $timePart';
    }
  }
}

/// Manages optional exterior photos for Masajid.
/// Stored as compressed JPEGs in Firestore (`masjid_photos/{masjidId}`) + local
/// SharedPreferences cache so both Imams (with PIN) and Developer can upload,
/// replace, or remove photos and all users see changes immediately.
class MasjidPhotoService extends ChangeNotifier {
  static final MasjidPhotoService instance = MasjidPhotoService._();
  MasjidPhotoService._();

  static const String _firestoreProjectId = 'sukkur-salah';
  static const String _collection = 'masjid_photos';
  static const String _legacyPrefCacheKey = 'cached_masjid_photos_v1';
  static const String _prefIndexKey = 'cached_masjid_photos_index_v2';
  static const String _prefSeenImamPhotosKey = 'developer_seen_imam_photos_v1';
  static const String _firestoreSeenDocUrl =
      'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/imam_activity/_developer_seen_photos';

  static Uri _collectionUri() => Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/$_collection?pageSize=300',
      );

  static Uri _docUri(String masjidId) => Uri.parse(
        'https://firestore.googleapis.com/v1/projects/$_firestoreProjectId/databases/(default)/documents/$_collection/${Uri.encodeComponent(masjidId)}',
      );

  final Map<String, MasjidPhotoRecord> _photos = {};
  final Map<String, String> _deletedAtTimestamps = {};
  final Map<String, String> _seenImamPhotoTimestamps = {};
  bool _seenLocalLoaded = false;
  Future<void>? _cacheLoadFuture;
  bool _isFetching = false;
  Directory? _photoDir;

  MasjidPhotoRecord? getPhoto(String masjidId) => _photos[masjidId];

  Uint8List? getPhotoBytes(String masjidId) => _photos[masjidId]?.bytes;

  bool hasPhoto(String masjidId) => _photos.containsKey(masjidId);

  bool isUploadedByImam(String masjidId) =>
      _photos[masjidId]?.uploadedBy == 'imam';

  /// True when an Imam uploaded/changed the photo AND the developer has not yet
  /// cleared/marked this specific upload timestamp as Seen.
  bool isUnseenImamPhoto(String masjidId) {
    final rec = _photos[masjidId];
    if (rec == null || rec.uploadedBy != 'imam') return false;
    final seenTs = _seenImamPhotoTimestamps[masjidId];
    if (seenTs == null || seenTs.isEmpty) return true;
    if (seenTs == rec.updatedAt) return false;
    final recDt = DateTime.tryParse(rec.updatedAt);
    final seenDt = DateTime.tryParse(seenTs);
    if (recDt != null && seenDt != null) {
      return recDt.isAfter(seenDt);
    }
    return true;
  }

  /// All Imam-uploaded photos (both unseen and previously seen), sorted newest first.
  List<MasjidPhotoRecord> get imamUploadedPhotos =>
      _photos.values.where((p) => p.uploadedBy == 'imam').toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  /// Only new/unseen Imam-uploaded photos that haven't been cleared by the developer yet.
  List<MasjidPhotoRecord> get unseenImamPhotos =>
      _photos.values
          .where((p) => p.uploadedBy == 'imam' && isUnseenImamPhoto(p.masjidId))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Future<void> _loadSeenLocal() async {
    if (_seenLocalLoaded) return;
    _seenLocalLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefSeenImamPhotosKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = json.decode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v != null && v.toString().isNotEmpty) {
              _seenImamPhotoTimestamps[k.toString()] = v.toString();
            }
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _saveSeenLocal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefSeenImamPhotosKey,
        json.encode(_seenImamPhotoTimestamps),
      );
    } catch (_) {}
  }

  Future<void> _syncSeenToFirestore() async {
    try {
      final body = json.encode({
        'fields': {
          'masjid_id': {'stringValue': '_developer_seen_photos'},
          'data': {'stringValue': json.encode(_seenImamPhotoTimestamps)},
          'updated_at': {'stringValue': DateTime.now().toUtc().toIso8601String()},
        },
      });
      await http
          .patch(
            Uri.parse(_firestoreSeenDocUrl),
            headers: const {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> _fetchSeenFromFirestore() async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final res = await http
          .get(
            Uri.parse('$_firestoreSeenDocUrl?t=$ts'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final fsData = json.decode(res.body);
        String? rawStr;
        if (fsData is Map<String, dynamic> &&
            fsData['fields'] is Map &&
            fsData['fields']['data'] is Map &&
            fsData['fields']['data']['stringValue'] != null) {
          rawStr = fsData['fields']['data']['stringValue'].toString();
        }
        if (rawStr != null && rawStr.isNotEmpty) {
          final decoded = json.decode(rawStr);
          if (decoded is Map) {
            bool changed = false;
            decoded.forEach((k, v) {
              final id = k.toString();
              final incomingTs = v?.toString() ?? '';
              if (incomingTs.isEmpty) return;
              final existingTs = _seenImamPhotoTimestamps[id];
              if (existingTs == null) {
                _seenImamPhotoTimestamps[id] = incomingTs;
                changed = true;
              } else if (existingTs != incomingTs) {
                final inDt = DateTime.tryParse(incomingTs);
                final exDt = DateTime.tryParse(existingTs);
                if (inDt != null && (exDt == null || inDt.isAfter(exDt))) {
                  _seenImamPhotoTimestamps[id] = incomingTs;
                  changed = true;
                }
              }
            });
            if (changed) {
              await _saveSeenLocal();
              notifyListeners();
            }
          }
        }
      }
    } catch (_) {}
  }

  /// Marks a single Imam-uploaded photo as Seen/Cleared (keeps the photo live for users,
  /// removes it from the purple unseen alert count until the Imam changes it again).
  Future<void> markImamPhotoSeen(String masjidId) async {
    await _loadSeenLocal();
    final rec = _photos[masjidId];
    final ts = (rec != null && rec.updatedAt.isNotEmpty)
        ? rec.updatedAt
        : DateTime.now().toUtc().toIso8601String();
    _seenImamPhotoTimestamps[masjidId] = ts;
    notifyListeners();
    await _saveSeenLocal();
    await _syncSeenToFirestore();
  }

  /// Clears all currently unseen Imam photos from the purple alert badge (keeps all photos live).
  Future<void> markAllImamPhotosSeen() async {
    await _loadSeenLocal();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final rec in imamUploadedPhotos) {
      _seenImamPhotoTimestamps[rec.masjidId] =
          rec.updatedAt.isNotEmpty ? rec.updatedAt : nowIso;
    }
    notifyListeners();
    await _saveSeenLocal();
    await _syncSeenToFirestore();
  }

  /// Reminder note in all 10 supported app languages.
  static String photoGuidelineNote(String language) {
    switch (language.toLowerCase()) {
      case 'urdu':
        return 'اپنی مسجد کی باہر کی تصویر لگائیں، تاکہ نئے نمازی کو مسجد تلاش کرنے میں آسانی ہو۔ دھیان رکھیے کہ جاندار کی تصویر نہ ہو۔';
      case 'sindhi':
        return 'پنهنجي مسجد جي ٻاهرين تصوير لڳايو، ته جيئن نون نمازين کي مسجد ڳولهڻ ۾ آساني ٿئي. ڌيان رکو ته جاندار جي تصوير نه هجي.';
      case 'arabic':
        return 'يرجى رفع صورة خارجية لمسجدك ليسهل على المصلين الجدد العثور عليه، مع التأكد من عدم وجود صور لذوات الأرواح.';
      case 'persian':
        return 'لطفاً عکس بیرونی مسجد خود را قرار دهید تا نمازگزاران جدید به آسانی مسجد را پیدا کنند. دقت کنید که تصویر موجود زنده در آن نباشد.';
      case 'turkish':
        return 'Yeni cemaatin camiyi kolayca bulabilmesi için caminizin dış görünüm fotoğrafını yükleyin. Fotoğrafta canlı (insan veya hayvan) bulunmamasına dikkat edin.';
      case 'french':
        return 'Veuillez ajouter une photo extérieure de votre mosquée afin que les nouveaux fidèles puissent la trouver facilement. Assurez-vous qu’aucun être vivant n’y figure.';
      case 'hindi':
        return 'कृपया अपनी मस्जिद की बाहर की तस्वीर लगाएँ, ताकि नए नमाज़ियों को मस्जिद ढूँढने में आसानी हो। ध्यान रखें कि तस्वीर में किसी जानदार की फोटो न हो।';
      case 'bengali':
        return 'নতুন মুসল্লিরা যেন সহজেই মসজিদটি খুঁজে পান, সেজন্য আপনার মসজিদের বাইরের ছবি দিন। ছবিতে যেন কোনো প্রাণীর ছবি না থাকে সেদিকে খেয়াল রাখুন।';
      case 'indonesian':
        return 'Silakan unggah foto bagian luar masjid Anda agar jamaah baru mudah menemukannya. Pastikan tidak ada makhluk hidup dalam foto tersebut.';
      default:
        return 'Please upload an exterior photo of your masjid so new worshippers can easily find it. Make sure there are no living beings (people or animals) in the photo.';
    }
  }

  static String uiLabel(String language, String key) {
    final l = language.toLowerCase();
    switch (key) {
      case 'title':
        return switch (l) {
          'urdu' => 'مسجد کی باہر کی تصویر',
          'sindhi' => 'مسجد جي ٻاهرين تصوير',
          'arabic' => 'صورة المسجد الخارجية',
          'persian' => 'عکس بیرونی مسجد',
          'turkish' => 'Cami Dış Fotoğrafı',
          'french' => 'Photo extérieure de la mosquée',
          'hindi' => 'मस्जिद की बाहरी तस्वीर',
          'bengali' => 'মসজিদের বাইরের ছবি',
          'indonesian' => 'Foto Luar Masjid',
          _ => 'Masjid Exterior Photo',
        };
      case 'camera':
        return switch (l) {
          'urdu' => 'کیمرہ',
          'sindhi' => 'ڪيمرا',
          'arabic' => 'الكاميرا',
          'persian' => 'دوربین',
          'turkish' => 'Kamera',
          'french' => 'Caméra',
          'hindi' => 'कैमरा',
          'bengali' => 'ক্যামেরা',
          'indonesian' => 'Kamera',
          _ => 'Camera',
        };
      case 'gallery':
        return switch (l) {
          'urdu' => 'گیلری',
          'sindhi' => 'گيلري',
          'arabic' => 'المعرض',
          'persian' => 'گالری',
          'turkish' => 'Galeri',
          'french' => 'Galerie',
          'hindi' => 'गैलरी',
          'bengali' => 'গ্যালারি',
          'indonesian' => 'Galeri',
          _ => 'Gallery',
        };
      case 'remove':
        return switch (l) {
          'urdu' => 'تصویر ہٹائیں',
          'sindhi' => 'تصوير هٽايو',
          'arabic' => 'إزالة الصورة',
          'persian' => 'حذف عکس',
          'turkish' => 'Kaldır',
          'french' => 'Supprimer',
          'hindi' => 'हटाएँ',
          'bengali' => 'মুছুন',
          'indonesian' => 'Hapus',
          _ => 'Remove',
        };
      case 'tap_zoom':
        return switch (l) {
          'urdu' => 'بڑی تصویر دیکھنے کے لیے ٹیپ کریں',
          'sindhi' => 'وڏي تصوير ڏسڻ لاءِ ٽيپ ڪريو',
          'arabic' => 'اضغط لعرض الصورة بالكامل',
          'persian' => 'برای بزرگنمایی ضربه بزنید',
          'turkish' => 'Büyütmek için dokunun',
          'french' => 'Appuyer pour agrandir',
          'hindi' => 'बड़ी तस्वीर देखने के लिए टैप करें',
          'bengali' => 'বড় করে দেখতে ট্যাপ করুন',
          'indonesian' => 'Ketuk untuk memperbesar',
          _ => 'Tap to view full photo',
        };
      default:
        return key;
    }
  }

  // ── Local storage: one small metadata index in SharedPreferences + one JPEG
  //    file per masjid (keeps SharedPreferences tiny so app startup stays fast).

  Future<Directory?> _getPhotoDir() async {
    if (kIsWeb) return null;
    if (_photoDir != null) return _photoDir;
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/masjid_photos');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _photoDir = dir;
    } catch (e) {
      debugPrint('MasjidPhotoService dir error: $e');
    }
    return _photoDir;
  }

  static String _fileNameFor(String id) =>
      '${base64Url.encode(utf8.encode(id)).replaceAll('=', '')}.jpg';

  Future<void> _writePhotoFile(String id, Uint8List bytes) async {
    final dir = await _getPhotoDir();
    if (dir == null) return;
    try {
      await File('${dir.path}/${_fileNameFor(id)}').writeAsBytes(bytes, flush: true);
    } catch (e) {
      debugPrint('MasjidPhotoService write error: $e');
    }
  }

  Future<void> _deletePhotoFile(String id) async {
    final dir = await _getPhotoDir();
    if (dir == null) return;
    try {
      final f = File('${dir.path}/${_fileNameFor(id)}');
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _persistIndex() async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final Map<String, dynamic> out = {};
      for (final entry in _photos.entries) {
        out[entry.key] = {
          'uploaded_by': entry.value.uploadedBy,
          'updated_at': entry.value.updatedAt,
          'masjid_name': entry.value.masjidName,
        };
      }
      await prefs.setString(_prefIndexKey, json.encode(out));
    } catch (e) {
      debugPrint('MasjidPhotoService index persist error: $e');
    }
  }

  Future<void> loadLocalCache() => _cacheLoadFuture ??= _loadLocalCacheCore();

  Future<void> _loadLocalCacheCore() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // One-time migration from the old large single-string cache.
      final legacy = prefs.getString(_legacyPrefCacheKey);
      if (legacy != null) {
        if (legacy.isNotEmpty) {
          final parsed = await compute(_parseLegacyCacheIsolate, legacy);
          for (final entry in parsed.entries) {
            final v = entry.value;
            final bytes = v['bytes'] as Uint8List;
            _photos[entry.key] = MasjidPhotoRecord(
              masjidId: entry.key,
              bytes: bytes,
              uploadedBy: v['uploaded_by'] as String,
              updatedAt: v['updated_at'] as String,
              masjidName: v['masjid_name'] as String,
            );
            await _writePhotoFile(entry.key, bytes);
          }
          await _persistIndex();
        }
        await prefs.remove(_legacyPrefCacheKey);
        if (_photos.isNotEmpty) notifyListeners();
        return;
      }

      final rawIndex = prefs.getString(_prefIndexKey);
      if (rawIndex == null || rawIndex.isEmpty) return;
      final index = json.decode(rawIndex);
      if (index is! Map) return;
      final dir = await _getPhotoDir();
      if (dir == null) return;
      for (final entry in index.entries) {
        final id = entry.key.toString();
        final v = entry.value;
        if (v is! Map) continue;
        final file = File('${dir.path}/${_fileNameFor(id)}');
        if (!await file.exists()) continue;
        try {
          final bytes = await file.readAsBytes();
          _photos[id] = MasjidPhotoRecord(
            masjidId: id,
            bytes: bytes,
            uploadedBy: (v['uploaded_by'] ?? 'developer').toString(),
            updatedAt: (v['updated_at'] ?? '').toString(),
            masjidName: (v['masjid_name'] ?? '').toString(),
          );
        } catch (_) {}
      }
      if (_photos.isNotEmpty) notifyListeners();
    } catch (e) {
      debugPrint('MasjidPhotoService cache load error: $e');
    }
  }

  /// Syncs masjid photos from Firestore so users & Developer see updates immediately.
  /// First downloads only a tiny metadata list, then downloads just the photos
  /// that are new or changed (decoded in a background isolate).
  Future<void> fetchAllRemote({bool force = false}) async {
    await loadLocalCache();
    await _loadSeenLocal();
    if (_isFetching && !force) return;
    _isFetching = true;
    _fetchSeenFromFirestore();
    try {
      final ts = DateTime.now().millisecondsSinceEpoch;
      final List<Map<String, String>> entries = [];
      String? pageToken;
      bool completedAllPages = false;
      for (int page = 0; page < 20; page++) {
        final tokenParam = (pageToken != null && pageToken.isNotEmpty)
            ? '&pageToken=${Uri.encodeQueryComponent(pageToken)}'
            : '';
        final uri = Uri.parse(
          '${_collectionUri()}'
          '&mask.fieldPaths=uploaded_by&mask.fieldPaths=updated_at&mask.fieldPaths=masjid_name'
          '$tokenParam&t=$ts',
        );
        final res = await (kIsWeb
                ? http.get(uri)
                : http.get(uri, headers: const {
                    'Accept': 'application/json',
                    'Cache-Control': 'no-cache',
                  }))
            .timeout(const Duration(seconds: 12));
        if (res.statusCode != 200) return;

        entries.addAll(await compute(_parsePhotoIndexIsolate, res.body));
        try {
          final decoded = jsonDecode(res.body);
          pageToken = decoded is Map<String, dynamic>
              ? decoded['nextPageToken']?.toString()
              : null;
        } catch (_) {
          pageToken = null;
        }
        if (pageToken == null || pageToken.isEmpty) {
          completedAllPages = true;
          break;
        }
      }

      bool changed = false;
      final Set<String> seenIds = {};
      final List<String> toDownload = [];

      for (final e in entries) {
        final id = e['id']!;
        final remoteTs = e['updated_at'] ?? '';
        final deletedTs = _deletedAtTimestamps[id];
        if (deletedTs != null && (remoteTs.isEmpty || remoteTs == deletedTs)) {
          continue;
        }
        seenIds.add(id);
        final local = _photos[id];
        if (local == null ||
            local.updatedAt != remoteTs ||
            local.uploadedBy != e['uploaded_by']) {
          toDownload.add(id);
        }
      }

      // Remove locally cached photos that were deleted remotely only when we
      // fetched the entire paginated collection.
      if (completedAllPages) {
        final toRemove = _photos.keys.where((k) => !seenIds.contains(k)).toList();
        for (final k in toRemove) {
          _photos.remove(k);
          await _deletePhotoFile(k);
          changed = true;
        }
      }

      // Download only new/changed photos, 3 at a time.
      for (int i = 0; i < toDownload.length; i += 3) {
        final batch = toDownload.skip(i).take(3);
        final results = await Future.wait(batch.map(_downloadSinglePhoto));
        if (results.any((r) => r)) changed = true;
      }

      if (changed) {
        notifyListeners();
        await _persistIndex();
      }
    } catch (e) {
      debugPrint('MasjidPhotoService fetch error: $e');
    } finally {
      _isFetching = false;
    }
  }

  Future<bool> _downloadSinglePhoto(String id) async {
    try {
      final res = await http
          .get(_docUri(id), headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 404) {
        if (_photos.remove(id) != null) {
          await _deletePhotoFile(id);
          return true;
        }
        return false;
      }
      if (res.statusCode != 200) return false;
      final parsed = await compute(_parsePhotoDocIsolate, res.body);
      if (parsed == null) return false;
      if (parsed['empty'] == true) {
        if (_photos.remove(id) != null) {
          await _deletePhotoFile(id);
          return true;
        }
        return false;
      }
      final bytes = parsed['bytes'] as Uint8List;
      _photos[id] = MasjidPhotoRecord(
        masjidId: id,
        bytes: bytes,
        uploadedBy: parsed['uploaded_by'] as String,
        updatedAt: parsed['updated_at'] as String,
        masjidName: parsed['masjid_name'] as String,
      );
      await _writePhotoFile(id, bytes);
      return true;
    } catch (e) {
      debugPrint('MasjidPhotoService photo download error ($id): $e');
      return false;
    }
  }

  /// Picks a compressed JPEG from Camera or Gallery, uploads immediately to Firestore,
  /// caches locally, and logs Imam uploads to Developer Activity.
  Future<({bool success, String message})> pickAndUploadPhoto({
    required String masjidId,
    required String masjidName,
    required ImageSource source,
    required bool isDeveloper,
  }) async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: source,
        maxWidth: 720,
        maxHeight: 540,
        imageQuality: 72,
      );
      if (picked == null) {
        return (success: false, message: 'cancelled');
      }
      final Uint8List bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 480 * 1024) {
        return (
          success: false,
          message: 'Photo is too large (${(bytes.lengthInBytes / 1024).round()} KB). Please choose a smaller photo.',
        );
      }
      final b64 = await compute(_encodeBase64Isolate, bytes);
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final role = isDeveloper ? 'developer' : 'imam';

      final body = json.encode({
        'fields': {
          'masjid_id': {'stringValue': masjidId},
          'masjid_name': {'stringValue': masjidName},
          'photo_b64': {'stringValue': b64},
          'uploaded_by': {'stringValue': role},
          'updated_at': {'stringValue': nowIso},
        },
      });

      final res = await http
          .patch(
            _docUri(masjidId),
            headers: const {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        _deletedAtTimestamps.remove(masjidId);
        _photos[masjidId] = MasjidPhotoRecord(
          masjidId: masjidId,
          bytes: bytes,
          uploadedBy: role,
          updatedAt: nowIso,
          masjidName: masjidName,
        );
        notifyListeners();
        await _writePhotoFile(masjidId, bytes);
        await _persistIndex();

        if (!isDeveloper) {
          AppActivityService.recordImamAction(
            masjidId: masjidId,
            masjidName: masjidName,
            action: 'photo_uploaded',
          );
        }
        return (success: true, message: 'Masjid photo saved and visible to all users!');
      }
      return (success: false, message: 'Cloud upload failed (HTTP ${res.statusCode}). Please check internet.');
    } catch (e) {
      return (success: false, message: 'Photo upload error: $e');
    }
  }

  /// Removes a masjid photo immediately from Firestore & local cache.
  Future<({bool success, String message})> removePhoto({
    required String masjidId,
    required String masjidName,
    required bool isDeveloper,
  }) async {
    try {
      final res = await http
          .delete(_docUri(masjidId))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 200 || res.statusCode == 204 || res.statusCode == 404) {
        final prevTs = _photos[masjidId]?.updatedAt ?? '';
        if (prevTs.isNotEmpty) {
          _deletedAtTimestamps[masjidId] = prevTs;
        }
        _photos.remove(masjidId);
        notifyListeners();
        await _deletePhotoFile(masjidId);
        await _persistIndex();

        if (!isDeveloper) {
          AppActivityService.recordImamAction(
            masjidId: masjidId,
            masjidName: masjidName,
            action: 'photo_removed',
          );
        }
        return (success: true, message: 'Masjid photo removed.');
      }
      return (success: false, message: 'Failed to remove photo (HTTP ${res.statusCode}).');
    } catch (e) {
      return (success: false, message: 'Error removing photo: $e');
    }
  }

  /// Opens a full-screen zoomable preview dialog for a masjid photo.
  static void showFullPhotoDialog(BuildContext context, Uint8List bytes, String title) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
              child: InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
