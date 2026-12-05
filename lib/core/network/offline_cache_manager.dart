import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/session_scope.dart';

class OfflineCacheManager {
  static Future<void> _queueTail = Future.value();
  static int _sequence = 0;
  static Future<T> _queueOperation<T>(Future<T> Function() action) {
    final result = _queueTail.then((_) => action());
    _queueTail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  static const String _keyCachedDecks = 'offline_cached_curated_decks';
  static const String _keyCachedNotebook = 'offline_cached_personal_notebook';
  static const String _keyPendingQueue = 'offline_pending_progress_queue';

  // 1. Cache Curated Decks List
  static Future<void> cacheDecks(List<Map<String, dynamic>> decks) async {
    final key = SessionScope.scopedKey(_keyCachedDecks);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(decks));
    } catch (_) {}
  }

  static Future<List<Map<String, dynamic>>?> getCachedDecks() async {
    final key = SessionScope.scopedKey(_keyCachedDecks);
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(key);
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
    final key = SessionScope.scopedKey('offline_session_$deckId');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(sessionData));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedSession(String deckId) async {
    final key = SessionScope.scopedKey('offline_session_$deckId');
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(key);
      if (str != null && str.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(str) as Map);
      }
    } catch (_) {}
    return null;
  }

  // 3. Cache Deck Detail
  static Future<void> cacheDeckDetail(
      String deckId, Map<String, dynamic> detailData) async {
    final key = SessionScope.scopedKey('offline_detail_$deckId');
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(detailData));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedDeckDetail(
      String deckId) async {
    final key = SessionScope.scopedKey('offline_detail_$deckId');
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(key);
      if (str != null && str.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(str) as Map);
      }
    } catch (_) {}
    return null;
  }

  // 4. Cache Personal Notebook
  static Future<void> cachePersonalNotebook(
      Map<String, dynamic> notebook) async {
    final key = SessionScope.scopedKey(_keyCachedNotebook);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(notebook));
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getCachedPersonalNotebook() async {
    final key = SessionScope.scopedKey(_keyCachedNotebook);
    try {
      final prefs = await SharedPreferences.getInstance();
      final str = prefs.getString(key);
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
    String? userId,
  }) {
    final queueKey =
        '${_keyPendingQueue}_${userId ?? SessionScope.currentUserId}';
    return _queueOperation(() async {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(queueKey) ?? [];
      final itemJson = jsonEncode({
        'id': '${DateTime.now().microsecondsSinceEpoch}_${_sequence++}',
        'deckId': deckId,
        'itemId': itemId,
        'masteryStatus': masteryStatus,
        'timestamp': DateTime.now().toIso8601String(),
      });
      list.add(itemJson);
      if (!await prefs.setStringList(queueKey, list)) {
        throw StateError('Không thể lưu tiến độ offline.');
      }
    });
  }

  static Future<List<Map<String, dynamic>>> getPendingQueue({String? userId}) {
    final key = '${_keyPendingQueue}_${userId ?? SessionScope.currentUserId}';
    return _queueOperation(() async {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(key) ?? [];
      final entries = list
          .map((e) => Map<String, dynamic>.from(jsonDecode(e) as Map))
          .toList();
      for (final entry in entries) {
        entry.putIfAbsent('id',
            () => '${DateTime.now().microsecondsSinceEpoch}_${_sequence++}');
      }
      if (entries.isNotEmpty &&
          !await prefs.setStringList(key, entries.map(jsonEncode).toList())) {
        throw StateError('Không thể đọc hàng đợi offline an toàn.');
      }
      return entries;
    });
  }

  static Future<void> queueGameActivity(Map<String, dynamic> payload,
      {required String userId}) {
    final key = '${_keyPendingQueue}_$userId';
    return _queueOperation(() async {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(key) ?? [];
      if (list
          .any((raw) => (jsonDecode(raw) as Map)['id'] == payload['eventId'])) {
        return;
      }
      list.add(jsonEncode(
          {'id': payload['eventId'], 'type': 'ACTIVITY', 'payload': payload}));
      if (!await prefs.setStringList(key, list)) {
        throw StateError('Không thể lưu hoạt động chờ đồng bộ.');
      }
    });
  }

  static Future<void> clearPendingQueue() {
    final key = SessionScope.scopedKey(_keyPendingQueue);
    return _queueOperation(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    });
  }

  /// Remove only acknowledged IDs; additions made during HTTP requests survive.
  static Future<void> acknowledgeProgress(Set<String> ids,
      {required String userId}) {
    final queueKey = '${_keyPendingQueue}_$userId';
    return _queueOperation(() async {
      final prefs = await SharedPreferences.getInstance();
      final remaining = (prefs.getStringList(queueKey) ?? [])
          .where((raw) => !ids.contains((jsonDecode(raw) as Map)['id']))
          .toList();
      if (!await prefs.setStringList(queueKey, remaining)) {
        throw StateError('Không thể xác nhận tiến độ đã đồng bộ.');
      }
    });
  }

  /// Evict caches on sign-out, retaining the account's durable unsent outbox.
  static Future<void> clearAllUserCaches() async {
    final uid = SessionScope.currentUserId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final keysToRemove = prefs
          .getKeys()
          .where((k) =>
              !k.startsWith(_keyPendingQueue) &&
              (k == _keyCachedDecks ||
                  k == _keyCachedNotebook ||
                  k == _keyPendingQueue ||
                  k == SessionScope.scopedKey(_keyCachedDecks) ||
                  k == SessionScope.scopedKey(_keyCachedNotebook) ||
                  k == SessionScope.scopedKey(_keyPendingQueue) ||
                  k.startsWith('offline_session_') ||
                  k.startsWith('offline_detail_') ||
                  (uid != 'guest' && k.endsWith('_$uid'))))
          .toList();
      for (final key in keysToRemove) {
        await prefs.remove(key);
      }
    } catch (_) {}
  }
}
