/// Holds the active authenticated user scope so local caches are strictly isolated per account.
class SessionScope {
  static String _userId = 'guest';
  static int _generation = 0;
  static int get generation => _generation;

  static String get currentUserId => _userId;

  static void setUser(String? userId) {
    final trimmed = userId?.trim();
    final next = (trimmed != null && trimmed.isNotEmpty) ? trimmed : 'guest';
    if (next != _userId) _generation++;
    _userId = next;
  }

  static void clear() {
    _userId = 'guest';
    _generation++;
  }

  static String scopedKey(String baseKey) => '${baseKey}_$_userId';
}
