import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/session_scope.dart';
import '../models/personalization_models.dart';

class LearningMemoryService {
  LearningMemoryService._();
  static final LearningMemoryService instance = LearningMemoryService._();

  static const String _weakWordsBase = 'weak_words_vault_v1';
  static const String _skillStatsBase = 'skill_accuracy_stats_v1';
  static const String _studySecondsBase = 'mobile_daily_study_seconds_v1';
  static const String _totalStudySecondsBase = 'mobile_total_study_seconds_v1';
  static const String _totalSessionsBase = 'mobile_total_study_sessions_v1';
  static String get _weakWordsKey => SessionScope.scopedKey(_weakWordsBase);
  static String get _skillStatsKey => SessionScope.scopedKey(_skillStatsBase);
  static String get _studySecondsKey => SessionScope.scopedKey(_studySecondsBase);
  static String get _totalStudySecondsKey =>
      SessionScope.scopedKey(_totalStudySecondsBase);
  static String get _totalSessionsKey =>
      SessionScope.scopedKey(_totalSessionsBase);
  static const int _maxStoredEntries = 150;

  final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);

  Future<List<WeakWordEntry>> getAllEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_weakWordsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => WeakWordEntry.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.word.trim().isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<void> _saveEntries(List<WeakWordEntry> list) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = list.take(_maxStoredEntries).map((e) => e.toJson()).toList();
    await prefs.setString(_weakWordsKey, jsonEncode(trimmed));
    revisionNotifier.value++;
  }

  static bool isVocabReviewEntry(WeakWordEntry e) {
    if (e.source.toUpperCase() == 'GRAMMAR') return false;
    final m = e.meaningVi.trim();
    if (m.isEmpty || m == 'Cụm từ cố định (Collocation)') return false;
    if (e.word.contains('→')) return false;
    return true;
  }

  Future<List<WeakWordEntry>> getActiveWeakWords({int limit = 30}) async {
    final all = await getAllEntries();
    final active = all.where((e) => !e.isResolved && isVocabReviewEntry(e)).toList()
      ..sort((a, b) {
        final m = b.mistakeCount.compareTo(a.mistakeCount);
        if (m != 0) return m;
        return b.updatedAt.compareTo(a.updatedAt);
      });
    return active.take(limit).toList();
  }

  Future<Set<String>> getWeakWordSetLower() async {
    final active = await getActiveWeakWords(limit: 120);
    return active.map((e) => e.word.toLowerCase().trim()).toSet();
  }

  Future<void> recordMistake({
    required String word,
    required String meaningVi,
    required String source,
    String cefr = 'B1',
  }) async {
    final cleanWord = word.trim();
    if (cleanWord.isEmpty) return;

    final list = List<WeakWordEntry>.from(await getAllEntries());
    final idx = list.indexWhere((e) => e.word.toLowerCase() == cleanWord.toLowerCase());
    if (idx >= 0) {
      final old = list[idx];
      list[idx] = old.copyWith(
        meaningVi: meaningVi.isNotEmpty ? meaningVi : old.meaningVi,
        source: source,
        cefr: cefr,
        mistakeCount: old.mistakeCount + 1,
        streakCorrect: 0,
        updatedAt: DateTime.now(),
      );
    } else {
      list.insert(
        0,
        WeakWordEntry(
          word: cleanWord,
          meaningVi: meaningVi,
          source: source,
          cefr: cefr,
          mistakeCount: 1,
          streakCorrect: 0,
          updatedAt: DateTime.now(),
        ),
      );
    }
    await _saveEntries(list);
    await _incrementSkillStats(source: source, isCorrect: false);
  }

  Future<bool> recordCorrect({
    required String word,
    required String source,
  }) async {
    bool graduatedNow = false;
    final cleanWord = word.trim();
    if (cleanWord.isNotEmpty) {
      final list = List<WeakWordEntry>.from(await getAllEntries());
      final idx = list.indexWhere((e) => e.word.toLowerCase() == cleanWord.toLowerCase());
      if (idx >= 0) {
        final old = list[idx];
        final updated = old.copyWith(
          streakCorrect: old.streakCorrect + 1,
          updatedAt: DateTime.now(),
        );
        graduatedNow = !old.isResolved && updated.isResolved;
        list[idx] = updated;
        await _saveEntries(list);
      }
    }
    await _incrementSkillStats(source: source, isCorrect: true);
    return graduatedNow;
  }

  /// Adds words looked up / saved from stories so Smart Review surfaces them too.
  Future<void> recordStoryLookup({
    required String word,
    required String meaningVi,
    String cefr = 'B1',
  }) async {
    final cleanWord = word.trim();
    if (cleanWord.isEmpty) return;
    final list = List<WeakWordEntry>.from(await getAllEntries());
    final idx = list.indexWhere((e) => e.word.toLowerCase() == cleanWord.toLowerCase());
    if (idx >= 0) {
      final old = list[idx];
      list[idx] = old.copyWith(
        meaningVi: meaningVi.isNotEmpty ? meaningVi : old.meaningVi,
        streakCorrect: 0,
        updatedAt: DateTime.now(),
      );
    } else {
      list.insert(
        0,
        WeakWordEntry(
          word: cleanWord,
          meaningVi: meaningVi,
          source: 'STORY',
          cefr: cefr,
          mistakeCount: 1,
          streakCorrect: 0,
          updatedAt: DateTime.now(),
        ),
      );
    }
    await _saveEntries(list);
  }

  Future<SkillStats> getSkillStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_skillStatsKey);
    if (raw == null || raw.isEmpty) return const SkillStats();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return SkillStats.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return const SkillStats();
  }

  /// Records skill accuracy without adding non-vocabulary phrases (Grammar / Collocation match errors)
  /// to the Vocabulary Meaning review deck.
  Future<void> recordSkillAttempt({
    required String source,
    required bool isCorrect,
  }) async {
    await _incrementSkillStats(source: source, isCorrect: isCorrect);
  }

  Future<void> _incrementSkillStats({
    required String source,
    required bool isCorrect,
  }) async {
    final current = await getSkillStats();
    final s = source.toUpperCase();
    SkillStats next = current;
    if (s == 'COLLOCATION') {
      next = SkillStats(
        vocabCorrect: current.vocabCorrect,
        vocabTotal: current.vocabTotal,
        collocationCorrect: current.collocationCorrect + (isCorrect ? 1 : 0),
        collocationTotal: current.collocationTotal + 1,
        grammarCorrect: current.grammarCorrect,
        grammarTotal: current.grammarTotal,
      );
    } else if (s == 'GRAMMAR') {
      next = SkillStats(
        vocabCorrect: current.vocabCorrect,
        vocabTotal: current.vocabTotal,
        collocationCorrect: current.collocationCorrect,
        collocationTotal: current.collocationTotal,
        grammarCorrect: current.grammarCorrect + (isCorrect ? 1 : 0),
        grammarTotal: current.grammarTotal + 1,
      );
    } else if (s == 'SPEED_VOCAB' || s == 'SMART_REVIEW') {
      next = SkillStats(
        vocabCorrect: current.vocabCorrect + (isCorrect ? 1 : 0),
        vocabTotal: current.vocabTotal + 1,
        collocationCorrect: current.collocationCorrect,
        collocationTotal: current.collocationTotal,
        grammarCorrect: current.grammarCorrect,
        grammarTotal: current.grammarTotal,
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skillStatsKey, jsonEncode(next.toJson()));
  }

  static String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  /// Records actual study session seconds for today (scoped per active account)
  /// so Mobile Mini-Games, Stories, Smart Review, and Speaking reflect on Analytics immediately.
  Future<void> recordStudyDurationSeconds(int seconds) async {
    if (seconds <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final map = await _readStudySecondsMap(prefs);
    final mapSum = map.values.fold<int>(0, (a, b) => a + b);
    final prevTotal = prefs.getInt(_totalStudySecondsKey) ?? mapSum;
    final prevSessions = prefs.getInt(_totalSessionsKey) ?? 0;

    final todayKey = _dateKey(DateTime.now());
    map[todayKey] = (map[todayKey] ?? 0) + seconds;

    final cutoff = DateTime.now().subtract(const Duration(days: 35));
    map.removeWhere((k, _) {
      final parsed = DateTime.tryParse(k);
      return parsed == null || parsed.isBefore(cutoff);
    });
    await prefs.setString(_studySecondsKey, jsonEncode(map));
    await prefs.setInt(_totalStudySecondsKey, prevTotal + seconds);
    await prefs.setInt(_totalSessionsKey, prevSessions + 1);
    revisionNotifier.value++;
  }

  Future<Map<String, int>> getDailyStudySecondsLastDays(int days) async {
    final prefs = await SharedPreferences.getInstance();
    final map = await _readStudySecondsMap(prefs);
    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);
    final result = <String, int>{};
    for (int i = 0; i < days; i++) {
      final key = _dateKey(todayOnly.subtract(Duration(days: i)));
      if (map.containsKey(key) && map[key]! > 0) {
        result[key] = map[key]!;
      }
    }
    return result;
  }

  Future<Map<String, int>> getDailyStudySecondsLast7Days() =>
      getDailyStudySecondsLastDays(7);

  Future<({int totalSeconds, int totalSessions})> getLifetimeStudySummary() async {
    final prefs = await SharedPreferences.getInstance();
    final map = await _readStudySecondsMap(prefs);
    final mapSum = map.values.fold<int>(0, (a, b) => a + b);
    final totalSecs = prefs.getInt(_totalStudySecondsKey) ?? mapSum;
    final totalSessions =
        prefs.getInt(_totalSessionsKey) ?? map.values.where((v) => v > 0).length;
    return (totalSeconds: totalSecs, totalSessions: totalSessions);
  }

  Future<Map<String, int>> _readStudySecondsMap(SharedPreferences prefs) async {
    final raw = prefs.getString(_studySecondsKey);
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map(
          (k, v) => MapEntry(k.toString(), (v as num?)?.toInt() ?? 0),
        );
      }
    } catch (_) {}
    return <String, int>{};
  }

  /// Clears stored weak words, study durations, and skill stats on sign-out to prevent cross-account bleed.
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_weakWordsKey);
    await prefs.remove(_skillStatsKey);
    await prefs.remove(_studySecondsKey);
    await prefs.remove(_totalStudySecondsKey);
    await prefs.remove(_totalSessionsKey);
    revisionNotifier.value++;
  }
}
