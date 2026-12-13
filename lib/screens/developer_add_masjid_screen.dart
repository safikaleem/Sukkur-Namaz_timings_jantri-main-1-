import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/settings_provider.dart';
import '../services/developer_gist_service.dart';
import '../services/jamaat_times_service.dart';
import '../services/masjid_translation_service.dart';
import '../utils/app_theme.dart';
import '../widgets/masjid_photo_manager_box.dart';
import '../l10n/world_translations.dart';

/// Screen for adding a new Masjid dynamically across all 10 languages,
/// saving to GitHub Gist & Google Cloud Firestore directly from Developer Mode.
class DeveloperAddMasjidScreen extends StatefulWidget {
  final JamaatMasjidInfo? initialMasjid;
  const DeveloperAddMasjidScreen({super.key, this.initialMasjid});

  @override
  State<DeveloperAddMasjidScreen> createState() => _DeveloperAddMasjidScreenState();
}

class _DeveloperAddMasjidScreenState extends State<DeveloperAddMasjidScreen> {
  final _formKey = GlobalKey<FormState>();

  // ── Primary Name & Address Controllers ────────────────────────────────
  final _nameEnController = TextEditingController();
  final _nameUrController = TextEditingController();
  final _addressEnController = TextEditingController(text: 'Sukkur');
  final _addressUrController = TextEditingController(text: 'سکھر');

  // ── 10 Languages Controllers ──────────────────────────────────────────
  final Map<String, TextEditingController> _langNameControllers = {
    'sindhi': TextEditingController(),
    'arabic': TextEditingController(),
    'hindi': TextEditingController(),
    'bengali': TextEditingController(),
    'persian': TextEditingController(),
    'turkish': TextEditingController(),
    'french': TextEditingController(),
    'indonesian': TextEditingController(),
  };

  final Map<String, TextEditingController> _langAddressControllers = {
    'sindhi': TextEditingController(),
    'arabic': TextEditingController(),
    'hindi': TextEditingController(),
    'bengali': TextEditingController(),
    'persian': TextEditingController(),
    'turkish': TextEditingController(),
    'french': TextEditingController(),
    'indonesian': TextEditingController(),
  };

  // Track which language fields were manually edited by the user so
  // auto-populate / save never overwrites user's manual corrections
  final Set<String> _manuallyEditedNames = {};
  final Set<String> _manuallyEditedAddresses = {};

  // ── Metadata Controllers ──────────────────────────────────────────────
  final _idController = TextEditingController();
  final _pinController = TextEditingController();
  // Up to 3 Developer Contacts (Name + Mobile Number)
  final _contact1NameController = TextEditingController(text: 'Imam Sb');
  final _contact1PhoneController = TextEditingController();
  final _contact2NameController = TextEditingController(text: 'Muazan Sb');
  final _contact2PhoneController = TextEditingController();
  final _contact3NameController = TextEditingController(text: 'Committee Admin');
  final _contact3PhoneController = TextEditingController();
  final _devNoteController = TextEditingController();
  final _mapUrlController = TextEditingController();
  bool _isFetchingGps = false;
  String _selectedCity = 'sukkur';
  bool _idManuallyEdited = false;
  bool _isSaving = false;
  bool _isTranslatingNames = false;
  bool _isTranslatingAddresses = false;
  bool _is10LanguagesExpanded = false;
  bool _is10AddressesExpanded = false;
  bool _hasGeminiKey = false;

  // ── Prayer Timings ────────────────────────────────────────────────────
  String _fajr = '06:00 AM';
  String _zuhar = '01:30 PM';
  String _asar = '04:45 PM';
  final String _maghrib = 'Sunset';
  String _isha = '08:00 PM';
  String _jummah = '01:45 PM';

  // ── Fixed Flags (if true, prayer is Fixed; update date is saved as empty string) ──
  bool _isFajrFixed = false;
  bool _isZuharFixed = true; // Fixed by default in Sukkur tradition
  bool _isAsarFixed = false;
  bool _isIshaFixed = false;
  bool _isJummahFixed = true; // Fixed by default in Sukkur tradition
  JamaatTiming? _initialTiming;

  // ── Prayer Notes Controllers ──────────────────────────────────────────
  final _fajrNoteController = TextEditingController();
  final _zuharNoteController = TextEditingController();
  final _asarNoteController = TextEditingController();
  final _maghribNoteController = TextEditingController();
  final _ishaNoteController = TextEditingController();
  final _jummahNoteController = TextEditingController(text: '');

  @override
  void initState() {
    super.initState();
    _loadGeminiKeyStatus();
    if (widget.initialMasjid != null) {
      final m = widget.initialMasjid!;
      _idController.text = m.id;
      _idManuallyEdited = true;
      _selectedCity = m.city.isNotEmpty ? m.city : 'sukkur';

      _nameEnController.text = m.localizedNames['english'] ?? m.nameKey;
      _nameUrController.text = m.localizedNames['urdu'] ?? '';
      _addressEnController.text = m.localizedAddresses['english'] ?? m.addressKey;
      _addressUrController.text = m.localizedAddresses['urdu'] ?? '';

      m.localizedNames.forEach((lang, text) {
        if (_langNameControllers.containsKey(lang)) {
          _langNameControllers[lang]!.text = text;
        }
      });

      m.localizedAddresses.forEach((lang, text) {
        if (_langAddressControllers.containsKey(lang)) {
          _langAddressControllers[lang]!.text = text;
        }
      });

      _is10LanguagesExpanded = m.localizedNames.isNotEmpty;
      _is10AddressesExpanded = m.localizedAddresses.isNotEmpty;

      final currentPin = m.pin ?? JamaatTimesService.instance.getMasjidPin(m.id);
      _pinController.text = currentPin ?? '';

      final contacts = m.contacts.isNotEmpty
          ? m.contacts
          : JamaatTimesService.instance.getMasjidContacts(m.id);
      if (contacts.isNotEmpty) {
        if (contacts.isNotEmpty) {
          _contact1NameController.text = contacts[0].name.isNotEmpty ? contacts[0].name : 'Imam Sb';
          _contact1PhoneController.text = contacts[0].phone;
        }
        if (contacts.length > 1) {
          _contact2NameController.text = contacts[1].name.isNotEmpty ? contacts[1].name : 'Muazan Sb';
          _contact2PhoneController.text = contacts[1].phone;
        }
        if (contacts.length > 2) {
          _contact3NameController.text = contacts[2].name.isNotEmpty ? contacts[2].name : 'Committee Admin';
          _contact3PhoneController.text = contacts[2].phone;
        }
      } else {
        final currentPhone = m.phone ?? JamaatTimesService.instance.getMasjidPhone(m.id);
        if (currentPhone != null && currentPhone.isNotEmpty) {
          _contact1PhoneController.text = currentPhone;
        }
      }

      final currentDevNote = m.devNote ?? JamaatTimesService.instance.getMasjidDevNote(m.id);
      _devNoteController.text = currentDevNote ?? '';
      final currentMapUrl = m.mapUrl ?? JamaatTimesService.instance.getMasjidMapUrl(m.id);
      _mapUrlController.text = currentMapUrl ?? '';

      final timing = JamaatTimesService.instance.getTimingFor(m);
      _initialTiming = timing;
      _fajr = timing.fajr;
      _zuhar = timing.zuhar;
      _asar = timing.asar;
      _isha = timing.isha;
      _jummah = timing.jummah;
      _isFajrFixed = timing.fajrUpdated.trim().isEmpty;
      _isZuharFixed = timing.zuharUpdated.trim().isEmpty;
      _isAsarFixed = timing.asarUpdated.trim().isEmpty;
      _isIshaFixed = timing.ishaUpdated.trim().isEmpty;
      _isJummahFixed = timing.jummahUpdated.trim().isEmpty;
      _fajrNoteController.text = timing.fajrNoteUr;
      _zuharNoteController.text = timing.zuharNoteUr;
      _asarNoteController.text = timing.asarNoteUr;
      _maghribNoteController.text = timing.maghribNoteUr;
      _ishaNoteController.text = timing.ishaNoteUr;
      _jummahNoteController.text = timing.jummahNoteUr;
    } else {
      _generateRandomPin();
      _nameEnController.addListener(_onEnglishNameChanged);
      _addressEnController.addListener(_onAddressChanged);
    }
  }

  @override
  void dispose() {
    _nameEnController.dispose();
    _nameUrController.dispose();
    _addressEnController.dispose();
    _addressUrController.dispose();
    _idController.dispose();
    _pinController.dispose();
    _contact1NameController.dispose();
    _contact1PhoneController.dispose();
    _contact2NameController.dispose();
    _contact2PhoneController.dispose();
    _contact3NameController.dispose();
    _contact3PhoneController.dispose();
    _devNoteController.dispose();
    _mapUrlController.dispose();
    for (final c in _langNameControllers.values) {
      c.dispose();
    }
    for (final c in _langAddressControllers.values) {
      c.dispose();
    }
    _fajrNoteController.dispose();
    _zuharNoteController.dispose();
    _asarNoteController.dispose();
    _maghribNoteController.dispose();
    _ishaNoteController.dispose();
    _jummahNoteController.dispose();
    super.dispose();
  }

  void _onEnglishNameChanged() {
    if (!_idManuallyEdited) {
      final nameSlug = _slugify(_nameEnController.text);
      final addrSlug = _slugify(_addressEnController.text);
      if (nameSlug.isNotEmpty) {
        _idController.text = addrSlug.isNotEmpty && addrSlug != 'sukkur'
            ? '${nameSlug}_$addrSlug'
            : nameSlug;
      }
    }
  }

  void _onAddressChanged() {
    if (!_idManuallyEdited && _nameEnController.text.isNotEmpty) {
      _onEnglishNameChanged();
    }
  }

  String _slugify(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
  }

  void _generateRandomPin() {
    final rand = Random();
    final pin = (1000 + rand.nextInt(9000)).toString();
    setState(() {
      _pinController.text = pin;
    });
  }

  Future<void> _loadGeminiKeyStatus() async {
    final key = await MasjidTranslationService.getGeminiApiKey();
    if (mounted) {
      setState(() => _hasGeminiKey = key.isNotEmpty);
    }
  }

  Future<void> _showGeminiKeyDialog() async {
    final existingKey = await MasjidTranslationService.getGeminiApiKey();
    if (!mounted) return;
    final keyController = TextEditingController(text: existingKey);
    bool obscure = true;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E282A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Icon(
                    Icons.auto_awesome_rounded,
                    color: _hasGeminiKey ? const Color(0xFF2E7D32) : const Color(0xFFD97706),
                    size: 22,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Gemini AI Translation Key',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Optional: Paste a free Google AI Studio Gemini API key for near-100% accurate 8-language translations using both Urdu & English together.\n\nIf left blank, upgraded Google Translate + MyMemory fallback is used automatically.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: keyController,
                      obscureText: obscure,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(obscure ? Icons.visibility_off : Icons.visibility, size: 18),
                          onPressed: () => setDialogState(() => obscure = !obscure),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                if (existingKey.isNotEmpty)
                  TextButton(
                    onPressed: () async {
                      await MasjidTranslationService.setGeminiApiKey('');
                      if (mounted) {
                        setState(() => _hasGeminiKey = false);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text('Gemini API key cleared. Using Google + MyMemory fallback.'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      }
                    },
                    child: const Text('Clear', style: TextStyle(color: Colors.redAccent)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () async {
                    final newKey = keyController.text.trim();
                    await MasjidTranslationService.setGeminiApiKey(newKey);
                    if (mounted) {
                      setState(() => _hasGeminiKey = newKey.isNotEmpty);
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        SnackBar(
                          content: Text(
                            newKey.isNotEmpty
                                ? 'Gemini AI Key saved! Auto-Populate will now use Gemini AI.'
                                : 'Gemini API key cleared. Using Google + MyMemory fallback.',
                          ),
                          backgroundColor: const Color(0xFF1B4332),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    keyController.dispose();
  }

  Future<void> _autoPopulateNames({bool silent = false}) async {
    final enName = _nameEnController.text.trim();
    final urName = _nameUrController.text.trim();

    if (enName.isEmpty && urName.isEmpty) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter English or Urdu Mosque Name first!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final targetLanguages = <String>[];
    for (final langKey in _langNameControllers.keys) {
      if (silent && _langNameControllers[langKey]!.text.trim().isNotEmpty) {
        continue;
      }
      if (!silent &&
          _manuallyEditedNames.contains(langKey) &&
          _langNameControllers[langKey]!.text.trim().isNotEmpty) {
        continue;
      }
      targetLanguages.add(langKey);
    }

    if (mounted) {
      setState(() => _isTranslatingNames = true);
    }

    try {
      final result = await MasjidTranslationService.translateMasjidField(
        englishInput: enName,
        urduInput: urName,
        targetLanguages: targetLanguages,
        isAddress: false,
      );

      if (mounted) {
        setState(() {
          if (urName.isEmpty && (result.translations['urdu'] ?? '').isNotEmpty) {
            _nameUrController.text = result.translations['urdu']!;
          }
          if (enName.isEmpty && (result.translations['english'] ?? '').isNotEmpty) {
            _nameEnController.text = result.translations['english']!;
          }
          for (final langKey in targetLanguages) {
            final translated = result.translations[langKey] ?? '';
            if (translated.isNotEmpty) {
              _langNameControllers[langKey]!.text = translated;
            }
          }
          if (!silent) {
            _is10LanguagesExpanded = true;
          }
        });
      }

      if (!silent && mounted) {
        _showTranslationFeedback(
          fieldLabel: 'Mosque Name',
          result: result,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isTranslatingNames = false);
      }
    }
  }

  Future<void> _autoPopulateAddresses({bool silent = false}) async {
    String enAddr = _addressEnController.text.trim();
    String urAddr = _addressUrController.text.trim();

    if (enAddr.isEmpty && urAddr.isEmpty) {
      if (!silent && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please enter English or Urdu Address first!'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // If one field is still the default 'Sukkur'/'سکھر' while the other was customized,
    // treat the default one as blank so it gets accurately translated too.
    final effectiveUr =
        (urAddr == 'سکھر' && enAddr.isNotEmpty && enAddr.toLowerCase() != 'sukkur') ? '' : urAddr;
    final effectiveEn =
        (enAddr.toLowerCase() == 'sukkur' && urAddr.isNotEmpty && urAddr != 'سکھر') ? '' : enAddr;

    final targetLanguages = <String>[];
    for (final langKey in _langAddressControllers.keys) {
      if (silent && _langAddressControllers[langKey]!.text.trim().isNotEmpty) {
        continue;
      }
      if (!silent &&
          _manuallyEditedAddresses.contains(langKey) &&
          _langAddressControllers[langKey]!.text.trim().isNotEmpty) {
        continue;
      }
      targetLanguages.add(langKey);
    }

    if (mounted) {
      setState(() => _isTranslatingAddresses = true);
    }

    try {
      final result = await MasjidTranslationService.translateMasjidField(
        englishInput: effectiveEn,
        urduInput: effectiveUr,
        targetLanguages: targetLanguages,
        isAddress: true,
      );

      if (mounted) {
        setState(() {
          if (effectiveUr.isEmpty && (result.translations['urdu'] ?? '').isNotEmpty) {
            _addressUrController.text = result.translations['urdu']!;
          }
          if (effectiveEn.isEmpty && (result.translations['english'] ?? '').isNotEmpty) {
            _addressEnController.text = result.translations['english']!;
          }
          for (final langKey in targetLanguages) {
            final translated = result.translations[langKey] ?? '';
            if (translated.isNotEmpty) {
              _langAddressControllers[langKey]!.text = translated;
            }
          }
          if (!silent) {
            _is10AddressesExpanded = true;
          }
        });
      }

      if (!silent && mounted) {
        _showTranslationFeedback(
          fieldLabel: 'Mosque Address',
          result: result,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isTranslatingAddresses = false);
      }
    }
  }

  void _showTranslationFeedback({
    required String fieldLabel,
    required MasjidTranslationResult result,
  }) {
    final String engineLabel;
    if (result.engineUsed == 'gemini') {
      engineLabel = 'Gemini AI';
    } else if (result.engineUsed == 'google_mymemory') {
      engineLabel = 'Google / MyMemory';
    } else {
      engineLabel = 'Offline Fallback';
    }

    String msg;
    Color bgColor = const Color(0xFF1B4332);

    if (result.fallbackLanguages.isEmpty) {
      msg = '$fieldLabel translated into all languages via $engineLabel!';
    } else {
      final failedList = result.fallbackLanguages.join(', ');
      msg = '$fieldLabel translated ($engineLabel). Offline fallback used for: $failedList — tap again to retry.';
      bgColor = const Color(0xFFD97706);
    }

    if (result.warningMessage != null && result.warningMessage!.isNotEmpty) {
      final isKeyError = result.warningMessage!.contains('rejected');
      if (isKeyError || result.fallbackLanguages.isNotEmpty) {
        msg = '${result.warningMessage!} $msg';
        bgColor = const Color(0xFFD97706);
      }
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: bgColor,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _pickTime(String current, ValueChanged<String> onSelected, {TimeOfDay? fallback}) async {
    final initial = _parseTimeOfDay(current, fallback: fallback ?? const TimeOfDay(hour: 12, minute: 0));
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked != null) {
      final hour = picked.hourOfPeriod == 0 ? 12 : picked.hourOfPeriod;
      final minute = picked.minute.toString().padLeft(2, '0');
      final period = picked.period == DayPeriod.am ? 'AM' : 'PM';
      onSelected('${hour.toString().padLeft(2, '0')}:$minute $period');
    }
  }

  TimeOfDay _parseTimeOfDay(String timeStr, {required TimeOfDay fallback}) {
    try {
      final clean = timeStr.trim().toUpperCase();
      if (clean == 'SUNSET' || clean.isEmpty) return fallback;
      final parts = clean.split(' ');
      final timeParts = parts[0].split(':');
      int h = int.parse(timeParts[0]);
      int m = int.parse(timeParts[1]);
      if (parts.length > 1) {
        if (parts[1] == 'PM' && h < 12) h += 12;
        if (parts[1] == 'AM' && h == 12) h = 0;
      }
      return TimeOfDay(hour: h, minute: m);
    } catch (_) {
      return fallback;
    }
  }

  Future<void> _saveAndPublish() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final id = _idController.text.trim();
    final nameEn = _nameEnController.text.trim();
    final nameUr = _nameUrController.text.trim();
    final pin = _pinController.text.trim();

    final List<MasjidContact> contactsList = [];
    final c1Phone = _contact1PhoneController.text.trim();
    if (c1Phone.isNotEmpty) {
      contactsList.add(MasjidContact(
        name: _contact1NameController.text.trim().isNotEmpty ? _contact1NameController.text.trim() : 'Imam Sb',
        phone: c1Phone,
      ));
    }
    final c2Phone = _contact2PhoneController.text.trim();
    if (c2Phone.isNotEmpty) {
      contactsList.add(MasjidContact(
        name: _contact2NameController.text.trim().isNotEmpty ? _contact2NameController.text.trim() : 'Muazan Sb',
        phone: c2Phone,
      ));
    }
    final c3Phone = _contact3PhoneController.text.trim();
    if (c3Phone.isNotEmpty) {
      contactsList.add(MasjidContact(
        name: _contact3NameController.text.trim().isNotEmpty ? _contact3NameController.text.trim() : 'Committee Admin',
        phone: c3Phone,
      ));
    }
    final primaryPhone = contactsList.isNotEmpty ? contactsList.first.phone : '';
    final devNote = _devNoteController.text.trim();
    final mapUrl = JamaatTimesService.normalizeMapUrl(_mapUrlController.text);

    if (id.isEmpty || (nameEn.isEmpty && nameUr.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter at least Name and unique Masjid ID.'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    // Check token
    final token = await DeveloperGistService.instance.getGistToken();
    if (token == null || token.isEmpty) {
      if (!mounted) return;
      _showTokenPrompt();
      return;
    }

    setState(() => _isSaving = true);

    try {
      // Ensure any remaining blank language fields are auto-translated before saving
      await Future.wait([
        _autoPopulateNames(silent: true),
        _autoPopulateAddresses(silent: true),
      ]);

      final finalNameEn = _nameEnController.text.trim();
      final finalNameUr = _nameUrController.text.trim();
      final finalAddrEn = _addressEnController.text.trim();
      final finalAddrUr = _addressUrController.text.trim();

      const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
      final now = DateTime.now();
      final todayStr = '${now.day.toString().padLeft(2, '0')} ${months[now.month - 1]} ${now.year}';

      // ── Assemble 10 Languages Dictionaries ──────────────────────────
      final Map<String, String> namesMap = {
        'english': finalNameEn.isNotEmpty ? finalNameEn : finalNameUr,
        'urdu': finalNameUr.isNotEmpty ? finalNameUr : finalNameEn,
      };
      _langNameControllers.forEach((lang, c) {
        final val = c.text.trim();
        if (val.isNotEmpty) namesMap[lang] = val;
      });

      final Map<String, String> addressesMap = {
        'english': finalAddrEn.isNotEmpty ? finalAddrEn : 'Sukkur',
        'urdu': finalAddrUr.isNotEmpty ? finalAddrUr : 'سکھر',
      };
      _langAddressControllers.forEach((lang, c) {
        final val = c.text.trim();
        if (val.isNotEmpty) addressesMap[lang] = val;
      });

      // ── Build Timing Object ────────────────────────────────────────
      String resolveUpdated(String newTime, bool isFixed, String? initialTime, String? initialUpdated) {
        if (isFixed) return '';
        if (initialTime == null || initialUpdated == null) {
          // New masjid being registered
          return todayStr;
        }
        final wasFixed = initialUpdated.trim().isEmpty;
        final timeChanged = newTime.trim() != initialTime.trim();
        if (wasFixed || timeChanged) {
          // User either un-fixed it or changed the time
          return todayStr;
        }
        // Time didn't change and was not fixed: preserve existing date
        return initialUpdated.isNotEmpty ? initialUpdated : todayStr;
      }

      final timing = JamaatTiming(
        fajr: _fajr,
        fajrUpdated: resolveUpdated(_fajr, _isFajrFixed, _initialTiming?.fajr, _initialTiming?.fajrUpdated),
        fajrNoteUr: _fajrNoteController.text.trim(),
        fajrNoteEn: _fajrNoteController.text.trim(),
        zuhar: _zuhar,
        zuharUpdated: resolveUpdated(_zuhar, _isZuharFixed, _initialTiming?.zuhar, _initialTiming?.zuharUpdated),
        zuharNoteUr: _zuharNoteController.text.trim(),
        zuharNoteEn: _zuharNoteController.text.trim(),
        asar: _asar,
        asarUpdated: resolveUpdated(_asar, _isAsarFixed, _initialTiming?.asar, _initialTiming?.asarUpdated),
        asarNoteUr: _asarNoteController.text.trim(),
        asarNoteEn: _asarNoteController.text.trim(),
        maghrib: 'Sunset',
        maghribNoteUr: _maghribNoteController.text.trim(),
        maghribNoteEn: _maghribNoteController.text.trim(),
        isha: _isha,
        ishaUpdated: resolveUpdated(_isha, _isIshaFixed, _initialTiming?.isha, _initialTiming?.ishaUpdated),
        ishaNoteUr: _ishaNoteController.text.trim(),
        ishaNoteEn: _ishaNoteController.text.trim(),
        jummah: _jummah,
        jummahUpdated: resolveUpdated(_jummah, _isJummahFixed, _initialTiming?.jummah, _initialTiming?.jummahUpdated),
        jummahNoteUr: _jummahNoteController.text.trim(),
        jummahNoteEn: _jummahNoteController.text.trim(),
      );

      // ── Gist Payload Map ───────────────────────────────────────────
      final bool isHidden = widget.initialMasjid?.isHidden ?? false;
      final String resolvedTargetCity = JamaatMasjidInfo.resolveCity(
        id: id,
        address: finalAddrEn.isNotEmpty ? finalAddrEn : finalAddrUr,
        city: _selectedCity,
        name: finalNameEn.isNotEmpty ? finalNameEn : finalNameUr,
        addresses: addressesMap,
        names: namesMap,
      );
      _selectedCity = resolvedTargetCity;

      final Map<String, dynamic> masjidGistMap = {
        'id': id,
        'pin': pin,
        'city': resolvedTargetCity,
        'name': finalNameEn.isNotEmpty ? finalNameEn : finalNameUr,
        'address': finalAddrEn.isNotEmpty ? finalAddrEn : finalAddrUr,
        'hidden': isHidden,
        if (contactsList.isNotEmpty) 'contacts': contactsList.map((c) => c.toJson()).toList(),
        if (primaryPhone.isNotEmpty) 'phone': primaryPhone,
        if (devNote.isNotEmpty) 'dev_note': devNote,
        'map_url': mapUrl,
        'names': namesMap,
        'addresses': addressesMap,
        ...timing.toJson(),
      };

      // 1. Publish directly to GitHub Gist
      final gistResult = await DeveloperGistService.instance.saveMasjidToGist(masjidGistMap);

      if (!gistResult.success) {
        if (mounted) {
          setState(() => _isSaving = false);
          _showErrorDialog(gistResult.message);
        }
        return;
      }

      // 2. Register runtime dynamic masjid in app & sync to Firestore
      final newMasjidInfo = JamaatMasjidInfo(
        id: id,
        nameKey: finalNameEn.isNotEmpty ? finalNameEn : finalNameUr,
        addressKey: finalAddrEn.isNotEmpty ? finalAddrEn : (resolvedTargetCity == 'karachi' ? 'Karachi' : 'Sukkur'),
        defaultTimings: timing,
        isHidden: isHidden,
        localizedNames: namesMap,
        localizedAddresses: addressesMap,
        pin: pin,
        city: resolvedTargetCity,
        contacts: contactsList,
        phone: primaryPhone.isNotEmpty ? primaryPhone : null,
        devNote: devNote.isNotEmpty ? devNote : null,
        mapUrl: mapUrl,
      );

      await JamaatTimesService.instance.registerDynamicMasjid(newMasjidInfo);

      if (mounted) {
        setState(() => _isSaving = false);
        final displayName = namesMap['english'] ?? finalNameEn;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1B4332),
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.initialMasjid != null
                        ? '$displayName updated successfully on Gist & Firestore!'
                        : '$displayName successfully published to Gist & Firestore!',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        _showErrorDialog('Failed to save masjid: $e');
      }
    }
  }

  void _showTokenPrompt() {
    final tokenController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('GitHub Token Required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'A GitHub Personal Access Token with "gist" permission is required to save changes to the cloud.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: tokenController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Personal Access Token (ghp_...)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B4332)),
            onPressed: () async {
              final t = tokenController.text.trim();
              if (t.isNotEmpty) {
                await DeveloperGistService.instance.saveGistToken(t);
                if (ctx.mounted) Navigator.pop(ctx);
                _saveAndPublish();
              }
            },
            child: const Text('Save Token & Continue', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String msg) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Publish Error'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  String _t(SettingsProvider settings, String en, [String? ur, String? sd, String? ar]) {
    final lang = settings.language;
    if (['urdu', 'sindhi', 'arabic', 'persian'].contains(lang)) {
      if (ur != null && ur.isNotEmpty) return ur;
    }
    final map = worldTranslations[lang];
    if (map != null && map.containsKey(en)) {
      return map[en]!;
    }
    return settings.translate(en, ur ?? en, sd ?? ur ?? en, ar);
  }

  String? _effectiveFont(BuildContext context, SettingsProvider settings) {
    if (['urdu', 'sindhi', 'arabic', 'persian'].contains(settings.language)) {
      return AppTheme.getFontForLanguage(context, 'urdu');
    }
    return AppTheme.getFontForLanguage(context, settings.language);
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRtl = settings.isRtl;

    final isEditMode = widget.initialMasjid != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditMode
              ? _t(settings, 'Edit Masjid Details', 'مسجد کی معلومات میں ترمیم', 'مسجد جي معلومات ۾ ترميم', 'تعديل بيانات المسجد')
              : _t(settings, 'Add New Masjid', 'نئی مسجد شامل کریں', 'نئين مسجد شامل ڪريو', 'إضافة مسجد جديد'),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontFamily: _effectiveFont(context, settings),
          ),
        ),
        backgroundColor: isDark ? const Color(0xFF1A2426) : const Color(0xFF1B4332),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _showGeminiKeyDialog,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: _hasGeminiKey
                    ? const Color(0xFF2E7D32).withValues(alpha: 0.45)
                    : Colors.white.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: _hasGeminiKey ? const Color(0xFF81C784) : Colors.white38,
                  ),
                ),
              ),
              icon: Icon(
                _hasGeminiKey ? Icons.auto_awesome_rounded : Icons.vpn_key_rounded,
                size: 16,
                color: _hasGeminiKey ? const Color(0xFFA5D6A7) : Colors.amberAccent,
              ),
              label: Text(
                _hasGeminiKey ? 'AI Ready' : 'AI Key',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
      body: Directionality(
        textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            children: [
              // ── Header Card ───────────────────────────────────────
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [const Color(0xFF1E282A), const Color(0xFF151C1E)]
                        : [const Color(0xFF1B4332), const Color(0xFF2D6A4F)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isEditMode ? Icons.edit_note_rounded : Icons.add_business_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEditMode
                                ? _t(settings, 'Edit Mosque Info (10 Languages)', 'مسجد کا نام اور پتہ اپڈیٹ کریں (10 زبانیں)', 'مسجد جو نالو ۽ پتو اپڊيٽ ڪريو (۱۰ ٻوليون)', 'تحديث بيانات المسجد (١٠ لغات)')
                                : _t(settings, 'Register Masjid Across 10 Languages', 'تمام 10 زبانوں کے ساتھ نئی مسجد شامل کریں', 'سڀ ۱۰ ٻولين سان نئين مسجد شامل ڪريو', 'تسجيل مسجد جديد بكل اللغات العشر'),
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                              fontFamily: _effectiveFont(context, settings),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isEditMode
                                ? _t(settings, 'Updates name, translations & address on Gist & Firestore', 'گٹ ہب جسٹ اور فائر اسٹور پر نام اور پتے کی معلومات اپڈیٹ کریں', 'گٽ هب جسٽ ۽ فائر اسٽور تي نالو ۽ پتو اپڊيٽ ڪريو', 'تحديث الاسم والعنوان على السحابة')
                                : _t(settings, 'Saves to GitHub Gist & Google Cloud Firestore', 'گٹ ہب جسٹ اور گوگل فائر اسٹور پر لائیو محفوظ ہوتا ہے', 'گٽ هب جسٽ ۽ گوگل فائر اسٽور تي لائيو محفوظ ٿيندو', 'يتم الحفظ في السحابة لجميع المستخدمين فوراً'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ── Step 1: Mosque Names ──────────────────────────────
              _buildSectionHeader(
                context,
                title: _t(settings, 'Mosque Names', 'مسجد کا نام', 'مسجد جو نالو', 'اسم المسجد'),
                icon: Icons.title_rounded,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              // English Name
              TextFormField(
                controller: _nameEnController,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'English Name *',
                  hintText: 'e.g. Jamia Masjid Al-Farooq',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.language_rounded),
                ),
                validator: (val) {
                  if ((val == null || val.trim().isEmpty) && _nameUrController.text.trim().isEmpty) {
                    return 'Please enter English or Urdu name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),

              // Urdu Name
              TextFormField(
                controller: _nameUrController,
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(
                  labelText: 'اردو نام * (Urdu Name)',
                  hintText: 'مثلاً: جامع مسجد الفاروق',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.edit_note_rounded),
                ),
                validator: (val) {
                  if ((val == null || val.trim().isEmpty) && _nameEnController.text.trim().isEmpty) {
                    return 'براہ کرم اردو یا انگلش نام درج کریں';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),

              // Auto-Populate Button (Names)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  side: const BorderSide(color: Color(0xFF2E7D32)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: _isTranslatingNames
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF2E7D32),
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, color: Color(0xFF2E7D32)),
                label: Text(
                  _isTranslatingNames
                      ? _t(settings, 'Auto-Translating Name...', 'نام ترجمہ ہو رہا ہے...', 'نالو ترجمو ٿي رهيو آهي...', 'جاري ترجمة الاسم...')
                      : _t(settings, 'Auto-Populate Remaining 8 Languages', 'باقی تمام ۸ زبانوں کے نام خودکار تیار کریں', 'باقي سڀني ۸ ٻولين جا نالا خودڪار ٺاهيو', 'توليد تلقائي لبقية اللغات الثمانية'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontFamily: _effectiveFont(context, settings),
                    color: const Color(0xFF2E7D32),
                  ),
                ),
                onPressed: _isTranslatingNames ? null : () => _autoPopulateNames(),
              ),

              const SizedBox(height: 14),

              // Expandable 10 Languages Accordion (Names)
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E282A) : const Color(0xFFF7F9FA),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: ExpansionTile(
                  key: ValueKey('names_expansion_$_is10LanguagesExpanded'),
                  initiallyExpanded: _is10LanguagesExpanded,
                  onExpansionChanged: (exp) => setState(() => _is10LanguagesExpanded = exp),
                  leading: const Icon(Icons.translate_rounded, color: Color(0xFF1B4332)),
                  title: Text(
                    _t(settings, 'View / Edit All 10 Languages', 'تمام 10 زبانیں دیکھیں اور تبدیل کریں', 'سڀ ۱۰ ٻوليون ڏسو ۽ تبديل ڪريو', 'عرض وتعديل كل اللغات العشر'),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: _effectiveFont(context, settings),
                    ),
                  ),
                  subtitle: Text(
                    'Sindhi, Arabic, Persian, Turkish, French, Hindi, Bengali, Indonesian',
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Column(
                        children: [
                          _buildLangRow('سنڌي (Sindhi)', _langNameControllers['sindhi']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedNames.add('sindhi')),
                          _buildLangRow('العربية (Arabic)', _langNameControllers['arabic']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedNames.add('arabic')),
                          _buildLangRow('فارسی (Persian)', _langNameControllers['persian']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedNames.add('persian')),
                          _buildLangRow('हिन्दी (Hindi)', _langNameControllers['hindi']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedNames.add('hindi')),
                          _buildLangRow('বাংলা (Bengali)', _langNameControllers['bengali']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedNames.add('bengali')),
                          _buildLangRow('Türkçe (Turkish)', _langNameControllers['turkish']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedNames.add('turkish')),
                          _buildLangRow('Français (French)', _langNameControllers['french']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedNames.add('french')),
                          _buildLangRow('Bahasa Indonesia', _langNameControllers['indonesian']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedNames.add('indonesian')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ── Step 2: Mosque Address ────────────────────────────
              _buildSectionHeader(
                context,
                title: _t(settings, 'Mosque Address', 'مسجد کا پتہ / علاقہ', 'مسجد جو پتو / علائقو', 'عنوان المسجد / المنطقة'),
                icon: Icons.location_on_rounded,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              // English Address
              TextFormField(
                controller: _addressEnController,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: 'English Address',
                  hintText: 'e.g. Military Road, Sukkur',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.place_rounded),
                ),
              ),
              const SizedBox(height: 10),

              // Urdu Address
              TextFormField(
                controller: _addressUrController,
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(
                  labelText: 'اردو پتہ (Urdu Address)',
                  hintText: 'مثلاً: ملٹری روڈ، سکھر',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.pin_drop_rounded),
                ),
              ),
              const SizedBox(height: 12),

              // Auto-Populate Button (Addresses)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  side: const BorderSide(color: Color(0xFF2E7D32)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: _isTranslatingAddresses
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF2E7D32),
                        ),
                      )
                    : const Icon(Icons.auto_awesome_rounded, color: Color(0xFF2E7D32)),
                label: Text(
                  _isTranslatingAddresses
                      ? _t(settings, 'Auto-Translating Address...', 'پتہ ترجمہ ہو رہا ہے...', 'پتو ترجمو ٿي رهيو آهي...', 'جاري ترجمة العنوان...')
                      : _t(settings, 'Auto-Populate Remaining 8 Languages', 'باقی تمام ۸ زبانوں کا پتہ خودکار تیار کریں', 'باقي سڀني ۸ ٻولين جو پتو خودڪار ٺاهيو', 'توليد تلقائي لبقية اللغات الثمانية'),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontFamily: _effectiveFont(context, settings),
                    color: const Color(0xFF2E7D32),
                  ),
                ),
                onPressed: _isTranslatingAddresses ? null : () => _autoPopulateAddresses(),
              ),

              const SizedBox(height: 14),

              // Expandable 10 Languages Accordion (Addresses)
              Container(
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E282A) : const Color(0xFFF7F9FA),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
                ),
                child: ExpansionTile(
                  key: ValueKey('addresses_expansion_$_is10AddressesExpanded'),
                  initiallyExpanded: _is10AddressesExpanded,
                  onExpansionChanged: (exp) => setState(() => _is10AddressesExpanded = exp),
                  leading: const Icon(Icons.translate_rounded, color: Color(0xFF1B4332)),
                  title: Text(
                    _t(settings, 'View / Edit All 10 Languages', 'تمام 10 زبانیں دیکھیں اور تبدیل کریں', 'سڀ ۱۰ ٻوليون ڏسو ۽ تبديل ڪريو', 'عرض وتعديل كل اللغات العشر'),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      fontFamily: _effectiveFont(context, settings),
                    ),
                  ),
                  subtitle: Text(
                    'Sindhi, Arabic, Persian, Turkish, French, Hindi, Bengali, Indonesian',
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.white60 : Colors.black54),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Column(
                        children: [
                          _buildLangRow('سنڌي (Sindhi)', _langAddressControllers['sindhi']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedAddresses.add('sindhi')),
                          _buildLangRow('العربية (Arabic)', _langAddressControllers['arabic']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedAddresses.add('arabic')),
                          _buildLangRow('فارسی (Persian)', _langAddressControllers['persian']!, TextDirection.rtl, onManualChanged: () => _manuallyEditedAddresses.add('persian')),
                          _buildLangRow('हिन्दी (Hindi)', _langAddressControllers['hindi']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedAddresses.add('hindi')),
                          _buildLangRow('বাংলা (Bengali)', _langAddressControllers['bengali']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedAddresses.add('bengali')),
                          _buildLangRow('Türkçe (Turkish)', _langAddressControllers['turkish']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedAddresses.add('turkish')),
                          _buildLangRow('Français (French)', _langAddressControllers['french']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedAddresses.add('french')),
                          _buildLangRow('Bahasa Indonesia', _langAddressControllers['indonesian']!, TextDirection.ltr, onManualChanged: () => _manuallyEditedAddresses.add('indonesian')),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ── Step 3: ID & Committee PIN ────────────────────────
              _buildSectionHeader(
                context,
                title: _t(settings, 'Masjid ID & Committee PIN', 'مسجد شناختی کوڈ اور کمیٹی پن', 'مسجد آءِ ڊي ۽ ڪميٽي پن', 'معرف المسجد والرقم السري'),
                icon: Icons.key_rounded,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              DropdownButtonFormField<String>(
                value: _selectedCity,
                decoration: InputDecoration(
                  labelText: 'Target City *',
                  helperText: 'Select which city this masjid belongs to',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.location_city_rounded),
                ),
                items: const [
                  DropdownMenuItem(value: 'sukkur', child: Text('Sukkur (سکھر)')),
                  DropdownMenuItem(value: 'karachi', child: Text('Karachi (کراچی)')),
                ],
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedCity = val;
                      if (!isEditMode && !_idManuallyEdited) {
                        if (val == 'karachi') {
                          _addressEnController.text = 'Karachi';
                          _addressUrController.text = 'کراچی';
                        } else {
                          _addressEnController.text = 'Sukkur';
                          _addressUrController.text = 'سکھر';
                        }
                      }
                    });
                  }
                },
              ),
              const SizedBox(height: 12),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _idController,
                      textDirection: TextDirection.ltr,
                      readOnly: isEditMode,
                      enabled: !isEditMode,
                      decoration: InputDecoration(
                        labelText: 'Unique ID *',
                        hintText: 'masjid_slug',
                        helperText: isEditMode ? 'Fixed ID (Permanent)' : 'Auto-generated or custom slug',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        prefixIcon: Icon(isEditMode ? Icons.lock_outline_rounded : Icons.tag_rounded),
                      ),
                      onChanged: (_) => _idManuallyEdited = true,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'ID is required';
                        if (!RegExp(r'^[a-z0-9_]+$').hasMatch(val.trim())) {
                          return 'Only lowercase a-z, 0-9, and _';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _pinController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(8),
                      ],
                      decoration: InputDecoration(
                        labelText: 'Committee PIN *',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.refresh_rounded),
                          tooltip: 'Generate Random PIN',
                          onPressed: _generateRandomPin,
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().length < 4) return 'Min 4 digits';
                        return null;
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // ── Developer Private Contacts (Up to 3 People) ─────────
              Text(
                _t(
                  settings,
                  'Imam / Muazan / Committee Contacts (Up to 3 - Dev Only)',
                  'امام / موذن / کمیٹی کے رابطے (زیادہ سے زیادہ 3 - ڈویلپر موڈ)',
                  'امام / موذن / ڪميٽي جا رابطا (3 تائين)',
                  'جهات اتصال المسجد (حتى 3 أشخاص - خاص بالمطور)',
                ),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  fontFamily: _effectiveFont(context, settings),
                  color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857),
                ),
              ),
              const SizedBox(height: 8),

              // Contact 1
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _contact1NameController,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Contact 1 Name', 'رابطہ 1 نام', 'رابطو 1 نالو', 'اسم 1'),
                        hintText: 'e.g. Imam Maulana XYZ',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.person_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextFormField(
                      controller: _contact1PhoneController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Mobile Number 1', 'موبائل نمبر 1', 'موبائل 1', 'الهاتف 1'),
                        hintText: '03001234567',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF10B981)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Contact 2
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _contact2NameController,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Contact 2 Name', 'رابطہ 2 نام', 'رابطو 2 نالو', 'اسم 2'),
                        hintText: 'e.g. Muazan Sb',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextFormField(
                      controller: _contact2PhoneController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Mobile Number 2', 'موبائل نمبر 2', 'موبائل 2', 'الهاتف 2'),
                        hintText: '03019876543',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF10B981)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Contact 3
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _contact3NameController,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Contact 3 Name', 'رابطہ 3 نام', 'رابطو 3 نالو', 'اسم 3'),
                        hintText: 'e.g. Committee Admin',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.person_outline_rounded, size: 18),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 4,
                    child: TextFormField(
                      controller: _contact3PhoneController,
                      textDirection: TextDirection.ltr,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: _t(settings, 'Mobile Number 3', 'موبائل نمبر 3', 'موبائل 3', 'الهاتف 3'),
                        hintText: '03025555555',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        prefixIcon: const Icon(Icons.phone_rounded, size: 18, color: Color(0xFF10B981)),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Developer Private Note (Private to Developer Mode)
              TextFormField(
                controller: _devNoteController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: _t(
                    settings,
                    'Developer Private Note (Optional)',
                    'ڈویلپر پرائیویٹ نوٹ (اختیاری)',
                    'ڊولپر پرائيويٽ نوٽ (اختياري)',
                    'ملاحظة خاصة بالمطور (اختياري)',
                  ),
                  hintText: _t(
                    settings,
                    'e.g. Committee contact person, best time to call Imam Sb, etc.',
                    'مثلاً رابطہ کار کا نام، امام صاحب سے بات کا مناسب وقت وغیرہ',
                    'رابطي جو مناسب وقت يا انتظاميه جا تفصيل',
                    'معلومات الاتصال، الأوقات المفضلة للمحادثة',
                  ),
                  helperText: _t(
                    settings,
                    '100% private in Developer Mode, never shown to public users.',
                    'صرف ڈویلپر موڈ میں نظر آئے گا، عام صارفین سے پوشیدہ رہے گا۔',
                    'صرف ڊولپر موڊ ۾ نظر ايندو.',
                    'خاص بالمطور فقط، لا يظهر للمستخدمين العاديين.',
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.sticky_note_2_rounded, color: Color(0xFFF59E0B)),
                ),
              ),

              const SizedBox(height: 14),

              // Masjid Location (Google Maps Link / GPS Coordinates)
              TextFormField(
                controller: _mapUrlController,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: _t(
                    settings,
                    'Masjid Location / Google Maps Link (Optional)',
                    'مسجد لوکیشن / گوگل میپس لنک (اختیاری)',
                    'مسجد لوڪيشن / گوگل ميپس لنڪ (اختياري)',
                    'موقع المسجد / رابط خرائط جوجل (اختياري)',
                  ),
                  hintText: 'https://maps.app.goo.gl/...  or  27.7052, 68.8574',
                  helperText: _t(
                    settings,
                    'Leave empty to hide Map button. Paste link or tap Current GPS.',
                    'خالی چھوڑیں تو میپ بٹن نہیں دکھے گا۔ لنک پیسٹ کریں یا کرنٹ GPS دبائیں۔',
                    'خالي ڇڏڻ سان ميپ بٽڻ نه ڏيکاريندو.',
                    'اتركه فارغاً لإخفاء زر الخريطة. الصق الرابط أو استخدم GPS.',
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  prefixIcon: const Icon(Icons.location_on_rounded, color: Color(0xFF0EA5E9)),
                  suffixIcon: _mapUrlController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => setState(() => _mapUrlController.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _isFetchingGps ? null : () async {
                      setState(() => _isFetchingGps = true);
                      try {
                        LocationPermission perm = await Geolocator.checkPermission();
                        if (perm == LocationPermission.denied) {
                          perm = await Geolocator.requestPermission();
                        }
                        if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Location permission denied')),
                            );
                          }
                          return;
                        }
                        final pos = await Geolocator.getCurrentPosition(
                          locationSettings: const LocationSettings(
                            accuracy: LocationAccuracy.high,
                            timeLimit: Duration(seconds: 15),
                          ),
                        );
                        final url = 'https://www.google.com/maps/search/?api=1&query=${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}';
                        if (mounted) {
                          setState(() => _mapUrlController.text = url);
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('GPS error: $e')),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _isFetchingGps = false);
                      }
                    },
                    icon: _isFetchingGps
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location_rounded, size: 16),
                    label: Text(_t(settings, 'Use Current GPS', 'موجودہ GPS لوکیشن', 'موجوده GPS', 'الموقع الحالي')),
                  ),
                  if (_mapUrlController.text.trim().isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final normalized = JamaatTimesService.normalizeMapUrl(_mapUrlController.text);
                        final uri = Uri.tryParse(normalized);
                        if (uri != null) {
                          await launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      icon: const Icon(Icons.map_rounded, size: 16),
                      label: Text(_t(settings, 'Test in Maps', 'میپس میں چیک کریں', 'ميپس ۾ چيڪ ڪريو', 'اختبار في الخرائط')),
                    ),
                ],
              ),

              const SizedBox(height: 14),

              // Masjid Exterior Photo (Developer Upload / Replace / Remove)
              MasjidPhotoManagerBox(
                masjidId: _idController.text.trim(),
                masjidName: _nameEnController.text.trim().isNotEmpty
                    ? _nameEnController.text.trim()
                    : _nameUrController.text.trim(),
                language: settings.language,
                isDeveloper: true,
                onChanged: () => setState(() {}),
              ),

              const SizedBox(height: 18),

              // ── Step 4: Prayer Timings & Notes ────────────────────
              _buildSectionHeader(
                context,
                title: _t(settings, 'Prayer Timings & Notes', 'اوقاتِ باجماعت اور نوٹس', 'باجماعت جا وقت ۽ نوٽ', 'مواقيت الصلاة والملاحظات'),
                icon: Icons.access_time_filled_rounded,
                isDark: isDark,
              ),
              const SizedBox(height: 10),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Fajr',
                timeValue: _fajr,
                onPickTime: () => _pickTime(_fajr, (v) => setState(() => _fajr = v), fallback: const TimeOfDay(hour: 6, minute: 0)),
                noteController: _fajrNoteController,
                noteHint: 'e.g. 15 mins after Azan',
                isFixed: _isFajrFixed,
                onFixedChanged: (v) => setState(() => _isFajrFixed = v),
              ),
              const SizedBox(height: 8),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Zuhar',
                timeValue: _zuhar,
                onPickTime: () => _pickTime(_zuhar, (v) => setState(() => _zuhar = v), fallback: const TimeOfDay(hour: 13, minute: 30)),
                noteController: _zuharNoteController,
                noteHint: 'e.g. Fixed time',
                isFixed: _isZuharFixed,
                onFixedChanged: (v) => setState(() => _isZuharFixed = v),
              ),
              const SizedBox(height: 8),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Asar',
                timeValue: _asar,
                onPickTime: () => _pickTime(_asar, (v) => setState(() => _asar = v), fallback: const TimeOfDay(hour: 16, minute: 45)),
                noteController: _asarNoteController,
                noteHint: 'e.g. In Winter: 04:30 PM',
                isFixed: _isAsarFixed,
                onFixedChanged: (v) => setState(() => _isAsarFixed = v),
              ),
              const SizedBox(height: 8),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Maghrib',
                timeValue: _maghrib,
                isLocked: true,
                onPickTime: () {},
                noteController: _maghribNoteController,
                noteHint: 'Fixed at Sunset according to Jantri',
              ),
              const SizedBox(height: 8),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Isha',
                timeValue: _isha,
                onPickTime: () => _pickTime(_isha, (v) => setState(() => _isha = v), fallback: const TimeOfDay(hour: 20, minute: 0)),
                noteController: _ishaNoteController,
                noteHint: 'e.g. Taraweeh begins 08:30 PM',
                isFixed: _isIshaFixed,
                onFixedChanged: (v) => setState(() => _isIshaFixed = v),
              ),
              const SizedBox(height: 8),

              _buildPrayerTimingCard(
                context,
                settings: settings,
                isDark: isDark,
                nameKey: 'Jummah',
                timeValue: _jummah,
                onPickTime: () => _pickTime(_jummah, (v) => setState(() => _jummah = v), fallback: const TimeOfDay(hour: 13, minute: 45)),
                noteController: _jummahNoteController,
                noteHint: 'e.g. 1st: 01:30 PM, 2nd: 02:15 PM',
                isFixed: _isJummahFixed,
                onFixedChanged: (v) => setState(() => _isJummahFixed = v),
              ),

              const SizedBox(height: 24),

              // ── Submit Button ─────────────────────────────────────
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1B4332),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 3,
                  ),
                  icon: _isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(isEditMode ? Icons.save_rounded : Icons.cloud_upload_rounded, size: 24),
                  label: Text(
                    _isSaving
                        ? _t(settings, 'Saving Changes to Cloud...', 'کلاؤڈ پر محفوظ ہو رہا ہے...', 'ڪلائوڊ تي محفوظ ٿي رهيو آهي...', 'جاري حفظ التغييرات...')
                        : (isEditMode
                            ? _t(settings, 'Update Masjid Details & Sync', 'مسجد کی تفصیلات محفوظ کریں', 'مسجد جي تفصيل محفوظ ڪريو', 'حفظ بيانات المسجد ومزامنتها')
                            : _t(settings, 'Save & Publish Masjid to Cloud', 'نئی مسجد کلاؤڈ پر شائع اور محفوظ کریں', 'نئين مسجد ڪلائوڊ تي شايع ۽ محفوظ ڪريو', 'حفظ ونشر المسجد في السحابة')),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      fontFamily: _effectiveFont(context, settings),
                    ),
                  ),
                  onPressed: _isSaving ? null : _saveAndPublish,
                ),
              ),

              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context, {
    required String title,
    required IconData icon,
    required bool isDark,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332)),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.bold,
            color: isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332),
          ),
        ),
      ],
    );
  }

  Widget _buildLangRow(
    String label,
    TextEditingController controller,
    TextDirection dir, {
    VoidCallback? onManualChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        controller: controller,
        textDirection: dir,
        onChanged: (_) => onManualChanged?.call(),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    );
  }

  Widget _buildPrayerTimingCard(
    BuildContext context, {
    required SettingsProvider settings,
    required bool isDark,
    required String nameKey,
    required String timeValue,
    required VoidCallback onPickTime,
    required TextEditingController noteController,
    required String noteHint,
    bool isLocked = false,
    bool isFixed = false,
    ValueChanged<bool>? onFixedChanged,
  }) {
    final lang = settings.language;
    final bool useUrdu = ['urdu', 'sindhi', 'arabic', 'persian'].contains(lang);
    final urduName = switch (nameKey) {
      'Fajr' => 'فجر',
      'Zuhar' => 'ظہر',
      'Asar' => 'عصر',
      'Maghrib' => 'مغرب',
      'Isha' => 'عشاء',
      'Jummah' => 'جمعہ',
      _ => nameKey,
    };
    String getDisplayName() {
      if (useUrdu) return urduName;
      switch (nameKey) {
        case 'Fajr': return settings.translate('Fajr', 'فجر', 'فجر', 'الفجر');
        case 'Zuhar': return settings.translate('Zuhar', 'ظہر', 'ظهر', 'الظهر');
        case 'Asar': return settings.translate('Asar', 'عصر', 'عصر', 'العصر');
        case 'Maghrib': return settings.translate('Maghrib', 'مغرب', 'مغرب', 'المغرب');
        case 'Isha': return settings.translate('Isha', 'عشاء', 'عشاء', 'العشاء');
        case 'Jummah': return settings.translate('Jummah', 'جمعہ', 'جمعو', 'الجمعة');
        default: return nameKey;
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF222C2E) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      getDisplayName(),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        fontFamily: _effectiveFont(context, settings),
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (onFixedChanged != null) ...[
                      const SizedBox(height: 3),
                      InkWell(
                        onTap: () => onFixedChanged(!isFixed),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isFixed ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                size: 16,
                                color: isFixed
                                    ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                    : (isDark ? Colors.white38 : Colors.grey),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isFixed
                                    ? _t(settings, 'Fixed (No Date)', 'مستقل وقت (بغیر تاریخ)', 'پڪو وقت (بغير تاريخ)', 'وقت ثابت (بدون تاريخ)')
                                    : _t(settings, 'Show Update Date', 'تاریخ دکھائیں', 'تاريخ ڏيکاريو', 'إظهار التاريخ'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: isFixed ? FontWeight.bold : FontWeight.w500,
                                  color: isFixed
                                      ? (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332))
                                      : (isDark ? Colors.white60 : Colors.grey[700]),
                                  fontFamily: _effectiveFont(context, settings),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else if (isLocked) ...[
                      const SizedBox(height: 3),
                      Text(
                        _t(settings, 'Fixed at Sunset', 'غروب آفتاب پر مقرر', 'سج لٿي تي مقرر', 'ثابت عند الغروب'),
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? const Color(0xFF81C784) : const Color(0xFF2D6A4F),
                          fontFamily: _effectiveFont(context, settings),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              InkWell(
                onTap: isLocked ? null : onPickTime,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: isLocked
                        ? (isDark ? Colors.white12 : Colors.grey.withValues(alpha: 0.15))
                        : const Color(0xFF1B4332).withValues(alpha: isDark ? 0.35 : 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isLocked
                          ? (isDark ? Colors.white24 : Colors.grey.withValues(alpha: 0.3))
                          : const Color(0xFF1B4332).withValues(alpha: isDark ? 0.45 : 0.25),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          timeValue,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: isLocked
                                ? (isDark ? Colors.white60 : Colors.black54)
                                : (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        isLocked ? Icons.lock_outline_rounded : Icons.edit_rounded,
                        size: 15,
                        color: isLocked
                            ? (isDark ? Colors.white54 : Colors.black45)
                            : (isDark ? const Color(0xFF81C784) : const Color(0xFF1B4332)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: noteController,
            style: const TextStyle(fontSize: 12.5),
            decoration: InputDecoration(
              isDense: true,
              labelText: _t(settings, '$nameKey Note (Optional)', '$urduName کا اضافی نوٹ (اختیاری)', '$nameKey جو اضافي نوٽ (اختياري)', 'ملاحظة $nameKey (اختياري)'),
              hintText: noteHint,
              prefixIcon: const Icon(Icons.sticky_note_2_outlined, size: 18),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
        ],
      ),
    );
  }
}
