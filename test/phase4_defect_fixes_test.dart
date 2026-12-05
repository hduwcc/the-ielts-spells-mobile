import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/network/api_client.dart';
import 'package:the_ielts_spells_mobile/core/network/offline_cache_manager.dart';
import 'package:the_ielts_spells_mobile/core/services/auth_service.dart';
import 'package:the_ielts_spells_mobile/core/services/session_scope.dart';
import 'package:the_ielts_spells_mobile/features/analytics/presentation/analytics_screen.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/register_screen.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_rank_service.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learning_memory_service.dart';
import 'package:the_ielts_spells_mobile/features/profile/services/user_profile_service.dart';

String _makeJwt({required int expSeconds}) {
  final header = base64Url
      .encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(utf8.encode('{"sub":"u1","exp":$expSeconds}'))
      .replaceAll('=', '');
  return '$header.$payload.sig';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AuthService.init rejects expired JWT and preserves valid JWT',
      () async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final expiredJwt = _makeJwt(expSeconds: now - 3600);
    SharedPreferences.setMockInitialValues({
      'student_access_token': expiredJwt,
      'student_user_data':
          jsonEncode({'id': 'u1', 'email': 'a@b.com', 'fullName': 'A'}),
    });

    await AuthService.init();
    expect(AuthService.isAuthenticated, isFalse);
    expect(AuthService.currentUser, isNull);

    final validJwt = _makeJwt(expSeconds: now + 3600);
    SharedPreferences.setMockInitialValues({
      'student_access_token': validJwt,
      'student_user_data':
          jsonEncode({'id': 'u1', 'email': 'a@b.com', 'fullName': 'A'}),
    });

    await AuthService.init();
    expect(AuthService.isAuthenticated, isTrue);
    expect(AuthService.currentUser?.id, 'u1');
    await AuthService.handleUnauthorized();
  });

  test(
      'AuthService.signOut clears visible caches but preserves scoped unsent progress',
      () async {
    SharedPreferences.setMockInitialValues({
      'student_access_token': 'test_token',
      'student_total_xp': 250,
      'student_streak_days': 4,
      'today_xp': 40,
      'activity_today_xp': 40,
    });
    SessionScope.setUser('logout-user');
    await LearningMemoryService.instance.recordMistake(
      word: 'ephemeral',
      meaningVi: 'ngắn ngủi',
      source: 'SPEED_VOCAB',
    );
    await UserProfileService.setAvatar('dragon');
    await BilingualStoryRepository.instance.toggleBookmark('story_01');
    await OfflineCacheManager.queueProgressUpdate(
      deckId: 'd1',
      itemId: 'i1',
      masteryStatus: 'MASTERED',
    );

    await AuthService.signOut();

    expect(await LearningMemoryService.instance.getActiveWeakWords(), isEmpty);
    expect(await UserProfileService.getAvatar(), isNull);
    expect(await BilingualStoryRepository.instance.getBookmarkedIds(), isEmpty);
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
    expect(await OfflineCacheManager.getPendingQueue(userId: 'logout-user'),
        hasLength(1));
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('student_total_xp'), isNull);
    expect(prefs.getInt('today_xp'), isNull);
  });

  test('ApiClient.syncPendingOfflineProgress keeps queue when unauthenticated',
      () async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.handleUnauthorized();
    await OfflineCacheManager.queueProgressUpdate(
      deckId: 'deck-1',
      itemId: 'item-1',
      masteryStatus: 'FAMILIAR',
    );

    await ApiClient.syncPendingOfflineProgress();

    final remaining = await OfflineCacheManager.getPendingQueue();
    expect(remaining.length, 1);
    expect(remaining.first['itemId'], 'item-1');
  });

  test(
      'AnalyticsScreen parses VocabularyNotebookResponse summary & activityCalendar',
      () async {
    final counts = AnalyticsScreen.parseNotebookSrsCounts({
      'summary': {'total': 12, 'notLearned': 3, 'familiar': 4, 'mastered': 5},
      'topics': [],
      'cards': [],
    });
    expect(counts.mastered, 5);
    expect(counts.reviewing, 4);
    expect(counts.learning, 3);
    expect(counts.newWords, 0);

    final daily = AnalyticsScreen.buildDailyMinutesMap([
      {'activityDate': '2026-11-23', 'durationSeconds': 600}, // Monday (T2)
      {'activityDate': '2026-11-29', 'durationSeconds': 900}, // Sunday (CN)
    ]);
    expect(daily['T2'], 10);
    expect(daily['CN'], 15);
    expect(daily['T3'], 0);

    SharedPreferences.setMockInitialValues({});
    await AuthService.handleUnauthorized();
    final offlineFallback = await ApiClient.getStudentVocabularyNotebook();
    expect(offlineFallback['summary'], isA<Map>());
  });

  test(
      'PvpRankService never applies rank from unverified local loss or surrender',
      () async {
    SharedPreferences.setMockInitialValues({'pvp_rank_points': 120});
    final loss = await PvpRankService.processMatchResult(
      isVictory: false,
      isRealPlayer: true,
      isSurrender: false,
      isPracticeBot: false,
      myScore: 30,
      maxCombo: 2,
    );
    expect(loss.deltaPoints, 0);
    expect(loss.newPoints, 120);
    expect(loss.isRankEligible, isFalse);

    final surrender = await PvpRankService.processMatchResult(
      isVictory: false,
      isRealPlayer: true,
      isSurrender: true,
      isPracticeBot: false,
      myScore: 0,
      maxCombo: 0,
    );
    expect(surrender.deltaPoints, 0);
    expect(surrender.newPoints, 120);
  });

  testWidgets('RegisterScreen validates confirm password mismatch client-side',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(const MaterialApp(home: RegisterScreen()));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), 'Nguyen QA');
    await tester.enterText(fields.at(1), 'qa@example.com');
    await tester.enterText(fields.at(2), 'Secret123');
    await tester.enterText(fields.at(3), 'Different123');

    await tester.tap(find.text('Hoàn tất đăng ký & Bắt đầu'));
    await tester.pump();

    expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
  });
}
