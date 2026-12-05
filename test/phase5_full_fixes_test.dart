import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/network/api_client.dart';
import 'package:the_ielts_spells_mobile/core/network/offline_cache_manager.dart';
import 'package:the_ielts_spells_mobile/core/services/app_navigation.dart';
import 'package:the_ielts_spells_mobile/core/services/auth_service.dart';
import 'package:the_ielts_spells_mobile/core/services/session_scope.dart';
import 'package:the_ielts_spells_mobile/core/theme/app_colors.dart';
import 'package:the_ielts_spells_mobile/core/theme/app_theme.dart';
import 'package:the_ielts_spells_mobile/core/theme/theme_picker_sheet.dart';
import 'package:the_ielts_spells_mobile/core/theme/theme_service.dart';
import 'package:the_ielts_spells_mobile/core/widgets/app_skeleton.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/models/bilingual_story_models.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/presentation/story_reader_screen.dart';
import 'package:the_ielts_spells_mobile/features/friends/models/friend_model.dart';
import 'package:the_ielts_spells_mobile/features/friends/services/challenge_invite_watcher.dart';
import 'package:the_ielts_spells_mobile/features/friends/services/friend_service.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/economy_service.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/data/mini_games_dataset.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/presentation/pvp_arena_screen.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_match_rules.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_rank_service.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_realtime_coordinator.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learning_memory_service.dart';
import 'package:the_ielts_spells_mobile/features/profile/services/user_profile_service.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/models/speaking_models.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/presentation/ai_feedback_sheet.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/presentation/quick_speaking_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'SessionScope isolates local caches across user accounts without cross-bleed',
      () async {
    SharedPreferences.setMockInitialValues({});

    SessionScope.setUser('user_alpha');
    await LearningMemoryService.instance.recordMistake(
      word: 'ubiquitous',
      meaningVi: 'có mặt khắp nơi',
      source: 'SPEED_VOCAB',
    );
    await UserProfileService.setAvatar('dragon');
    await BilingualStoryRepository.instance.toggleBookmark('story_alpha');
    await OfflineCacheManager.queueProgressUpdate(
      deckId: 'd1',
      itemId: 'i1',
      masteryStatus: 'MASTERED',
    );
    await PvpRankService.applyVerifiedResult({
      'status': 'FINISHED',
      'ranked': true,
      'victory': true,
      'draw': false,
      'wallet': {'pvpRankPoints': 145, 'gems': 45},
    });
    expect(await PvpRankService.getRankPoints(), 145);

    // Switch directly to user_beta without explicit signOut
    SessionScope.setUser('user_beta');
    expect(await LearningMemoryService.instance.getActiveWeakWords(), isEmpty);
    expect(await UserProfileService.getAvatar(), isNull);
    expect(await BilingualStoryRepository.instance.getBookmarkedIds(), isEmpty);
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
    expect(await PvpRankService.getRankPoints(), 120);

    SessionScope.clear();
  });

  test(
      'PvpRealtimeCoordinator syncs host, question set, score updates and surrender',
      () {
    expect(PvpRealtimeCoordinator.isMatchHost('user_a', 'user_b'), isTrue);
    expect(PvpRealtimeCoordinator.isMatchHost('user_b', 'user_a'), isFalse);

    final setA = PvpRealtimeCoordinator.resolveQuestionSet(
        GameDifficulty.medium,
        setId: 'medium_set_02');
    final setB = PvpRealtimeCoordinator.resolveQuestionSet(
        GameDifficulty.medium,
        setId: 'medium_set_02');
    expect(setA.setId, setB.setId);
    expect(setA.questions.first.word, setB.questions.first.word);

    // Ignore self-broadcast echoes; accept opponent updates
    expect(
      PvpRealtimeCoordinator.parseScoreUpdate(
          {'fromId': 'me', 'score': 50, 'combo': 2}, 'me', 'peer'),
      isNull,
    );
    final opp = PvpRealtimeCoordinator.parseScoreUpdate(
        {'fromId': 'peer', 'score': 65, 'combo': 3}, 'me', 'peer');
    expect(opp, isNotNull);
    expect(opp!.score, 65);
    expect(opp.combo, 3);

    expect(
        PvpRealtimeCoordinator.isOpponentSurrender(
            {'fromId': 'me'}, 'me', 'peer'),
        isFalse);
    expect(
        PvpRealtimeCoordinator.isOpponentSurrender(
            {'fromId': 'peer'}, 'me', 'peer'),
        isTrue);
    expect(
        PvpRealtimeCoordinator.parseScoreUpdate(
            {'fromId': 'stranger', 'score': 999, 'combo': 1}, 'me', 'peer'),
        isNull);
    expect(
        PvpRealtimeCoordinator.parseScoreUpdate(
            {'fromId': 'peer', 'score': 999999, 'combo': -4}, 'me', 'peer'),
        isNull);
    expect(
        PvpRealtimeCoordinator.isOpponentSurrender(
            {'fromId': 'stranger'}, 'me', 'peer'),
        isFalse);
  });

  test(
      'ApiClient.evaluateQuickSpeaking rejects missing audio and text without fake data',
      () async {
    await expectLater(
      ApiClient.evaluateQuickSpeaking(
        questionPrompt: 'Tell me about your hometown',
        audioPath: '',
        durationSeconds: 10,
      ),
      throwsA(isA<Exception>()),
    );
  });

  testWidgets(
      'QuickSpeakingScreen never fabricates fake feedback when server is unreachable',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: QuickSpeakingScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Luyện Nói Phản Xạ'), findsOneWidget);

    await tester.enterText(
      find.byType(TextField),
      'Technology makes practicing English more flexible every day.',
    );
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();

    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Never falls back to fake hardcoded transcript or fake words
    expect(find.textContaining('In my view, regular speaking practice'),
        findsNothing);
    expect(find.text('consistent'), findsNothing);
  });

  testWidgets(
      'AiFeedbackSheet renders real evaluation & playback button cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    final feedback = SpeakingAiFeedback(
      pronunciationScore: 7.0,
      fluencyScore: 6.5,
      overallScore: 7.0,
      transcript: 'I live in Da Nang and I enjoy walking by the beach.',
      mispronouncedWords: [
        MispronouncedWord(
            word: 'beach', ipa: '/biːtʃ/', tip: 'Kéo dài nguyên âm /iː/.'),
      ],
      fillerWordsCount: 0,
      shortFeedbackVi: 'Bạn nói tự nhiên và đúng trọng tâm.',
      upgradedSampleBand75:
          'I reside in Da Nang, a coastal city where I enjoy evening strolls.',
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AiFeedbackSheet(
          feedback: feedback,
          recordedAudioUrl: 'blob:http://localhost:3002/fake-test-id',
          onClose: () {},
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('Nghe lại bản ghi âm của bạn'), findsOneWidget);
    expect(find.textContaining('I live in Da Nang'), findsOneWidget);
    expect(find.text('beach'), findsOneWidget);

    final speakerBtn = find.byTooltip('Nghe phát âm mẫu');
    expect(speakerBtn, findsOneWidget);
    await tester.tap(speakerBtn);
    await tester.pump();
  });

  testWidgets(
      'StoryReaderScreen focuses active sentence on auto-read and offers navigation on completion',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    final story = BilingualStory(
      id: 'story_focus_nav_test',
      titleEn: 'A Quiet Morning',
      titleVi: 'Một buổi sáng yên tĩnh',
      cefr: 'A1',
      category: 'Đời sống',
      readingMinutes: 1,
      wordCount: 24,
      summaryEn: 'A short test story.',
      summaryVi: 'Truyện ngắn kiểm thử.',
      highlights: const [],
      sentences: List.generate(
        8,
        (i) => StorySentence(
          id: 's_$i',
          en: 'Sentence number ${i + 1} describes the peaceful morning walk in detail.',
          vi: 'Câu số ${i + 1} miêu tả buổi đi dạo sáng yên bình.',
        ),
      ),
      questions: const [],
      source: 'Test',
    );

    bool libraryPopped = false;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(ctx)
                    .push(
                  MaterialPageRoute(
                    builder: (_) => StoryReaderScreen(
                      story: story,
                      openedFromLibrary: true,
                    ),
                  ),
                )
                    .then((res) {
                  if (res == true) libraryPopped = true;
                });
              },
              child: const Text('OpenReader'),
            ),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('OpenReader'));
    await tester.pumpAndSettle();

    // Auto-read toggle scrolls to focus active sentence cleanly; stop via sticky AppBar control
    await tester.tap(find.text('Nghe toàn bài').first);
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byTooltip('Dừng đọc'), findsOneWidget);
    await tester.tap(find.byTooltip('Dừng đọc'));
    await tester.pumpAndSettle();

    // Scroll to bottom and tap Complete Reading
    final completeBtn = find.text('Hoàn thành bài đọc');
    await tester.ensureVisible(completeBtn);
    await tester.tap(completeBtn);
    await tester.pumpAndSettle();

    expect(find.text('Chọn truyện khác để đọc'), findsOneWidget);
    expect(find.text('Về trang chủ'), findsNWidgets(2));

    // Navigating back to Story Library pops with completion flag
    await tester.tap(find.text('Chọn truyện khác để đọc'));
    await tester.pumpAndSettle();
    expect(libraryPopped, isTrue);
  });

  test(
      'AuthService parses OAuth user_banned URI errors and allows all valid roles into Mobile app',
      () async {
    final bannedUri = Uri.parse(
      'http://localhost:3002/?error=access_denied&error_code=user_banned&error_description=User+is+banned',
    );
    final parsedError = AuthService.parseOAuthErrorFromUri(bannedUri);
    expect(parsedError, isNotNull);
    expect(parsedError, contains('user_banned'));

    final cleanUri = Uri.parse('http://localhost:3002/');
    expect(AuthService.parseOAuthErrorFromUri(cleanUri), isNull);

    String makeJwt(List<String> roles) {
      final header = base64Url
          .encode(utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})))
          .replaceAll('=', '');
      final exp = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 3600;
      final payload = base64Url
          .encode(utf8.encode(
              jsonEncode({'sub': 'user-1', 'exp': exp, 'user_roles': roles})))
          .replaceAll('=', '');
      return '$header.$payload.sig';
    }

    final teacherJwt = makeJwt(['TEACHER']);
    SharedPreferences.setMockInitialValues(
        {'student_access_token': teacherJwt});
    await AuthService.init();
    expect(AuthService.isAuthenticated, isTrue);
    await AuthService.handleUnauthorized();

    final studentJwt = makeJwt(['STUDENT']);
    SharedPreferences.setMockInitialValues(
        {'student_access_token': studentJwt});
    await AuthService.init();
    expect(AuthService.isAuthenticated, isTrue);
    await AuthService.handleUnauthorized();
  });

  test('PvpMatchRules penalizes wrong spam answers and rewards high accuracy',
      () {
    final hit1 = PvpMatchRules.evaluateAnswer(
      currentScore: 0,
      currentCombo: 0,
      currentWrongStreak: 0,
      isCorrect: true,
    );
    expect(hit1.newScore, 18); // 15 + 1*3
    expect(hit1.newCombo, 1);
    expect(hit1.lockDurationMs, 280);

    final wrong1 = PvpMatchRules.evaluateAnswer(
      currentScore: hit1.newScore,
      currentCombo: hit1.newCombo,
      currentWrongStreak: 0,
      isCorrect: false,
    );
    expect(wrong1.newScore, 8); // 18 - 10
    expect(wrong1.deltaScore, -10);
    expect(wrong1.newCombo, 0);
    expect(wrong1.newWrongStreak, 1);
    expect(wrong1.lockDurationMs, 1200);

    final wrong2 = PvpMatchRules.evaluateAnswer(
      currentScore: wrong1.newScore,
      currentCombo: wrong1.newCombo,
      currentWrongStreak: wrong1.newWrongStreak,
      isCorrect: false,
    );
    expect(wrong2.newScore, 0); // Floor at 0
    expect(wrong2.newWrongStreak, 2);
    expect(wrong2.lockDurationMs, 1800);

    expect(
        PvpMatchRules.computeAccuracyBonus(correctCount: 5, wrongCount: 1), 20);
    expect(
        PvpMatchRules.computeAccuracyBonus(correctCount: 4, wrongCount: 4), 0);
  });

  testWidgets(
      'Challenge cooldown enforces 15s and IncomingChallengeDialog auto-closes & declines politely',
      (tester) async {
    FriendService.clearCooldowns();
    final t0 = DateTime(2026, 12, 2, 17, 0, 0);
    FriendService.recordChallengeSent('opp_123', now: t0);
    expect(
      FriendService.remainingChallengeCooldown('opp_123',
          now: t0.add(const Duration(seconds: 4))),
      11,
    );
    expect(
      FriendService.remainingChallengeCooldown('opp_123',
          now: t0.add(const Duration(seconds: 15))),
      0,
    );

    String? declinedReason;
    const invite = PvpChallengeInvite(
      id: 'ch_1',
      challengerId: 'u_a',
      challengerName: 'Minh Anh',
      opponentId: 'u_b',
      opponentName: 'Đức Võ',
      gameMode: 'SPEED_VOCAB',
      difficulty: 'HARD',
      wagerGems: 0,
      status: 'PENDING',
      roomCode: 'duel_1234',
    );

    await tester.pumpWidget(MaterialApp(
      navigatorKey: AppNavigation.navigatorKey,
      home: const Scaffold(body: Center(child: Text('RootScreen'))),
    ));

    final nav = AppNavigation.navigatorKey.currentState!;
    final dialogFuture = ChallengeInviteWatcher.instance.showIncomingDialog(
      nav,
      invite,
      countdownSeconds: 3,
      onAcceptOverride: () async {},
      onDeclineOverride: (reason) async {
        declinedReason = reason;
        Navigator.of(AppNavigation.navigatorKey.currentState!.context).pop();
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Lời mời thách đấu 1v1'), findsOneWidget);
    expect(find.text('3s'), findsOneWidget);
    expect(find.text('Chấp nhận đấu ngay ⚔️'), findsOneWidget);
    expect(find.text('Xin lỗi tôi bận rồi, để lần sau nhé!'), findsNWidgets(2));

    // Verify auto-dismiss timer closes the DialogRoute cleanly via navigatorKey
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Lời mời thách đấu 1v1'), findsNothing);
    await dialogFuture;

    // Also test polite decline path closes dialog and passes default message
    final dialogFuture2 = ChallengeInviteWatcher.instance.showIncomingDialog(
      nav,
      invite,
      countdownSeconds: 10,
      onAcceptOverride: () async {},
      onDeclineOverride: (reason) async {
        declinedReason = reason;
        if (nav.canPop()) nav.pop();
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Xin lỗi tôi bận rồi, để lần sau nhé!').last);
    await tester.pumpAndSettle();
    expect(declinedReason, 'Xin lỗi tôi bận rồi, để lần sau nhé!');
    await dialogFuture2;
  });

  testWidgets(
      'Friendly 1v1 duel separates waiting room, surrender copy, and rematch from Ranked UI',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    // 1. Friendly Waiting Room (matching state)
    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          customRoomCode: 'duel_test1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          initialDebugState: PvpState.matching,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('PHÒNG CHỜ GIAO HỮU 1v1'), findsOneWidget);
    expect(
        find.text('Đang chờ Đức Võ vào phòng duel_test1...'), findsOneWidget);
    expect(find.text('Rời Phòng Chờ'), findsOneWidget);
    expect(find.text('ĐANG TÌM ĐỐI THỦ...'), findsNothing);

    // 2. Playing Header Badge & Surrender Dialog (clean copy without Rank clutter)
    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          key: ValueKey('playing_friendly'),
          customRoomCode: 'duel_test1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          initialDebugState: PvpState.playing,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('ĐẤU GIAO HỮU 1v1'), findsOneWidget);
    expect(find.text('ĐẤU RANK 1v1'), findsNothing);

    await tester.tap(find.text('Đầu hàng'));
    await tester.pumpAndSettle();
    expect(
      find.text('Đấu giao hữu: Thoát sớm sẽ kết thúc ván và xử thua trận này.'),
      findsOneWidget,
    );
    expect(
        find.text('Phạt: Trừ 10 Điểm Xếp Hạng (Rank Points)!'), findsNothing);
    await tester.tap(find.text('Tiếp tục đấu'));
    await tester.pumpAndSettle();

    // 3. Finished Screen: clean Friendly card, no Add-Friend CTA, offers Friend Rematch
    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          key: ValueKey('finished_friendly'),
          customRoomCode: 'duel_test1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          initialDebugState: PvpState.finished,
        ),
      ),
    );
    await tester.pump();
    expect(PvpArenaScreen.isMatchActive, isFalse);
    expect(find.text('TRẬN ĐẤU GIAO HỮU 1v1'), findsOneWidget);
    expect(find.text('Xem Hồ Sơ & Kết Bạn Với Đức Võ 🤝'), findsNothing);
    expect(find.text('Mời Đức Võ Tái Đấu ⚔️'), findsOneWidget);
    expect(find.text('Tái Đấu Trận Mới ⚔️'), findsNothing);
  });

  testWidgets(
      'Wager 1v1 match renders unmistakable Diamond Stake UI across popup, arena, and summary',
      (tester) async {
    SharedPreferences.setMockInitialValues({});

    // 1. Incoming challenge popup highlights 20-gem stake
    const wagerInvite = PvpChallengeInvite(
      id: 'ch_wager',
      challengerId: 'u_a',
      challengerName: 'Minh Anh',
      opponentId: 'u_b',
      opponentName: 'Đức Võ',
      gameMode: 'SPEED_VOCAB',
      difficulty: 'HARD',
      wagerGems: 20,
      status: 'PENDING',
      roomCode: 'duel_wager1',
    );

    await tester.pumpWidget(MaterialApp(
      navigatorKey: AppNavigation.navigatorKey,
      home: const Scaffold(body: Center(child: Text('RootScreen'))),
    ));
    final nav = AppNavigation.navigatorKey.currentState!;
    final dlgFuture = ChallengeInviteWatcher.instance.showIncomingDialog(
      nav,
      wagerInvite,
      countdownSeconds: 3,
      onAcceptOverride: () async {},
      onDeclineOverride: (_) async {
        if (nav.canPop()) nav.pop();
      },
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Thách đấu Cược 20 💎'), findsOneWidget);
    expect(find.text('Chấp nhận Cược 20 💎 ⚔️'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await dlgFuture;

    // 2. Arena Waiting Room + Playing + Surrender + Finished for Wager 20 gems
    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          key: ValueKey('matching_wager'),
          customRoomCode: 'duel_wager1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          wagerGems: 20,
          initialDebugState: PvpState.matching,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('PHÒNG CHỜ ĐẤU CƯỢC 💎 20'), findsOneWidget);
    expect(
      find.text('💎 Mức cược: 20 Kim cương • Thắng +20 💎 / Thua -20 💎'),
      findsOneWidget,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          key: ValueKey('playing_wager'),
          customRoomCode: 'duel_wager1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          wagerGems: 20,
          initialDebugState: PvpState.playing,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('💎 ĐẤU CƯỢC: 20 KIM CƯƠNG'), findsOneWidget);

    await tester.tap(find.text('Đầu hàng'));
    await tester.pumpAndSettle();
    expect(
      find.text(
          'Cảnh báo Đấu Cược: Nếu thoát sớm, bạn sẽ bị xử thua và MẤT 20 💎 tiền cược!'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tiếp tục đấu'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          key: ValueKey('finished_wager'),
          customRoomCode: 'duel_wager1',
          customOpponentId: 'u_friend',
          customOpponentName: 'Đức Võ',
          wagerGems: 20,
          initialDebugState: PvpState.finished,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('⚖️ HÒA TRẬN • BẢO TOÀN 20 💎 CƯỢC'), findsOneWidget);
    expect(find.text('Mời Đức Võ Tái Đấu (20 💎) ⚔️'), findsOneWidget);
  });

  test(
      'FriendModel parses live activityStatus and ChallengeInviteWatcher tracks busy state',
      () {
    final inMatch = FriendModel.fromBackendJson({
      'userId': 'u_1',
      'fullName': 'Đức Võ',
      'activityStatus': 'IN_MATCH',
      'status': 'ACCEPTED',
    });
    expect(inMatch.isBusyInMatch, isTrue);
    expect(inMatch.isBusy, isTrue);
    expect(inMatch.isPresenceOnline, isTrue);

    final offline = FriendModel.fromBackendJson({
      'userId': 'u_2',
      'fullName': 'Minh Anh',
      'activityStatus': 'OFFLINE',
      'status': 'ACCEPTED',
    });
    expect(offline.isBusy, isFalse);
    expect(offline.isPresenceOnline, isFalse);

    ChallengeInviteWatcher.instance.setActivityStatus(
      'IN_PRACTICE',
      autoDeclineReason: 'Đang luyện Speaking',
    );
    expect(ChallengeInviteWatcher.instance.isUserBusy, isTrue);
    ChallengeInviteWatcher.instance.setActivityStatus('ONLINE');
    expect(ChallengeInviteWatcher.instance.isUserBusy, isFalse);
  });

  testWidgets(
      'EconomyService.useArenaHint consumes 50/50 hints and PvpArenaScreen exposes ? help & 50/50',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await EconomyService.instance.loadWallet();
    final errBuy = await EconomyService.instance.buyItem(
      const ShopItem(
        id: 'ARENA_HINT_PACK',
        name: 'Gói 3 Gợi Ý Đấu Trường',
        description: 'Loại 2 đáp án sai',
        category: 'UTILITY',
        priceGems: 30,
        consumable: true,
        badgeEmoji: '🔍',
      ),
    );
    expect(errBuy, isNull);
    expect(EconomyService.instance.current.arenaHints, 3);

    await tester.pumpWidget(
      const MaterialApp(
        home: PvpArenaScreen(
          initialDebugState: PvpState.playing,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('50/50 (3)'), findsOneWidget);
    expect(find.byIcon(Icons.help_outline_rounded), findsOneWidget);

    await tester.tap(find.text('50/50 (3)'));
    await tester.pumpAndSettle();
    expect(EconomyService.instance.current.arenaHints, 2);
    expect(find.text('50/50 (2)'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.help_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Thể lệ & Tính điểm Đấu Trường 1v1'), findsOneWidget);
  });

  test('ThemeService persists ThemeMode across light, dark and system choices',
      () async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService.instance.init();
    expect(ThemeService.instance.themeMode, ThemeMode.light);
    expect(ThemeService.labelOf(ThemeMode.system), 'Hệ thống');

    await ThemeService.instance.setThemeMode(ThemeMode.dark);
    expect(ThemeService.instance.themeMode, ThemeMode.dark);
    expect(ThemeService.labelOf(ThemeMode.dark), 'Tối');

    await ThemeService.instance.setThemeMode(ThemeMode.light);
    expect(ThemeService.instance.themeMode, ThemeMode.light);
    expect(ThemeService.labelOf(ThemeMode.light), 'Sáng');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_theme_mode'), 'light');

    await ThemeService.instance.setThemeMode(ThemeMode.system);
  });

  testWidgets(
      'AppTheme light and dark provide AppSemanticColors and ThemePickerSheet switches mode',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService.instance.init();
    await ThemeService.instance.setThemeMode(ThemeMode.light);

    await tester.pumpWidget(
      ValueListenableBuilder<ThemeMode>(
        valueListenable: ThemeService.instance.themeModeNotifier,
        builder: (_, mode, __) => MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: mode,
          home: Builder(
            builder: (ctx) {
              final c = AppColors.of(ctx);
              return Scaffold(
                backgroundColor: c.canvas,
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => ThemePickerSheet.show(ctx),
                      child: const Text('Mở chọn giao diện'),
                    ),
                    const Expanded(child: HomeDashboardSkeleton()),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(HomeDashboardSkeleton), findsOneWidget);

    await tester.tap(find.text('Mở chọn giao diện'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Chủ đề giao diện'), findsOneWidget);

    await tester.tap(find.text('Giao diện Tối'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(ThemeService.instance.themeMode, ThemeMode.dark);
    await ThemeService.instance.setThemeMode(ThemeMode.system);
  });

  test(
      'Expanded Shop catalog provides artwork assets, Rank Shield, Double XP, and Achievement rewards',
      () async {
    SharedPreferences.setMockInitialValues({});
    await AuthService.handleUnauthorized();
    EconomyService.instance.resetInMemory();
    await EconomyService.instance.loadWallet(syncRemote: false);

    // Includes eight complete mascot outfits alongside utilities and titles.
    expect(EconomyWallet.defaultCatalog.length, 19);
    for (final item in EconomyWallet.defaultCatalog) {
      expect(item.resolvedImageAsset, isNotNull);
      expect(item.resolvedImageAsset, startsWith('assets/shop/'));
    }

    // Claim Master streak achievement locally -> grants +80 gems & exclusive title
    final achRes = await EconomyService.instance.claimAchievementReward(
      'STREAK_T4',
      80,
      exclusiveTitleId: 'ACH_TITLE_ETERNAL_FLAME',
    );
    expect(achRes['awardedGems'], 80);
    expect(achRes['unlockedTitle'], 'Người Giữ Lửa Vĩnh Cửu');
    expect(EconomyService.instance.current.gems, 110); // 30 default + 80

    // Equip exclusive achievement title cleanly
    await EconomyService.instance.equipItem('ACH_TITLE_ETERNAL_FLAME');
    expect(EconomyService.instance.current.equippedTitle,
        'Người Giữ Lửa Vĩnh Cửu');

    // Buy Double XP (35 gems) & Rank Shield (45 gems) -> leaves 30 gems, activates boost & 1 rank shield
    final xpItem =
        EconomyWallet.defaultCatalog.firstWhere((e) => e.id == 'DOUBLE_XP_30M');
    final shieldItem =
        EconomyWallet.defaultCatalog.firstWhere((e) => e.id == 'RANK_SHIELD');
    expect(await EconomyService.instance.buyItem(xpItem), isNull);
    expect(await EconomyService.instance.buyItem(shieldItem), isNull);
    expect(EconomyService.instance.current.xpBoostActive, isTrue);
    expect(EconomyService.instance.current.rankShields, 1);
    expect(EconomyService.instance.current.gems, 30);
  });
}
