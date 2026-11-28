import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/features/ai_mentor/models/ai_mentor_models.dart';
import 'package:the_ielts_spells_mobile/features/ai_mentor/services/ai_mentor_service.dart';
import 'package:the_ielts_spells_mobile/features/friends/services/friend_service.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/economy_service.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/data/mini_games_dataset.dart';
import 'package:the_ielts_spells_mobile/features/personalization/models/personalization_models.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/daily_routine_service.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learner_profile_service.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learning_memory_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Placement test evaluates CEFR levels & persists Ignis/Spellie companion profile', () async {
    SharedPreferences.setMockInitialValues({});
    expect(LearnerProfileService.evaluatePlacement([1, 0, 1, 0, 1, 0]), CefrLevel.a1);
    expect(LearnerProfileService.evaluatePlacement([1, 1, 1, 0, 1, 0]), CefrLevel.a2);
    expect(LearnerProfileService.evaluatePlacement([1, 1, 0, 2, 0, 0]), CefrLevel.c1);
    expect(LearnerProfileService.evaluatePlacement([1, 1, 0, 2, 0, 1]), CefrLevel.c2);

    expect(MascotKind.dragon.displayName, 'Ignis');
    expect(MascotKind.dragon.genderLabel, 'Giọng Nam');
    expect(MascotKind.dragon.isMaleVoice, isTrue);
    expect(MascotKind.dragon.accentColor, const Color(0xFF2563EB));
    expect(MascotKind.dragon.voiceDescriptionFor(MascotAccent.us), contains('Giọng Nam'));
    expect(MascotKind.dragon.voiceDescriptionFor(MascotAccent.uk), contains('Giọng Nam'));

    expect(MascotKind.owl.displayName, 'Spellie');
    expect(MascotKind.owl.genderLabel, 'Giọng Nữ');
    expect(MascotKind.owl.isMaleVoice, isFalse);
    expect(MascotKind.owl.accentColor, const Color(0xFFD6336C));
    expect(MascotKind.owl.voiceDescriptionFor(MascotAccent.us), contains('Giọng Nữ'));
    expect(MascotKind.owl.voiceDescriptionFor(MascotAccent.uk), contains('Giọng Nữ'));

    // Verify owl speaking maps gracefully to teacher asset path
    expect(
      MascotAssets.pathFor(MascotKind.owl, MascotPose.speaking),
      'assets/mascots/owl/spellie_owl_teacher.webp',
    );
    expect(
      MascotAssets.pathFor(MascotKind.dragon, MascotPose.speaking),
      'assets/mascots/dragon/spellie_dragon_speaking.webp',
    );

    final service = LearnerProfileService.instance;
    await service.saveProfile(const LearnerProfile(
      mascotKind: MascotKind.dragon,
      accent: MascotAccent.uk,
      cefrLevel: CefrLevel.b2,
      goal: LearningGoal.ielts,
      preferredGame: 'COLLOCATION',
      dailyTargetXp: 150,
      onboardingCompleted: true,
    ));
    final reloaded = await service.loadProfile(syncRemote: false);
    expect(reloaded.cefrLevel, CefrLevel.b2);
    expect(reloaded.mentor.name, 'Ignis');
    expect(reloaded.mentor.ttsLocale, 'en-GB');
    expect(reloaded.preferredGame, 'COLLOCATION');
    expect(reloaded.onboardingCompleted, isTrue);

    service.resetInMemory();
    expect(service.current.onboardingCompleted, isFalse);
  });

  test('DailyRoutineService builds 3 steps and tracks completion', () async {
    SharedPreferences.setMockInitialValues({});
    const profile = LearnerProfile(
      mascotKind: MascotKind.owl,
      accent: MascotAccent.us,
      cefrLevel: CefrLevel.b1,
      preferredGame: 'GRAMMAR',
      favoriteCategories: ['Du lịch & Khám phá'],
      onboardingCompleted: true,
    );

    var steps = await DailyRoutineService.instance.getTodayRoutine(profile);
    expect(steps.length, 3);
    expect(steps[0].title, contains('Grammar Detective'));
    expect(steps[1].subtitle, contains('Du lịch & Khám phá'));
    expect(steps[2].title, contains('Spellie'));
    expect(steps.every((s) => !s.completed), isTrue);

    await DailyRoutineService.instance.markStepCompleted('STORY');
    steps = await DailyRoutineService.instance.getTodayRoutine(profile);
    expect(steps.firstWhere((s) => s.stepKey == 'STORY').completed, isTrue);
  });

  test('LearningMemoryService tracks weak words and graduates after 3 consecutive hits', () async {
    SharedPreferences.setMockInitialValues({});
    final mem = LearningMemoryService.instance;

    await mem.recordMistake(
      word: 'mitigate',
      meaningVi: 'làm giảm nhẹ',
      source: 'SPEED_VOCAB',
      cefr: 'C1',
    );
    var active = await mem.getActiveWeakWords();
    expect(active.length, 1);
    expect(active.first.word, 'mitigate');

    await mem.recordCorrect(word: 'mitigate', source: 'SMART_REVIEW');
    await mem.recordCorrect(word: 'mitigate', source: 'SMART_REVIEW');
    await mem.recordCorrect(word: 'mitigate', source: 'SMART_REVIEW');

    active = await mem.getActiveWeakWords();
    expect(active, isEmpty);

    final stats = await mem.getSkillStats();
    expect(stats.vocabTotal, 4);
    expect(stats.vocabCorrect, 3);
  });

  test('AiMentorService generates proactive context-aware greeting and offline fallback', () async {
    SharedPreferences.setMockInitialValues({});
    await LearnerProfileService.instance.saveProfile(const LearnerProfile(
      mascotKind: MascotKind.dragon,
      accent: MascotAccent.us,
      cefrLevel: CefrLevel.b1,
      goal: LearningGoal.communication,
      onboardingCompleted: true,
    ));
    await LearningMemoryService.instance.recordMistake(
      word: 'resilient',
      meaningVi: 'kiên cường',
      source: 'SPEED_VOCAB',
      cefr: 'B2',
    );
    await LearningMemoryService.instance.recordMistake(
      word: 'take advantage',
      meaningVi: 'tận dụng',
      source: 'COLLOCATION',
      cefr: 'B1',
    );
    await LearningMemoryService.instance.recordMistake(
      word: 'fluctuate',
      meaningVi: 'dao động',
      source: 'SPEED_VOCAB',
      cefr: 'B2',
    );

    final greeting = await AiMentorService.instance.buildProactiveGreeting(
      mode: MentorMode.recommend,
    );
    expect(greeting.enText, contains('Ignis'));
    expect(greeting.actionCard?.actionType, 'SMART_REVIEW');

    final grammarReply = await AiMentorService.instance.sendMessage(
      mode: MentorMode.grammar,
      userMessage: '"since" và "for" khác nhau thế nào?',
      history: const [],
    );
    expect(grammarReply.microQuest, isNotNull);
    expect(grammarReply.viText, isNotEmpty);
  });

  test('EconomyService rewards Gems for routine steps & allows purchasing Freeze Shield/Skins', () async {
    SharedPreferences.setMockInitialValues({});
    EconomyService.instance.resetInMemory();
    final wallet = await EconomyService.instance.loadWallet(syncRemote: false);
    expect(wallet.gems, 30);

    final stepAward = await EconomyService.instance.claimRoutineReward('GAME');
    expect(stepAward, 10);
    expect(EconomyService.instance.current.gems, 40);

    final shield = EconomyWallet.defaultCatalog.firstWhere((e) => e.id == 'FREEZE_SHIELD');
    final errTooPoor = await EconomyService.instance.buyItem(shield);
    expect(errTooPoor, isNotNull);

    final chestAward = await EconomyService.instance.claimRoutineReward('CHEST');
    expect(chestAward, 25);
    expect(EconomyService.instance.current.gems, 65);

    final buyOk = await EconomyService.instance.buyItem(shield);
    expect(buyOk, isNull);
    expect(EconomyService.instance.current.gems, 15);
    expect(EconomyService.instance.current.freezeShields, 1);
  });

  test('FriendService pins active AI Companion as permanent non-removable friend', () async {
    SharedPreferences.setMockInitialValues({});
    await LearnerProfileService.instance.saveProfile(const LearnerProfile(
      mascotKind: MascotKind.dragon,
      accent: MascotAccent.uk,
      onboardingCompleted: true,
    ));

    final friends = await FriendService.getFriends();
    expect(friends.length, 1);
    expect(friends.first.isAiCompanion, isTrue);
    expect(friends.first.fullName, contains('Ignis'));

    final removed = await FriendService.removeFriend(friends.first.id);
    expect(removed, isFalse);
  });

  test('AiMentorService builds distinct conversational greetings for each mode without forcing stories', () async {
    SharedPreferences.setMockInitialValues({});
    await LearnerProfileService.instance.saveProfile(const LearnerProfile(
      mascotKind: MascotKind.owl,
      accent: MascotAccent.us,
      cefrLevel: CefrLevel.b2,
      onboardingCompleted: true,
    ));

    final service = AiMentorService.instance;
    final rec = await service.buildProactiveGreeting(mode: MentorMode.recommend);
    final sh = await service.buildProactiveGreeting(mode: MentorMode.shadowing);
    final rp = await service.buildProactiveGreeting(mode: MentorMode.roleplay);
    final vb = await service.buildProactiveGreeting(mode: MentorMode.vocab);
    final gr = await service.buildProactiveGreeting(mode: MentorMode.grammar);

    final openings = {rec.enText, sh.enText, rp.enText, vb.enText, gr.enText};
    expect(openings.length, 5);
    expect(sh.isShadowingCard, isTrue);
    expect(sh.actionCard?.actionType, isNot('OPEN_STORY'));
    expect(rp.actionCard, isNull);
    expect(vb.vocabTips, isNotEmpty);
    expect(gr.microQuest, isNotNull);
  });
}
