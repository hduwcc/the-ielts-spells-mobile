import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../home/presentation/home_screen.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../notifications/services/notification_center_service.dart';
import '../models/personalization_models.dart';
import '../services/learner_profile_service.dart';
import 'widgets/spellie_mascot_widget.dart';

class _OnboardingMessage {
  final bool isUser;
  final String en;
  final String vi;

  const _OnboardingMessage({
    required this.isUser,
    required this.en,
    this.vi = '',
  });
}

class MascotOnboardingScreen extends StatefulWidget {
  final bool isMandatory;

  const MascotOnboardingScreen({
    super.key,
    this.isMandatory = true,
  });

  @override
  State<MascotOnboardingScreen> createState() => _MascotOnboardingScreenState();
}

class _MascotOnboardingScreenState extends State<MascotOnboardingScreen>
    with SingleTickerProviderStateMixin {
  final ScrollController _chatScroll = ScrollController();
  late final AnimationController _pulseController;

  // Phase 0: Pick Mascot (Ignis / Spellie) & Accent (US / UK)
  // Phase 1: Story-Game NPC Spotlight Dialogue + Auto-Voice TTS
  int _phase = 0;

  late MascotKind _mascotKind;
  late MascotAccent _accent;
  late LearningGoal _goal;
  late CefrLevel _cefrLevel;
  late int _dailyTargetXp;
  late String _preferredGame;
  late List<String> _favoriteCategories;
  String _preferredStudyTime = '20:00';

  int _dialogueStep = 0; // 0: goal, 1: level/test, 2: schedule & routine, 3: summary
  bool _inQuickPlacement = false;
  int _placementIdx = 0;
  final List<int?> _placementAnswers =
      List<int?>.filled(LearnerProfileService.placementQuestions.length, null);
  String? _levelResultDetail;
  int _levelAnimSeed = 0;
  bool _isCustomStudyTime = false;
  MascotPose _pose = MascotPose.greeting;
  final List<_OnboardingMessage> _messages = [];
  bool _isSaving = false;
  bool _autoVoice = true;
  bool _isSpeakingNpc = false;
  bool _spotlightNudge = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    final current = LearnerProfileService.instance.current;
    _mascotKind = current.mascotKind;
    _accent = current.accent;
    _goal = current.goal;
    _cefrLevel = current.cefrLevel;
    _dailyTargetXp = current.dailyTargetXp;
    _preferredGame = current.preferredGame;
    _favoriteCategories = List<String>.from(current.favoriteCategories);
    AudioService.init();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    AudioService.stopSpeaking();
    _chatScroll.dispose();
    super.dispose();
  }

  Future<void> _speakNpcLine(String enLine) async {
    if (!_autoVoice || enLine.trim().isEmpty) return;
    if (mounted) {
      setState(() {
        _isSpeakingNpc = true;
        _pose = MascotPose.speaking;
      });
    }
    await AudioService.speakAndWait(
      enLine,
      locale: _accent.ttsLocale,
      preferMale: _mascotKind.isMaleVoice,
      interrupt: true,
    );
    if (mounted) {
      setState(() {
        _isSpeakingNpc = false;
        _pose = _dialogueStep == 3 ? MascotPose.celebration : MascotPose.greeting;
      });
    }
  }

  void _playAccentSamplePreview() {
    AudioService.unlockOnWebGesture();
    final sample = ActiveCompanion(mascotKind: _mascotKind, accent: _accent).sampleVoicePreviewEn;
    AudioService.setCompanionVoice(
      isMale: _mascotKind.isMaleVoice,
      locale: _accent.ttsLocale,
    );
    AudioService.speak(
      sample,
      locale: _accent.ttsLocale,
      preferMale: _mascotKind.isMaleVoice,
    );
  }

  void _triggerSpotlightNudge() {
    HapticService.light();
    setState(() => _spotlightNudge = true);
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _spotlightNudge = false);
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScroll.hasClients) {
        _chatScroll.animateTo(
          _chatScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _startDialoguePhase() {
    HapticService.medium();
    final studentName = AuthService.currentUser?.fullName.split(' ').last ?? 'bạn';
    final greeting = ActiveCompanion(mascotKind: _mascotKind, accent: _accent).sampleGreetingEn;
    final fullEn = "$greeting First, what's your main English goal right now?";

    setState(() {
      _phase = 1;
      _dialogueStep = 0;
      _pose = MascotPose.greeting;
      _messages
        ..clear()
        ..add(
          _OnboardingMessage(
            isUser: false,
            en: fullEn,
            vi: "Chào $studentName! Mình là ${_mascotKind.displayName} (${_mascotKind.voiceDescriptionFor(_accent)}). Trước tiên, mục tiêu học tiếng Anh chính của bạn lúc này là gì?",
          ),
        );
    });
    _pulseController.repeat(reverse: true);
    _speakNpcLine(fullEn);
  }

  void _selectGoal(LearningGoal goal, {String? customTitle}) {
    HapticService.selection();
    final displayTitle = (customTitle != null && customTitle.trim().isNotEmpty)
        ? customTitle.trim()
        : goal.title;
    const nextEn =
        "Awesome! Roughly where is your current level? Self-select below or try a quick 6-question check.";
    setState(() {
      _goal = goal;
      _dialogueStep = 1;
      _pose = MascotPose.thinking;
      _messages.add(_OnboardingMessage(isUser: true, en: displayTitle));
      _messages.add(
        const _OnboardingMessage(
          isUser: false,
          en: nextEn,
          vi: "Tuyệt vời! Bạn tự ước lượng trình độ hiện tại của mình đang ở khoảng nào? Nếu chưa chắc, bạn có thể thử 6 câu gợi ý nhanh (~60 giây) nhé.",
        ),
      );
    });
    _scrollToBottom();
    _speakNpcLine(nextEn);
  }

  void _selectQuickLevel(CefrLevel cefr, String label, {String? resultDetail}) {
    HapticService.medium();
    final nextEn =
        "Got it, starting at ${cefr.code}! Now let's personalize your daily pace, reminder time, and topics.";
    setState(() {
      _cefrLevel = cefr;
      _inQuickPlacement = false;
      _levelResultDetail = resultDetail ?? 'Bạn đã chọn tự đánh giá: ${cefr.code}';
      _levelAnimSeed++;
      _dialogueStep = 2;
      _pose = MascotPose.celebration;
      _messages.add(_OnboardingMessage(isUser: true, en: label));
      _messages.add(
        _OnboardingMessage(
          isUser: false,
          en: nextEn,
          vi: "Đã ghi nhận mốc xuất phát ${cefr.code}! Giờ bạn chọn nhịp độ học, giờ nhắc phù hợp và chủ đề truyện bạn thích nhé.",
        ),
      );
    });
    AudioService.playSuccess();
    _scrollToBottom();
    _speakNpcLine(nextEn);
  }

  void _startPlacementQuiz() {
    HapticService.selection();
    setState(() {
      _inQuickPlacement = true;
      _placementIdx = 0;
      _placementAnswers.fillRange(0, _placementAnswers.length, null);
      _pose = MascotPose.thinking;
    });
    _scrollToBottom();
    _speakNpcLine(LearnerProfileService.placementQuestions[0].prompt);
  }

  void _answerPlacement(int choiceIdx) {
    HapticService.selection();
    if (_placementIdx < LearnerProfileService.placementQuestions.length - 1) {
      setState(() {
        _placementAnswers[_placementIdx] = choiceIdx;
        _placementIdx++;
      });
    } else {
      _placementAnswers[_placementIdx] = choiceIdx;
      int correctCount = 0;
      for (int i = 0; i < LearnerProfileService.placementQuestions.length; i++) {
        if (_placementAnswers[i] == LearnerProfileService.placementQuestions[i].correctIndex) {
          correctCount++;
        }
      }
      final evaluated = LearnerProfileService.evaluatePlacement(_placementAnswers);
      _selectQuickLevel(
        evaluated,
        'Ước lượng nhanh: $correctCount/${LearnerProfileService.placementQuestions.length} câu → ${evaluated.code}',
        resultDetail: 'Hoàn thành $correctCount/${LearnerProfileService.placementQuestions.length} câu ước lượng → Đề xuất ${evaluated.code}',
      );
    }
  }

  void _confirmRoutineSchedule() {
    HapticService.medium();
    final minutes = _dailyTargetXp >= 200
        ? '20+ phút'
        : (_dailyTargetXp == 150
            ? '15 phút'
            : (_dailyTargetXp == 50 ? '5 phút' : '10 phút'));
    final studentName = AuthService.currentUser?.fullName.split(' ').last ?? 'bạn';
    final nextEn =
        "Welcome to The IELTS Spells, $studentName! Your personalized daily routine is ready. Let's start strong together!";
    setState(() {
      _dialogueStep = 3;
      _pose = MascotPose.celebration;
      _messages.add(
        _OnboardingMessage(
          isUser: true,
          en: '$minutes/ngày • Nhắc $_preferredStudyTime • ${_gameLabel(_preferredGame)}',
        ),
      );
      _messages.add(
        _OnboardingMessage(
          isUser: false,
          en: nextEn,
          vi: "Chào mừng $studentName gia nhập The IELTS Spells! ${_mascotKind.displayName} đã sẵn sàng đồng hành cùng lộ trình $minutes/ngày (nhắc lúc $_preferredStudyTime) để bạn giữ chuỗi Streak!",
        ),
      );
    });
    _pulseController.stop();
    AudioService.playSuccess();
    _scrollToBottom();
    _speakNpcLine(nextEn);
  }

  Future<void> _finishOnboarding() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    HapticService.heavy();
    await AudioService.stopSpeaking();

    final profile = LearnerProfile(
      mascotKind: _mascotKind,
      accent: _accent,
      cefrLevel: _cefrLevel,
      goal: _goal,
      favoriteCategories: _favoriteCategories.isNotEmpty
          ? _favoriteCategories
          : const ['Đời sống hàng ngày'],
      dailyTargetXp: _dailyTargetXp,
      preferredGame: _preferredGame,
      onboardingCompleted: true,
    );

    await LearnerProfileService.instance.saveProfile(profile);
    await NotificationCenterService.instance.saveSchedule(
      StudyNotificationSchedule(
        dailyReminderEnabled: true,
        preferredStudyTime: _preferredStudyTime,
        streakSaverEnabled: true,
        pvpChallengeAlert: true,
        srsDueAlert: true,
      ),
    );
    if (!mounted) return;
    setState(() => _isSaving = false);

    if (widget.isMandatory) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (r) => false,
      );
    } else {
      Navigator.pop(context, true);
    }
  }

  static String _gameLabel(String code) {
    switch (code) {
      case 'COLLOCATION':
        return 'Collocation Hunter';
      case 'GRAMMAR':
        return 'Grammar Detective';
      case 'PVP':
        return 'Đấu trường 1v1';
      case 'SPEED_VOCAB':
      default:
        return 'Speed Vocab';
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return PopScope(
      canPop: !widget.isMandatory,
      child: Scaffold(
        backgroundColor: _phase == 1 ? const Color(0xFF171418) : c.canvas,
        appBar: AppBar(
          backgroundColor: _phase == 1 ? const Color(0xFF171418) : c.canvas,
          foregroundColor: _phase == 1 ? Colors.white : c.textPrimary,
          iconTheme: IconThemeData(color: _phase == 1 ? Colors.white : c.textPrimary),
          titleTextStyle: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: _phase == 1 ? Colors.white : c.textPrimary,
          ),
          elevation: 0,
          automaticallyImplyLeading: !widget.isMandatory,
          leading: !widget.isMandatory
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () {
                    AudioService.stopSpeaking();
                    if (_phase == 1) {
                      _pulseController.stop();
                      setState(() => _phase = 0);
                    } else {
                      Navigator.pop(context, false);
                    }
                  },
                )
              : (_phase == 1
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () {
                        AudioService.stopSpeaking();
                        _pulseController.stop();
                        setState(() => _phase = 0);
                      },
                    )
                  : null),
          title: Text(
            _phase == 0 ? 'Chọn Linh Vật Đồng Hành' : 'Hội Thoại Cùng ${_mascotKind.displayName}',
          ),
          actions: _phase == 1
              ? [
                  IconButton(
                    tooltip: _autoVoice ? 'Tắt giọng đọc tự động' : 'Bật giọng đọc tự động',
                    icon: Icon(
                      _autoVoice ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                      color: _autoVoice ? Colors.white : Colors.white54,
                    ),
                    onPressed: () async {
                      final next = !_autoVoice;
                      setState(() => _autoVoice = next);
                      if (!next) {
                        await AudioService.stopSpeaking();
                        if (mounted) setState(() => _isSpeakingNpc = false);
                      } else if (_messages.any((m) => !m.isUser)) {
                        final lastNpc = _messages.lastWhere((m) => !m.isUser);
                        _speakNpcLine(lastNpc.en);
                      }
                    },
                  ),
                ]
              : null,
        ),
        body: SafeArea(
          child: _phase == 0 ? _buildSelectionPhase(c) : _buildSpotlightDialoguePhase(c),
        ),
        bottomNavigationBar: _phase == 0
            ? AppBottomActionDock(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _mascotKind.accentColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _startDialoguePhase,
                      icon: const Icon(Icons.chat_bubble_rounded, size: 19),
                      label: Text('Trò chuyện ngắn cùng ${_mascotKind.displayName} →'),
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }

  Widget _buildSelectionPhase(AppSemanticColors c) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ai sẽ đồng hành cùng bạn mỗi ngày?',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Rồng Ignis luôn có giọng Nam (US/UK) • Cú Spellie luôn có giọng Nữ (US/UK). Hãy chọn nhân vật và Accent bạn muốn luyện:',
                style: TextStyle(fontSize: 13.5, color: c.textMuted, height: 1.4),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(child: _buildMascotCard(c, MascotKind.dragon)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildMascotCard(c, MascotKind.owl)),
                ],
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chọn giọng đọc mục tiêu (Accent):',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: c.textPrimary),
                        ),
                        TextButton.icon(
                          onPressed: _playAccentSamplePreview,
                          icon: Icon(Icons.volume_up_rounded, size: 18, color: _mascotKind.accentColor),
                          label: Text(
                            'Nghe lại mẫu',
                            style: TextStyle(color: _mascotKind.accentColor, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: MascotAccent.values.map((acc) {
                        final selected = _accent == acc;
                        return Expanded(
                          child: GestureDetector(
                            onTap: () {
                              HapticService.selection();
                              setState(() => _accent = acc);
                              _playAccentSamplePreview();
                            },
                            child: Container(
                              margin: EdgeInsets.only(right: acc == MascotAccent.us ? 8 : 0),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: selected ? _mascotKind.accentColor : c.surfaceSoft,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected ? _mascotKind.accentColor : c.border,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  acc.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                    color: selected ? Colors.white : c.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: _mascotKind.accentColor.withOpacity(c.isDark ? 0.16 : 0.10),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.record_voice_over_rounded, size: 16, color: _mascotKind.accentColor),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${_mascotKind.displayName}: ${_mascotKind.voiceDescriptionFor(_accent)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _mascotKind.accentColor,
                              ),
                            ),
                          ),
                        ],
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
  }

  Widget _buildMascotCard(AppSemanticColors c, MascotKind kind) {
    final selected = _mascotKind == kind;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() => _mascotKind = kind);
        _playAccentSamplePreview();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? kind.accentColor.withOpacity(c.isDark ? 0.18 : 0.08) : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? kind.accentColor : c.border,
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: kind.accentColor.withOpacity(0.14),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            SpellieMascotWidget(
              kind: kind,
              pose: selected ? MascotPose.greeting : MascotPose.idle,
              size: 104,
              animateFloat: selected,
            ),
            const SizedBox(height: 8),
            Text(
              kind.displayName,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: selected ? kind.accentColor : c.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: kind.accentColor.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${kind == MascotKind.dragon ? "Rồng" : "Cú"} • ${kind.genderLabel}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: kind.accentColor,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              kind.tagline,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  /// Story-game NPC Spotlight Dialogue: dims the backdrop around the non-active elements
  /// so user focuses exclusively on the NPC speech bubble and required reply controls.
  Widget _buildSpotlightDialoguePhase(AppSemanticColors c) {
    final activeNpcMsg = _messages.lastWhere(
      (m) => !m.isUser,
      orElse: () => const _OnboardingMessage(isUser: false, en: ''),
    );
    final historyCount = _messages.length > 1 ? _messages.length - 1 : 0;

    return Stack(
      children: [
        // 1. Dimmed background scrim — tapping it nudges user toward the illuminated reply zone
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _dialogueStep < 3 ? _triggerSpotlightNudge : null,
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.35),
                  radius: 1.05,
                  colors: [
                    _mascotKind.accentColor.withOpacity(0.24),
                    const Color(0xFF171418),
                  ],
                ),
              ),
            ),
          ),
        ),

        // 2. Illuminated NPC Spotlight Foreground Stage
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                // Top Spotlight NPC Character Stage
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Column(
                    children: [
                      // Step progress bar
                      Row(
                        children: List.generate(4, (i) {
                          final active = i <= _dialogueStep;
                          return Expanded(
                            child: Container(
                              height: 4.5,
                              margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                              decoration: BoxDecoration(
                                color: active ? _mascotKind.accentColor : Colors.white12,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: _isSpeakingNpc
                                ? Colors.amberAccent
                                : _mascotKind.accentColor.withOpacity(0.7),
                            width: _isSpeakingNpc ? 2 : 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: _mascotKind.accentColor.withOpacity(0.32),
                              blurRadius: 24,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    _mascotKind.accentColor.withOpacity(0.35),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                              child: SpellieMascotWidget(kind: _mascotKind, pose: _pose, size: 92),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        _mascotKind.displayName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _mascotKind.accentColor,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '${_mascotKind.genderLabel} • ${_accent.shortLabel}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _dialogueStep < 3
                                        ? 'Bước ${_dialogueStep + 1}/3 • Thiết lập Lộ trình cá nhân'
                                        : '✓ Lộ trình & Nhắc học đã sẵn sàng!',
                                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                                  ),
                                  const SizedBox(height: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _speakNpcLine(activeNpcMsg.en),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            _isSpeakingNpc ? Icons.graphic_eq_rounded : Icons.volume_up_rounded,
                                            color: _isSpeakingNpc ? Colors.amberAccent : Colors.white,
                                            size: 16,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _isSpeakingNpc ? 'Đang phát giọng ${_mascotKind.displayName}...' : 'Nghe lại câu này',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Active Highlighted NPC Speech Bubble + Locked Target Reply Area
                Expanded(
                  child: ListView(
                    controller: _chatScroll,
                    physics: _dialogueStep < 3
                        ? const ClampingScrollPhysics()
                        : const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    children: [
                      if (historyCount > 0)
                        Opacity(
                          opacity: 0.42,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              'Đã chọn: ${_messages.where((m) => m.isUser).map((m) => m.en).join(' • ')}',
                              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),

                      // Bright Spotlight Speech Card
                      TweenAnimationBuilder<double>(
                        key: ValueKey<String>(activeNpcMsg.en),
                        tween: Tween<double>(begin: 0.92, end: 1.0),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutBack,
                        builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _mascotKind.accentColor, width: 1.6),
                            boxShadow: [
                              BoxShadow(
                                color: _mascotKind.accentColor.withOpacity(0.28),
                                blurRadius: 20,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                activeNpcMsg.en,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                  height: 1.4,
                                ),
                              ),
                              if (activeNpcMsg.vi.isNotEmpty) ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(height: 1, color: c.borderSubtle),
                                ),
                                Text(
                                  activeNpcMsg.vi,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: c.textMuted,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Pulsing Spotlight Instruction Cue
                      if (_dialogueStep < 3)
                        AnimatedBuilder(
                          animation: _pulseController,
                          builder: (_, child) => Transform.translate(
                            offset: Offset(0, _spotlightNudge ? -4 : _pulseController.value * 2),
                            child: child,
                          ),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: _spotlightNudge
                                  ? const Color(0xFFF59E0B)
                                  : _mascotKind.accentColor.withOpacity(0.24),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _spotlightNudge ? Colors.amberAccent : _mascotKind.accentColor,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.touch_app_rounded, color: Colors.white, size: 17),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    _spotlightNudge
                                        ? 'Bắt buộc chọn 1 phương án nổi bật bên dưới để đi tiếp!'
                                        : 'Chạm vào lựa chọn bên dưới để trả lời ${_mascotKind.displayName}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                      // Spotlight Target Controls Container
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _spotlightNudge ? Colors.amber : _mascotKind.accentColor,
                            width: _spotlightNudge ? 2.5 : 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (_spotlightNudge ? Colors.amber : _mascotKind.accentColor)
                                  .withOpacity(0.28),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_dialogueStep == 0) _buildStep0GoalChips(),
                            if (_dialogueStep == 1)
                              (_inQuickPlacement ? _buildInlinePlacementQuiz() : _buildStep1LevelChips()),
                            if (_dialogueStep == 2) _buildStep2RoutineBuilder(),
                            if (_dialogueStep == 3) _buildStep3SummaryCard(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStep0GoalChips() {
    final c = AppColors.of(context);
    final presetGoals = <(String label, IconData icon, LearningGoal goal)>[
      ('Chinh phục IELTS Band 6.5 – 8.0+', Icons.school_rounded, LearningGoal.ielts),
      ('Giao tiếp, Công việc & Phỏng vấn', Icons.forum_rounded, LearningGoal.communication),
      ('Luyện Phát âm & Phản xạ Nói', Icons.record_voice_over_rounded, LearningGoal.communication),
      ('Nâng nền tảng & Ôn thi Học kỳ / THPT', Icons.assignment_turned_in_rounded, LearningGoal.exam),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in presetGoals) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _selectGoal(item.$3, customTitle: item.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: c.isDark ? c.surfaceSoft : _mascotKind.accentColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _mascotKind.accentColor.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    Icon(item.$2, size: 18, color: _mascotKind.accentColor),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        item.$1,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: c.isDark ? c.textPrimary : _mascotKind.accentColor,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: _mascotKind.accentColor),
                  ],
                ),
              ),
            ),
          ),
        ],
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: c.textPrimary,
            backgroundColor: c.isDark ? c.surfaceRaised : c.surfaceSoft,
            side: BorderSide(color: c.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          ),
          onPressed: _showCustomGoalSheet,
          icon: Icon(Icons.edit_note_rounded, size: 19, color: _mascotKind.accentColor),
          label: const Text(
            'Mục tiêu khác (Du lịch, TOEIC, Từ vựng tự do...)',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Future<void> _showCustomGoalSheet() async {
    final c = AppColors.of(context);
    final controller = TextEditingController();
    const quickCustomTags = [
      ('Du lịch & Sinh sống nước ngoài', LearningGoal.communication),
      ('Mở rộng từ vựng & Đọc sách tiếng Anh', LearningGoal.exam),
      ('Bổ trợ nghe – đọc từ vựng cho TOEIC / Công việc', LearningGoal.communication),
    ];

    final picked = await showModalBottomSheet<({String label, LearningGoal goal})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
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
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Mục tiêu học tập khác của bạn',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              'App sẽ điều phối truyện song ngữ, SRS và luyện nói theo đúng trình độ của bạn.',
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: quickCustomTags.map((tag) {
                return ActionChip(
                  backgroundColor: c.surfaceSoft,
                  side: BorderSide(color: c.border),
                  label: Text(tag.$1, style: TextStyle(fontSize: 12.5, color: c.textPrimary)),
                  onPressed: () => Navigator.pop(ctx, (label: tag.$1, goal: tag.$2)),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              style: TextStyle(color: c.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Hoặc nhập ngắn gọn mục tiêu của bạn...',
                hintStyle: TextStyle(color: c.textSoft, fontSize: 13),
              ),
              textInputAction: TextInputAction.done,
              onSubmitted: (v) {
                final clean = v.trim();
                if (clean.isNotEmpty) {
                  Navigator.pop(ctx, (label: clean, goal: LearningGoal.communication));
                }
              },
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _mascotKind.accentColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final clean = controller.text.trim();
                Navigator.pop(
                  ctx,
                  (
                    label: clean.isNotEmpty ? clean : 'Học tiếng Anh mở rộng tự do',
                    goal: LearningGoal.communication,
                  ),
                );
              },
              child: const Text('Xác nhận mục tiêu'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (picked != null && mounted) {
      _selectGoal(picked.goal, customTitle: picked.label);
    }
  }

  Widget _buildStep1LevelChips() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tự đánh giá trình độ hiện tại (khuyên dùng):',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: c.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        _levelOptionTile(c, CefrLevel.a1, 'A1 · Mới bắt đầu', 'Biết ít từ vựng, câu đơn giản hàng ngày'),
        _levelOptionTile(c, CefrLevel.a2, 'A2 · Cơ bản', 'Hiểu giao tiếp quen thuộc, đọc câu ngắn'),
        _levelOptionTile(c, CefrLevel.b1, 'B1 · Trung cấp', 'Tương đương IELTS ~4.5 – 5.5'),
        _levelOptionTile(c, CefrLevel.b2, 'B2 · Trung cao', 'Tương đương IELTS ~6.0 – 6.5'),
        _levelOptionTile(c, CefrLevel.c1, 'C1 · Nâng cao', 'Tương đương IELTS ~7.0 – 8.0'),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _mascotKind.accentColor,
            backgroundColor: c.isDark ? c.surfaceRaised : c.surfaceSoft,
            side: BorderSide(color: _mascotKind.accentColor.withOpacity(0.45)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
          onPressed: _startPlacementQuiz,
          icon: const Icon(Icons.quiz_outlined, size: 17),
          label: const Text(
            'Chưa chắc? Thử 6 câu ước lượng nhanh (~60s)',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Mốc gợi ý ban đầu (kể cả C2 nếu đạt tối đa ở test) — bạn luôn đổi lại được bất cứ lúc nào.',
          style: TextStyle(fontSize: 11.5, color: c.textSoft, height: 1.35),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _levelOptionTile(
    AppSemanticColors c,
    CefrLevel level,
    String title,
    String cue,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _selectQuickLevel(
          level,
          title,
          resultDetail: 'Bạn tự đánh giá trình độ xuất phát: $title',
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: c.isDark ? c.surfaceRaised : c.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 30,
                decoration: BoxDecoration(
                  color: _mascotKind.accentColor.withOpacity(c.isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Center(
                  child: Text(
                    level.code,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: _mascotKind.accentColor,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      cue,
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 18, color: c.textSoft),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInlinePlacementQuiz() {
    final c = AppColors.of(context);
    final q = LearnerProfileService.placementQuestions[_placementIdx];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Ước lượng nhanh ${_placementIdx + 1}/${LearnerProfileService.placementQuestions.length} (${q.cefr})',
          style: TextStyle(fontWeight: FontWeight.bold, color: _mascotKind.accentColor, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Text(
          q.prompt,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: c.textPrimary),
        ),
        const SizedBox(height: 10),
        ...List.generate(q.options.length, (i) {
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: c.textPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _answerPlacement(i),
              child: Text('${String.fromCharCode(65 + i)}. ${q.options[i]}'),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStep2RoutineBuilder() {
    final c = AppColors.of(context);
    const games = [
      ('SPEED_VOCAB', 'Speed Vocab'),
      ('COLLOCATION', 'Collocation Hunter'),
      ('GRAMMAR', 'Grammar Detective'),
      ('PVP', 'Đấu 1v1'),
    ];
    const studyTimes = ['07:30', '12:30', '19:30', '20:00', '21:00'];
    final allCategoriesSelected =
        LearnerProfile.availableStoryCategories.every(_favoriteCategories.contains);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Prominent animated Level Result Highlight Badge so user never misses it!
        TweenAnimationBuilder<double>(
          key: ValueKey<int>(_levelAnimSeed),
          tween: Tween<double>(begin: 0.88, end: 1.0),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  _mascotKind.accentColor.withOpacity(c.isDark ? 0.30 : 0.16),
                  c.goldSoft.withOpacity(c.isDark ? 0.38 : 0.55),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _mascotKind.accentColor, width: 1.4),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: _mascotKind.accentColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(
                      _cefrLevel.code,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded, size: 15, color: _mascotKind.accentColor),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Trình độ đã chốt: ${_cefrLevel.code}',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _levelResultDetail ?? _cefrLevel.label,
                        style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        Text(
          'Thời lượng luyện tập mỗi ngày:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _timePill(50, '5 phút'),
            const SizedBox(width: 6),
            _timePill(100, '10 phút'),
            const SizedBox(width: 6),
            _timePill(150, '15 phút'),
            const SizedBox(width: 6),
            _timePill(200, '20+ phút'),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Giờ nhắc học cá nhân hằng ngày:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ...studyTimes.map((t) {
              final picked = _preferredStudyTime == t && !_isCustomStudyTime;
              return ChoiceChip(
                avatar: Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: picked ? _mascotKind.accentColor : c.textMuted,
                ),
                label: Text(t),
                selected: picked,
                selectedColor: c.isDark ? c.accentSoft : _mascotKind.subtleBg,
                onSelected: (_) => setState(() {
                  _preferredStudyTime = t;
                  _isCustomStudyTime = false;
                }),
              );
            }),
            if (_isCustomStudyTime && !studyTimes.contains(_preferredStudyTime))
              ChoiceChip(
                avatar: Icon(Icons.schedule_rounded, size: 15, color: _mascotKind.accentColor),
                label: Text(_preferredStudyTime),
                selected: true,
                selectedColor: c.isDark ? c.accentSoft : _mascotKind.subtleBg,
                onSelected: (_) => _pickCustomStudyTime(),
              ),
            ActionChip(
              avatar: Icon(Icons.more_time_rounded, size: 16, color: _mascotKind.accentColor),
              label: const Text('Giờ khác...'),
              backgroundColor: c.isDark ? c.surfaceRaised : c.surfaceSoft,
              side: BorderSide(color: c.border),
              onPressed: _pickCustomStudyTime,
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Mini-game ưu tiên khởi động mỗi ngày:',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: games.map((g) {
            final picked = _preferredGame == g.$1;
            return ChoiceChip(
              label: Text(g.$2),
              selected: picked,
              selectedColor: c.isDark ? c.accentSoft : _mascotKind.subtleBg,
              onSelected: (_) => setState(() => _preferredGame = g.$1),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(
                'Chủ đề truyện yêu thích:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5, color: c.textPrimary),
              ),
            ),
            TextButton(
              onPressed: () {
                HapticService.selection();
                setState(() {
                  if (allCategoriesSelected) {
                    _favoriteCategories = [LearnerProfile.availableStoryCategories.first];
                  } else {
                    _favoriteCategories =
                        List<String>.from(LearnerProfile.availableStoryCategories);
                  }
                });
              },
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              child: Text(
                allCategoriesSelected ? 'Thu gọn' : 'Chọn tất cả (Đa dạng)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _mascotKind.accentColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: LearnerProfile.availableStoryCategories.map((cat) {
            final picked = _favoriteCategories.contains(cat);
            return FilterChip(
              label: Text(cat, style: const TextStyle(fontSize: 12)),
              selected: picked,
              selectedColor: c.isDark ? c.accentSoft : _mascotKind.subtleBg,
              onSelected: (v) {
                setState(() {
                  if (v) {
                    if (!_favoriteCategories.contains(cat)) {
                      _favoriteCategories.add(cat);
                    }
                  } else if (_favoriteCategories.length > 1) {
                    _favoriteCategories.remove(cat);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: _mascotKind.accentColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _confirmRoutineSchedule,
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: const Text('Tạo Lộ Trình & Lịch Nhắc', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Future<void> _pickCustomStudyTime() async {
    final parts = _preferredStudyTime.split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts.first) ?? 20,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null || !mounted) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    HapticService.selection();
    setState(() {
      _preferredStudyTime = formatted;
      _isCustomStudyTime = true;
    });
  }

  Widget _timePill(int targetVal, String label) {
    final c = AppColors.of(context);
    final selected = _dailyTargetXp == targetVal;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _dailyTargetXp = targetVal),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? _mascotKind.accentColor : c.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? _mascotKind.accentColor : c.border),
          ),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : c.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep3SummaryCard() {
    final c = AppColors.of(context);
    final studentName = AuthService.currentUser?.fullName.split(' ').last ?? 'bạn';
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Animated Welcome Celebration Header
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0.9, end: 1.0),
              duration: const Duration(milliseconds: 500),
              curve: Curves.elasticOut,
              builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
              child: Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _mascotKind.accentColor,
                      c.primaryAction,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.celebration_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chào mừng $studentName gia nhập!',
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          Text(
                            'Lộ trình ${_cefrLevel.code} · Nhắc lúc $_preferredStudyTime đã sẵn sàng',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.white.withOpacity(0.88),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            _routinePreviewRow(c, '1. Khởi động (+10 Kim cương)', '${_gameLabel(_preferredGame)} cấp ${_cefrLevel.code}'),
            _routinePreviewRow(c, '2. Đọc & Lưu từ (+10 Kim cương)', '1 Truyện Song Ngữ (${_favoriteCategories.first})'),
            _routinePreviewRow(c, '3. Phản xạ Nói (+10 Kim cương)', 'Nói cùng ${_mascotKind.displayName} (${_accent.shortLabel})'),
            _routinePreviewRow(c, 'Rương ngày 3/3', 'Nhận thêm +25 Kim cương để mua Khiên & Trang bị!'),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.success,
                  foregroundColor: Colors.white,
                ),
                onPressed: _isSaving ? null : _finishOnboarding,
                icon: const Icon(Icons.rocket_launch_rounded),
                label: Text(_isSaving ? 'Đang lưu...' : 'Bắt đầu ngay cùng ${_mascotKind.displayName}'),
              ),
            ),
          ],
        ),
        // Non-blocking decorative celebration burst over top corners
        const Positioned.fill(
          child: IgnorePointer(
            child: _CelebrationBurstOverlay(),
          ),
        ),
      ],
    );
  }

  Widget _routinePreviewRow(AppSemanticColors c, String title, String detail) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 18, color: _mascotKind.accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                children: [
                  TextSpan(text: '$title: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: detail, style: TextStyle(color: c.textMuted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CelebrationBurstOverlay extends StatefulWidget {
  const _CelebrationBurstOverlay();

  @override
  State<_CelebrationBurstOverlay> createState() => _CelebrationBurstOverlayState();
}

class _CelebrationBurstOverlayState extends State<_CelebrationBurstOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) => CustomPaint(
        painter: _BurstConfettiPainter(progress: _controller.value),
      ),
    );
  }
}

class _BurstConfettiPainter extends CustomPainter {
  final double progress;

  const _BurstConfettiPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    const palette = [
      Color(0xFFF4C430),
      Color(0xFFBD4F70),
      Color(0xFF318867),
      Color(0xFF3B82F6),
    ];
    final origin = Offset(size.width * 0.5, 24);
    for (int i = 0; i < 16; i++) {
      final angle = (-math.pi * 0.9) + (i / 15) * (math.pi * 0.8);
      final dist = 28 + progress * (60 + (i % 4) * 18);
      final dx = origin.dx + math.cos(angle) * dist * 1.4;
      final dy = origin.dy + math.sin(angle).abs() * dist * 0.45 + progress * 24;
      final paint = Paint()
        ..color = palette[i % palette.length].withOpacity(opacity * 0.9)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(dx, dy), 3.2 - progress * 1.4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BurstConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
