/// Holds the active authenticated user scope so local caches are strictly isolated per account.
class SessionScope {
  static String _userId = 'guest';

  static String get currentUserId => _userId;

  static void setUser(String? userId) {
    final trimmed = userId?.trim();
    _userId = (trimmed != null && trimmed.isNotEmpty) ? trimmed : 'guest';
  }

  static void clear() {
    _userId = 'guest';
  }

  static String scopedKey(String baseKey) => '${baseKey}_$_userId';
}
