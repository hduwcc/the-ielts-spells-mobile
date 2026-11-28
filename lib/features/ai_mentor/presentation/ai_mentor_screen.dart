import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../bilingual_stories/models/bilingual_story_models.dart';
import '../../bilingual_stories/presentation/story_library_screen.dart';
import '../../bilingual_stories/presentation/story_reader_screen.dart';
import '../../dictionary/data/hybrid_dictionary_repository.dart';
import '../../dictionary/models/dictionary_models.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/collocation_hunter_screen.dart';
import '../../mini_games/presentation/grammar_detective_screen.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../mini_games/presentation/speed_vocab_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../models/ai_mentor_models.dart';
import '../services/ai_mentor_service.dart';
import '../services/in_chat_speech_stub.dart'
    if (dart.library.js_interop) '../services/in_chat_speech_web.dart';

class AiMentorScreen extends StatefulWidget {
  final MentorMode initialMode;
  final BilingualStory? storyContext;

  const AiMentorScreen({
    super.key,
    this.initialMode = MentorMode.recommend,
    this.storyContext,
  });

  @override
  State<AiMentorScreen> createState() => _AiMentorScreenState();
}

class _AiMentorScreenState extends State<AiMentorScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late MentorMode _activeMode;
  bool _showVietnamese = true;
  bool _autoVoice = true;
  String? _speakingMessageId;
  bool _isSending = false;
  bool _isInitializing = true;
  final List<MentorChatMessage> _messages = [];
  final Set<String> _savedWords = {};

  @override
  void initState() {
    super.initState();
    _activeMode = widget.initialMode;
    AudioService.init();
    _loadAutoVoicePref();
    _initGreeting();
  }

  Future<void> _loadAutoVoicePref() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _autoVoice = prefs.getBool('mentor_auto_voice_v1') ?? true);
  }

  Future<void> _toggleAutoVoice() async {
    HapticService.selection();
    AudioService.unlockOnWebGesture();
    final next = !_autoVoice;
    setState(() => _autoVoice = next);
    if (!next) {
      await AudioService.stopSpeaking();
      if (mounted) setState(() => _speakingMessageId = null);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('mentor_auto_voice_v1', next);
  }

  Future<void> _speakCompanionMessage(MentorChatMessage msg) async {
    if (!_autoVoice || msg.isUser) return;
    final profile = LearnerProfileService.instance.current;
    final mentor = profile.mentor;
    final text = msg.shadowingModelSentence ?? msg.enText;
    if (text.trim().isEmpty) return;

    if (mounted) setState(() => _speakingMessageId = msg.id);
    await AudioService.speakAndWait(
      text,
      locale: mentor.ttsLocale,
      preferMale: mentor.mascotKind.isMaleVoice,
      interrupt: true,
    );
    if (mounted && _speakingMessageId == msg.id) {
      setState(() => _speakingMessageId = null);
    }
  }

  @override
  void dispose() {
    AudioService.stopSpeaking();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initGreeting() async {
    final greeting = await AiMentorService.instance.buildProactiveGreeting(
      mode: _activeMode,
      storyContext: widget.storyContext,
    );
    if (!mounted) return;
    setState(() {
      _messages.add(greeting);
      _isInitializing = false;
    });
    _speakCompanionMessage(greeting);
  }

  Future<void> _switchMode(MentorMode mode) async {
    if (_activeMode == mode && _messages.isNotEmpty) return;
    HapticService.selection();
    AudioService.unlockOnWebGesture();
    setState(() {
      _activeMode = mode;
      _isSending = true;
    });
    final msg = await AiMentorService.instance.buildProactiveGreeting(
      mode: mode,
      storyContext: widget.storyContext,
    );
    if (!mounted) return;
    setState(() {
      _messages.add(msg);
      _isSending = false;
    });
    _scrollToBottom();
    _speakCompanionMessage(msg);
  }

  Future<void> _send(String text) async {
    final clean = text.trim();
    if (clean.isEmpty || _isSending) return;
    HapticService.selection();
    AudioService.unlockOnWebGesture();
    _inputController.clear();

    final userMsg = MentorChatMessage(
      id: 'u_${DateTime.now().millisecondsSinceEpoch}',
      isUser: true,
      enText: clean,
    );

    setState(() {
      _messages.add(userMsg);
      _isSending = true;
    });
    _scrollToBottom();

    final reply = await AiMentorService.instance.sendMessage(
      mode: _activeMode,
      userMessage: clean,
      history: _messages,
      storyContext: widget.storyContext,
    );
    if (_activeMode == MentorMode.shadowing || _activeMode == MentorMode.roleplay) {
      await DailyRoutineService.instance.markStepCompleted('SPEAK');
    }
    if (!mounted) return;
    setState(() {
      _messages.add(reply);
      _isSending = false;
    });
    _scrollToBottom();
    _speakCompanionMessage(reply);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _saveVocabTip(MentorVocabTip tip) async {
    HapticService.selection();
    await LearningMemoryService.instance.recordStoryLookup(
      word: tip.word,
      meaningVi: tip.meaningVi,
      cefr: tip.cefr,
    );
    await HybridDictionaryRepository.instance.saveToNotebook(
      DictionaryLookupResult(
        headword: tip.word,
        direction: 'EN_VI',
        cefrLevel: tip.cefr,
        partOfSpeech: tip.pos,
        summary: tip.meaningVi,
        meanings: const [],
        ieltsDefinitions: const [],
        wordFamily: const [],
        source: 'AI_MENTOR',
      ),
    );
    if (!mounted) return;
    setState(() => _savedWords.add(tip.word.toLowerCase()));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã lưu "${tip.word}" vào Kho Ôn & Sổ từ!'),
        backgroundColor: AppColors.success,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openActionCard(MentorActionCard card) async {
    HapticService.medium();
    final cefr = CefrLevel.values.firstWhere(
      (c) => c.code == card.targetCefr,
      orElse: () => LearnerProfileService.instance.current.cefrLevel,
    );
    switch (card.actionType) {
      case 'OPEN_STORY':
        if (card.storyId != null) {
          final stories = await BilingualStoryRepository.instance.loadStories();
          final found = stories.where((s) => s.id == card.storyId).firstOrNull;
          if (found != null && mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => StoryReaderScreen(story: found)),
            );
            return;
          }
        }
        if (mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const StoryLibraryScreen()));
        }
        break;
      case 'STORY_LIBRARY':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const StoryLibraryScreen()));
        break;
      case 'SMART_REVIEW':
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SmartReviewScreen()));
        break;
      case 'SPEED_VOCAB':
        Navigator.push(context, MaterialPageRoute(builder: (_) => SpeedVocabScreen(cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'COLLOCATION':
        Navigator.push(context, MaterialPageRoute(builder: (_) => CollocationHunterScreen(cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'GRAMMAR':
        Navigator.push(context, MaterialPageRoute(builder: (_) => GrammarDetectiveScreen(cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'PVP_ARENA':
        Navigator.push(context, MaterialPageRoute(builder: (_) => PvpArenaScreen(difficulty: cefr.toGameDifficulty())));
        break;
      case 'QUICK_SPEAKING':
      default:
        _openInChatVoiceModal(LearnerProfileService.instance.current.mentor);
        break;
    }
  }

  void _showMentorSwitcher() {
    HapticService.selection();
    var selectedKind = LearnerProfileService.instance.current.mascotKind;
    var selectedAccent = LearnerProfileService.instance.current.accent;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Đổi Linh Vật & Accent',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Ignis (Rồng) luôn giọng Nam (US/UK) • Spellie (Cú) luôn giọng Nữ (US/UK)',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: MascotKind.values.map((k) {
                      final isPicked = selectedKind == k;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setModalState(() => selectedKind = k),
                          child: Container(
                            margin: EdgeInsets.only(right: k == MascotKind.dragon ? 10 : 0),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isPicked ? k.subtleBg : AppColors.background,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isPicked ? k.accentColor : AppColors.borderCard,
                                width: isPicked ? 1.8 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                SpellieMascotWidget(kind: k, pose: MascotPose.greeting, size: 58, animateFloat: false),
                                const SizedBox(height: 4),
                                Text('${k.displayName} (${k.genderLabel})',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: k.accentColor)),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: MascotAccent.values.map((acc) {
                      final isPicked = selectedAccent == acc;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setModalState(() => selectedAccent = acc),
                          child: Container(
                            margin: EdgeInsets.only(right: acc == MascotAccent.us ? 8 : 0),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isPicked ? selectedKind.accentColor : AppColors.background,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                acc.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: isPicked ? Colors.white : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: selectedKind.accentColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        await LearnerProfileService.instance.updateMascotAndAccent(selectedKind, selectedAccent);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) setState(() {});
                      },
                      child: Text(
                        'Áp dụng ${selectedKind.displayName} (${selectedKind.voiceDescriptionFor(selectedAccent)})',
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: GestureDetector(
              onTap: _showMentorSwitcher,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: mentor.accentColor.withOpacity(0.12),
                    child: SpellieMascotWidget(
                      kind: mentor.mascotKind,
                      pose: _isSending
                          ? MascotPose.thinking
                          : (_speakingMessageId != null ? MascotPose.speaking : MascotPose.idle),
                      size: 32,
                      animateFloat: false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            mentor.name,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: mentor.accentColor.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${mentor.accentLabel} • ${profile.cefrLevel.code}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: mentor.accentColor,
                              ),
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                        ],
                      ),
                      Text(
                        mentor.specialty,
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              IconButton(
                tooltip: _autoVoice ? 'Tắt tự động đọc giọng ${mentor.name}' : 'Bật tự động đọc giọng ${mentor.name}',
                onPressed: _toggleAutoVoice,
                icon: Icon(
                  _autoVoice ? Icons.record_voice_over_rounded : Icons.voice_over_off_rounded,
                  color: _autoVoice ? mentor.accentColor : AppColors.textTertiary,
                ),
              ),
              IconButton(
                tooltip: _showVietnamese ? 'Ẩn bản dịch tiếng Việt' : 'Hiện bản dịch tiếng Việt',
                onPressed: () {
                  HapticService.selection();
                  setState(() => _showVietnamese = !_showVietnamese);
                },
                icon: Icon(
                  Icons.translate_rounded,
                  color: _showVietnamese ? AppColors.primary : AppColors.textTertiary,
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                // 5+1 Mentor Mode Selector Pills
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    scrollDirection: Axis.horizontal,
                    itemCount: MentorMode.values.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, idx) {
                      final m = MentorMode.values[idx];
                      final selected = _activeMode == m;
                      return GestureDetector(
                        onTap: () => _switchMode(m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: selected ? mentor.accentColor : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected ? mentor.accentColor : AppColors.borderCard,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                m.icon,
                                size: 15,
                                color: selected ? Colors.white : AppColors.textSecondary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                m.title,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: selected ? Colors.white : AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Chat Messages List
                Expanded(
                  child: _isInitializing
                      ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                          itemCount: _messages.length + (_isSending ? 1 : 0),
                          itemBuilder: (_, idx) {
                            if (idx >= _messages.length) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: mentor.accentColor.withOpacity(0.12),
                                      child: SpellieMascotWidget(
                                        kind: mentor.mascotKind,
                                        pose: MascotPose.thinking,
                                        size: 28,
                                        animateFloat: false,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      '${mentor.name} đang suy nghĩ...',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontStyle: FontStyle.italic,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }
                            final msg = _messages[idx];
                            final isLastAi = !msg.isUser && idx == _messages.length - 1 && !_isSending;
                            return _buildMessageBubble(msg, mentor, isLastAi);
                          },
                        ),
                ),

                // Bottom Composer Bar
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.borderCard)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Nói trực tiếp trong cuộc trò chuyện',
                        icon: Icon(Icons.mic_rounded, color: mentor.accentColor),
                        onPressed: () => _openInChatVoiceModal(mentor),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _inputController,
                          onSubmitted: _send,
                          textInputAction: TextInputAction.send,
                          decoration: InputDecoration(
                            hintText: 'Nhắn cho ${mentor.name} (${mentor.accentLabel})...',
                            filled: true,
                            fillColor: AppColors.background,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        backgroundColor: mentor.accentColor,
                        child: IconButton(
                          icon: const Icon(Icons.arrow_upward_rounded, color: Colors.white, size: 20),
                          onPressed: () => _send(_inputController.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  MascotPose _poseForMessage(MentorChatMessage msg) {
    final q = msg.microQuest;
    if (q != null && q.pickedIndex != null) {
      return q.pickedIndex == q.correctIndex ? MascotPose.celebration : MascotPose.encouraging;
    }
    if (_activeMode == MentorMode.shadowing || _activeMode == MentorMode.roleplay) {
      return MascotPose.speaking;
    }
    return MascotPose.teacher;
  }

  Widget _buildMessageBubble(MentorChatMessage msg, ActiveCompanion mentor, bool showChips) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 56),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: mentor.accentColor,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(
            msg.enText,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: mentor.accentColor.withOpacity(0.12),
                child: SpellieMascotWidget(
                  kind: mentor.mascotKind,
                  pose: _poseForMessage(msg),
                  size: 30,
                  animateFloat: false,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: mentor.accentColor.withOpacity(0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.enText,
                        style: const TextStyle(
                          fontSize: 14.5,
                          color: AppColors.textPrimary,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (_showVietnamese && msg.viText.isNotEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1, color: AppColors.borderLight),
                        ),
                        Text(
                          msg.viText,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              AudioService.unlockOnWebGesture();
                              AudioService.speak(
                                msg.shadowingModelSentence ?? msg.enText,
                                locale: mentor.ttsLocale,
                                preferMale: mentor.mascotKind.isMaleVoice,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.volume_up_rounded, size: 18, color: mentor.accentColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Nghe (${mentor.accentLabel})',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: mentor.accentColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Extracted Vocab Chips with 1-tap Save
                      if (msg.vocabTips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: msg.vocabTips.map((tip) {
                            final isSaved = _savedWords.contains(tip.word.toLowerCase());
                            return ActionChip(
                              backgroundColor: isSaved ? const Color(0xFFECFDF5) : AppColors.primarySubtle,
                              avatar: Icon(
                                isSaved ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                                size: 16,
                                color: isSaved ? AppColors.success : AppColors.primary,
                              ),
                              label: Text(
                                '${tip.word} (${tip.cefr}): ${tip.meaningVi}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                              ),
                              onPressed: isSaved ? null : () => _saveVocabTip(tip),
                            );
                          }).toList(),
                        ),
                      ],

                      // Breakthrough #2: In-Chat Live Micro-Quest
                      if (msg.microQuest != null) _buildMicroQuestBox(msg.microQuest!),

                      // Clickable Deep-Link Action Card
                      if (msg.actionCard != null) _buildActionCardBox(msg.actionCard!, mentor),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Quick follow-up chips
          if (showChips && msg.chips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 38),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: msg.chips.map((chip) {
                  return OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: mentor.accentColor,
                      side: BorderSide(color: mentor.accentColor.withOpacity(0.35)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                    ),
                    onPressed: () => _send(chip),
                    child: Text(chip, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMicroQuestBox(MentorMicroQuest quest) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bolt_rounded, size: 16, color: AppColors.gold),
              SizedBox(width: 4),
              Text(
                'Thử nhanh tại chỗ (Live Micro-Quest)',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primaryDark),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(quest.question, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...List.generate(quest.options.length, (i) {
            final answered = quest.pickedIndex != null;
            final isRight = i == quest.correctIndex;
            final isPicked = i == quest.pickedIndex;
            Color bg = Colors.white;
            Color border = AppColors.borderCard;
            if (answered) {
              if (isRight) {
                bg = const Color(0xFFECFDF5);
                border = AppColors.success;
              } else if (isPicked) {
                bg = const Color(0xFFFEF2F2);
                border = AppColors.error;
              }
            }
            return GestureDetector(
              onTap: answered
                  ? null
                  : () {
                      HapticService.selection();
                      setState(() => quest.pickedIndex = i);
                      if (i == quest.correctIndex) {
                        AudioService.playSuccess();
                      } else {
                        AudioService.playError();
                      }
                    },
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border),
                ),
                child: Text(quest.options[i], style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            );
          }),
          if (quest.pickedIndex != null && quest.explanationVi.isNotEmpty)
            Text(
              '💡 ${quest.explanationVi}',
              style: const TextStyle(fontSize: 12, color: AppColors.primaryDark, fontWeight: FontWeight.w500),
            ),
        ],
      ),
    );
  }

  Widget _buildActionCardBox(MentorActionCard card, ActiveCompanion mentor) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openActionCard(card),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [mentor.accentColor.withOpacity(0.12), AppColors.primarySubtle],
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: mentor.accentColor.withOpacity(0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.play_circle_fill_rounded, color: mentor.accentColor, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: mentor.accentColor),
                    ),
                    Text(
                      card.subtitle,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: mentor.accentColor),
            ],
          ),
        ),
      ),
    );
  }

  String? _latestShadowingTarget() {
    for (int i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (!m.isUser) {
        if (m.shadowingModelSentence != null && m.shadowingModelSentence!.trim().isNotEmpty) {
          return m.shadowingModelSentence!.trim();
        }
        return m.enText.trim();
      }
    }
    return null;
  }

  Future<void> _openInChatVoiceModal(ActiveCompanion mentor) async {
    HapticService.selection();
    AudioService.unlockOnWebGesture();
    await AudioService.stopSpeaking();

    if (!mounted) return;
    final targetSentence = _latestShadowingTarget();
    final transcriptController = TextEditingController();
    bool isListening = InChatSpeechPlatform.isSupported;
    String? micStatus;

    Future<void> startListening(StateSetter setModalState) async {
      setModalState(() {
        isListening = true;
        micStatus = null;
      });
      await InChatSpeechPlatform.start(
        locale: mentor.ttsLocale,
        onResult: (transcript, _) {
          if (transcript.isNotEmpty) {
            transcriptController.text = transcript;
            transcriptController.selection = TextSelection.fromPosition(
              TextPosition(offset: transcript.length),
            );
            setModalState(() {});
          }
        },
        onError: (err) {
          setModalState(() {
            isListening = false;
            micStatus = err;
          });
        },
        onEnd: () {
          setModalState(() => isListening = false);
        },
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        bool startedOnce = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            if (!startedOnce && InChatSpeechPlatform.isSupported) {
              startedOnce = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (ctx.mounted) startListening(setModalState);
              });
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: mentor.accentColor.withOpacity(0.12),
                        child: Icon(Icons.mic_rounded, color: mentor.accentColor),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _activeMode == MentorMode.shadowing
                                  ? 'Đọc nhại cùng ${mentor.name}'
                                  : 'Nói chuyện bằng giọng nói (${mentor.accentLabel})',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              isListening
                                  ? 'Đang lắng nghe giọng tiếng Anh của bạn...'
                                  : 'Nhấn micro để nói hoặc chỉnh nội dung bên dưới',
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (targetSentence != null && targetSentence.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: mentor.accentColor.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: mentor.accentColor.withOpacity(0.25)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              targetSentence,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Nghe lại câu mẫu',
                            icon: Icon(Icons.volume_up_rounded, color: mentor.accentColor),
                            onPressed: () {
                              AudioService.speak(
                                targetSentence,
                                locale: mentor.ttsLocale,
                                preferMale: mentor.mascotKind.isMaleVoice,
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: transcriptController,
                    maxLines: 3,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: isListening
                          ? 'Hãy nói bằng tiếng Anh ngay bây giờ...'
                          : 'Nội dung giọng nói của bạn sẽ hiển thị tại đây...',
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: AppColors.borderCard),
                      ),
                    ),
                  ),
                  if (micStatus != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      micStatus!,
                      style: const TextStyle(fontSize: 12, color: Color(0xFFB45309)),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isListening ? AppColors.error : mentor.accentColor,
                            side: BorderSide(
                              color: isListening ? AppColors.error : mentor.accentColor,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: () {
                            HapticService.selection();
                            if (isListening) {
                              InChatSpeechPlatform.stop();
                              setModalState(() => isListening = false);
                            } else {
                              startListening(setModalState);
                            }
                          },
                          icon: Icon(isListening ? Icons.stop_rounded : Icons.mic_rounded),
                          label: Text(
                            isListening ? 'Dừng thu' : 'Nói lại',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: mentor.accentColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: transcriptController.text.trim().isEmpty
                              ? null
                              : () {
                                  InChatSpeechPlatform.stop();
                                  final spoken = transcriptController.text.trim();
                                  Navigator.pop(ctx);
                                  _handleInChatSpokenInput(spoken, targetSentence);
                                },
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Gửi để nhận xét', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    InChatSpeechPlatform.stop();
    transcriptController.dispose();
  }

  Future<void> _handleInChatSpokenInput(String spoken, String? targetSentence) async {
    if (_activeMode == MentorMode.shadowing &&
        targetSentence != null &&
        targetSentence.trim().isNotEmpty) {
      await DailyRoutineService.instance.markStepCompleted('SPEAK');
      final cleanTarget = targetSentence
          .toLowerCase()
          .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      final cleanSpoken = spoken
          .toLowerCase()
          .replaceAll(RegExp(r"[^a-z0-9'\s]"), ' ')
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toSet();

      final matched = cleanTarget.where(cleanSpoken.contains).length;
      final missed = cleanTarget.where((w) => !cleanSpoken.contains(w)).take(4).toList();
      final pct = cleanTarget.isEmpty ? 100 : ((matched * 100) / cleanTarget.length).round().clamp(0, 100);

      final userMsg = MentorChatMessage(
        id: 'u_voice_${DateTime.now().millisecondsSinceEpoch}',
        isUser: true,
        enText: spoken,
      );
      final enFeedback = pct >= 80
          ? "Spot on! You matched $pct% of the words smoothly. Try another sentence whenever you're ready!"
          : "Nice try ($pct% match)! Watch these words closely: ${missed.join(', ')}. Listen once more and repeat!";
      final viFeedback = pct >= 80
          ? 'Phát âm rất tốt (khớp $pct% từ chuẩn)! Bạn đã nắm chắc nhịp điệu câu này rồi đó.'
          : 'Khá tốt (khớp $pct%): chú ý đọc rõ hơn các từ [${missed.join(', ')}] rồi thử lại một lần nữa nhé!';

      final reply = MentorChatMessage(
        id: 'sh_eval_${DateTime.now().millisecondsSinceEpoch}',
        isUser: false,
        enText: enFeedback,
        viText: viFeedback,
        chips: MentorMode.shadowing.defaultChips,
        isShadowingCard: true,
        shadowingModelSentence: targetSentence,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(userMsg);
        _messages.add(reply);
      });
      _scrollToBottom();
      if (pct >= 80) {
        AudioService.playSuccess();
      }
      _speakCompanionMessage(reply);
      return;
    }

    await _send(spoken);
  }
}
