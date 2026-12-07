import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';
import '../network/api_client.dart';
import '../network/offline_cache_manager.dart';
import '../network/progress_sync_service.dart';
import 'session_scope.dart';
import 'secure_session_storage.dart';
import '../../features/bilingual_stories/data/bilingual_story_repository.dart';
import '../../features/gamification/services/economy_service.dart';
import '../../features/gamification/services/quest_service.dart';
import '../../features/gamification/services/xp_service.dart';
import '../../features/mini_games/services/pvp_rank_service.dart';
import '../../features/personalization/services/learner_profile_service.dart';
import '../../features/personalization/services/learning_memory_service.dart';
import '../../features/profile/services/user_profile_service.dart';

class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String? studentCode;
  final double? currentBand;
  final double? targetBand;
  final String? avatarUrl;
  final String? enrolledCourseCode;
  final String? enrolledCourseName;
  final int totalXp;
  final int streakDays;

  UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    this.studentCode,
    this.currentBand,
    this.targetBand,
    this.avatarUrl,
    this.enrolledCourseCode,
    this.enrolledCourseName,
    this.totalXp = 0,
    this.streakDays = 0,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] ?? '',
      email: json['email'] ?? '',
      fullName: json['fullName'] ?? json['full_name'] ?? 'Học viên',
      studentCode: json['studentCode'],
      currentBand: (json['currentBand'] as num?)?.toDouble(),
      targetBand: (json['targetBand'] as num?)?.toDouble(),
      avatarUrl: json['avatarUrl'] ?? json['avatarPath'],
      enrolledCourseCode: json['enrolledCourseCode'],
      enrolledCourseName: json['enrolledCourseName'],
      totalXp: (json['totalXp'] as num?)?.toInt() ?? 0,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'fullName': fullName,
        'studentCode': studentCode,
        'currentBand': currentBand,
        'targetBand': targetBand,
        'avatarUrl': avatarUrl,
        'enrolledCourseCode': enrolledCourseCode,
        'enrolledCourseName': enrolledCourseName,
        'totalXp': totalXp,
        'streakDays': streakDays,
      };
}

class AuthService {
  static const sessionStorage = SecureSessionStorage(
    legacyKey: 'sb-uhicxsohrlisbgtwdmld-auth-token',
  );
  static Future<void>? _initializingSdk;
  static Future<void> initializeSupabase() =>
      _initializingSdk ??= Supabase.initialize(
        url: AppConfig.supabaseUrl,
        anonKey: AppConfig.supabaseAnonKey,
        authOptions: const FlutterAuthClientOptions(
            localStorage: sessionStorage,
            pkceAsyncStorage: SecurePkceStorage()),
      ).then<void>((_) {}).whenComplete(() => _initializingSdk = null);
  static final Map<int, Future<String?>> _refreshingTokens = {};
  static const String _tokenKey = 'student_access_token';
  static const String _refreshTokenKey = 'student_refresh_token';
  static const String _userKey = 'student_user_data';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  static final Dio _supabaseDio = Dio(BaseOptions(
    baseUrl: '${AppConfig.supabaseUrl}/auth/v1',
    headers: {
      'apikey': AppConfig.supabaseAnonKey,
      'Content-Type': 'application/json',
    },
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  ));

  static UserModel? _currentUser;
  static String? _accessToken;
  static String? _lastAuthError;

  static UserModel? get currentUser => _currentUser;
  static String? get accessToken => _accessToken;
  static bool get isAuthenticated =>
      _accessToken != null && _accessToken!.isNotEmpty;

  static String? consumeLastAuthError() {
    final msg = _lastAuthError;
    _lastAuthError = null;
    return msg;
  }

  /// Extracts a human-readable Vietnamese error from a Supabase OAuth redirect URI
  /// (query parameters or hash fragment). Returns null if no error is present.
  static String? parseOAuthErrorFromUri(Uri uri) {
    final params = <String, String>{...uri.queryParameters};
    if (uri.fragment.contains('=')) {
      try {
        params.addAll(Uri.splitQueryString(uri.fragment));
      } catch (_) {}
    }

    final rawError = (params['error'] ?? '').trim();
    final rawCode = (params['error_code'] ?? '').trim().toLowerCase();
    final rawDesc = (params['error_description'] ?? params['msg'] ?? '').trim();
    if (rawError.isEmpty && rawCode.isEmpty) {
      return null;
    }

    final lowerDesc = rawDesc.toLowerCase();
    if (rawCode == 'user_banned' || lowerDesc.contains('banned')) {
      return 'Tài khoản Google này đang bị khóa trên hệ thống xác thực Supabase (user_banned). Vui lòng kiểm tra trạng thái tài khoản trên Supabase Dashboard hoặc liên hệ trung tâm.';
    }
    if (rawCode == 'signup_disabled' ||
        lowerDesc.contains('signups not allowed')) {
      return 'Hệ thống hiện không cho phép tự tạo tài khoản mới qua cổng này. Vui lòng liên hệ trung tâm.';
    }
    if (rawError.toLowerCase() == 'access_denied') {
      final detail = rawDesc.isNotEmpty ? ' ($rawDesc)' : '';
      return 'Đăng nhập qua tài khoản liên kết bị từ chối hoặc chưa hoàn tất$detail.';
    }
    return rawDesc.isNotEmpty
        ? rawDesc
        : 'Không thể hoàn tất đăng nhập liên kết ($rawError).';
  }

  static bool get isTestEnvironment => _isTestEnvironment;

  static bool get _isTestEnvironment {
    try {
      final binding = WidgetsBinding.instance.runtimeType.toString();
      return binding.contains('Test');
    } catch (_) {
      return false;
    }
  }

  static Future<void> _writeSecureTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    if (_isTestEnvironment) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, accessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await prefs.setString(_refreshTokenKey, refreshToken);
      }
      return;
    }
    {
      await _secureStorage.write(key: _tokenKey, value: accessToken);
      if (refreshToken != null && refreshToken.isNotEmpty) {
        await _secureStorage.write(key: _refreshTokenKey, value: refreshToken);
      }
    }
    // Ensure legacy plaintext token is never retained in SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_refreshTokenKey);
  }

  static Future<String?> _readSecureToken() async {
    if (_isTestEnvironment) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tokenKey);
    }
    String? secureValue = await _secureStorage.read(key: _tokenKey);
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_tokenKey);
    if ((secureValue == null || secureValue.isEmpty) &&
        legacy != null &&
        legacy.isNotEmpty) {
      secureValue = legacy;
      await _secureStorage.write(key: _tokenKey, value: legacy);
    }
    if (prefs.containsKey(_tokenKey)) {
      await prefs.remove(_tokenKey);
    }
    return secureValue;
  }

  static Future<String?> _readRefreshToken() async {
    if (_isTestEnvironment) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_refreshTokenKey);
    }
    try {
      return await _secureStorage.read(key: _refreshTokenKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> _deleteSecureTokens() async {
    if (!_isTestEnvironment) {
      try {
        await _secureStorage.delete(key: _tokenKey);
        await _secureStorage.delete(key: _refreshTokenKey);
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_refreshTokenKey);
  }

  static bool get isSupabaseInitialized {
    try {
      Supabase.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Returns true if [token] is a 3-part JWT whose `exp` claim has elapsed.
  static bool isJwtExpired(String token, {DateTime? now}) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map && payload['exp'] is num) {
        final expMs = (payload['exp'] as num).toInt() * 1000;
        final currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
        return currentMs >= (expMs - 30000);
      }
    } catch (_) {
      return true;
    }
    return false;
  }

  /// Refreshes an expired JWT via Supabase SDK or REST refresh_token grant.
  static Future<String?> refreshAccessToken() async {
    final generation = SessionScope.generation;
    return _refreshingTokens.putIfAbsent(
        generation,
        () => _refreshAccessToken().whenComplete(() {
              _refreshingTokens.remove(generation);
            }));
  }

  static Future<String?> _refreshAccessToken() async {
    final generation = SessionScope.generation;
    if (isSupabaseInitialized) {
      try {
        final refreshed = await Supabase.instance.client.auth.refreshSession();
        final newToken = refreshed.session?.accessToken;
        if (generation != SessionScope.generation) return null;
        if (newToken != null &&
            newToken.isNotEmpty &&
            !isJwtExpired(newToken)) {
          _accessToken = newToken;
          ApiClient.setAuthToken(newToken);
          await _writeSecureTokens(
            accessToken: newToken,
            refreshToken: refreshed.session?.refreshToken,
          );
          return newToken;
        }
      } catch (_) {}
    }

    final storedRefresh = await _readRefreshToken();
    if (storedRefresh == null || storedRefresh.isEmpty) return null;

    try {
      final response = await _supabaseDio.post(
        '/token?grant_type=refresh_token',
        data: {'refresh_token': storedRefresh},
      );
      final data = response.data;
      if (generation != SessionScope.generation) return null;
      if (data is Map) {
        final newAccess = data['access_token']?.toString();
        final newRefresh = data['refresh_token']?.toString();
        if (newAccess != null &&
            newAccess.isNotEmpty &&
            !isJwtExpired(newAccess)) {
          _accessToken = newAccess;
          ApiClient.setAuthToken(newAccess);
          await _writeSecureTokens(
              accessToken: newAccess, refreshToken: newRefresh);
          return newAccess;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Clears in-memory and cached credentials when a session expires or returns 401.
  static Future<void> handleUnauthorized() async {
    ProgressSyncService.instance.stop();
    _accessToken = null;
    _currentUser = null;
    SessionScope.clear();
    ApiClient.setAuthToken('');
    if (isSupabaseInitialized) {
      try {
        await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {
        await sessionStorage.removePersistedSession();
      }
    }
    await _deleteSecureTokens();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userKey);
  }

  /// Khởi tạo trạng thái đăng nhập từ SecureStorage & Supabase OAuth session khi mở app
  static Future<void> init() async {
    ApiClient.onUnauthorized = handleUnauthorized;
    ApiClient.onRefreshToken = refreshAccessToken;

    if (_isTestEnvironment) {
      final storedToken = await _readSecureToken();
      if (storedToken != null &&
          storedToken.isNotEmpty &&
          isJwtExpired(storedToken)) {
        await handleUnauthorized();
        return;
      }
      _accessToken = storedToken;
      final prefs = await SharedPreferences.getInstance();
      final userJson = prefs.getString(_userKey);
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        ApiClient.setAuthToken(_accessToken!);
        if (userJson != null) {
          try {
            _currentUser = UserModel.fromJson(jsonDecode(userJson));
          } catch (_) {
            _currentUser = null;
          }
        }
        SessionScope.setUser(_currentUser?.id);
      } else {
        _currentUser = null;
        _accessToken = null;
        SessionScope.clear();
      }
      return;
    }

    if (!isSupabaseInitialized) {
      try {
        await initializeSupabase();
      } catch (e) {
        debugPrint('Supabase initialize info: $e');
      }
    }

    // Kiểm tra xem Supabase client có session tích cực không (Google OAuth redirect về)
    if (isSupabaseInitialized) {
      final supabaseSession = Supabase.instance.client.auth.currentSession;
      if (supabaseSession != null) {
        final user = supabaseSession.user;
        final token = supabaseSession.accessToken;
        _accessToken = token;
        ApiClient.setAuthToken(token);

        final userMetadata = user.userMetadata ?? {};
        final String fullName = userMetadata['full_name'] ??
            userMetadata['name'] ??
            user.email?.split('@').first ??
            'Học viên';

        _currentUser = UserModel(
          id: user.id,
          email: user.email ?? '',
          fullName: fullName,
          studentCode: null,
          currentBand: null,
          targetBand: null,
          enrolledCourseCode: null,
          enrolledCourseName: null,
          totalXp: 0,
          streakDays: 0,
        );
        SessionScope.setUser(user.id);

        await _writeSecureTokens(
          accessToken: token,
          refreshToken: supabaseSession.refreshToken,
        );
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));

        final onboardingError =
            await ApiClient.completeStudentOnboardingWithError(
                fullName: fullName);
        if (onboardingError != null) {
          _lastAuthError = onboardingError;
          await signOut();
          return;
        }
        await syncStudentProfileWithBackend();
        unawaited(ApiClient.syncPendingOfflineProgress());
        return;
      }
    }

    var restoredToken = await _readSecureToken();
    final prefs = await SharedPreferences.getInstance();
    final userJson = prefs.getString(_userKey);

    if (restoredToken != null &&
        restoredToken.isNotEmpty &&
        isJwtExpired(restoredToken)) {
      final refreshedToken = await refreshAccessToken();
      if (refreshedToken != null && refreshedToken.isNotEmpty) {
        restoredToken = refreshedToken;
      } else {
        await handleUnauthorized();
        return;
      }
    }

    _accessToken = restoredToken;
    if (_accessToken != null && _accessToken!.isNotEmpty) {
      ApiClient.setAuthToken(_accessToken!);
      if (userJson != null) {
        try {
          _currentUser = UserModel.fromJson(jsonDecode(userJson));
        } catch (_) {
          _currentUser = null;
        }
      }
      SessionScope.setUser(_currentUser?.id);
      final onboardingError =
          await ApiClient.completeStudentOnboardingWithError(
        fullName: _currentUser?.fullName,
      );
      if (onboardingError != null) {
        _lastAuthError = onboardingError;
        await signOut();
        return;
      }
      unawaited(ApiClient.syncPendingOfflineProgress());
    } else {
      // Không có token -> Người dùng chưa đăng nhập (KHÔNG TẠO USER GIẢ)
      _currentUser = null;
      _accessToken = null;
      SessionScope.clear();
    }
  }

  /// Đăng nhập bằng Google OAuth thật qua Supabase (Tự động tạo tài khoản mới nếu chưa có)
  static Future<bool> signInWithGoogle({String? redirectUrl}) async {
    if (!isSupabaseInitialized) {
      await initializeSupabase();
    }

    final targetRedirect = redirectUrl ??
        (kIsWeb
            ? Uri.base.origin
            : 'io.supabase.theieltsspells://login-callback/');

    if (kIsWeb) {
      return await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: targetRedirect,
        authScreenLaunchMode: LaunchMode.platformDefault,
      );
    } else {
      return await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: targetRedirect,
      );
    }
  }

  /// Đăng nhập bằng Email & Mật khẩu Supabase (Chuẩn bảo mật giống bản Web)
  static Future<String?> signIn(String email, String password) async {
    try {
      final response = await _supabaseDio.post(
        '/token?grant_type=password',
        data: {
          'email': email.trim(),
          'password': password,
        },
      );

      final data = response.data as Map<String, dynamic>;
      final token = data['access_token'] as String;
      final refreshToken = data['refresh_token'] as String?;
      final userMap = data['user'] as Map<String, dynamic>;
      final userMetadata =
          (userMap['user_metadata'] as Map<String, dynamic>?) ?? {};

      _accessToken = token;
      ApiClient.setAuthToken(token);

      final String fullName = userMetadata['full_name'] ??
          userMetadata['fullName'] ??
          email.split('@').first;

      // Tài khoản mới khởi tạo ban đầu mọi thứ đều 0
      _currentUser = UserModel(
        id: userMap['id'] ?? '',
        email: email.trim(),
        fullName: fullName,
        studentCode: null, // Sẽ lấy từ backend nếu đã có
        currentBand: null,
        targetBand: null,
        enrolledCourseCode: null, // Không có lớp thì là null
        enrolledCourseName: null,
        totalXp: 0,
        streakDays: 0,
      );
      SessionScope.setUser(_currentUser?.id);

      await _writeSecureTokens(accessToken: token, refreshToken: refreshToken);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));

      // Tự động khởi tạo hồ sơ học viên trên Backend nếu chưa có & kiểm tra quyền hợp lệ
      final onboardingError =
          await ApiClient.completeStudentOnboardingWithError(
              fullName: fullName);
      if (onboardingError != null) {
        _lastAuthError = onboardingError;
        await signOut();
        return onboardingError;
      }
      await syncStudentProfileWithBackend();
      unawaited(ApiClient.syncPendingOfflineProgress());

      return null; // Thành công
    } on DioException catch (e) {
      return _parseAuthError(e);
    } catch (e) {
      return 'Lỗi không xác định: ${e.toString()}';
    }
  }

  /// Đăng ký tài khoản học viên mới
  static Future<String?> signUp(
      String fullName, String email, String password) async {
    try {
      final response = await _supabaseDio.post(
        '/signup',
        data: {
          'email': email.trim(),
          'password': password,
          'data': {
            'full_name': fullName.trim(),
          },
        },
      );

      final data = response.data as Map<String, dynamic>;
      final token = data['access_token'] as String?;
      final refreshToken = data['refresh_token'] as String?;

      if (token != null) {
        _accessToken = token;
        ApiClient.setAuthToken(token);
        _currentUser = UserModel(
          id: data['user']?['id'] ?? '',
          email: email.trim(),
          fullName: fullName.trim(),
          studentCode: null,
          totalXp: 0,
          streakDays: 0,
        );
        SessionScope.setUser(_currentUser?.id);

        await _writeSecureTokens(
            accessToken: token, refreshToken: refreshToken);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));

        await ApiClient.completeStudentOnboarding(fullName: fullName.trim());
        await syncStudentProfileWithBackend();
      }

      return null;
    } on DioException catch (e) {
      return _parseAuthError(e);
    } catch (e) {
      return 'Lỗi khi đăng ký: ${e.toString()}';
    }
  }

  /// URL điều hướng OAuth (Google / Facebook) qua Supabase Auth
  static String getOAuthAuthorizeUrl(String provider) {
    const callbackUrl = 'https://theieltsspells.vn/student/auth/callback';
    return '${AppConfig.supabaseUrl}/auth/v1/authorize?provider=$provider&redirect_to=$callbackUrl';
  }

  /// Đồng bộ hồ sơ học viên thật với Spring Boot backend
  static Future<void> syncStudentProfileWithBackend() async {
    try {
      final overview = await ApiClient.getStudentPortalOverview();
      if (overview != null && overview['profile'] != null) {
        final profile = overview['profile'] as Map<String, dynamic>;
        final enrollments = overview['enrollments'] as List<dynamic>?;
        final metrics = overview['metrics'] as Map<String, dynamic>?;

        String? courseCode;
        String? courseName;

        if (enrollments != null && enrollments.isNotEmpty) {
          final first = enrollments.first as Map<String, dynamic>;
          courseCode = first['courseCode'];
          courseName = first['courseName'];
        }

        final prefs = await SharedPreferences.getInstance();
        final localXp = prefs.getInt('student_total_xp') ?? 0;
        final baseBackendXp =
            (metrics?['completedAttempts'] as num? ?? 0).toInt() * 30;
        final finalTotalXp = baseBackendXp > localXp ? baseBackendXp : localXp;

        final localStreak = prefs.getInt('student_streak_days') ?? 0;
        final backendStreak =
            (metrics?['currentStreakDays'] as num?)?.toInt() ?? 0;
        final finalStreak =
            backendStreak > localStreak ? backendStreak : localStreak;

        _currentUser = UserModel(
          id: profile['id'] ?? _currentUser?.id ?? '',
          email: profile['email'] ?? _currentUser?.email ?? '',
          fullName: profile['fullName'] ?? _currentUser?.fullName ?? 'Học viên',
          studentCode: profile['studentCode'],
          currentBand: (profile['currentBand'] as num?)?.toDouble(),
          targetBand: (profile['targetBand'] as num?)?.toDouble(),
          avatarUrl: profile['avatarPath'],
          enrolledCourseCode: courseCode, // Thật 100%, nếu rỗng là null
          enrolledCourseName: courseName,
          totalXp: finalTotalXp,
          streakDays: finalStreak,
        );

        await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));
      }
    } catch (_) {
      // Backend offline hoặc chưa có profile, giữ nguyên thông tin hiện tại
    }
    await ApiClient.refreshMobileActivitySummary();
  }

  /// Replace cached mobile XP only with an acknowledged server summary.
  static Future<void> _activitySummaryTail = Future.value();
  static Future<void> applyVerifiedActivitySummary(Map<String, dynamic> summary,
      {required int generation}) {
    final result = _activitySummaryTail.then(
        (_) => _applyVerifiedActivitySummary(summary, generation: generation));
    _activitySummaryTail =
        result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  static Future<void> _applyVerifiedActivitySummary(
      Map<String, dynamic> summary,
      {required int generation}) async {
    final key = SessionScope.scopedKey('mobile_activity_summary');
    final total = (summary['totalXp'] as num).toInt();
    final today = (summary['todayXp'] as num).toInt();
    final streak = (summary['streakDays'] as num).toInt();
    final date = summary['activityDate'] as String;
    if (total < 0 ||
        today < 0 ||
        today > total ||
        streak < 0 ||
        DateTime.tryParse(date) == null) {
      throw StateError('Dữ liệu XP chưa hợp lệ.');
    }
    final prefs = await SharedPreferences.getInstance();
    if (generation != SessionScope.generation) return;
    final previous = prefs.getString(key);
    if (previous != null) {
      final old = jsonDecode(previous) as Map;
      if ((old['totalXp'] as num) > total ||
          old['activityDate'].toString().compareTo(date) > 0) {
        return;
      }
    }
    await prefs.setString(key, jsonEncode(summary));
    final values = <String, int>{
      'student_total_xp': total,
      'total_xp': total,
      'activity_today_xp': today,
      'today_xp': today,
      'student_streak_days': streak,
      'student_longest_streak':
          (summary['longestStreak'] as num? ?? streak).toInt(),
    };
    for (final entry in values.entries) {
      if (generation != SessionScope.generation) return;
      await prefs.setInt(entry.key, entry.value);
    }
    if (generation != SessionScope.generation) return;
    await prefs.setString('activity_today_date', date);
    if (generation != SessionScope.generation) return;
    if (_currentUser != null) {
      _currentUser = UserModel.fromJson(
          {..._currentUser!.toJson(), 'totalXp': total, 'streakDays': streak});
      await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));
    }
    await XpService.instance
        .loadFromStorage(overrideTotalXp: total, overrideTodayXp: today);
  }

  /// Cộng điểm kinh nghiệm (XP) và cập nhật chuỗi học (Streak) thật cho học viên
  static Future<void> addEarnedXpAndRecordStreak(int earnedXp) async {
    if (earnedXp <= 0) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final xpBoostRaw =
          prefs.getString(SessionScope.scopedKey('active_xp_boost_until')) ??
              '';
      final xpBoostUntil =
          xpBoostRaw.isNotEmpty ? DateTime.tryParse(xpBoostRaw) : null;
      final effectiveXp =
          (xpBoostUntil != null && xpBoostUntil.isAfter(DateTime.now()))
              ? earnedXp * 2
              : earnedXp;
      final now = DateTime.now();
      final todayStr = now.toIso8601String().split('T')[0];

      // 1. Cập nhật XP hôm nay
      final savedTodayDate = prefs.getString('activity_today_date') ?? '';
      int currentTodayXp = (savedTodayDate == todayStr)
          ? (prefs.getInt('activity_today_xp') ?? 0)
          : 0;
      currentTodayXp += effectiveXp;
      await prefs.setString('activity_today_date', todayStr);
      await prefs.setInt('activity_today_xp', currentTodayXp);

      // 2. Cập nhật chuỗi Streak ngày liên tiếp
      final lastActiveDate = prefs.getString('last_active_date');
      int currentStreak =
          prefs.getInt('student_streak_days') ?? _currentUser?.streakDays ?? 0;

      if (lastActiveDate == null) {
        currentStreak = 1;
      } else if (lastActiveDate != todayStr) {
        final lastDate = DateTime.tryParse(lastActiveDate);
        if (lastDate != null) {
          final diff = DateTime(now.year, now.month, now.day)
              .difference(DateTime(lastDate.year, lastDate.month, lastDate.day))
              .inDays;
          if (diff == 1) {
            currentStreak += 1;
          } else if (diff > 1) {
            currentStreak = 1;
          }
        } else {
          currentStreak = 1;
        }
      }
      await prefs.setString('last_active_date', todayStr);
      await prefs.setInt('student_streak_days', currentStreak);

      // 3. Cập nhật tổng điểm XP
      int totalXp =
          prefs.getInt('student_total_xp') ?? _currentUser?.totalXp ?? 0;
      totalXp += effectiveXp;
      await prefs.setInt('student_total_xp', totalXp);

      // 4. Đồng bộ UserModel trên bộ nhớ
      if (_currentUser != null) {
        _currentUser = UserModel(
          id: _currentUser!.id,
          email: _currentUser!.email,
          fullName: _currentUser!.fullName,
          studentCode: _currentUser!.studentCode,
          currentBand: _currentUser!.currentBand,
          targetBand: _currentUser!.targetBand,
          avatarUrl: _currentUser!.avatarUrl,
          enrolledCourseCode: _currentUser!.enrolledCourseCode,
          enrolledCourseName: _currentUser!.enrolledCourseName,
          totalXp: totalXp,
          streakDays: currentStreak,
        );
        await prefs.setString(_userKey, jsonEncode(_currentUser!.toJson()));
      }
      await XpService.instance.loadFromStorage(
        overrideTotalXp: totalXp,
        overrideTodayXp: currentTodayXp,
      );
    } catch (_) {}
  }

  /// Đăng xuất tài khoản an toàn
  static Future<void> signOut() async {
    if (isSupabaseInitialized) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
    }

    LearnerProfileService.instance.resetInMemory();
    EconomyService.instance.resetInMemory();
    XpService.instance.resetInMemory();
    await LearningMemoryService.instance.clearAll();
    await UserProfileService.clearAll();
    await PvpRankService.clearLocalRank();
    await OfflineCacheManager.clearAllUserCaches();
    await QuestService.clearAll();
    await BilingualStoryRepository.instance.clearUserProgress();

    await handleUnauthorized();

    final prefs = await SharedPreferences.getInstance();
    const sharedActivityKeys = [
      'student_total_xp',
      'student_streak_days',
      'student_longest_streak',
      'last_active_date',
      'activity_today_xp',
      'activity_today_date',
      'activity_history_dates',
      'today_xp',
      'total_xp',
      'freeze_shields',
      'active_xp_boost_until',
    ];
    for (final key in sharedActivityKeys) {
      await prefs.remove(key);
    }
  }

  /// Chuyển đổi mã lỗi Supabase sang Tiếng Việt chuẩn web
  static String _parseAuthError(DioException e) {
    final responseData = e.response?.data;
    String rawMsg = '';
    if (responseData is Map<String, dynamic>) {
      rawMsg = responseData['error_description'] ??
          responseData['msg'] ??
          responseData['message'] ??
          '';
    } else {
      rawMsg = e.message ?? '';
    }

    final lower = rawMsg.toLowerCase();
    if (lower.contains('banned') || lower.contains('user_banned')) {
      return 'Tài khoản này đang bị tạm khóa trên hệ thống xác thực. Vui lòng liên hệ trung tâm để được hỗ trợ.';
    }
    if (lower.contains('invalid login credentials')) {
      return 'Email hoặc mật khẩu chưa đúng. Vui lòng kiểm tra lại.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Bạn cần xác nhận email trước khi đăng nhập.';
    }
    if (lower.contains('rate limit') || lower.contains('too many')) {
      return 'Bạn đã thử quá nhiều lần. Vui lòng chờ một chút rồi thử lại.';
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists')) {
      return 'Email này đã được sử dụng. Bạn có thể chuyển sang đăng nhập.';
    }
    if (lower.contains('password')) {
      return 'Mật khẩu cần ít nhất 6 ký tự và đáp ứng yêu cầu bảo mật.';
    }
    return rawMsg.isNotEmpty
        ? rawMsg
        : 'Không thể kết nối đến máy chủ xác thực. Vui lòng thử lại sau.';
  }
}
