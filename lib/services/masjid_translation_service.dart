import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Result of translating a Masjid name or address across all 10 supported languages.
class MasjidTranslationResult {
  /// Map of language key -> translated string.
  /// Keys: english, urdu, sindhi, arabic, persian, hindi, bengali, turkish, french, indonesian
  final Map<String, String> translations;

  /// Primary engine that produced the results: 'gemini', 'google_mymemory', or 'offline'
  final String engineUsed;

  /// Languages that could not be translated online and fell back to offline heuristics.
  final List<String> fallbackLanguages;

  /// Optional diagnostic warning (e.g. if Gemini API key failed and fallback was used).
  final String? warningMessage;

  const MasjidTranslationResult({
    required this.translations,
    required this.engineUsed,
    this.fallbackLanguages = const [],
    this.warningMessage,
  });
}

/// High-accuracy translation service for Masjid names and Sukkur addresses across
/// all 10 app languages.
///
/// Strategy:
/// 1. Primary: Gemini API (if developer has configured a free Gemini API key) —
///    uses BOTH English and Urdu inputs together for human-grade transliteration &
///    translation of Pakistani/Islamic names and Sukkur addresses in 1 request.
/// 2. Secondary (automatic fallback): Upgraded Google Translate (explicit `sl=ur`/`sl=en`,
///    staggered batches, retry) + MyMemory API backup + script validation + domain rules.
/// 3. Tertiary: Smart offline heuristic fallback.
class MasjidTranslationService {
  static const String _prefKeyGeminiApiKey = 'dev_gemini_api_key';
  static String? _cachedGeminiModel;

  /// Dynamically discovers the best active Gemini Flash model for the given API key
  /// via the `models` list endpoint so it never breaks when older models retire.
  static Future<List<String>> _resolveGeminiModels(String apiKey) async {
    final candidates = <String>[];
    if (_cachedGeminiModel != null && _cachedGeminiModel!.isNotEmpty) {
      candidates.add(_cachedGeminiModel!);
    }

    try {
      final listUri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?pageSize=100',
      );
      final res = await http
          .get(
            listUri,
            headers: {
              'Accept': 'application/json',
              'x-goog-api-key': apiKey,
            },
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final models = decoded['models'];
        if (models is List) {
          final flashModels = <String>[];
          final otherGeminiModels = <String>[];
          for (final m in models) {
            if (m is! Map) continue;
            final rawName = (m['name'] ?? '').toString();
            final methods = (m['supportedGenerationMethods'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const [];
            if (!methods.contains('generateContent')) continue;
            final shortName = rawName.startsWith('models/')
                ? rawName.substring('models/'.length)
                : rawName;
            final lower = shortName.toLowerCase();
            if (!lower.contains('gemini')) continue;
            // Skip specialized non-text models (tts, image, audio, embedding, robotics)
            if (lower.contains('tts') ||
                lower.contains('image') ||
                lower.contains('audio') ||
                lower.contains('embed') ||
                lower.contains('vision') ||
                lower.contains('robotics')) {
              continue;
            }
            if (lower.contains('flash')) {
              flashModels.add(shortName);
            } else {
              otherGeminiModels.add(shortName);
            }
          }
          // Prefer stable Flash-Lite & stable Flash models first (highest free-tier availability),
          // then preview/experimental models last.
          flashModels.sort((a, b) {
            final al = a.toLowerCase();
            final bl = b.toLowerCase();
            final aPreview = (al.contains('preview') || al.contains('exp')) ? 1 : 0;
            final bPreview = (bl.contains('preview') || bl.contains('exp')) ? 1 : 0;
            if (aPreview != bPreview) return aPreview.compareTo(bPreview);
            final aLite = al.contains('lite') ? 0 : 1;
            final bLite = bl.contains('lite') ? 0 : 1;
            if (aLite != bLite) return aLite.compareTo(bLite);
            return b.compareTo(a);
          });
          for (final m in [...flashModels, ...otherGeminiModels]) {
            if (!candidates.contains(m)) {
              candidates.add(m);
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Gemini ListModels error: $e');
    }

    // Fallback aliases if ListModels didn't return anything
    for (final fallback in const [
      'gemini-2.5-flash-lite',
      'gemini-flash-lite-latest',
      'gemini-flash-latest',
      'gemini-2.5-flash',
      'gemini-2.0-flash-lite',
      'gemini-2.0-flash',
    ]) {
      if (!candidates.contains(fallback)) {
        candidates.add(fallback);
      }
    }

    return candidates.take(6).toList();
  }

  static const List<String> target8Languages = [
    'sindhi',
    'arabic',
    'persian',
    'hindi',
    'bengali',
    'turkish',
    'french',
    'indonesian',
  ];

  static const Map<String, String> _langIsoCodes = {
    'english': 'en',
    'urdu': 'ur',
    'sindhi': 'sd',
    'arabic': 'ar',
    'persian': 'fa',
    'hindi': 'hi',
    'bengali': 'bn',
    'turkish': 'tr',
    'french': 'fr',
    'indonesian': 'id',
  };

  /// Loads the saved developer Gemini API key from local storage (empty if not set).
  static Future<String> getGeminiApiKey() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getString(_prefKeyGeminiApiKey) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  /// Saves (or clears if empty) the developer Gemini API key in local storage.
  static Future<void> setGeminiApiKey(String apiKey) async {
    _cachedGeminiModel = null;
    final prefs = await SharedPreferences.getInstance();
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_prefKeyGeminiApiKey);
    } else {
      await prefs.setString(_prefKeyGeminiApiKey, trimmed);
    }
  }

  /// Translates a mosque name or address into all requested languages.
  ///
  /// [englishInput] and [urduInput] can both be provided, or just one of them.
  /// [targetLanguages] specifies which of the 8 remaining languages should be populated.
  static Future<MasjidTranslationResult> translateMasjidField({
    required String englishInput,
    required String urduInput,
    required List<String> targetLanguages,
    bool isAddress = false,
  }) async {
    String en = englishInput.trim();
    String ur = urduInput.trim();

    if (en.isEmpty && ur.isEmpty) {
      return const MasjidTranslationResult(
        translations: {},
        engineUsed: 'offline',
      );
    }

    String? geminiWarning;
    final apiKey = await getGeminiApiKey();

    // ── 1. Primary: Gemini AI (single-shot using BOTH English + Urdu) ─────
    if (apiKey.isNotEmpty) {
      final geminiOutcome = await _translateWithGemini(
        apiKey: apiKey,
        englishInput: en,
        urduInput: ur,
        isAddress: isAddress,
      );

      if (geminiOutcome.translations != null) {
        final rawMap = geminiOutcome.translations!;
        final cleaned = <String, String>{};

        // Fill English/Urdu if one was blank
        if (en.isEmpty && (rawMap['english'] ?? '').trim().isNotEmpty) {
          en = rawMap['english']!.trim();
          cleaned['english'] = en;
        }
        if (ur.isEmpty && (rawMap['urdu'] ?? '').trim().isNotEmpty) {
          ur = rawMap['urdu']!.trim();
          cleaned['urdu'] = ur;
        }

        final primaryRtl = ur.isNotEmpty ? ur : en;
        final primaryLtr = en.isNotEmpty ? en : ur;
        final missingForFallback = <String>[];

        for (final lang in targetLanguages) {
          final candidate = _postProcess(
            (rawMap[lang] ?? '').trim(),
            lang,
            isAddress: isAddress,
          );
          if (candidate.isNotEmpty &&
              _isValidScript(
                candidate,
                lang,
                sourceEn: primaryLtr,
                sourceUr: primaryRtl,
              )) {
            cleaned[lang] = candidate;
          } else {
            missingForFallback.add(lang);
          }
        }

        // If Gemini filled everything cleanly, return immediately!
        if (missingForFallback.isEmpty) {
          return MasjidTranslationResult(
            translations: cleaned,
            engineUsed: 'gemini',
          );
        }

        // Top up any missing/invalid language via Google + MyMemory
        final topUp = await _translateWithGoogleAndMyMemory(
          englishInput: en,
          urduInput: ur,
          targetLanguages: missingForFallback,
          isAddress: isAddress,
        );
        cleaned.addAll(topUp.translations);
        return MasjidTranslationResult(
          translations: cleaned,
          engineUsed: 'gemini',
          fallbackLanguages: topUp.fallbackLanguages,
        );
      } else {
        geminiWarning = geminiOutcome.error;
      }
    }

    // ── 2. Secondary: Upgraded Google Translate + MyMemory + Validation ───
    final fallbackResult = await _translateWithGoogleAndMyMemory(
      englishInput: en,
      urduInput: ur,
      targetLanguages: targetLanguages,
      isAddress: isAddress,
    );

    return MasjidTranslationResult(
      translations: fallbackResult.translations,
      engineUsed: fallbackResult.engineUsed,
      fallbackLanguages: fallbackResult.fallbackLanguages,
      warningMessage: geminiWarning,
    );
  }

  /// Calls Gemini API (tries gemini-2.5-flash, falls back to gemini-2.0-flash).
  static Future<({Map<String, String>? translations, String? error})> _translateWithGemini({
    required String apiKey,
    required String englishInput,
    required String urduInput,
    required bool isAddress,
  }) async {
    final fieldType = isAddress ? 'Mosque Address (in Sukkur, Sindh, Pakistan)' : 'Mosque Name (in Sukkur, Sindh, Pakistan)';

    final prompt = '''
You are an expert multilingual translator for an Islamic prayer-timings app ("Sukkur Salah") in Sukkur, Sindh, Pakistan.
Translate and accurately transliterate the following $fieldType into ALL 10 languages.

Input:
- English: ${englishInput.isEmpty ? '(not provided — please translate from Urdu)' : englishInput}
- Urdu: ${urduInput.isEmpty ? '(not provided — please translate from English)' : urduInput}

Strict rules:
1. Use BOTH English and Urdu inputs together to get exact pronunciation and meaning.
2. Preserve proper nouns, Islamic titles, and Sukkur locality names accurately in each language's native script:
   - "sindhi": Use authentic Sindhi script (e.g., سکر for Sukkur, روڊ for Road, جامع مسجد for Jamia Masjid; avoid Urdu-only letters ٹ ڈ ڑ ے where Sindhi uses ٽ ڊ ڙ ي).
   - "arabic": Use authentic Arabic script (use ك instead of ک, ي instead of ی/ے, سكر for Sukkur, مسجد / المسجد الجامع naturally; NO Urdu-only letters like ٹ ڈ ڑ ں ے ھ گ پ چ).
   - "persian": Use authentic Persian script (مسجد جامع / مسجد, سکر).
   - "hindi": Use pure Devanagari script (e.g., जामिया मस्जिद, सक्खर, रोड) — no Latin letters.
   - "bengali": Use pure Bengali script (e.g., জামে মসজিদ / মসজিদ, সুক্কুর, রোড) — no Latin letters.
   - "turkish": Use natural Turkish (e.g., "Camii" for Masjid, "Ulu Camii" or "Cami" for Jamia Masjid, natural Turkish address formatting).
   - "french": Use natural French (e.g., "Mosquée" for Masjid, "Grande Mosquée" for Jamia Masjid, natural French address formatting).
   - "indonesian": Use natural Bahasa Indonesia (e.g., "Masjid", "Masjid Jami'").
   - "english" & "urdu": Keep the provided input (or accurately translate if one was missing).
3. Return ONLY a valid JSON object with exactly these 10 keys and plain string values (no markdown, no explanation):
{"english":"","urdu":"","sindhi":"","arabic":"","persian":"","hindi":"","bengali":"","turkish":"","french":"","indonesian":""}
''';

    final models = await _resolveGeminiModels(apiKey);
    String? lastError;

    for (final model in models) {
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final uri = Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
          );
          final res = await http
              .post(
                uri,
                headers: {
                  'Content-Type': 'application/json',
                  'x-goog-api-key': apiKey,
                },
                body: jsonEncode({
                  'contents': [
                    {
                      'parts': [
                        {'text': prompt},
                      ],
                    }
                  ],
                  'generationConfig': {
                    'temperature': 0.1,
                    'responseMimeType': 'application/json',
                  },
                }),
              )
              .timeout(const Duration(seconds: 15));

          if (res.statusCode == 200) {
            final decoded = jsonDecode(res.body);
            final candidates = decoded['candidates'];
            if (candidates is List && candidates.isNotEmpty) {
              final parts = candidates[0]['content']?['parts'];
              if (parts is List && parts.isNotEmpty) {
                String rawText = (parts[0]['text'] ?? '').toString().trim();
                // Strip optional markdown code fences just in case
                rawText = rawText
                    .replaceAll(RegExp(r'^```json\s*', multiLine: true), '')
                    .replaceAll(RegExp(r'^```\s*', multiLine: true), '')
                    .replaceAll(RegExp(r'\s*```$', multiLine: true), '')
                    .trim();

                final jsonStart = rawText.indexOf('{');
                final jsonEnd = rawText.lastIndexOf('}');
                if (jsonStart != -1 && jsonEnd > jsonStart) {
                  rawText = rawText.substring(jsonStart, jsonEnd + 1);
                }

                final parsed = jsonDecode(rawText);
                if (parsed is Map) {
                  final result = <String, String>{};
                  parsed.forEach((k, v) {
                    if (v != null) {
                      result[k.toString().toLowerCase().trim()] = v.toString().trim();
                    }
                  });
                  if (result.isNotEmpty) {
                    _cachedGeminiModel = model;
                    return (translations: result, error: null);
                  }
                }
              }
            }
            lastError = 'Gemini returned an unexpected response format.';
            break;
          } else if (res.statusCode == 400 || res.statusCode == 401 || res.statusCode == 403) {
            return (
              translations: null,
              error: 'Gemini API key rejected (HTTP ${res.statusCode}). Falling back to Google/MyMemory.',
            );
          } else if (res.statusCode == 503 || res.statusCode == 429) {
            lastError = res.statusCode == 429
                ? 'Gemini rate limit reached (HTTP 429).'
                : 'Gemini server busy (HTTP 503).';
            if (attempt == 0) {
              await Future.delayed(const Duration(milliseconds: 550));
              continue;
            }
            break;
          } else {
            lastError = 'Gemini HTTP ${res.statusCode}.';
            break;
          }
        } catch (e) {
          debugPrint('Gemini ($model) translation error: $e');
          lastError = 'Gemini request failed ($e).';
          break;
        }
      }
    }

    return (translations: null, error: lastError);
  }

  /// Upgraded Google Translate + MyMemory fallback engine.
  static Future<MasjidTranslationResult> _translateWithGoogleAndMyMemory({
    required String englishInput,
    required String urduInput,
    required List<String> targetLanguages,
    required bool isAddress,
  }) async {
    String en = englishInput.trim();
    String ur = urduInput.trim();
    final translations = <String, String>{};
    final fallbackLanguages = <String>[];
    int onlineSuccessCount = 0;

    // Auto-fill English or Urdu if one of them was left blank
    if (ur.isEmpty && en.isNotEmpty) {
      final res = await _translateSingleLanguage(
        primarySource: en,
        primarySourceLang: 'en',
        secondarySource: null,
        secondarySourceLang: null,
        targetLangKey: 'urdu',
        fallbackRtl: en,
        fallbackLtr: en,
        isAddress: isAddress,
      );
      ur = res.text;
      translations['urdu'] = ur;
      if (res.usedOnline) onlineSuccessCount++;
    } else if (en.isEmpty && ur.isNotEmpty) {
      final res = await _translateSingleLanguage(
        primarySource: ur,
        primarySourceLang: 'ur',
        secondarySource: null,
        secondarySourceLang: null,
        targetLangKey: 'english',
        fallbackRtl: ur,
        fallbackLtr: ur,
        isAddress: isAddress,
      );
      en = res.text;
      translations['english'] = en;
      if (res.usedOnline) onlineSuccessCount++;
    }

    final primaryRtl = ur.isNotEmpty ? ur : en;
    final primaryLtr = en.isNotEmpty ? en : ur;

    // Process in staggered batches of 2 to avoid rate-limiting (HTTP 429)
    for (var i = 0; i < targetLanguages.length; i += 2) {
      final batch = targetLanguages.sublist(
        i,
        (i + 2 > targetLanguages.length) ? targetLanguages.length : i + 2,
      );

      final batchResults = await Future.wait(
        batch.map((langKey) {
          // Use explicit Urdu source for South Asian & Arabic-script languages
          final preferUrdu = langKey == 'sindhi' ||
              langKey == 'arabic' ||
              langKey == 'persian' ||
              langKey == 'hindi' ||
              langKey == 'bengali';

          final String pSrc;
          final String pSl;
          final String? sSrc;
          final String? sSl;

          if (preferUrdu && ur.isNotEmpty) {
            pSrc = ur;
            pSl = 'ur';
            sSrc = en.isNotEmpty ? en : null;
            sSl = en.isNotEmpty ? 'en' : null;
          } else if (en.isNotEmpty) {
            pSrc = en;
            pSl = 'en';
            sSrc = ur.isNotEmpty ? ur : null;
            sSl = ur.isNotEmpty ? 'ur' : null;
          } else {
            pSrc = ur;
            pSl = 'ur';
            sSrc = null;
            sSl = null;
          }

          return _translateSingleLanguage(
            primarySource: pSrc,
            primarySourceLang: pSl,
            secondarySource: sSrc,
            secondarySourceLang: sSl,
            targetLangKey: langKey,
            fallbackRtl: primaryRtl,
            fallbackLtr: primaryLtr,
            isAddress: isAddress,
          );
        }),
      );

      for (var j = 0; j < batch.length; j++) {
        final langKey = batch[j];
        final outcome = batchResults[j];
        translations[langKey] = outcome.text;
        if (outcome.usedOnline) {
          onlineSuccessCount++;
        } else {
          fallbackLanguages.add(langKey);
        }
      }

      if (i + 2 < targetLanguages.length) {
        await Future.delayed(const Duration(milliseconds: 160));
      }
    }

    return MasjidTranslationResult(
      translations: translations,
      engineUsed: onlineSuccessCount > 0 ? 'google_mymemory' : 'offline',
      fallbackLanguages: fallbackLanguages,
    );
  }

  static Future<({String text, bool usedOnline})> _translateSingleLanguage({
    required String primarySource,
    required String primarySourceLang,
    required String? secondarySource,
    required String? secondarySourceLang,
    required String targetLangKey,
    required String fallbackRtl,
    required String fallbackLtr,
    required bool isAddress,
  }) async {
    final tl = _langIsoCodes[targetLangKey] ?? 'en';

    // Attempt 1: Google Translate (explicit sl -> tl) with 1 retry
    for (var attempt = 0; attempt < 2; attempt++) {
      final googleRes = await _callGoogleTranslate(primarySource, primarySourceLang, tl);
      if (googleRes != null && googleRes.isNotEmpty) {
        final cleaned = _postProcess(googleRes, targetLangKey, isAddress: isAddress);
        if (_isValidScript(
          cleaned,
          targetLangKey,
          sourceEn: fallbackLtr,
          sourceUr: fallbackRtl,
        )) {
          return (text: cleaned, usedOnline: true);
        }
      }
      if (attempt == 0) {
        await Future.delayed(const Duration(milliseconds: 220));
      }
    }

    // Attempt 2: Google Translate using alternate source language (if available)
    if (secondarySource != null && secondarySourceLang != null) {
      final altGoogleRes = await _callGoogleTranslate(secondarySource, secondarySourceLang, tl);
      if (altGoogleRes != null && altGoogleRes.isNotEmpty) {
        final cleaned = _postProcess(altGoogleRes, targetLangKey, isAddress: isAddress);
        if (_isValidScript(
          cleaned,
          targetLangKey,
          sourceEn: fallbackLtr,
          sourceUr: fallbackRtl,
        )) {
          return (text: cleaned, usedOnline: true);
        }
      }
    }

    // Attempt 3: MyMemory API backup (primary source, then secondary source)
    final mmRes = await _callMyMemoryTranslate(primarySource, primarySourceLang, tl);
    if (mmRes != null && mmRes.isNotEmpty) {
      final cleaned = _postProcess(mmRes, targetLangKey, isAddress: isAddress);
      if (_isValidScript(
        cleaned,
        targetLangKey,
        sourceEn: fallbackLtr,
        sourceUr: fallbackRtl,
      )) {
        return (text: cleaned, usedOnline: true);
      }
    }

    if (secondarySource != null && secondarySourceLang != null) {
      final altMmRes = await _callMyMemoryTranslate(secondarySource, secondarySourceLang, tl);
      if (altMmRes != null && altMmRes.isNotEmpty) {
        final cleaned = _postProcess(altMmRes, targetLangKey, isAddress: isAddress);
        if (_isValidScript(
          cleaned,
          targetLangKey,
          sourceEn: fallbackLtr,
          sourceUr: fallbackRtl,
        )) {
          return (text: cleaned, usedOnline: true);
        }
      }
    }

    // Attempt 4: Offline smart heuristic fallback
    return (
      text: _offlineFallback(
        targetLangKey,
        fallbackRtl: fallbackRtl,
        fallbackLtr: fallbackLtr,
        isAddress: isAddress,
      ),
      usedOnline: false,
    );
  }

  static Future<String?> _callGoogleTranslate(String text, String sl, String tl) async {
    try {
      final url = Uri.parse(
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=$sl&tl=$tl&dt=t&q=${Uri.encodeComponent(text)}',
      );
      final res = await http
          .get(
            url,
            headers: const {
              'Accept': 'application/json',
              'User-Agent': 'Mozilla/5.0',
            },
          )
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is List && decoded.isNotEmpty && decoded[0] is List) {
          final buffer = StringBuffer();
          for (final seg in decoded[0] as List) {
            if (seg is List && seg.isNotEmpty && seg[0] != null) {
              buffer.write(seg[0].toString());
            }
          }
          final translated = buffer.toString().trim();
          if (translated.isNotEmpty) return translated;
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _callMyMemoryTranslate(String text, String sl, String tl) async {
    try {
      final url = Uri.parse(
        'https://api.mymemory.translated.net/get?q=${Uri.encodeComponent(text)}&langpair=$sl|$tl',
      );
      final res = await http
          .get(url, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map) {
          final status = decoded['responseStatus'];
          final translated = decoded['responseData']?['translatedText']?.toString().trim() ?? '';
          if (status == 200 &&
              translated.isNotEmpty &&
              !translated.toUpperCase().contains('MYMEMORY WARNING') &&
              !translated.toUpperCase().contains('PLEASE SELECT TWO DISTINCT LANGUAGES')) {
            return translated;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Validates that the translated text actually uses the expected script for the language.
  static bool _isValidScript(
    String text,
    String targetLangKey, {
    required String sourceEn,
    required String sourceUr,
  }) {
    final t = text.trim();
    if (t.isEmpty) return false;

    switch (targetLangKey) {
      case 'hindi':
        // Must contain Devanagari script and no leftover Urdu-Arabic script
        return RegExp(r'[\u0900-\u097F]').hasMatch(t) &&
            !RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      case 'bengali':
        // Must contain Bengali script and no leftover Urdu-Arabic script
        return RegExp(r'[\u0980-\u09FF]').hasMatch(t) &&
            !RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      case 'arabic':
        // Must contain Arabic script and no Urdu-only letters (ٹ ڈ ڑ ں ے ھ گ پ چ ژ)
        return RegExp(r'[\u0600-\u06FF]').hasMatch(t) &&
            !RegExp(r'[ٹڈڑںےھگپچژ]').hasMatch(t);
      case 'sindhi':
      case 'persian':
      case 'urdu':
        return RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      case 'english':
      case 'turkish':
      case 'french':
      case 'indonesian':
        // Must contain Latin characters and no Arabic/Urdu script
        return RegExp(r'[A-Za-z\u00C0-\u024F]').hasMatch(t) &&
            !RegExp(r'[\u0600-\u06FF]').hasMatch(t);
      default:
        return true;
    }
  }

  /// Applies domain-specific Masjid & Sukkur normalization to clean up common
  /// machine-translation quirks across languages.
  static String _postProcess(String text, String targetLangKey, {required bool isAddress}) {
    var out = text.trim();
    if (out.isEmpty) return out;

    switch (targetLangKey) {
      case 'sindhi':
        out = out
            .replaceAll('سکھر', 'سکر')
            .replaceAll('روڈ', 'روڊ')
            .replaceAll('ٹاور', 'ٽاور')
            .replaceAll('گوٹھ', 'ڳوٺ')
            .replaceAll('گوتھ', 'ڳوٺ');
        break;
      case 'arabic':
        out = out
            .replaceAll('سکھر', 'سكر')
            .replaceAll('سوكور', 'سكر')
            .replaceAll('ک', 'ك')
            .replaceAll('ی', 'ي')
            .replaceAll('ے', 'ي')
            .replaceAll('ہ', 'ه');
        break;
      case 'turkish':
        if (!isAddress) {
          out = out
              .replaceAll(RegExp(r'\bJamia\s+Masjid\b', caseSensitive: false), 'Ulu Camii')
              .replaceAll(RegExp(r'\bMasjid\b', caseSensitive: false), 'Camii');
        }
        out = _toTitleCase(out);
        break;
      case 'french':
        if (!isAddress) {
          out = out
              .replaceAll(RegExp(r'\bJamia\s+Masjid\b', caseSensitive: false), 'Grande Mosquée')
              .replaceAll(RegExp(r'\bMasjid\b', caseSensitive: false), 'Mosquée');
        }
        out = _toTitleCase(out);
        break;
      case 'indonesian':
      case 'english':
        out = _toTitleCase(out);
        break;
    }
    return out;
  }

  /// Smart Title-Case for Latin scripts so lowercase inputs (e.g. "faisal masjid")
  /// always produce clean, properly capitalized mosque names & addresses.
  static String _toTitleCase(String text) {
    const minorWords = {'de', 'du', 'des', 'la', 'le', 'les', 'et', 'en', 've', 'di', 'of', 'the'};
    final words = text.split(RegExp(r'\s+'));
    return List.generate(words.length, (index) {
      final w = words[index];
      if (w.isEmpty) return w;
      if (index > 0 && minorWords.contains(w.toLowerCase())) {
        return w.toLowerCase();
      }
      // Preserve hyphenated words like "Al-Farooq"
      if (w.contains('-')) {
        return w
            .split('-')
            .map((part) => part.isEmpty ? part : '${part[0].toUpperCase()}${part.substring(1)}')
            .join('-');
      }
      return '${w[0].toUpperCase()}${w.substring(1)}';
    }).join(' ');
  }

  static String _offlineFallback(
    String targetLangKey, {
    required String fallbackRtl,
    required String fallbackLtr,
    required bool isAddress,
  }) {
    switch (targetLangKey) {
      case 'sindhi':
        return _postProcess(fallbackRtl, 'sindhi', isAddress: isAddress);
      case 'arabic':
        return _postProcess(fallbackRtl, 'arabic', isAddress: isAddress);
      case 'persian':
        return fallbackRtl;
      case 'turkish':
        return isAddress
            ? fallbackLtr
            : _postProcess(fallbackLtr, 'turkish', isAddress: false);
      case 'french':
        return isAddress
            ? fallbackLtr
            : _postProcess(fallbackLtr, 'french', isAddress: false);
      case 'hindi':
        return fallbackLtr
            .replaceAll(RegExp(r'\bJamia\b', caseSensitive: false), 'जामिया')
            .replaceAll(RegExp(r'\bMasjid\b', caseSensitive: false), 'मस्जिद')
            .replaceAll(RegExp(r'\bRoad\b', caseSensitive: false), 'रोड')
            .replaceAll(RegExp(r'\bBazar\b', caseSensitive: false), 'बाज़ार')
            .replaceAll(RegExp(r'\bColony\b', caseSensitive: false), 'कॉलोनी')
            .replaceAll(RegExp(r'\bSukkur\b', caseSensitive: false), 'सक्खर');
      case 'bengali':
        return fallbackLtr
            .replaceAll(RegExp(r'\bJamia\b', caseSensitive: false), 'জামিয়া')
            .replaceAll(RegExp(r'\bMasjid\b', caseSensitive: false), 'মসজিদ')
            .replaceAll(RegExp(r'\bRoad\b', caseSensitive: false), 'রোড')
            .replaceAll(RegExp(r'\bBazar\b', caseSensitive: false), 'বাজার')
            .replaceAll(RegExp(r'\bColony\b', caseSensitive: false), 'কলোনি')
            .replaceAll(RegExp(r'\bSukkur\b', caseSensitive: false), 'সুক্কুর');
      case 'indonesian':
      default:
        return fallbackLtr;
    }
  }
}
