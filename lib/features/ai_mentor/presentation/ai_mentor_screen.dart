import '../../../core/widgets/illustrated_surface.dart';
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
    if (AudioService.soundEnabled) {
      AudioService.init();
    }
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
    if (_activeMode == MentorMode.shadowing ||
        _activeMode == MentorMode.roleplay) {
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
              MaterialPageRoute(
                  builder: (_) => StoryReaderScreen(story: found)),
            );
            return;
          }
        }
        if (mounted) {
          Navigator.push(context,
              MaterialPageRoute(builder: (_) => const StoryLibraryScreen()));
        }
        break;
      case 'STORY_LIBRARY':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const StoryLibraryScreen()));
        break;
      case 'SMART_REVIEW':
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => const SmartReviewScreen()));
        break;
      case 'SPEED_VOCAB':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => SpeedVocabScreen(
                    cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'COLLOCATION':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CollocationHunterScreen(
                    cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'GRAMMAR':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => GrammarDetectiveScreen(
                    cefrLevel: cefr, difficulty: cefr.toGameDifficulty())));
        break;
      case 'PVP_ARENA':
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    PvpArenaScreen(difficulty: cefr.toGameDifficulty())));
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
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final c = AppColors.of(ctx);
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đổi Linh Vật & Accent',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Ignis (Rồng) luôn giọng Nam (US/UK) • Spellie (Cú) luôn giọng Nữ (US/UK)',
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: MascotKind.values.map((k) {
                      final isPicked = selectedKind == k;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setModalState(() => selectedKind = k),
                          child: Container(
                            margin: EdgeInsets.only(
                                right: k == MascotKind.dragon ? 10 : 0),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: isPicked
                                  ? (c.isDark
                                      ? k.accentColor.withValues(alpha: 0.16)
                                      : k.subtleBg)
                                  : c.canvas,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isPicked ? k.accentColor : c.borderCard,
                                width: isPicked ? 1.8 : 1,
                              ),
                            ),
                            child: Column(
                              children: [
                                SpellieMascotWidget(
                                    kind: k,
                                    pose: MascotPose.greeting,
                                    size: 58,
                                    animateFloat: false),
                                const SizedBox(height: 4),
                                Text('${k.displayName} (${k.genderLabel})',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: k.accentColor)),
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
                          onTap: () =>
                              setModalState(() => selectedAccent = acc),
                          child: Container(
                            margin: EdgeInsets.only(
                                right: acc == MascotAccent.us ? 8 : 0),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isPicked
                                  ? selectedKind.accentColor
                                  : c.canvas,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isPicked
                                    ? selectedKind.accentColor
                                    : c.borderCard,
                              ),
                            ),
                            child: Center(
                              child: Text(
                                acc.label,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  color:
                                      isPicked ? Colors.white : c.textPrimary,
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
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () async {
                        await LearnerProfileService.instance
                            .updateMascotAndAccent(
                                selectedKind, selectedAccent);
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
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return MagicalBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              title: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _showMentorSwitcher,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SpellieMascotWidget(
                        kind: mentor.mascotKind,
                        size: 34,
                        animateFloat: false),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '${mentor.name} – AI Mentor',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.auto_awesome_rounded,
                                  size: 14, color: c.gold),
                            ],
                          ),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: c.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  'Online • ${_activeMode.title} (${mentor.accentLabel} · ${profile.cefrLevel.code})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 10.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.keyboard_arrow_down_rounded,
                        color: c.accent, size: 18),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: _autoVoice
                    ? 'Tắt tự động đọc giọng ${mentor.name}'
                    : 'Bật tự động đọc giọng ${mentor.name}',
                onPressed: _toggleAutoVoice,
                icon: Icon(
                  _autoVoice
                      ? Icons.record_voice_over_rounded
                      : Icons.voice_over_off_rounded,
                  color: _autoVoice ? c.primaryAction : c.textSoft,
                ),
              ),
              IconButton(
                tooltip: _showVietnamese
                    ? 'Ẩn bản dịch tiếng Việt'
                    : 'Hiện bản dịch tiếng Việt',
                onPressed: () {
                  HapticService.selection();
                  setState(() => _showVietnamese = !_showVietnamese);
                },
                icon: Icon(
                  Icons.translate_rounded,
                  color: _showVietnamese ? c.accentStrong : c.textSoft,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Tùy chọn',
                icon: Icon(Icons.more_horiz_rounded, color: c.textPrimary),
                onSelected: (val) {
                  if (val == 'switch') {
                    _showMentorSwitcher();
                  } else if (val == 'voice') {
                    _openInChatVoiceModal(mentor);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'switch',
                    child: Text('Đổi Linh Vật & Accent'),
                  ),
                  const PopupMenuItem(
                    value: 'voice',
                    child: Text('Nói trực tiếp qua Micro'),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: _isInitializing
                      ? Center(
                          child:
                              CircularProgressIndicator(color: c.accentStrong))
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                          itemCount: _messages.length + (_isSending ? 1 : 0),
                          itemBuilder: (_, idx) {
                            if (idx >= _messages.length) {
                              return Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 10),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: c.accentSoft,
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
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontStyle: FontStyle.italic,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }
                            final msg = _messages[idx];
                            final isLastAi = !msg.isUser &&
                                idx == _messages.length - 1 &&
                                !_isSending;
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (idx == 0 && _messages.length == 1)
                                    _buildWelcome(mentor),
                                  _buildMessageBubble(msg, mentor, isLastAi),
                                ]);
                          },
                        ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 12, 10),
                  decoration: BoxDecoration(
                    color: c.surface.withValues(alpha: c.isDark ? 0.90 : 0.92),
                    border: Border(top: BorderSide(color: c.borderCard)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Chủ đề luyện tập nhanh',
                        icon: Icon(Icons.add_rounded,
                            color: c.primaryAction, size: 24),
                        onPressed: () => _showQuickModePicker(mentor),
                      ),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.canvas,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: c.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _inputController,
                                  onSubmitted: _send,
                                  textInputAction: TextInputAction.send,
                                  style: TextStyle(
                                      color: c.textPrimary, fontSize: 13.5),
                                  decoration: InputDecoration(
                                    hintText: 'Nhắn cho ${mentor.name}...',
                                    hintStyle: TextStyle(
                                        color: c.textSoft, fontSize: 13.5),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    filled: false,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 10),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Nói trực tiếp trong cuộc trò chuyện',
                                icon: Icon(Icons.mic_none_rounded,
                                    color: c.textMuted, size: 21),
                                onPressed: () => _openInChatVoiceModal(mentor),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: c.primaryAction,
                          shape: BoxShape.circle,
                          boxShadow: c.isDark
                              ? null
                              : [
                                  BoxShadow(
                                    color: c.primaryAction.withValues(alpha: .28),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                        ),
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.send_rounded,
                              color: Colors.white, size: 19),
                          onPressed: () => _send(_inputController.text),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  void _showQuickModePicker(ActiveCompanion mentor) {
    HapticService.selection();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chọn chế độ học cùng ${mentor.name}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                for (final mode in MentorMode.values)
                  ListTile(
                    leading: Icon(mode.icon, color: c.primaryAction),
                    title: Text(mode.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: _activeMode == mode
                        ? Icon(Icons.check_rounded, color: c.primaryAction)
                        : const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.pop(ctx);
                      _switchMode(mode);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildWelcome(ActiveCompanion mentor) {
    final c = AppColors.of(context);
    final quickActions = [
      (
        mode: MentorMode.shadowing,
        title: MentorMode.shadowing.title,
        subtitle: 'Nghe câu mẫu và nhại lại chuẩn ngữ điệu',
        icon: MentorMode.shadowing.icon,
        bg: c.accentSoft,
        ink: c.primaryAction,
      ),
      (
        mode: MentorMode.roleplay,
        title: MentorMode.roleplay.title,
        subtitle: 'Nhập vai hội thoại thực tế với AI',
        icon: MentorMode.roleplay.icon,
        bg: c.speakingSoft,
        ink: c.speakingAccent,
      ),
      (
        mode: MentorMode.vocab,
        title: MentorMode.vocab.title,
        subtitle: 'Tra cứu, phân biệt từ & mở rộng vốn từ',
        icon: MentorMode.vocab.icon,
        bg: c.accentSoft,
        ink: c.primaryAction,
      ),
      (
        mode: MentorMode.grammar,
        title: MentorMode.grammar.title,
        subtitle: 'Sửa câu tự nhiên & giải thích ngữ pháp',
        icon: MentorMode.grammar.icon,
        bg: c.infoSoft,
        ink: c.info,
      ),
      (
        mode: MentorMode.pvpWarmup,
        title: MentorMode.pvpWarmup.title,
        subtitle: 'Khởi động phản xạ trước khi đấu 1v1',
        icon: MentorMode.pvpWarmup.icon,
        bg: c.warningSoft,
        ink: c.warning,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, box) {
          const double stageH = 196;
          final double stageW = box.maxWidth;
          // Exact placement on the circular golden podium in shop-stage.png (1752x897)
          const srcSize = Size(1752, 897);
          final dstSize = Size(stageW, stageH);
          final fitted = applyBoxFit(BoxFit.cover, srcSize, dstSize);
          const stageAlignment = Alignment(0.45, 0.0);
          final sourceRect =
              stageAlignment.inscribe(fitted.source, Offset.zero & srcSize);
          final double podiumX =
              ((srcSize.width * 0.695 - sourceRect.left) / sourceRect.width) *
                  stageW;
          final double podiumY =
              ((srcSize.height * 0.645 - sourceRect.top) / sourceRect.height) *
                  stageH;
          const double mascotSize = 104;
          final double mascotLeft =
              (podiumX - mascotSize / 2).clamp(8.0, stageW - mascotSize - 8.0);
          final double mascotTop =
              (podiumY - mascotSize * 0.88).clamp(4.0, stageH - mascotSize);
          final double tailLeft = (podiumX - 11).clamp(24.0, stageW - 44.0);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    height: stageH,
                    width: stageW,
                    child: ShaderMask(
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.white,
                          Colors.white,
                          Colors.transparent,
                        ],
                        stops: [0.0, 0.12, 0.78, 1.0],
                      ).createShader(rect),
                      blendMode: BlendMode.dstIn,
                      child: Opacity(
                        opacity: c.isDark ? 0.38 : 0.78,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Image.asset(
                            StudyArt.library,
                            fit: BoxFit.cover,
                            alignment: stageAlignment,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: mascotLeft,
                    top: mascotTop,
                    child: SpellieMascotWidget(
                      kind: mentor.mascotKind,
                      pose: MascotPose.teacher,
                      size: mascotSize,
                      animateFloat: true,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: EdgeInsets.only(left: tailLeft),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: CustomPaint(
                    size: const Size(22, 10),
                    painter: _SpeechTailPainter(
                      fillColor: c.isDark
                          ? c.surface.withValues(alpha: 0.90)
                          : Colors.white.withValues(alpha: 0.94),
                      borderColor: c.isDark
                          ? c.border
                          : Colors.white.withValues(alpha: 0.98),
                    ),
                  ),
                ),
              ),
              MagicalCard(
                radius: 20,
                padding: const EdgeInsets.all(15),
                child: Text.rich(
                  TextSpan(
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 14.5,
                      height: 1.42,
                    ),
                    children: [
                      const TextSpan(text: 'Xin chào! Mình là '),
                      TextSpan(
                        text: mentor.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const TextSpan(text: ' 👋\n'),
                      TextSpan(
                        text:
                            'Trợ lý học tập AI của bạn. Chọn nhanh một chế độ bên dưới để bắt đầu nhé:',
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final item in quickActions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: MagicalCard(
                    radius: 17,
                    tint: item.bg,
                    borderColor: _activeMode == item.mode ? item.ink : null,
                    onTap: _isSending ? null : () => _switchMode(item.mode),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: item.bg
                                .withValues(alpha: c.isDark ? 0.55 : 0.85),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(item.icon, size: 19, color: item.ink),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                item.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            size: 20, color: c.textSoft),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  MascotPose _poseForMessage(MentorChatMessage msg) {
    final q = msg.microQuest;
    if (q != null && q.pickedIndex != null) {
      return q.pickedIndex == q.correctIndex
          ? MascotPose.celebration
          : MascotPose.encouraging;
    }
    if (_activeMode == MentorMode.shadowing ||
        _activeMode == MentorMode.roleplay) {
      return MascotPose.speaking;
    }
    return MascotPose.teacher;
  }

  Widget _buildMessageBubble(
      MentorChatMessage msg, ActiveCompanion mentor, bool showChips) {
    final c = AppColors.of(context);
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
            style:
                const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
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
                backgroundColor: mentor.accentColor.withValues(alpha: 0.14),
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
                    color: c.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                        color: mentor.accentColor.withValues(alpha: 0.28)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        msg.enText,
                        style: TextStyle(
                          fontSize: 14.5,
                          color: c.textPrimary,
                          height: 1.45,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (_showVietnamese && msg.viText.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1, color: c.borderSoft),
                        ),
                        Text(
                          msg.viText,
                          style: TextStyle(
                            fontSize: 13,
                            color: c.textMuted,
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
                                  Icon(Icons.volume_up_rounded,
                                      size: 18, color: mentor.accentColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Nghe (${mentor.accentLabel})',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: mentor.accentColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (msg.vocabTips.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: msg.vocabTips.map((tip) {
                            final isSaved =
                                _savedWords.contains(tip.word.toLowerCase());
                            return ActionChip(
                              backgroundColor: isSaved
                                  ? c.success.withValues(alpha: 0.14)
                                  : c.accentSoft,
                              side: BorderSide(
                                  color:
                                      isSaved ? c.success : c.borderHighlight),
                              avatar: Icon(
                                isSaved
                                    ? Icons.bookmark_added_rounded
                                    : Icons.bookmark_add_outlined,
                                size: 16,
                                color: isSaved ? c.success : c.accentStrong,
                              ),
                              label: Text(
                                '${tip.word} (${tip.cefr}): ${tip.meaningVi}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: c.textPrimary,
                                ),
                              ),
                              onPressed:
                                  isSaved ? null : () => _saveVocabTip(tip),
                            );
                          }).toList(),
                        ),
                      ],
                      if (msg.microQuest != null)
                        _buildMicroQuestBox(msg.microQuest!),
                      if (msg.actionCard != null)
                        _buildActionCardBox(msg.actionCard!, mentor),
                    ],
                  ),
                ),
              ),
            ],
          ),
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
                      backgroundColor: c.surface,
                      foregroundColor: mentor.accentColor,
                      side: BorderSide(
                          color: mentor.accentColor.withValues(alpha: 0.35)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18)),
                    ),
                    onPressed: () => _send(chip),
                    child: Text(chip,
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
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
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bolt_rounded, size: 16, color: c.gold),
              const SizedBox(width: 4),
              Text(
                'Thử nhanh tại chỗ (Live Micro-Quest)',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: c.accentStrong),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(quest.question,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary)),
          const SizedBox(height: 8),
          ...List.generate(quest.options.length, (i) {
            final answered = quest.pickedIndex != null;
            final isRight = i == quest.correctIndex;
            final isPicked = i == quest.pickedIndex;
            Color bg = c.surface;
            Color border = c.borderCard;
            if (answered) {
              if (isRight) {
                bg = c.success.withValues(alpha: 0.14);
                border = c.success;
              } else if (isPicked) {
                bg = c.error.withValues(alpha: 0.14);
                border = c.error;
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border),
                ),
                child: Text(
                  quest.options[i],
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary),
                ),
              ),
            );
          }),
          if (quest.pickedIndex != null && quest.explanationVi.isNotEmpty)
            Text(
              '💡 ${quest.explanationVi}',
              style: TextStyle(
                  fontSize: 12,
                  color: c.accentStrong,
                  fontWeight: FontWeight.w500),
            ),
        ],
      ),
    );
  }

  Widget _buildActionCardBox(MentorActionCard card, ActiveCompanion mentor) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openActionCard(card),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                mentor.accentColor.withValues(alpha: 0.14),
                c.accentSoft
              ],
            ),
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: mentor.accentColor.withValues(alpha: 0.4)),
          ),
          child: Row(
            children: [
              Icon(Icons.play_circle_fill_rounded,
                  color: mentor.accentColor, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.title,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: mentor.accentColor),
                    ),
                    Text(
                      card.subtitle,
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded,
                  size: 14, color: mentor.accentColor),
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
        if (m.shadowingModelSentence != null &&
            m.shadowingModelSentence!.trim().isNotEmpty) {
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
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        bool startedOnce = false;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final c = AppColors.of(ctx);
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
                        color: c.borderSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor:
                            mentor.accentColor.withValues(alpha: 0.14),
                        child:
                            Icon(Icons.mic_rounded, color: mentor.accentColor),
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
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary),
                            ),
                            Text(
                              isListening
                                  ? 'Đang lắng nghe giọng tiếng Anh của bạn...'
                                  : 'Nhấn micro để nói hoặc chỉnh nội dung bên dưới',
                              style:
                                  TextStyle(fontSize: 12, color: c.textMuted),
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
                        color: mentor.accentColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: mentor.accentColor.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              targetSentence,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                height: 1.35,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Nghe lại câu mẫu',
                            icon: Icon(Icons.volume_up_rounded,
                                color: mentor.accentColor),
                            onPressed: () {
                              AudioService.unlockOnWebGesture();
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
                    style: TextStyle(color: c.textPrimary),
                    decoration: InputDecoration(
                      hintText: isListening
                          ? 'Hãy nói bằng tiếng Anh ngay bây giờ...'
                          : 'Nội dung giọng nói của bạn sẽ hiển thị tại đây...',
                      hintStyle: TextStyle(color: c.textSoft),
                      filled: true,
                      fillColor: c.canvas,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: c.borderCard),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: c.borderCard),
                      ),
                    ),
                  ),
                  if (micStatus != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      micStatus!,
                      style: TextStyle(fontSize: 12, color: c.warning),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor:
                                isListening ? c.error : mentor.accentColor,
                            side: BorderSide(
                              color: isListening ? c.error : mentor.accentColor,
                            ),
                            minimumSize: const Size(double.infinity, 46),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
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
                          icon: Icon(isListening
                              ? Icons.stop_rounded
                              : Icons.mic_rounded),
                          label: Text(
                            isListening ? 'Dừng thu' : 'Nói lại',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: mentor.accentColor,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 46),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: transcriptController.text.trim().isEmpty
                              ? null
                              : () {
                                  InChatSpeechPlatform.stop();
                                  final spoken =
                                      transcriptController.text.trim();
                                  Navigator.pop(ctx);
                                  _handleInChatSpokenInput(
                                      spoken, targetSentence);
                                },
                          icon: const Icon(Icons.send_rounded, size: 18),
                          label: const Text('Gửi để nhận xét',
                              style: TextStyle(fontWeight: FontWeight.w700)),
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

  Future<void> _handleInChatSpokenInput(
      String spoken, String? targetSentence) async {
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
      final missed =
          cleanTarget.where((w) => !cleanSpoken.contains(w)).take(4).toList();
      final pct = cleanTarget.isEmpty
          ? 100
          : ((matched * 100) / cleanTarget.length).round().clamp(0, 100);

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

class _SpeechTailPainter extends CustomPainter {
  const _SpeechTailPainter({
    required this.fillColor,
    required this.borderColor,
  });
  final Color fillColor;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = fillColor);
    final stroke = Path()
      ..moveTo(0, size.height)
      ..lineTo(size.width / 2, 0)
      ..lineTo(size.width, size.height);
    canvas.drawPath(
      stroke,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeechTailPainter oldDelegate) =>
      oldDelegate.fillColor != fillColor ||
      oldDelegate.borderColor != borderColor;
}
