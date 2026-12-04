import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/session_scope.dart';
import '../models/bilingual_story_models.dart';

class BilingualStoryRepository {
  BilingualStoryRepository._();
  static final BilingualStoryRepository instance = BilingualStoryRepository._();

  static String get _bookmarksKey => SessionScope.scopedKey('story_bookmarks_v1');
  static String get _completedKey => SessionScope.scopedKey('story_completed_v1');
  static const String _fontScaleKey = 'story_font_scale_v1';
  static const String _showViKey = 'story_show_vi_v1';

  List<BilingualStory>? _cachedStories;

  Future<List<BilingualStory>> loadStories() async {
    if (_cachedStories != null) return _cachedStories!;
    try {
      final raw = await rootBundle.loadString('assets/stories/bilingual_stories_bank.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final list = (decoded['stories'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => BilingualStory.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      _cachedStories = list;
      return list;
    } catch (_) {
      return const [];
    }
  }

  Future<Set<String>> getBookmarkedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_bookmarksKey) ?? const []).toSet();
  }

  Future<bool> toggleBookmark(String storyId) async {
    final prefs = await SharedPreferences.getInstance();
    final set = (prefs.getStringList(_bookmarksKey) ?? const []).toSet();
    final bool added;
    if (set.contains(storyId)) {
      set.remove(storyId);
      added = false;
    } else {
      set.add(storyId);
      added = true;
    }
    await prefs.setStringList(_bookmarksKey, set.toList());
    return added;
  }

  Future<Set<String>> getCompletedIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_completedKey) ?? const []).toSet();
  }

  /// Marks a story as read and returns true if this is the first completion.
  Future<bool> markCompleted(String storyId) async {
    final prefs = await SharedPreferences.getInstance();
    final set = (prefs.getStringList(_completedKey) ?? const []).toSet();
    final isNew = set.add(storyId);
    if (isNew) {
      await prefs.setStringList(_completedKey, set.toList());
    }
    return isNew;
  }

  Future<double> getFontScale() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_fontScaleKey) ?? 1.0;
  }

  Future<void> setFontScale(double scale) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontScaleKey, scale.clamp(0.85, 1.45));
  }

  Future<bool> getShowTranslationDefault() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_showViKey) ?? true;
  }

  Future<void> setShowTranslationDefault(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_showViKey, show);
  }

  /// Clears user story bookmarks and completion history on sign-out.
  Future<void> clearUserProgress() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_bookmarksKey);
    await prefs.remove(_completedKey);
  }
}
