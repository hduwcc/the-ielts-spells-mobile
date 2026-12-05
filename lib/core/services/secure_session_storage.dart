import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase must use the same platform-backed protection as our REST tokens.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage(
      {required this.legacyKey, this.storage = const FlutterSecureStorage()});

  final String legacyKey;
  final FlutterSecureStorage storage;
  static const sessionKey = 'supabase_secure_session_v1';

  @override
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(legacyKey);
    if (legacy != null) {
      if (await storage.read(key: sessionKey) == null) {
        // Only remove the old copy after a successful secure write.
        await storage.write(key: sessionKey, value: legacy);
      }
      await prefs.remove(legacyKey);
    }
  }

  @override
  Future<String?> accessToken() => storage.read(key: sessionKey);
  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;
  @override
  Future<void> persistSession(String persistSessionString) =>
      storage.write(key: sessionKey, value: persistSessionString);
  @override
  Future<void> removePersistedSession() async {
    await storage.delete(key: sessionKey);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(legacyKey);
  }
}

class SecurePkceStorage extends GotrueAsyncStorage {
  const SecurePkceStorage();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> getItem({required String key}) async {
    final secureKey = 'supabase_pkce_$key';
    var value = await _storage.read(key: secureKey);
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (value == null && legacy != null) {
      await _storage.write(key: secureKey, value: legacy);
      value = legacy;
    }
    if (legacy != null) await prefs.remove(key);
    return value;
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await _storage.write(key: 'supabase_pkce_$key', value: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  Future<void> removeItem({required String key}) async {
    await _storage.delete(key: 'supabase_pkce_$key');
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
