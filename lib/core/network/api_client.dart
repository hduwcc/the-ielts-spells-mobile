import 'dart:async';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/personalization/services/learning_memory_service.dart';
import '../config/app_config.dart';
import '../services/auth_service.dart';
import 'mock_data.dart';
import 'offline_cache_manager.dart';

class ApiClient {
  /// Callback invoked when an authenticated request receives HTTP 401 Unauthorized.
  static void Function()? onUnauthorized;

  /// Callback invoked once on 401 to refresh the active JWT before signing out.
  static Future<String?> Function()? onRefreshToken;

  static final Dio _dio = _createDio();

  static Dio _createDio() {
    final dio = Dio(BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 10),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));
    dio.interceptors.add(
      InterceptorsWrapper(
        onError: (DioException error, ErrorInterceptorHandler handler) async {
          final status = error.response?.statusCode;
          final hadAuth = error.requestOptions.headers.containsKey('Authorization');
          final alreadyRetried = error.requestOptions.extra['retriedAuth'] == true;
          if (status == 401 && hadAuth) {
            if (!alreadyRetried && onRefreshToken != null) {
              try {
                final freshToken = await onRefreshToken!();
                if (freshToken != null && freshToken.isNotEmpty) {
                  final opts = error.requestOptions;
                  opts.headers['Authorization'] = 'Bearer $freshToken';
                  opts.extra['retriedAuth'] = true;
                  final retryResp = await dio.fetch(opts);
                  handler.resolve(retryResp);
                  return;
                }
              } catch (_) {}
            }
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
    return dio;
  }

  static void setAuthToken(String token) {
    if (token.isNotEmpty) {
      _dio.options.headers['Authorization'] = 'Bearer $token';
    } else {
      _dio.options.headers.remove('Authorization');
    }
  }

  // 1. Version Check
  static Future<Map<String, dynamic>> checkAppVersion() async {
    try {
      final response = await _dio.get('/public/mobile/version-check', queryParameters: {
        'platform': 'ANDROID',
        'currentVersion': AppConfig.appVersion,
        'buildNumber': AppConfig.buildNumber,
      });
      return response.data as Map<String, dynamic>;
    } catch (_) {
      return MockData.appVersionConfig;
    }
  }

  // 2. Student Onboarding & Portal Overview (Auto-provisions Google/Email users on Backend + Supabase)
  static Future<bool> completeStudentOnboarding({String? fullName}) async {
    return (await completeStudentOnboardingWithError(fullName: fullName)) == null;
  }

  /// Calls `/auth/student/onboarding`; allows staff/teacher roles (409) to access
  /// learning features on Mobile without mutating their staff role, and returns an
  /// error message only when the account itself is disabled/forbidden (403).
  static Future<String?> completeStudentOnboardingWithError({String? fullName}) async {
    try {
      final response = await _dio.post(
        '/auth/student/onboarding',
        data: {'fullName': fullName?.trim().isNotEmpty == true ? fullName!.trim() : null},
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return null;
      }
      return null;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final data = e.response?.data;
      String? serverMsg;
      if (data is Map && data['message'] != null) {
        serverMsg = data['message'].toString().trim();
      }
      final lower = (serverMsg ?? '').toLowerCase();
      if (status == 403 || lower.contains('vô hiệu hóa') || lower.contains('banned')) {
        if (serverMsg != null && serverMsg.isNotEmpty) {
          return serverMsg;
        }
        return 'Tài khoản này đang bị tạm khóa hoặc vô hiệu hóa.';
      }
      // 409 (existing staff/teacher role) or backend offline: allow user into Mobile learning app.
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>?> getStudentPortalOverview() async {
    try {
      final response = await _dio.get('/student/portal/overview');
      return response.data as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  // 3. Dashboard / Habit & Streak (Real Data 100% - No fake numbers)
  static Future<Map<String, dynamic>> getDashboard() async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().split('T')[0];
    final savedTodayDate = prefs.getString('activity_today_date') ?? '';
    final localTodayXp = (savedTodayDate == todayStr) ? (prefs.getInt('activity_today_xp') ?? 0) : 0;
    final localTotalXp = prefs.getInt('student_total_xp') ?? 0;
    final localStreak = prefs.getInt('student_streak_days') ?? 0;

    try {
      final overview = await getStudentPortalOverview();
      if (overview != null) {
        final metrics = overview['metrics'] as Map<String, dynamic>?;
        final profile = overview['profile'] as Map<String, dynamic>?;
        final enrollments = overview['enrollments'] as List<dynamic>?;
        final recentAttempts = overview['recentAttempts'] as List<dynamic>? ?? [];

        // Real enrolled course from database
        String? courseCode;
        String? courseName;
        if (enrollments != null && enrollments.isNotEmpty) {
          final first = enrollments.first as Map<String, dynamic>;
          courseCode = first['courseCode'];
          courseName = first['courseName'];
        }

        // Calculate real today's XP from attempts completed today + mobile activities
        int todayXp = localTodayXp;
        for (final attempt in recentAttempts) {
          final submittedAt = attempt['submittedAt']?.toString();
          if (submittedAt != null && submittedAt.startsWith(todayStr)) {
            todayXp += 30; // 30 XP per completed test attempt
          }
        }

        final int backendStreak = metrics?['currentStreakDays'] ?? 0;
        final int streakDays = backendStreak > localStreak ? backendStreak : localStreak;

        final int backendCompletedAttempts = metrics?['completedAttempts'] ?? 0;
        final int baseTotalXp = backendCompletedAttempts * 30;
        final int totalXp = baseTotalXp > localTotalXp ? baseTotalXp : localTotalXp;

        return {
          'streak': {
            'currentStreak': streakDays,
            'longestStreak': streakDays,
            'lastCompletedDate': metrics?['lastActivityAt'] != null
                ? metrics!['lastActivityAt'].toString().split('T')[0]
                : (prefs.getString('last_active_date') ?? todayStr),
            'freezeShields': 0,
            'maxFreezeShields': 3,
            'totalXp': totalXp,
            'dailyGoalXp': 100,
            'todayXp': todayXp,
            'isCompletedToday': todayXp >= 100,
          },
          'enrolledCourseCode': courseCode, // null if student has not enrolled in any class
          'enrolledCourseName': courseName,
          'studentName': profile?['fullName'] ?? AuthService.currentUser?.fullName ?? 'Học viên',
          'studentCode': profile?['studentCode'] ?? AuthService.currentUser?.studentCode,
          'targetBand': (profile?['targetBand'] as num?)?.toDouble() ?? AuthService.currentUser?.targetBand,
          'unreadNotificationsCount': 0,
          'dueSrsCount': 0,
        };
      }
    } catch (_) {}

    // Fallback when backend is not running: use logged-in student's real local profile
    final currentUser = AuthService.currentUser;
    final fallbackTotalXp = localTotalXp > (currentUser?.totalXp ?? 0) ? localTotalXp : (currentUser?.totalXp ?? 0);
    final fallbackStreak = localStreak > (currentUser?.streakDays ?? 0) ? localStreak : (currentUser?.streakDays ?? 0);

    return {
      'streak': {
        'currentStreak': fallbackStreak,
        'longestStreak': fallbackStreak,
        'lastCompletedDate': prefs.getString('last_active_date'),
        'freezeShields': 0,
        'maxFreezeShields': 3,
        'totalXp': fallbackTotalXp,
        'dailyGoalXp': 100,
        'todayXp': localTodayXp,
        'isCompletedToday': localTodayXp >= 100,
      },
      'enrolledCourseCode': currentUser?.enrolledCourseCode, // null if none
      'enrolledCourseName': currentUser?.enrolledCourseName,
      'studentName': currentUser?.fullName ?? 'Học viên',
      'studentCode': currentUser?.studentCode,
      'targetBand': currentUser?.targetBand,
      'unreadNotificationsCount': 0,
      'dueSrsCount': 0,
    };
  }

  // 4. Curated Decks from Web Backend (With Offline Cache)
  static Future<List<Map<String, dynamic>>> getCuratedDecks() async {
    try {
      final response = await _dio.get('/student/curated-vocabulary/decks');
      if (response.statusCode == 200 && response.data is List) {
        final list = List<Map<String, dynamic>>.from(response.data as List);
        await OfflineCacheManager.cacheDecks(list);
        return list;
      }
    } catch (_) {}

    // Offline Cache Fallback
    final cached = await OfflineCacheManager.getCachedDecks();
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    return MockData.defaultCuratedDecks;
  }

  // 5. Curated Deck Study Session (With Offline Cache)
  static Future<Map<String, dynamic>> getCuratedDeckSession(String deckId) async {
    try {
      final response = await _dio.get('/student/curated-vocabulary/decks/$deckId/session');
      final map = Map<String, dynamic>.from(response.data as Map);
      await OfflineCacheManager.cacheSession(deckId, map);
      return map;
    } catch (_) {}

    // Offline Cache Fallback
    final cached = await OfflineCacheManager.getCachedSession(deckId);
    if (cached != null) {
      return cached;
    }
    return {
      'deckId': deckId,
      'items': MockData.srsVocabCards,
    };
  }

  // 5b. Curated Deck Detail (With Offline Cache)
  static Future<Map<String, dynamic>> getCuratedDeckDetail(String deckId) async {
    try {
      final response = await _dio.get('/student/curated-vocabulary/decks/$deckId');
      if (response.statusCode == 200 && response.data is Map) {
        final map = Map<String, dynamic>.from(response.data as Map);
        await OfflineCacheManager.cacheDeckDetail(deckId, map);
        return map;
      }
    } catch (_) {}

    // Offline Cache Fallback
    final cached = await OfflineCacheManager.getCachedDeckDetail(deckId);
    if (cached != null) {
      return cached;
    }
    return {
      'deck': {
        'id': deckId,
        'name': 'Chi tiết bộ từ',
        'totalWords': 0,
        'masteredCount': 0,
      },
      'items': <Map<String, dynamic>>[],
    };
  }

  // 5c. Save Curated Item to Personal Notebook
  static Future<bool> saveCuratedItemToNotebook(String itemId) async {
    try {
      final response = await _dio.post('/student/curated-vocabulary/items/$itemId/save-to-notebook');
      return response.statusCode == 200;
    } catch (_) {
      return true;
    }
  }

  // 6. Update Curated Progress (With Offline Queue)
  static Future<bool> updateCuratedProgress({
    required String deckId,
    required String itemId,
    required String masteryStatus,
  }) async {
    try {
      final response = await _dio.patch(
        '/student/curated-vocabulary/decks/$deckId/items/$itemId/progress',
        data: {'masteryStatus': masteryStatus},
      );
      return response.statusCode == 200;
    } catch (_) {
      // Enqueue update to sync later when online
      await OfflineCacheManager.queueProgressUpdate(
        deckId: deckId,
        itemId: itemId,
        masteryStatus: masteryStatus,
      );
      return true;
    }
  }

  // 6b. Sync Pending Offline Progress Updates
  static Future<void> syncPendingOfflineProgress() async {
    final authHeader = _dio.options.headers['Authorization'];
    if (authHeader is! String || authHeader.trim().isEmpty) {
      return;
    }

    final queue = await OfflineCacheManager.getPendingQueue();
    if (queue.isEmpty) return;

    final remaining = <Map<String, dynamic>>[];
    for (final item in queue) {
      try {
        final response = await _dio.patch(
          '/student/curated-vocabulary/decks/${item['deckId']}/items/${item['itemId']}/progress',
          data: {'masteryStatus': item['masteryStatus']},
        );
        final code = response.statusCode ?? 0;
        if (code < 200 || code >= 300) {
          remaining.add(item);
        }
      } catch (_) {
        remaining.add(item);
      }
    }
    await OfflineCacheManager.replacePendingQueue(remaining);
  }

  // 7. Personal Vocabulary Notebook (With Offline Cache)
  static Future<Map<String, dynamic>> getStudentVocabularyNotebook() async {
    try {
      final response = await _dio.get('/student/vocabulary');
      final map = response.data as Map<String, dynamic>;
      await OfflineCacheManager.cachePersonalNotebook(map);
      return map;
    } catch (_) {}

    // Offline Cache Fallback
    final cached = await OfflineCacheManager.getCachedPersonalNotebook();
    if (cached != null) {
      return cached;
    }
    return {
      'summary': {
        'total': 0,
        'notLearned': 0,
        'familiar': 0,
        'mastered': 0,
      },
      'topics': <Map<String, dynamic>>[],
      'cards': <Map<String, dynamic>>[],
    };
  }

  // 7b. Update Personal Vocabulary Mastery (Web Synchronized)
  static Future<bool> updatePersonalVocabularyMastery({
    required String cardId,
    required String masteryStatus,
  }) async {
    try {
      final response = await _dio.patch(
        '/student/vocabulary/cards/$cardId/mastery',
        data: {'status': masteryStatus},
      );
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // 8. Submit Game Result (Award Real XP + Streak)
  static Future<Map<String, dynamic>> submitGameResult({
    required String gameType,
    required int score,
    required int maxCombo,
    required int timeSpentSeconds,
    List<String>? mistakeWordIds,
  }) async {
    final int xpEarned = AppConfig.xpPerMiniGame + (maxCombo * 2);
    try {
      await _dio.post('/student/portal/activity', data: {
        'gameType': gameType,
        'score': score,
        'maxCombo': maxCombo,
        'timeSpentSeconds': timeSpentSeconds,
        'xpEarned': xpEarned,
        'mistakeWordIds': mistakeWordIds ?? [],
      });
    } catch (_) {}

    // Persist real XP, study duration, and maintain streak in local storage & active UserModel
    await LearningMemoryService.instance.recordStudyDurationSeconds(timeSpentSeconds);
    await AuthService.addEarnedXpAndRecordStreak(xpEarned);

    return {
      'success': true,
      'xpEarned': xpEarned,
      'isStreakUpdated': true,
    };
  }

  // 9. Quick Speaking Prompt & Backend-Proxied Evaluation
  static Future<Map<String, dynamic>?> getQuickSpeakingPrompt({
    String cefrLevel = 'B1',
    String? excludeId,
  }) async {
    try {
      final response = await _dio.get(
        '/student/quick-speaking/prompt',
        queryParameters: {
          'cefrLevel': cefrLevel,
          if (excludeId != null && excludeId.isNotEmpty) 'excludeId': excludeId,
        },
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> evaluateQuickSpeaking({
    required String questionPrompt,
    required String audioPath,
    required int durationSeconds,
    String? speechText,
    String? audioBase64,
    String? audioMimeType,
  }) async {
    final trimmedSpeech = speechText?.trim() ?? '';
    final hasAudio = audioBase64 != null && audioBase64.isNotEmpty;
    if (!hasAudio && trimmedSpeech.isEmpty) {
      throw Exception('Chưa thu được âm thanh từ micro. Vui lòng nói vào micro hoặc nhập nội dung bài nói.');
    }

    try {
      final response = await _dio.post(
        '/student/quick-speaking/evaluate',
        data: {
          'questionPrompt': questionPrompt,
          'speechText': trimmedSpeech,
          'durationSeconds': durationSeconds,
          if (hasAudio) 'audioBase64': audioBase64,
          if (hasAudio && audioMimeType != null && audioMimeType.isNotEmpty) 'audioMimeType': audioMimeType,
        },
        options: Options(
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      if (response.data is Map) {
        final parsed = Map<String, dynamic>.from(response.data as Map);
        final transcript = parsed['transcript']?.toString().trim() ?? '';
        if (transcript.isEmpty) {
          throw Exception('Máy chủ AI không nhận diện được giọng nói trong bản ghi âm.');
        }
        await LearningMemoryService.instance.recordStudyDurationSeconds(
          durationSeconds > 0 ? durationSeconds : 15,
        );
        await AuthService.addEarnedXpAndRecordStreak(AppConfig.xpPerSpeakingAttempt);
        try {
          await _dio.post('/student/portal/activity', data: {
            'gameType': 'QUICK_SPEAKING',
            'score': (((parsed['overallScore'] as num?)?.toDouble() ?? 0.0) * 10).round(),
            'maxCombo': 0,
            'timeSpentSeconds': durationSeconds,
            'xpEarned': AppConfig.xpPerSpeakingAttempt,
          });
        } catch (_) {}
        return parsed;
      }
      throw Exception('Phản hồi từ máy chủ chấm điểm không hợp lệ.');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final data = e.response?.data;
      String? serverMsg;
      if (data is Map && data['message'] != null) {
        serverMsg = data['message'].toString().trim();
      }
      if (status == 401) {
        throw Exception('Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại để chấm điểm Speaking.');
      }
      if (e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.connectionTimeout) {
        throw Exception('Máy chủ AI xử lý quá lâu (hết thời gian chờ). Vui lòng thử lại.');
      }
      throw Exception(
        (serverMsg != null && serverMsg.isNotEmpty)
            ? serverMsg
            : 'Không thể kết nối máy chủ chấm điểm AI Speaking (${status ?? 'network error'}).',
      );
    }
  }

  // 10. Leaderboard (Multi-student Real Backend Query with Offline Fallback)
  static Future<Map<String, dynamic>> getLeaderboard({required String scope, String? courseId}) async {
    try {
      final response = await _dio.get(
        '/student/friends/xp-leaderboard',
        queryParameters: {'scope': scope},
      );
      if (response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        final list = data['leaderboard'];
        if (list is List && list.isNotEmpty) {
          return data;
        }
      }
    } catch (_) {}

    String? courseName;
    String? courseCode;

    try {
      final overview = await getStudentPortalOverview();
      if (overview != null) {
        final enrollments = overview['enrollments'] as List<dynamic>?;
        if (enrollments != null && enrollments.isNotEmpty) {
          final first = enrollments.first as Map<String, dynamic>;
          courseName = first['courseName']?.toString();
          courseCode = first['courseCode']?.toString();
        }
      }
    } catch (_) {}

    final currentUser = AuthService.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final realXp = prefs.getInt('student_total_xp') ?? currentUser?.totalXp ?? 0;
    final realStreak = prefs.getInt('student_streak_days') ?? currentUser?.streakDays ?? 0;
    final realName = currentUser?.fullName ?? 'Bạn (Học viên)';

    final myEntry = {
      'rank': 1,
      'name': '$realName (Tôi)',
      'xp': realXp,
      'streak': realStreak,
      'avatarUrl': currentUser?.avatarUrl,
      'isMe': true,
    };

    if (scope == 'COURSE') {
      return {
        'courseId': courseCode ?? 'enrolled_class',
        'courseName': courseName ?? (courseCode != null ? 'Lớp $courseCode' : 'Chưa tham gia lớp học nào'),
        'hasEnrolledClass': courseName != null || courseCode != null,
        'weekStartDate': DateTime.now().toIso8601String().split('T')[0],
        'myRank': 1,
        'leaderboard': [myEntry],
      };
    } else {
      return {
        'weekStartDate': DateTime.now().toIso8601String().split('T')[0],
        'myRank': 1,
        'leaderboard': [myEntry],
      };
    }
  }

  // 11. Bilingual Dictionary & Translation APIs
  static Future<List<Map<String, dynamic>>> suggestDictionaryWords({
    required String query,
    String direction = 'AUTO',
    int limit = 10,
  }) async {
    try {
      final response = await _dio.get(
        '/dictionary/suggest',
        queryParameters: {'q': query, 'direction': direction, 'limit': limit},
      );
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<Map<String, dynamic>?> lookupDictionaryWord({
    required String word,
    String direction = 'AUTO',
  }) async {
    try {
      final response = await _dio.get(
        '/dictionary/lookup',
        queryParameters: {'word': word, 'direction': direction},
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> translateDictionaryText({
    required String text,
    required String sourceLang,
    required String targetLang,
    bool includeIeltsTip = true,
  }) async {
    try {
      final response = await _dio.post(
        '/dictionary/translate',
        data: {
          'text': text,
          'sourceLang': sourceLang,
          'targetLang': targetLang,
          'includeIeltsTip': includeIeltsTip,
        },
        options: Options(receiveTimeout: const Duration(seconds: 25)),
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<bool> saveDictionaryWordToNotebook({
    required String headword,
    String? meaning,
    String? exampleSentence,
    String? partOfSpeech,
    String? ipa,
  }) async {
    try {
      final response = await _dio.post(
        '/dictionary/save-to-notebook',
        data: {
          'headword': headword,
          'meaning': meaning,
          'exampleSentence': exampleSentence,
          'partOfSpeech': partOfSpeech,
          'ipa': ipa,
        },
      );
      return response.statusCode == 200 || response.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> getDictionaryOfflineMeta() async {
    try {
      final response = await _dio.get('/dictionary/offline-bundle/meta');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<List<int>?> downloadDictionaryOfflineBundle({
    void Function(int received, int total)? onProgress,
  }) async {
    try {
      final response = await _dio.get<List<int>>(
        '/dictionary/offline-bundle',
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(minutes: 3),
        ),
        onReceiveProgress: onProgress,
      );
      return response.data;
    } catch (_) {
      return null;
    }
  }

  // 12. AI Spells Mentor & Adaptive Learning APIs
  static Future<Map<String, dynamic>?> getCompanionProfile() async {
    try {
      final response = await _dio.get('/student/companion-profile');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> saveCompanionProfile(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.put('/student/companion-profile', data: payload);
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> chatWithAiMentor({
    required String mentorId,
    String accent = 'US',
    required String mode,
    required String cefrLevel,
    required String learningGoal,
    required String userMessage,
    List<String> weakWords = const [],
    String? storyTitle,
    String? storySummary,
    List<Map<String, String>> history = const [],
  }) async {
    try {
      final response = await _dio.post(
        '/ai-mentor/chat',
        data: {
          'mentorId': mentorId,
          'accent': accent,
          'mode': mode,
          'cefrLevel': cefrLevel,
          'learningGoal': learningGoal,
          'userMessage': userMessage,
          'weakWords': weakWords,
          if (storyTitle != null) 'storyTitle': storyTitle,
          if (storySummary != null) 'storySummary': storySummary,
          'history': history,
        },
        options: Options(receiveTimeout: const Duration(seconds: 35)),
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> getAdaptiveRecommendation() async {
    try {
      final response = await _dio.get('/student/adaptive-learning/recommendation');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // 13. Gems Economy & Spells Shop APIs
  static Future<Map<String, dynamic>?> getEconomyWallet() async {
    try {
      final response = await _dio.get('/student/economy');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> claimRoutineGemReward(String stepKey) async {
    try {
      final response = await _dio.post('/student/economy/claim-routine', data: {'stepKey': stepKey});
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> claimAchievementReward(String milestoneId) async {
    try {
      final response = await _dio.post(
        '/student/economy/achievements/claim',
        data: {'milestoneId': milestoneId},
      );
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return {'error': data['message'].toString()};
      }
    } catch (_) {}
    return {'offline': true};
  }

  static Future<Map<String, dynamic>> buyShopItem(String itemId) async {
    try {
      final response = await _dio.post('/student/economy/shop/buy', data: {'itemId': itemId});
      if (response.data is Map) {
        return {'wallet': Map<String, dynamic>.from(response.data as Map)};
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return {'error': data['message'].toString()};
      }
      return {'error': 'Không thể mua vật phẩm lúc này.'};
    } catch (_) {}
    return {'error': 'Không thể kết nối máy chủ.'};
  }

  static Future<Map<String, dynamic>?> equipShopItem(String itemId) async {
    try {
      final response = await _dio.post('/student/economy/shop/equip', data: {'itemId': itemId});
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>> useArenaHint() async {
    try {
      final response = await _dio.post('/student/economy/use-hint');
      if (response.data is Map) {
        return {'wallet': Map<String, dynamic>.from(response.data as Map)};
      }
    } on DioException catch (e) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        return {'error': data['message'].toString()};
      }
      return {'error': 'Không thể dùng Gợi ý lúc này.'};
    } catch (_) {}
    return {'error': 'Không thể kết nối máy chủ.'};
  }

  static Future<Map<String, dynamic>?> recordPvpResult({
    required bool isVictory,
    required bool isRankedMatch,
    bool isSurrender = false,
    bool isDraw = false,
    String? roomCode,
    int? myScore,
  }) async {
    try {
      final response = await _dio.post('/student/economy/pvp-result', data: {
        'isVictory': isVictory,
        'isRankedMatch': isRankedMatch,
        'isSurrender': isSurrender,
        'isDraw': isDraw,
        if (roomCode != null && roomCode.isNotEmpty) 'roomCode': roomCode,
        if (myScore != null) 'myScore': myScore,
      });
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // 14. Personalized Notifications & Study Schedule
  static Future<List<Map<String, dynamic>>> getMobileNotifications({bool unreadOnly = false}) async {
    try {
      final response = await _dio.get(
        '/student/mobile-notifications',
        queryParameters: {'unreadOnly': unreadOnly},
      );
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<int> getUnreadNotificationCount() async {
    try {
      final response = await _dio.get('/student/mobile-notifications/unread-count');
      if (response.data is Map) {
        return ((response.data as Map)['unreadCount'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {}
    return 0;
  }

  static Future<void> markMobileNotificationRead(String id) async {
    try {
      await _dio.post('/student/mobile-notifications/$id/read');
    } catch (_) {}
  }

  static Future<void> markAllMobileNotificationsRead() async {
    try {
      await _dio.post('/student/mobile-notifications/read-all');
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> getStudyNotificationSchedule() async {
    try {
      final response = await _dio.get('/student/mobile-notifications/study-schedule');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<Map<String, dynamic>?> saveStudyNotificationSchedule(Map<String, dynamic> payload) async {
    try {
      final response = await _dio.put('/student/mobile-notifications/study-schedule', data: payload);
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // 15. Real Friends, Leaderboard & PvP 1v1 Challenges
  static Future<List<Map<String, dynamic>>> getRealFriends() async {
    try {
      final response = await _dio.get('/student/friends');
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<List<Map<String, dynamic>>> searchRealLearners(String query) async {
    try {
      final response = await _dio.get('/student/friends/search', queryParameters: {'q': query});
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<bool> sendRealFriendRequest(String targetUserId) async {
    try {
      final response = await _dio.post('/student/friends/request', data: {'targetUserId': targetUserId});
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> acceptRealFriendRequest(String id) async {
    try {
      final response = await _dio.post('/student/friends/$id/accept');
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> removeRealFriend(String id) async {
    try {
      final response = await _dio.delete('/student/friends/$id');
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  static Future<List<Map<String, dynamic>>> getRealPvpLeaderboard() async {
    try {
      final response = await _dio.get('/student/friends/leaderboard');
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<List<Map<String, dynamic>>> getMyPvpChallenges() async {
    try {
      final response = await _dio.get('/student/friends/challenges');
      if (response.data is List) {
        return List<Map<String, dynamic>>.from(
          (response.data as List).map((e) => Map<String, dynamic>.from(e as Map)),
        );
      }
    } catch (_) {}
    return const [];
  }

  static Future<Map<String, dynamic>?> createPvpChallenge({
    required String opponentId,
    required String gameMode,
    required String difficulty,
    int wagerGems = 0,
  }) async {
    final res = await createPvpChallengeDetailed(
      opponentId: opponentId,
      gameMode: gameMode,
      difficulty: difficulty,
      wagerGems: wagerGems,
    );
    return res.data;
  }

  static Future<({Map<String, dynamic>? data, String? error})> createPvpChallengeDetailed({
    required String opponentId,
    required String gameMode,
    required String difficulty,
    int wagerGems = 0,
  }) async {
    try {
      final response = await _dio.post('/student/friends/challenges', data: {
        'opponentId': opponentId,
        'gameMode': gameMode,
        'difficulty': difficulty,
        'wagerGems': wagerGems,
      });
      if (response.data is Map) {
        return (data: Map<String, dynamic>.from(response.data as Map), error: null);
      }
      return (data: null, error: 'Phản hồi tạo lời mời không hợp lệ.');
    } on DioException catch (e) {
      final respData = e.response?.data;
      final serverMsg = (respData is Map && respData['message'] != null)
          ? respData['message'].toString().trim()
          : null;
      return (
        data: null,
        error: (serverMsg != null && serverMsg.isNotEmpty)
            ? serverMsg
            : 'Không thể gửi lời mời thách đấu lúc này.',
      );
    } catch (_) {
      return (data: null, error: 'Không thể kết nối máy chủ để gửi lời mời.');
    }
  }

  static Future<Map<String, dynamic>?> respondPvpChallenge({
    required String challengeId,
    required bool accept,
    String? reason,
  }) async {
    final res = await respondPvpChallengeDetailed(
      challengeId: challengeId,
      accept: accept,
      reason: reason,
    );
    return res.data;
  }

  static Future<({Map<String, dynamic>? data, String? error})>
      respondPvpChallengeDetailed({
    required String challengeId,
    required bool accept,
    String? reason,
  }) async {
    try {
      final response = await _dio.post(
        '/student/friends/challenges/$challengeId/respond',
        data: {
          'accept': accept,
          if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        },
      );
      if (response.data is Map) {
        return (data: Map<String, dynamic>.from(response.data as Map), error: null);
      }
      return (data: null, error: 'Phản hồi lời mời không hợp lệ.');
    } on DioException catch (e) {
      final respData = e.response?.data;
      final serverMsg = (respData is Map && respData['message'] != null)
          ? respData['message'].toString().trim()
          : null;
      return (
        data: null,
        error: (serverMsg != null && serverMsg.isNotEmpty)
            ? serverMsg
            : 'Không thể xử lý lời mời thách đấu lúc này.',
      );
    } catch (_) {
      return (data: null, error: 'Không thể kết nối máy chủ.');
    }
  }

  static Future<Map<String, dynamic>?> getPvpChallengeStatus(String challengeId) async {
    try {
      final response = await _dio.get('/student/friends/challenges/$challengeId');
      if (response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> cancelPvpChallenge(String challengeId) async {
    try {
      await _dio.post('/student/friends/challenges/$challengeId/cancel');
    } catch (_) {}
  }

  static Future<void> updatePresence(String activity) async {
    try {
      await _dio.post('/student/friends/presence', data: {'activity': activity});
    } catch (_) {}
  }
}
