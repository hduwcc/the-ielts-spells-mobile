import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/session_scope.dart';

class OfflineCacheManager {
  static const String _keyCachedDecks = 'offline_cached_curated_decks';
  static const String _keyCachedNotebook = 'offline_cached_personal_notebook';
  static const String _keyPendingQueue = 'offline_pending_progress_queue';

  // 1. Cache Curated Decks List
  static Future<void> cacheDecks(List<Map<String, dynamic>> decks) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SessionScope.scopedKey(_keyCachedDecks), jsonEncode(decks));
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>?> getCachedDecks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(SessionScope.scopedKey(_keyCachedDecks));
      if (str != null && str.isNotEmpty) {
        final decoded = jsonDecode(str);
        if (decoded is List) {
          return List<Map<String, dynamic>>.from(
            decoded.map((e) => Map<String, dynamic>.from(e as Map)),
          );
        }
      }
    } catch (_) {}
    return null;
  }

  // 2. Cache Deck Session Items
  static Future<void> cacheSession(
      String deckId, Map<String, dynamic> sessionData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SessionScope.scopedKey('offline_session_$deckId'), jsonEncode(sessionData));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedSession(String deckId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(SessionScope.scopedKey('offline_session_$deckId'));
      if (str != null && str.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(str) as Map);
      }
    } catch (_) {}
    return null;
  }

  // 3. Cache Deck Detail
  static Future<void> cacheDeckDetail(
      String deckId, Map<String, dynamic> detailData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SessionScope.scopedKey('offline_detail_$deckId'), jsonEncode(detailData));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedDeckDetail(String deckId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(SessionScope.scopedKey('offline_detail_$deckId'));
      if (str != null && str.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(str) as Map);
      }
    } catch (_) {}
    return null;
  }

  // 4. Cache Personal Notebook
  static Future<void> cachePersonalNotebook(
      Map<String, dynamic> notebook) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(SessionScope.scopedKey(_keyCachedNotebook), jsonEncode(notebook));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedPersonalNotebook() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(SessionScope.scopedKey(_keyCachedNotebook));
      if (str != null && str.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(str) as Map);
      }
    } catch (_) {}
    return null;
  }

  // 5. Offline Queue for Progress Updates
  static Future<void> queueProgressUpdate({
    required String deckId,
    required String itemId,
    required String masteryStatus,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queueKey = SessionScope.scopedKey(_keyPendingQueue);
      final list = prefs.getStringList(queueKey) ?? [];
      final itemJson = jsonEncode({
        'deckId': deckId,
        'itemId': itemId,
        'masteryStatus': masteryStatus,
        'timestamp': DateTime.now().toIso8601String(),
      });
      list.add(itemJson);
      await prefs.setStringList(queueKey, list);
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>> getPendingQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(SessionScope.scopedKey(_keyPendingQueue)) ?? [];
      return list
          .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> clearPendingQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(SessionScope.scopedKey(_keyPendingQueue));
    } catch (_) {}
  }

  /// Replaces the pending offline progress queue with only the items that have not synced yet.
  static Future<void> replacePendingQueue(List<Map<String, dynamic>> remaining) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final queueKey = SessionScope.scopedKey(_keyPendingQueue);
      if (remaining.isEmpty) {
        await prefs.remove(queueKey);
        return;
      }
      await prefs.setStringList(
        queueKey,
        remaining.map(jsonEncode).toList(),
      );
    } catch (_) {}
  }

  /// Clears user-specific cached decks, notebook, and pending queue on sign-out.
  static Future<void> clearAllUserCaches() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = SessionScope.currentUserId;
      final keysToRemove = prefs.getKeys().where((k) =>
          k == _keyCachedDecks ||
          k == _keyCachedNotebook ||
          k == _keyPendingQueue ||
          k == SessionScope.scopedKey(_keyCachedDecks) ||
          k == SessionScope.scopedKey(_keyCachedNotebook) ||
          k == SessionScope.scopedKey(_keyPendingQueue) ||
          k.startsWith('offline_session_') ||
          k.startsWith('offline_detail_') ||
          (uid != 'guest' && k.endsWith('_$uid'))).toList();
      for (final key in keysToRemove) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }
}
