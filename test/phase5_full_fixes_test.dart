import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/network/api_client.dart';
import 'package:the_ielts_spells_mobile/core/network/offline_cache_manager.dart';
import 'package:the_ielts_spells_mobile/core/services/session_scope.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/models/bilingual_story_models.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/presentation/story_reader_screen.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/data/mini_games_dataset.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_rank_service.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_realtime_coordinator.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learning_memory_service.dart';
import 'package:the_ielts_spells_mobile/features/profile/services/user_profile_service.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/models/speaking_models.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/presentation/ai_feedback_sheet.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/presentation/quick_speaking_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SessionScope isolates local caches across user accounts without cross-bleed', () async {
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
    await PvpRankService.processMatchResult(
      isVictory: true,
      isRealPlayer: true,
      isSurrender: false,
      isPracticeBot: false,
      myScore: 90,
      maxCombo: 4,
    );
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

  test('PvpRealtimeCoordinator syncs host, question set, score updates and surrender', () {
    expect(PvpRealtimeCoordinator.isMatchHost('user_a', 'user_b'), isTrue);
    expect(PvpRealtimeCoordinator.isMatchHost('user_b', 'user_a'), isFalse);

    final setA = PvpRealtimeCoordinator.resolveQuestionSet(GameDifficulty.medium, setId: 'medium_set_02');
    final setB = PvpRealtimeCoordinator.resolveQuestionSet(GameDifficulty.medium, setId: 'medium_set_02');
    expect(setA.setId, setB.setId);
    expect(setA.questions.first.word, setB.questions.first.word);

    // Ignore self-broadcast echoes; accept opponent updates
    expect(
      PvpRealtimeCoordinator.parseScoreUpdate({'fromId': 'me', 'score': 50, 'combo': 2}, 'me'),
      isNull,
    );
    final opp = PvpRealtimeCoordinator.parseScoreUpdate({'fromId': 'peer', 'score': 65, 'combo': 3}, 'me');
    expect(opp, isNotNull);
    expect(opp!.score, 65);
    expect(opp.combo, 3);

    expect(PvpRealtimeCoordinator.isOpponentSurrender({'fromId': 'me'}, 'me'), isFalse);
    expect(PvpRealtimeCoordinator.isOpponentSurrender({'fromId': 'peer'}, 'me'), isTrue);
  });

  test('ApiClient.evaluateQuickSpeaking rejects missing audio and text without fake data', () async {
    await expectLater(
      ApiClient.evaluateQuickSpeaking(
        questionPrompt: 'Tell me about your hometown',
        audioPath: '',
        durationSeconds: 10,
      ),
      throwsA(isA<Exception>()),
    );
  });

  testWidgets('QuickSpeakingScreen never fabricates fake feedback when server is unreachable', (tester) async {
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
    expect(find.textContaining('In my view, regular speaking practice'), findsNothing);
    expect(find.text('consistent'), findsNothing);
  });

  testWidgets('AiFeedbackSheet renders real evaluation & playback button cleanly', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    final feedback = SpeakingAiFeedback(
      pronunciationScore: 7.0,
      fluencyScore: 6.5,
      overallScore: 7.0,
      transcript: 'I live in Da Nang and I enjoy walking by the beach.',
      mispronouncedWords: [
        MispronouncedWord(word: 'beach', ipa: '/biːtʃ/', tip: 'Kéo dài nguyên âm /iː/.'),
      ],
      fillerWordsCount: 0,
      shortFeedbackVi: 'Bạn nói tự nhiên và đúng trọng tâm.',
      upgradedSampleBand75: 'I reside in Da Nang, a coastal city where I enjoy evening strolls.',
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

  testWidgets('StoryReaderScreen focuses active sentence on auto-read and offers navigation on completion', (tester) async {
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
}
