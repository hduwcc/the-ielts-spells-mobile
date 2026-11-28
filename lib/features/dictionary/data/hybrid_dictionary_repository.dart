import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../models/dictionary_models.dart';
import 'mlkit_translator_stub.dart'
    if (dart.library.io) 'mlkit_translator_io.dart';
import 'sqlite_dict_stub.dart'
    if (dart.library.io) 'sqlite_dict_io.dart';

class HybridDictionaryRepository {
  HybridDictionaryRepository._();
  static final HybridDictionaryRepository instance = HybridDictionaryRepository._();

  static const String _recentCacheKey = 'dict_recent_entries_v1';
  static const String _historyWordsKey = 'dict_recent_queries_v1';
  static const String _geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

  final SqliteDictionaryAdapter _sqlite = SqliteDictionaryAdapter();
  final MlKitTranslatorAdapter _mlkit = MlKitTranslatorAdapter();

  List<Map<String, dynamic>>? _coreEntries;
  final Map<String, Map<String, dynamic>> _exactIndex = {};
  final Map<String, Map<String, dynamic>> _normIndex = {};
  final Map<String, DictionaryWordFamilyItem> _wordFamilyFallback = {};

  bool get supportsNativeOffline => !kIsWeb;
  bool get supportsMlKit => !kIsWeb && _mlkit.isSupported;

  Future<void> _ensureCoreLoaded() async {
    if (_coreEntries != null) return;
    try {
      final raw = await rootBundle.loadString('assets/dict/core_ielts_dict.json');
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final list = <Map<String, dynamic>>[];
        for (final rawItem in decoded) {
          if (rawItem is! Map) continue;
          final rawMap = Map<String, dynamic>.from(rawItem);
          final dir = (rawMap['d'] ?? rawMap['direction'] ?? 'EN_VI').toString();
          final headword = (rawMap['w'] ?? rawMap['headword'] ?? '').toString().trim();
          if (headword.isEmpty) continue;
          final lower = headword.toLowerCase();
          final norm = DictionaryDirection.normalizeForSearch(headword);
          final payload = Map<String, dynamic>.from(
            (rawMap['pl'] ?? rawMap['payload'] ?? const {}) as Map,
          );
          final normalized = <String, dynamic>{
            'direction': dir,
            'headword': headword,
            'headwordLower': lower,
            'normalizedHeadword': norm,
            'ipa': rawMap['i'] ?? rawMap['ipa'],
            'cefrLevel': rawMap['c'] ?? rawMap['cefrLevel'],
            'partOfSpeech': rawMap['p'] ?? rawMap['partOfSpeech'],
            'summary': rawMap['s'] ?? rawMap['summary'],
            'payload': payload,
            'source': rawMap['src'] ?? rawMap['source'] ?? 'CORE',
          };
          list.add(normalized);
          _exactIndex.putIfAbsent('$dir::$lower', () => normalized);
          _normIndex.putIfAbsent('$dir::$norm', () => normalized);

          final wfList = payload['wordFamily'];
          if (wfList is List) {
            for (final wf in wfList) {
              if (wf is Map) {
                final item = DictionaryWordFamilyItem.fromJson(Map<String, dynamic>.from(wf));
                if (item.word.isNotEmpty) {
                  _wordFamilyFallback.putIfAbsent(item.word.toLowerCase(), () => item);
                }
              }
            }
          }
        }
        _coreEntries = list;
      } else {
        _coreEntries = const [];
      }
    } catch (_) {
      _coreEntries = const [];
    }
  }

  Future<bool> isOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return !results.contains(ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }

  Future<Map<String, dynamic>> getOfflineStatus() async {
    final sqliteInstalled = await _sqlite.isBundleInstalled();
    final sqliteCount = sqliteInstalled ? await _sqlite.getEntryCount() : 0;
    final mlkitReady = supportsMlKit ? await _mlkit.areModelsDownloaded() : false;
    await _ensureCoreLoaded();
    return {
      'supportsNativeOffline': supportsNativeOffline,
      'sqliteInstalled': sqliteInstalled,
      'sqliteCount': sqliteCount,
      'mlkitReady': mlkitReady,
      'coreCount': _coreEntries?.length ?? 0,
    };
  }

  Future<bool> downloadOfflineSqliteBundle({
    void Function(int received, int total)? onProgress,
  }) async {
    if (kIsWeb) return false;
    final bytes = await ApiClient.downloadDictionaryOfflineBundle(
      onProgress: onProgress,
    );
    if (bytes == null || bytes.isEmpty) return false;
    return _sqlite.saveBundleBytes(bytes);
  }

  Future<bool> downloadOfflineMlKitModels() async {
    if (!supportsMlKit) return false;
    return _mlkit.downloadModels();
  }

  Future<void> removeOfflinePacks() async {
    await _sqlite.deleteBundle();
    await _mlkit.deleteModels();
  }

  Future<List<DictionarySuggestItem>> suggest(
    String query, {
    DictionaryDirection direction = DictionaryDirection.auto,
    int limit = 10,
  }) async {
    final clean = query.trim();
    if (clean.isEmpty) return const [];

    // 1. Local SQLite first on native mobile (instant < 10ms)
    if (!kIsWeb && await _sqlite.isBundleInstalled()) {
      final localRows = await _sqlite.suggest(clean, direction, limit);
      if (localRows.isNotEmpty) return localRows;
    }

    // 2. Local Core 30,182 entries (instant, O(N) prefix scan < 5ms)
    await _ensureCoreLoaded();
    final resolved = DictionaryDirection.resolve(clean, direction);
    final lower = clean.toLowerCase();
    final norm = DictionaryDirection.normalizeForSearch(clean);
    final localMatches = <Map<String, dynamic>>[];

    for (final e in _coreEntries ?? const []) {
      if (e['direction'] != resolved.wireValue) continue;
      final hl = e['headwordLower']?.toString() ?? '';
      final hn = e['normalizedHeadword']?.toString() ?? '';
      if (hl.startsWith(lower) || hn.startsWith(norm)) {
        localMatches.add(e);
      }
    }

    if (localMatches.isNotEmpty) {
      localMatches.sort((a, b) {
        final al = a['headwordLower'].toString();
        final bl = b['headwordLower'].toString();
        if (al == lower && bl != lower) return -1;
        if (bl == lower && al != lower) return 1;
        final lenCmp = al.length.compareTo(bl.length);
        return lenCmp != 0 ? lenCmp : al.compareTo(bl);
      });
      return localMatches
          .take(limit)
          .map((e) => DictionarySuggestItem(
                headword: e['headword']?.toString() ?? '',
                direction: e['direction']?.toString() ?? resolved.wireValue,
                ipa: e['ipa']?.toString(),
                cefrLevel: e['cefrLevel']?.toString(),
                partOfSpeech: e['partOfSpeech']?.toString(),
                summary: e['summary']?.toString(),
              ))
          .toList();
    }

    // 3. Online backend suggest fallback
    if (await isOnline()) {
      final online = await ApiClient.suggestDictionaryWords(
        query: clean,
        direction: direction.wireValue,
        limit: limit,
      );
      if (online.isNotEmpty) {
        return online.map(DictionarySuggestItem.fromJson).toList();
      }
    }

    return const [];
  }

  /// TFLAT-style related entries for phrases or near-misses (e.g. "Cơn mưa" -> ["mưa", "cơn", ...])
  Future<List<DictionarySuggestItem>> findRelatedWords(String query, {int limit = 6}) async {
    await _ensureCoreLoaded();
    final clean = query.trim();
    if (clean.isEmpty) return const [];
    final dir = DictionaryDirection.resolve(clean, DictionaryDirection.auto);
    final tokens = clean
        .toLowerCase()
        .split(RegExp(r'[\s,.;:!?]+'))
        .where((t) => t.length >= 2)
        .toList();

    final results = <DictionarySuggestItem>[];
    final seen = <String>{};

    // Exact matches for constituent words
    for (final tok in tokens) {
      final normTok = DictionaryDirection.normalizeForSearch(tok);
      final hit = _exactIndex['${dir.wireValue}::$tok'] ?? _normIndex['${dir.wireValue}::$normTok'];
      if (hit != null && seen.add(hit['headwordLower'].toString())) {
        results.add(DictionarySuggestItem(
          headword: hit['headword'].toString(),
          direction: hit['direction'].toString(),
          ipa: hit['ipa']?.toString(),
          cefrLevel: hit['cefrLevel']?.toString(),
          partOfSpeech: hit['partOfSpeech']?.toString(),
          summary: hit['summary']?.toString(),
        ));
      }
    }

    // Substring / prefix matches
    final normQuery = DictionaryDirection.normalizeForSearch(clean);
    for (final e in _coreEntries ?? const []) {
      if (results.length >= limit) break;
      if (e['direction'] != dir.wireValue) continue;
      final hl = e['headwordLower'].toString();
      final hn = e['normalizedHeadword'].toString();
      final matchesPhrase = hn.contains(normQuery) ||
          (tokens.isNotEmpty && tokens.any((t) => hl.startsWith(t) && hl.length <= t.length + 5));
      if (matchesPhrase && seen.add(hl)) {
        results.add(DictionarySuggestItem(
          headword: e['headword'].toString(),
          direction: e['direction'].toString(),
          ipa: e['ipa']?.toString(),
          cefrLevel: e['cefrLevel']?.toString(),
          partOfSpeech: e['partOfSpeech']?.toString(),
          summary: e['summary']?.toString(),
        ));
      }
    }

    return results.take(limit).toList();
  }

  Future<DictionaryLookupResult?> lookup(
    String word, {
    DictionaryDirection direction = DictionaryDirection.auto,
  }) async {
    final clean = word.trim();
    if (clean.isEmpty) return null;

    // 1. Offline SQLite lookup first (native mobile 128k words)
    DictionaryLookupResult? localResult;
    if (!kIsWeb && await _sqlite.isBundleInstalled()) {
      localResult = await _sqlite.lookup(clean, direction);
    }

    // 2. Online lookup (for notebook status, 128k PG, or AI fallback)
    if (await isOnline()) {
      final onlineMap = await ApiClient.lookupDictionaryWord(
        word: clean,
        direction: direction.wireValue,
      );
      if (onlineMap != null) {
        final onlineResult = DictionaryLookupResult.fromJson(onlineMap, isOffline: false);
        await _cacheResult(onlineResult);
        await _recordQueryHistory(onlineResult.headword);
        return onlineResult;
      }
    }

    if (localResult != null) {
      await _recordQueryHistory(localResult.headword);
      return localResult;
    }

    // 3. Cached online lookups
    final cached = await _getCachedResult(clean);
    if (cached != null) {
      await _recordQueryHistory(cached.headword);
      return cached;
    }

    // 4. O(1) lookup in Core 30,182 entries (EN_VI + linked wordFamily + VI_EN)
    await _ensureCoreLoaded();
    final resolved = DictionaryDirection.resolve(clean, direction);
    final lower = clean.toLowerCase();
    final norm = DictionaryDirection.normalizeForSearch(clean);
    final other = resolved == DictionaryDirection.enVi
        ? DictionaryDirection.viEn
        : DictionaryDirection.enVi;

    final coreHit = _exactIndex['${resolved.wireValue}::$lower'] ??
        _normIndex['${resolved.wireValue}::$norm'] ??
        _exactIndex['${other.wireValue}::$lower'] ??
        _normIndex['${other.wireValue}::$norm'];

    if (coreHit != null) {
      final res = _mapCoreEntry(coreHit);
      await _recordQueryHistory(res.headword);
      return res;
    }

    // 5. Word Family metadata fallback (guaranteed click-safe on any word family chip)
    final wfItem = _wordFamilyFallback[lower];
    if (wfItem != null) {
      final res = DictionaryLookupResult(
        headword: wfItem.word,
        direction: 'EN_VI',
        partOfSpeech: wfItem.pos,
        summary: wfItem.meaningVi,
        meanings: [
          DictionaryMeaningGroup(
            partOfSpeech: wfItem.pos.isNotEmpty ? wfItem.pos : 'general',
            items: [DictionaryMeaningItem(meaning: wfItem.meaningVi, examples: const [])],
          ),
        ],
        ieltsDefinitions: const [],
        wordFamily: const [],
        source: 'Word Family (Offline)',
        isOffline: true,
      );
      await _recordQueryHistory(res.headword);
      return res;
    }

    // 6. TFLAT-style Smart Automatic Translation Fallback when headword isn't in static dict
    final autoTrans = await translate(
      text: clean,
      sourceLang: 'auto',
      targetLang: 'auto',
      includeIeltsTip: true,
    );
    if (autoTrans != null && autoTrans.translatedText.trim().isNotEmpty) {
      final dirStr = autoTrans.sourceLang == 'vi' ? 'VI_EN' : 'EN_VI';
      final meanings = [
        DictionaryMeaningGroup(
          partOfSpeech: 'Dịch tự động (${autoTrans.sourceLang.toUpperCase()} ➔ ${autoTrans.targetLang.toUpperCase()})',
          items: [
            DictionaryMeaningItem(
              meaning: autoTrans.translatedText,
              examples: autoTrans.ieltsTip != null && autoTrans.ieltsTip!.isNotEmpty
                  ? [DictionaryExampleItem(text: 'Gợi ý IELTS:', translation: autoTrans.ieltsTip!)]
                  : const [],
            ),
          ],
        ),
      ];
      final res = DictionaryLookupResult(
        headword: clean,
        direction: dirStr,
        summary: autoTrans.translatedText,
        meanings: meanings,
        ieltsDefinitions: const [],
        wordFamily: const [],
        source: autoTrans.isOffline ? 'ML Kit Offline' : 'AI Dịch Nhanh',
        isOffline: autoTrans.isOffline,
      );
      await _cacheResult(res);
      await _recordQueryHistory(res.headword);
      return res;
    }

    return null;
  }

  Future<TranslationResult?> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
    bool includeIeltsTip = true,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return null;

    // Auto-detect Vietnamese diacritics so Vietnamese input never echoes back untranslated
    String effectiveSource = sourceLang;
    String effectiveTarget = targetLang;
    final hasVietnameseDiacritics =
        DictionaryDirection.resolve(clean, DictionaryDirection.auto) == DictionaryDirection.viEn;

    if (effectiveSource == 'auto' || (hasVietnameseDiacritics && effectiveSource == 'en')) {
      effectiveSource = hasVietnameseDiacritics ? 'vi' : 'en';
      effectiveTarget = effectiveSource == 'vi' ? 'en' : 'vi';
    } else if (effectiveTarget == 'auto') {
      effectiveTarget = effectiveSource == 'vi' ? 'en' : 'vi';
    }

    if (await isOnline()) {
      final online = await ApiClient.translateDictionaryText(
        text: clean,
        sourceLang: effectiveSource,
        targetLang: effectiveTarget,
        includeIeltsTip: includeIeltsTip,
      );
      if (online != null) {
        return TranslationResult.fromJson(online);
      }

      // Direct Gemini fallback when backend server hasn't restarted yet or is unreachable
      final geminiRes = await _translateViaDirectGemini(
        text: clean,
        sourceLang: effectiveSource,
        targetLang: effectiveTarget,
        includeIeltsTip: includeIeltsTip,
      );
      if (geminiRes != null) {
        return geminiRes;
      }
    }

    // Offline ML Kit fallback (Android/iOS)
    if (supportsMlKit) {
      final translated = await _mlkit.translate(
        text: clean,
        sourceLang: effectiveSource,
        targetLang: effectiveTarget,
      );
      if (translated != null && translated.isNotEmpty) {
        return TranslationResult(
          sourceText: clean,
          translatedText: translated,
          sourceLang: effectiveSource,
          targetLang: effectiveTarget,
          provider: 'MLKIT_OFFLINE',
          isOffline: true,
        );
      }
    }

    return null;
  }

  Future<TranslationResult?> _translateViaDirectGemini({
    required String text,
    required String sourceLang,
    required String targetLang,
    required bool includeIeltsTip,
  }) async {
    if (_geminiApiKey.isEmpty) return null;
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 18),
      ));
      final srcName = sourceLang == 'vi' ? 'Vietnamese' : 'English';
      final tgtName = targetLang == 'en' ? 'English' : 'Vietnamese';
      final prompt = '''
You are an accurate English-Vietnamese dictionary & IELTS translator.
Translate the following $srcName text into natural $tgtName.
${includeIeltsTip ? 'Also provide a concise IELTS academic phrasing tip in Vietnamese and up to 3 useful keyVocabulary items.' : 'Set ieltsTip to null and keyVocabulary to [].'}
Return STRICTLY RAW JSON (no markdown fences):
{
  "translatedText": "...",
  "ieltsTip": "...",
  "keyVocabulary": [{"term": "...", "meaning": "...", "partOfSpeech": "..."}]
}
Text:
$text
''';
      final response = await dio.post(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_geminiApiKey',
        data: {
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ]
        },
      );
      if (response.statusCode == 200 && response.data != null) {
        final candidates = response.data['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final rawText = candidates[0]['content']['parts'][0]['text'] as String;
          final cleanJson = rawText
              .replaceAll(RegExp(r'^```(?:json)?\s*', multiLine: true), '')
              .replaceAll(RegExp(r'```\s*$', multiLine: true), '')
              .trim();
          final parsed = jsonDecode(cleanJson) as Map<String, dynamic>;
          final translated = parsed['translatedText']?.toString().trim() ?? '';
          if (translated.isNotEmpty) {
            return TranslationResult(
              sourceText: text,
              translatedText: translated,
              sourceLang: sourceLang,
              targetLang: targetLang,
              provider: 'GEMINI_AI',
              ieltsTip: parsed['ieltsTip']?.toString(),
              keyVocabulary: ((parsed['keyVocabulary'] as List?) ?? const [])
                  .whereType<Map>()
                  .map((e) => KeyVocabHighlight.fromJson(Map<String, dynamic>.from(e)))
                  .toList(),
              isOffline: false,
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<bool> saveToNotebook(DictionaryLookupResult result) async {
    String? firstMeaning = result.summary;
    String? firstExample;
    if ((firstMeaning == null || firstMeaning.isEmpty) && result.meanings.isNotEmpty) {
      firstMeaning = result.meanings.first.items.firstOrNull?.meaning;
    }
    if (result.ieltsDefinitions.isNotEmpty) {
      final d = result.ieltsDefinitions.first;
      if (d.definitionVi.isNotEmpty) firstMeaning = d.definitionVi;
      if (d.exampleEn.isNotEmpty) firstExample = d.exampleEn;
    } else if (result.meanings.isNotEmpty) {
      final ex = result.meanings.first.items.firstOrNull?.examples.firstOrNull;
      if (ex != null && ex.text.isNotEmpty) {
        firstExample = ex.text;
      }
    }

    return ApiClient.saveDictionaryWordToNotebook(
      headword: result.headword,
      meaning: firstMeaning,
      exampleSentence: firstExample,
      partOfSpeech: result.partOfSpeech,
      ipa: result.ipa,
    );
  }

  Future<List<String>> getRecentQueries() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_historyWordsKey) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _recordQueryHistory(String word) async {
    final clean = word.trim();
    if (clean.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final current = List<String>.from(prefs.getStringList(_historyWordsKey) ?? const []);
      current.removeWhere((w) => w.toLowerCase() == clean.toLowerCase());
      current.insert(0, clean);
      if (current.length > 20) current.removeRange(20, current.length);
      await prefs.setStringList(_historyWordsKey, current);
    } catch (_) {}
  }

  Future<void> _cacheResult(DictionaryLookupResult result) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_recentCacheKey);
      Map<String, dynamic> cache = {};
      if (raw != null) {
        try {
          cache = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        } catch (_) {}
      }
      final key = '${result.direction}::${result.headword.toLowerCase()}';
      cache[key] = result.toJson();
      if (cache.length > 150) {
        final firstKey = cache.keys.first;
        cache.remove(firstKey);
      }
      await prefs.setString(_recentCacheKey, jsonEncode(cache));
    } catch (_) {}
  }

  Future<DictionaryLookupResult?> _getCachedResult(String word) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_recentCacheKey);
      if (raw == null) return null;
      final cache = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final lower = word.toLowerCase();
      for (final dir in const ['EN_VI', 'VI_EN']) {
        final item = cache['$dir::$lower'];
        if (item is Map) {
          return DictionaryLookupResult.fromJson(
            Map<String, dynamic>.from(item),
            isOffline: true,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  DictionaryLookupResult _mapCoreEntry(Map<String, dynamic> entry) {
    final payload = Map<String, dynamic>.from((entry['payload'] as Map?) ?? const {});
    return DictionaryLookupResult.fromJson({
      'headword': entry['headword'],
      'direction': entry['direction'],
      'ipa': entry['ipa'],
      'phoneticUk': payload['phoneticUk'],
      'phoneticUs': payload['phoneticUs'],
      'audioUrl': payload['audioUrl'],
      'cefrLevel': entry['cefrLevel'],
      'partOfSpeech': entry['partOfSpeech'],
      'summary': entry['summary'],
      'meanings': payload['meanings'] ?? const [],
      'ieltsDefinitions': payload['ieltsDefinitions'] ?? const [],
      'wordFamily': payload['wordFamily'] ?? const [],
      'etymology': payload['etymology'],
      'source': '${entry['source']} (Offline)',
      'savedInNotebook': false,
      'isOffline': true,
    });
  }
}
