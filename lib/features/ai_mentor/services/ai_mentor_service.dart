import '../../../core/network/api_client.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../bilingual_stories/models/bilingual_story_models.dart';
import '../../dictionary/data/hybrid_dictionary_repository.dart';
import '../../dictionary/models/dictionary_models.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../models/ai_mentor_models.dart';

class AiMentorService {
  AiMentorService._();
  static final AiMentorService instance = AiMentorService._();

  Future<MentorChatMessage> buildProactiveGreeting({
    required MentorMode mode,
    BilingualStory? storyContext,
  }) async {
    final profile = await LearnerProfileService.instance.loadProfile();
    final mentor = profile.mentor;
    final weakWords = await LearningMemoryService.instance.getActiveWeakWords(limit: 8);
    final skillStats = await LearningMemoryService.instance.getSkillStats();
    final stories = await BilingualStoryRepository.instance.loadStories();
    final completedIds = await BilingualStoryRepository.instance.getCompletedIds();

    if (storyContext != null) {
      final firstHighlight = storyContext.highlights.isNotEmpty ? storyContext.highlights.first : null;
      final modelSentence = storyContext.sentences.isNotEmpty
          ? storyContext.sentences.first.en
          : storyContext.titleEn;
      return MentorChatMessage(
        id: 'greet_story_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "I noticed you're reading \"${storyContext.titleEn}\" (${storyContext.cefr}). Let's turn it into active speaking! Want to shadow a sentence or role-play a character?",
        viText:
            "${mentor.name} thấy bạn đang đọc truyện \"${storyContext.titleVi.isNotEmpty ? storyContext.titleVi : storyContext.titleEn}\" (${storyContext.cefr}). Hãy biến bài đọc thành phản xạ nói: thử đọc nhại (Shadowing) hoặc nhập vai nhân vật ngay nhé!",
        chips: [
          'Shadowing câu hay trong truyện này',
          'Nhập vai nhân vật trong truyện',
          if (firstHighlight != null) 'Đặt câu với "${firstHighlight.word}"',
        ],
        vocabTips: firstHighlight != null
            ? [
                MentorVocabTip(
                  word: firstHighlight.word,
                  pos: firstHighlight.pos,
                  meaningVi: firstHighlight.meaningVi,
                  cefr: firstHighlight.cefr,
                ),
              ]
            : const [],
        isShadowingCard: true,
        shadowingModelSentence: modelSentence,
      );
    }

    if (mode == MentorMode.pvpWarmup) {
      final preview = weakWords.take(3).map((w) => w.word).join(', ');
      return MentorChatMessage(
        id: 'greet_pvp_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: weakWords.isNotEmpty
            ? "Before entering the ${profile.cefrLevel.code} Arena, let's warm up on ${weakWords.length} tricky words ($preview) and sharpen your ${skillStats.weakestSkillLabelVi}!"
            : "Ready for the ${profile.cefrLevel.code} Arena? Let's run a 60-second warm-up check so you enter at peak sharpness!",
        viText: weakWords.isNotEmpty
            ? "Trước khi vào Đấu trường 1v1 cấp ${profile.cefrLevel.code}, ${mentor.name} gợi ý khởi động nhanh với ${weakWords.length} từ bạn hay nhầm ($preview) nhé!"
            : "Sẵn sàng vào Đấu trường 1v1 cấp ${profile.cefrLevel.code} chưa? Làm nóng 60 giây trước khi so tài nào!",
        chips: mode.defaultChips,
        actionCard: weakWords.isNotEmpty
            ? MentorActionCard(
                actionType: 'SMART_REVIEW',
                title: 'Ôn ${weakWords.length} Từ Hay Nhầm (60s)',
                subtitle: 'Củng cố đúng các từ vừa sai trước khi thi đấu',
                targetCefr: profile.cefrLevel.code,
              )
            : MentorActionCard(
                actionType: 'COLLOCATION',
                title: 'Khởi động Cụm từ ${profile.cefrLevel.code}',
                subtitle: 'Ghép nhanh cụm từ tự nhiên trong 30 giây',
                targetCefr: profile.cefrLevel.code,
              ),
      );
    }

    if (mode == MentorMode.shadowing) {
      final sampleSentence = _shadowingSentenceForCefr(profile.cefrLevel.code, 0);
      return MentorChatMessage(
        id: 'greet_shadow_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: "Let's tune your ${mentor.accentLabel} rhythm! Listen closely and repeat after me: \"$sampleSentence\"",
        viText:
            "Cùng luyện ngữ điệu ${mentor.accentLabel} nhé! Nghe kỹ câu mẫu chuẩn trình độ ${profile.cefrLevel.code} rồi nhấn biểu tượng Micro ngay dưới khung chat để đọc lại.",
        chips: mode.defaultChips,
        isShadowingCard: true,
        shadowingModelSentence: sampleSentence,
      );
    }

    if (mode == MentorMode.roleplay) {
      final city = profile.accent == MascotAccent.uk ? 'London' : 'Seattle';
      return MentorChatMessage(
        id: 'greet_roleplay_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "Welcome to our coffee chat in $city! I'm ${mentor.name} — imagine I'm your barista today. What would you like to order, and how's your morning going?",
        viText:
            "Nhập vai ngay nhé! Tưởng tượng bạn đang gọi đồ uống tại một quán cà phê ở $city. Hãy trả lời bằng 1–2 câu tiếng Anh (gõ hoặc nhấn Micro bên dưới)!",
        chips: mode.defaultChips,
      );
    }

    if (mode == MentorMode.vocab) {
      final spotlight = _vocabSpotlightForCefr(profile.cefrLevel.code);
      return MentorChatMessage(
        id: 'greet_vocab_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "Word of the moment for ${profile.cefrLevel.code}: \"${spotlight.word}\" (${spotlight.pos}) — \"${spotlight.exampleEn}\". Try typing any word below to explore nuances or synonyms!",
        viText:
            "Từ vựng đáng nhớ hôm nay ở mức ${profile.cefrLevel.code}: \"${spotlight.word}\" (${spotlight.meaningVi}). Bạn cũng có thể gõ bất kỳ từ nào để ${mentor.name} giải thích sắc thái & đặt câu cùng nhé!",
        chips: mode.defaultChips,
        vocabTips: [
          MentorVocabTip(
            word: spotlight.word,
            pos: spotlight.pos,
            meaningVi: spotlight.meaningVi,
            cefr: profile.cefrLevel.code,
          ),
        ],
        microQuest: spotlight.quest,
      );
    }

    if (mode == MentorMode.grammar) {
      final trap = _grammarSpotlightForCefr(profile.cefrLevel.code);
      return MentorChatMessage(
        id: 'greet_grammar_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: trap.enText,
        viText: trap.viText,
        chips: mode.defaultChips,
        microQuest: trap.quest,
      );
    }

    // MentorMode.recommend: tailored study suggestion without forcing unrelated screens
    final adaptive = await ApiClient.getAdaptiveRecommendation();
    final unreadStory = _pickBestUnreadStory(stories, completedIds, profile);
    final weakCount = weakWords.length;
    if (weakCount >= 3) {
      final topWeak = weakWords.take(3).map((e) => e.word).join(', ');
      return MentorChatMessage(
        id: 'greet_ctx_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "Hey! I'm ${mentor.name}. You currently have $weakCount words to strengthen ($topWeak) and your priority skill today is ${skillStats.weakestSkillCode}. Want a quick 3-minute session?",
        viText:
            "Chào bạn! Mình là ${mentor.name}. Hôm nay bạn có $weakCount từ dễ quên ($topWeak) và kỹ năng nên ưu tiên là ${skillStats.weakestSkillLabelVi}. Mình cùng ôn nhanh 3 phút nhé?",
        chips: mode.defaultChips,
        actionCard: MentorActionCard(
          actionType: 'SMART_REVIEW',
          title: 'Ôn $weakCount Từ Hay Nhầm',
          subtitle: 'Đúng 3 lần liên tiếp để ghi nhớ vững vàng',
          targetCefr: profile.cefrLevel.code,
        ),
      );
    }

    if (adaptive != null && (adaptive['title']?.toString().isNotEmpty ?? false)) {
      return MentorChatMessage(
        id: 'greet_adaptive_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "Hi there! Based on your ${profile.cefrLevel.code} level and ${profile.goal.shortLabel} goal, here's a high-impact activity to tackle right now.",
        viText:
            "Chào bạn! Dựa trên trình độ ${profile.cefrLevel.code} và mục tiêu ${profile.goal.shortLabel}, đây là gợi ý tối ưu cho bạn lúc này: ${adaptive['reason'] ?? adaptive['title']}.",
        chips: mode.defaultChips,
        actionCard: MentorActionCard(
          actionType: unreadStory != null ? 'OPEN_STORY' : 'SPEED_VOCAB',
          title: unreadStory != null ? 'Đọc truyện: ${unreadStory.titleEn}' : adaptive['title'].toString(),
          subtitle: unreadStory != null
              ? '${unreadStory.cefr} • ${unreadStory.titleVi} (~${unreadStory.readingMinutes} phút)'
              : (adaptive['reason'] ?? 'Hoạt động đề xuất cho trình độ ${profile.cefrLevel.code}').toString(),
          targetCefr: profile.cefrLevel.code,
          storyId: unreadStory?.id,
        ),
      );
    }

    return MentorChatMessage(
      id: 'greet_default_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      enText:
          "Hey there! I'm ${mentor.name} (${mentor.accentLabel}). How many minutes do you have today — 5 or 10? Pick a focus below or tell me what you'd like to practice!",
      viText:
          "Chào bạn! Mình là ${mentor.name} (${mentor.accentLabel}). Hôm nay bạn có 5 hay 10 phút? Chọn nhanh một gợi ý bên dưới hoặc nhắn điều bạn muốn luyện hôm nay nhé!",
      chips: mode.defaultChips,
      actionCard: unreadStory != null
          ? MentorActionCard(
              actionType: 'OPEN_STORY',
              title: 'Gợi ý đọc: ${unreadStory.titleEn}',
              subtitle: '${unreadStory.cefr} • ${unreadStory.titleVi} (~${unreadStory.readingMinutes} phút)',
              targetCefr: unreadStory.cefr,
              storyId: unreadStory.id,
            )
          : MentorActionCard(
              actionType: 'SPEED_VOCAB',
              title: 'Luyện phản xạ ${profile.cefrLevel.code}',
              subtitle: '15 giây mỗi câu theo đúng trình độ của bạn',
              targetCefr: profile.cefrLevel.code,
            ),
    );
  }

  Future<MentorChatMessage> sendMessage({
    required MentorMode mode,
    required String userMessage,
    required List<MentorChatMessage> history,
    BilingualStory? storyContext,
  }) async {
    final profile = LearnerProfileService.instance.current;
    final weakWords = await LearningMemoryService.instance.getActiveWeakWords(limit: 8);
    final recentTurns = history
        .where((m) => m.enText.trim().isNotEmpty)
        .toList()
        .reversed
        .take(6)
        .toList()
        .reversed
        .map((m) => {'role': m.isUser ? 'user' : 'assistant', 'text': m.enText})
        .toList();

    final remote = await ApiClient.chatWithAiMentor(
      mentorId: profile.mentorId,
      accent: profile.accent.wireValue,
      mode: mode.wireValue,
      cefrLevel: profile.cefrLevel.code,
      learningGoal: profile.goal.wireValue,
      userMessage: userMessage,
      weakWords: weakWords.map((w) => w.word).toList(),
      storyTitle: storyContext?.titleEn,
      storySummary: storyContext?.summaryEn,
      history: recentTurns,
    );

    if (remote != null && (remote['enReply']?.toString().isNotEmpty ?? false)) {
      final chips = List<String>.from(
        (remote['suggestedChips'] as List? ?? const []).map((e) => e.toString()),
      );
      final vocab = (remote['extractedVocab'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => MentorVocabTip.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      final quest = remote['microQuest'] is Map
          ? MentorMicroQuest.fromJson(Map<String, dynamic>.from(remote['microQuest'] as Map))
          : null;
      final card = remote['actionCard'] is Map
          ? MentorActionCard.fromJson(Map<String, dynamic>.from(remote['actionCard'] as Map))
          : null;
      final enText = remote['enReply'].toString();
      return MentorChatMessage(
        id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: enText,
        viText: (remote['viReply'] ?? '').toString(),
        chips: chips.isNotEmpty ? chips : mode.defaultChips,
        vocabTips: vocab,
        microQuest: quest,
        actionCard: card,
        isShadowingCard: mode == MentorMode.shadowing,
        shadowingModelSentence: mode == MentorMode.shadowing ? enText : null,
      );
    }

    return _buildSmartLocalReply(
      mode: mode,
      userMessage: userMessage,
      profile: profile,
      weakWords: weakWords,
      storyContext: storyContext,
    );
  }

  Future<MentorChatMessage> _buildSmartLocalReply({
    required MentorMode mode,
    required String userMessage,
    required LearnerProfile profile,
    required List<WeakWordEntry> weakWords,
    BilingualStory? storyContext,
  }) async {
    final lower = userMessage.toLowerCase();
    final cefr = profile.cefrLevel.code;
    final stories = await BilingualStoryRepository.instance.loadStories();
    final completed = await BilingualStoryRepository.instance.getCompletedIds();

    // 1. Vocabulary lookup fallback using HybridDictionaryRepository
    if (mode == MentorMode.vocab || (!lower.contains(' ') && RegExp(r'^[a-zA-Z\-]+$').hasMatch(userMessage.trim()))) {
      final cleanWord = userMessage.trim();
      final hit = await HybridDictionaryRepository.instance.lookup(
        cleanWord,
        direction: DictionaryDirection.auto,
      );
      if (hit != null) {
        final fallbackMeaning = hit.meanings.isNotEmpty && hit.meanings.first.items.isNotEmpty
            ? hit.meanings.first.items.first.meaning
            : '';
        final meaning = (hit.summary != null && hit.summary!.trim().isNotEmpty)
            ? hit.summary!.trim()
            : fallbackMeaning;
        return MentorChatMessage(
          id: 'local_v_${DateTime.now().millisecondsSinceEpoch}',
          isUser: false,
          enText:
              "\"${hit.headword}\" (${hit.partOfSpeech ?? 'vocab'}, ${hit.cefrLevel ?? cefr}): $meaning. Try using it in a sentence today!",
          viText:
              "Từ \"${hit.headword}\" ${hit.ipa ?? ''} mang nghĩa: $meaning. Bấm nút Lưu bên dưới để thêm ngay vào Sổ từ vựng nhé!",
          chips: ['Cho ví dụ câu Band 7.0', 'Từ đồng nghĩa với ${hit.headword}', 'Ôn từ yếu của tôi'],
          vocabTips: [
            MentorVocabTip(
              word: hit.headword,
              pos: hit.partOfSpeech ?? 'vocab',
              meaningVi: meaning,
              cefr: hit.cefrLevel ?? cefr,
            ),
          ],
          microQuest: meaning.isNotEmpty
              ? MentorMicroQuest(
                  question: 'Nghĩa chính xác của "${hit.headword}" là gì?',
                  options: [meaning, 'sự trì hoãn công việc', 'từ bỏ kế hoạch'],
                  correctIndex: 0,
                  explanationVi: '"${hit.headword}" có nghĩa là "$meaning".',
                )
              : null,
        );
      }
    }

    // 2. Shadowing mode
    if (mode == MentorMode.shadowing || lower.contains('shadow')) {
      final variantIdx = lower.contains('khách hàng') || lower.contains('công việc')
          ? 2
          : (lower.contains('ielts') || lower.contains('7.5') ? 1 : 0);
      final sentence = (storyContext != null && storyContext.sentences.isNotEmpty && variantIdx == 0)
          ? storyContext.sentences.first.en
          : _shadowingSentenceForCefr(cefr, variantIdx);
      return MentorChatMessage(
        id: 'local_sh_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: sentence,
        viText:
            'Nghe câu mẫu trên rồi nhấn biểu tượng Micro ngay ô nhập tin nhắn để nói lại — mình sẽ kiểm tra độ khớp từ cho bạn ngay tại đây!',
        chips: ['Câu Shadowing giao tiếp hàng ngày', 'Shadowing IELTS Speaking Band 7.5', 'Đổi sang chủ đề công việc'],
        isShadowingCard: true,
        shadowingModelSentence: sentence,
      );
    }

    // 3. Grammar mode
    if (mode == MentorMode.grammar || lower.contains('since') || lower.contains('went') || lower.contains('ngữ pháp')) {
      final isSinceFor = lower.contains('since') || lower.contains('for');
      return MentorChatMessage(
        id: 'local_gr_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: isSinceFor
            ? 'Use "since" with a specific starting point (since 2022, since Monday), and "for" with a duration of time (for 3 years, for two hours).'
            : 'Avoid pairing Present Perfect ("have + V3") with finished past time words like "last year" or "yesterday" — use Past Simple instead.',
        viText: isSinceFor
            ? 'Mẹo nhớ cực nhanh: "since" + MỐC thời gian (since 2022), còn "for" + KHOẢNG thời gian (for 3 years).'
            : 'Lỗi kinh điển cần tránh: khi câu có mốc quá khứ đã kết thúc (last year, yesterday), hãy chia Quá khứ đơn (went) thay vì Hiện tại hoàn thành (have went).',
        chips: ['Thử thêm 1 câu bẫy', 'Săn lỗi sai Grammar Detective', 'Phân biệt affect vs effect'],
        microQuest: MentorMicroQuest(
          question: isSinceFor
              ? 'Điền từ đúng: I have lived in Hanoi ___ five years.'
              : 'Chọn câu đúng ngữ pháp:',
          options: isSinceFor
              ? const ['for', 'since', 'during']
              : const ['She visited Da Nang last summer.', 'She has visited Da Nang last summer.', 'She visit Da Nang last summer.'],
          correctIndex: 0,
          explanationVi: isSinceFor
              ? '"five years" là khoảng thời gian → dùng "for".'
              : '"last summer" là mốc quá khứ đã xong → chia Quá khứ đơn "visited".',
        ),
        actionCard: MentorActionCard(
          actionType: 'GRAMMAR',
          title: 'Chơi Grammar Detective ($cefr)',
          subtitle: 'Săn lỗi sai ngữ pháp 10 giây/câu',
          targetCefr: cefr,
        ),
      );
    }

    // 4. Roleplay / Story coaching
    if (mode == MentorMode.roleplay || lower.contains('nhập vai') || lower.contains('phỏng vấn') || lower.contains('nhà hàng') || lower.contains('du lịch') || lower.contains('sân bay')) {
      final String prompt;
      final String viHint;
      if (storyContext != null) {
        prompt = "Imagine you are a character in \"${storyContext.titleEn}\". What would you do differently, and why?";
        viHint = 'Hãy nhập vai nhân vật trong truyện "${storyContext.titleVi}" và trả lời bằng 2–3 câu tiếng Anh phía dưới nhé!';
      } else if (lower.contains('nhà hàng') || lower.contains('gọi món')) {
        prompt = "Good evening! Welcome to The Terrace Bistro. Have you booked a table, or would you like to see today's specials first?";
        viHint = 'Nhập vai thực khách tại nhà hàng! Hãy trả lời bạn nhân viên bằng 1–2 câu tiếng Anh nhé.';
      } else if (lower.contains('du lịch') || lower.contains('sân bay') || lower.contains('khách sạn')) {
        prompt = "Hello! May I see your passport and booking reference please? Are you checking any luggage for today's flight?";
        viHint = 'Nhập vai làm thủ tục tại sân bay! Thử đáp lại tiếp viên bằng tiếng Anh ngay bên dưới.';
      } else {
        prompt = "Nice to meet you! Thanks for coming in for today's interview. Could you walk me through a recent project or challenge you handled?";
        viHint = 'Nhập vai phỏng vấn xin việc ngay! Gõ hoặc nhấn Micro để trả lời câu hỏi trên trong 2–3 câu nhé.';
      }
      return MentorChatMessage(
        id: 'local_rp_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: prompt,
        viText: viHint,
        chips: ['Gợi ý cách trả lời tự nhiên', 'Đổi sang tình huống nhà hàng', 'Đổi sang tình huống sân bay'],
      );
    }

    // 5. Smart recommendation ("5 phút học gì" / "truyện phù hợp" / default)
    final unread = _pickBestUnreadStory(stories, completed, profile);
    final skillStats = await LearningMemoryService.instance.getSkillStats();
    final needsReview = weakWords.length >= 3 && (lower.contains('yếu') || lower.contains('sai') || lower.contains('5 phút'));

    if (needsReview) {
      return MentorChatMessage(
        id: 'local_rec_w_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText:
            "With 5 minutes right now, the smartest move is clearing your ${weakWords.length} weak words (${weakWords.take(3).map((e) => e.word).join(', ')}) so they stick long-term!",
        viText:
            'Với 5 phút rảnh lúc này, tối ưu nhất là xử lý ${weakWords.length} từ bạn vừa sai/lưu gần đây trước khi quên nhé!',
        chips: ['Mở truyện song ngữ $cefr', 'Luyện ${skillStats.weakestSkillLabelVi}', 'Cho câu Shadowing'],
        actionCard: MentorActionCard(
          actionType: 'SMART_REVIEW',
          title: 'Ôn ${weakWords.length} Từ Yếu ngay',
          subtitle: 'Mất ~2 phút để củng cố trí nhớ dài hạn',
          targetCefr: cefr,
        ),
      );
    }

    return MentorChatMessage(
      id: 'local_rec_s_${DateTime.now().millisecondsSinceEpoch}',
      isUser: false,
      enText: unread != null
          ? "Here is your tailored $cefr pick: read \"${unread.titleEn}\" (~${unread.readingMinutes} min), tap any unfamiliar word to save it, then test your speed in Collocation Hunter!"
          : "Let's focus on ${skillStats.weakestSkillCode} at level $cefr to keep your daily streak sharp!",
      viText: unread != null
          ? 'Lộ trình gọn cho trình độ $cefr ngay lúc này: đọc truyện "${unread.titleVi.isNotEmpty ? unread.titleVi : unread.titleEn}" (~${unread.readingMinutes} phút), chạm từ mới để lưu Sổ từ rồi làm 1 ván phản xạ!'
          : 'Mình đề xuất luyện ${skillStats.weakestSkillLabelVi} ở mức $cefr để giữ nhịp streak hôm nay!',
      chips: ['Ôn lại từ hay sai', 'Luyện Collocation $cefr', 'Kiểm tra ngữ pháp nhanh'],
      actionCard: unread != null
          ? MentorActionCard(
              actionType: 'OPEN_STORY',
              title: 'Đọc ngay: ${unread.titleEn}',
              subtitle: '${unread.cefr} • ${unread.category} • ~${unread.readingMinutes} phút',
              targetCefr: unread.cefr,
              storyId: unread.id,
            )
          : MentorActionCard(
              actionType: skillStats.weakestSkillCode == 'COLLOCATION'
                  ? 'COLLOCATION'
                  : (skillStats.weakestSkillCode == 'GRAMMAR' ? 'GRAMMAR' : 'SPEED_VOCAB'),
              title: 'Luyện ${skillStats.weakestSkillLabelVi} ($cefr)',
              subtitle: 'Cải thiện đúng kỹ năng đang thấp nhất của bạn',
              targetCefr: cefr,
            ),
    );
  }

  BilingualStory? _pickBestUnreadStory(
    List<BilingualStory> stories,
    Set<String> completedIds,
    LearnerProfile profile,
  ) {
    final targetCefr = profile.cefrLevel.code;
    final favs = profile.favoriteCategories.toSet();
    final unread = stories.where((s) => !completedIds.contains(s.id)).toList();
    final sameCefrFav = unread.where((s) => s.cefr == targetCefr && favs.contains(s.category)).toList();
    if (sameCefrFav.isNotEmpty) return sameCefrFav.first;
    final sameCefr = unread.where((s) => s.cefr == targetCefr).toList();
    if (sameCefr.isNotEmpty) return sameCefr.first;
    return unread.isNotEmpty ? unread.first : (stories.isNotEmpty ? stories.first : null);
  }

  static String _shadowingSentenceForCefr(String cefr, int variant) {
    if (cefr == 'A1' || cefr == 'A2') {
      const bank = [
        'Excuse me, could you repeat that a bit more slowly? I want to catch every word.',
        'I usually start my morning with a cup of coffee and ten minutes of English reading.',
        'Would you mind sending me the meeting notes right after we finish our call?',
      ];
      return bank[variant % bank.length];
    }
    const bank = [
      'Even when schedules get hectic, setting aside ten focused minutes builds remarkable fluency.',
      'Striking a balance between urban development and green spaces remains crucial for sustainable cities.',
      'Before finalizing the proposal, let us double-check whether the timeline aligns with every stakeholder.',
    ];
    return bank[variant % bank.length];
  }

  static ({
    String word,
    String pos,
    String meaningVi,
    String exampleEn,
    MentorMicroQuest quest,
  }) _vocabSpotlightForCefr(String cefr) {
    if (cefr == 'A1' || cefr == 'A2') {
      return (
        word: 'convenient',
        pos: 'adjective',
        meaningVi: 'tiện lợi, thuận tiện',
        exampleEn: 'Taking the metro is very convenient during rush hour.',
        quest: MentorMicroQuest(
          question: 'Chọn cách dùng đúng của "convenient":',
          options: const [
            'This app is very convenient for daily practice.',
            'I am very convenient with this app.',
            'It happened very convenient yesterday.',
          ],
          correctIndex: 0,
          explanationVi: 'Thường dùng "something is convenient" (vật/việc thuận tiện), không dùng "I am convenient".',
        ),
      );
    }
    return (
      word: 'mitigate',
      pos: 'verb',
      meaningVi: 'giảm nhẹ, làm dịu bớt tác động',
      exampleEn: 'Expanding public transit helps mitigate severe traffic congestion.',
      quest: MentorMicroQuest(
        question: 'Từ nào đồng nghĩa gần nhất với "mitigate"?',
        options: const ['alleviate', 'worsen', 'neglect'],
        correctIndex: 0,
        explanationVi: '"Alleviate" = làm giảm bớt mức độ nghiêm trọng (trái nghĩa là worsen).',
      ),
    );
  }

  static ({String enText, String viText, MentorMicroQuest quest}) _grammarSpotlightForCefr(String cefr) {
    if (cefr == 'A1' || cefr == 'A2') {
      return (
        enText: 'Quick tip: Use "did + V1" in Past Simple questions — say "Did you go?" instead of "Did you went?". Paste any sentence below and I will polish it!',
        viText: 'Mẹo ngữ pháp dễ nhầm ở trình độ $cefr: sau trợ động từ "Did", động từ luôn để nguyên mẫu ("Did you go?"). Bạn cũng có thể gõ 1 câu bất kỳ để mình sửa giúp!',
        quest: MentorMicroQuest(
          question: 'Chọn câu hỏi Quá khứ đơn đúng:',
          options: const ['Did you enjoy the movie?', 'Did you enjoyed the movie?', 'Were you enjoy the movie?'],
          correctIndex: 0,
          explanationVi: 'Sau "Did" động từ trở về nguyên mẫu "enjoy".',
        ),
      );
    }
    return (
      enText: 'Band 7.0+ polish tip: Pair "Despite" directly with a noun/V-ing ("Despite the rain"), never "Despite of"! Drop any English sentence below for instant feedback.',
      viText: 'Mẹo tránh lỗi mất điểm ở trình độ $cefr: sau "Despite" tuyệt đối KHÔNG thêm "of" ("Despite the rain" hoặc "In spite of the rain"). Thử gõ một câu bất kỳ bên dưới để mình sửa giúp nhé!',
      quest: MentorMicroQuest(
        question: 'Chọn cấu trúc đúng:',
        options: const [
          'Despite working late, she met the deadline.',
          'Despite of working late, she met the deadline.',
          'Despite she worked late, she met the deadline.',
        ],
        correctIndex: 0,
        explanationVi: '"Despite" đi trực tiếp với V-ing hoặc cụm danh từ (không có "of", không đi trực tiếp mệnh đề S+V).',
      ),
    );
  }
}
