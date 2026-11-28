import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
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

  void _selectGoal(LearningGoal goal) {
    HapticService.selection();
    const nextEn =
        "Awesome! Roughly where is your current level? Pick one below or try a quick 6-question check.";
    setState(() {
      _goal = goal;
      _dialogueStep = 1;
      _pose = MascotPose.thinking;
      _messages.add(_OnboardingMessage(isUser: true, en: goal.title));
      _messages.add(
        const _OnboardingMessage(
          isUser: false,
          en: nextEn,
          vi: "Tuyệt vời! Trình độ hiện tại của bạn đang ở khoảng nào? Chọn nhanh bên dưới hoặc làm bài test 6 câu (~60 giây) cùng mình nhé.",
        ),
      );
    });
    _scrollToBottom();
    _speakNpcLine(nextEn);
  }

  void _selectQuickLevel(CefrLevel cefr, String label) {
    HapticService.selection();
    final nextEn =
        "Got it, level ${cefr.code}! Let's set your daily study time, reminder hour, and favorite mini-game.";
    setState(() {
      _cefrLevel = cefr;
      _inQuickPlacement = false;
      _dialogueStep = 2;
      _pose = MascotPose.speaking;
      _messages.add(_OnboardingMessage(isUser: true, en: label));
      _messages.add(
        _OnboardingMessage(
          isUser: false,
          en: nextEn,
          vi: "Đã rõ (${cefr.code})! Hãy chọn thời lượng mỗi ngày, giờ nhắc học vàng và mini-game khởi động yêu thích của bạn nhé.",
        ),
      );
    });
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
    setState(() {
      _placementAnswers[_placementIdx] = choiceIdx;
      if (_placementIdx < LearnerProfileService.placementQuestions.length - 1) {
        _placementIdx++;
      } else {
        final evaluated = LearnerProfileService.evaluatePlacement(_placementAnswers);
        _selectQuickLevel(evaluated, 'Kết quả test nhanh: ${evaluated.code}');
      }
    });
  }

  void _confirmRoutineSchedule() {
    HapticService.medium();
    final minutes = _dailyTargetXp == 50 ? '5 phút' : (_dailyTargetXp == 150 ? '15+ phút' : '10 phút');
    const nextEn =
        "Your personalized daily routine is ready! Complete these 3 quick steps each day to earn Gems and grow your streak.";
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
          vi: "Xong rồi! ${_mascotKind.displayName} đã dựng xong Lộ trình 3 chặng hằng ngày ($minutes/ngày • nhắc lúc $_preferredStudyTime) để bạn tích Kim cương & giữ chuỗi Streak!",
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
    return PopScope(
      canPop: !widget.isMandatory,
      child: Scaffold(
        backgroundColor: _phase == 1 ? const Color(0xFF0F172A) : AppColors.background,
        appBar: AppBar(
          backgroundColor: _phase == 1 ? const Color(0xFF0F172A) : null,
          foregroundColor: _phase == 1 ? Colors.white : null,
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
          child: _phase == 0 ? _buildSelectionPhase() : _buildSpotlightDialoguePhase(),
        ),
      ),
    );
  }

  Widget _buildSelectionPhase() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Ai sẽ đồng hành cùng bạn mỗi ngày?',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              const Text(
                'Rồng Ignis luôn có giọng Nam (US/UK) • Cú Spellie luôn có giọng Nữ (US/UK). Hãy chọn nhân vật và Accent bạn muốn luyện:',
                style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(child: _buildMascotCard(MascotKind.dragon)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildMascotCard(MascotKind.owl)),
                ],
              ),
              const SizedBox(height: 20),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Chọn giọng đọc mục tiêu (Accent):',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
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
                                color: selected ? _mascotKind.accentColor : AppColors.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected ? _mascotKind.accentColor : AppColors.borderCard,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  acc.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                    color: selected ? Colors.white : AppColors.textPrimary,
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
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: _mascotKind.subtleBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.record_voice_over_rounded, size: 15, color: _mascotKind.accentColor),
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
              const SizedBox(height: 22),

              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _mascotKind.accentColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _startDialoguePhase,
                icon: const Icon(Icons.chat_bubble_rounded, size: 19),
                label: Text(
                  'Trò chuyện ngắn cùng ${_mascotKind.displayName} →',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMascotCard(MascotKind kind) {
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
          color: selected ? kind.subtleBg : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? kind.accentColor : AppColors.borderCard,
            width: selected ? 2.2 : 1,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: kind.accentColor.withOpacity(0.16),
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
              size: 108,
              animateFloat: selected,
            ),
            const SizedBox(height: 8),
            Text(
              kind.displayName,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: selected ? kind.accentColor : AppColors.textPrimary,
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
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.35),
            ),
          ],
        ),
      ),
    );
  }

  /// Story-game NPC Spotlight Dialogue: dims the backdrop around the non-active elements
  /// so user focuses exclusively on the NPC speech bubble and required reply controls.
  Widget _buildSpotlightDialoguePhase() {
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
                    const Color(0xFF090D16),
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
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: _mascotKind.accentColor, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: _mascotKind.accentColor.withOpacity(0.35),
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
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                  height: 1.4,
                                ),
                              ),
                              if (activeNpcMsg.vi.isNotEmpty) ...[
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(height: 1, color: AppColors.borderLight),
                                ),
                                Text(
                                  activeNpcMsg.vi,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary,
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
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.96),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _spotlightNudge ? Colors.amber : _mascotKind.accentColor,
                            width: _spotlightNudge ? 2.5 : 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (_spotlightNudge ? Colors.amber : _mascotKind.accentColor)
                                  .withOpacity(0.32),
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: LearningGoal.values.map((g) {
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _mascotKind.subtleBg,
            foregroundColor: _mascotKind.accentColor,
            elevation: 0,
            side: BorderSide(color: _mascotKind.accentColor.withOpacity(0.45)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: () => _selectGoal(g),
          icon: Icon(g.icon, size: 17),
          label: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        );
      }).toList(),
    );
  }

  Widget _buildStep1LevelChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _levelChip(CefrLevel.a1, 'Mới bắt đầu (A1)'),
        _levelChip(CefrLevel.a2, 'Cơ bản (A2)'),
        _levelChip(CefrLevel.b1, 'Trung cấp (B1)'),
        _levelChip(CefrLevel.b2, 'Trung cao (B2)'),
        _levelChip(CefrLevel.c1, 'Nâng cao (C1)'),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: _mascotKind.accentColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _startPlacementQuiz,
          icon: const Icon(Icons.quiz_rounded, size: 17),
          label: const Text('Chưa chắc → Test nhanh 6 câu (60s)'),
        ),
      ],
    );
  }

  Widget _levelChip(CefrLevel level, String label) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        side: BorderSide(color: _mascotKind.accentColor.withOpacity(0.45)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      onPressed: () => _selectQuickLevel(level, label),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildInlinePlacementQuiz() {
    final q = LearnerProfileService.placementQuestions[_placementIdx];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kiểm tra nhanh ${_placementIdx + 1}/${LearnerProfileService.placementQuestions.length} (${q.cefr})',
          style: TextStyle(fontWeight: FontWeight.bold, color: _mascotKind.accentColor, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Text(q.prompt, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        ...List.generate(q.options.length, (i) {
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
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
    const games = [
      ('SPEED_VOCAB', 'Speed Vocab'),
      ('COLLOCATION', 'Collocation Hunter'),
      ('GRAMMAR', 'Grammar Detective'),
      ('PVP', 'Đấu 1v1'),
    ];
    const studyTimes = ['07:30', '12:30', '19:30', '20:00', '21:00'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Thời lượng luyện tập mỗi ngày:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
        const SizedBox(height: 8),
        Row(
          children: [
            _timePill(50, '5 phút/ngày'),
            const SizedBox(width: 8),
            _timePill(100, '10 phút/ngày'),
            const SizedBox(width: 8),
            _timePill(150, '15+ phút/ngày'),
          ],
        ),
        const SizedBox(height: 14),
        const Text('Giờ nhắc học cá nhân hằng ngày:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: studyTimes.map((t) {
            final picked = _preferredStudyTime == t;
            return ChoiceChip(
              label: Text('⏰ $t'),
              selected: picked,
              selectedColor: _mascotKind.subtleBg,
              onSelected: (_) => setState(() => _preferredStudyTime = t),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        const Text('Mini-game ưu tiên khởi động mỗi ngày:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: games.map((g) {
            final picked = _preferredGame == g.$1;
            return ChoiceChip(
              label: Text(g.$2),
              selected: picked,
              selectedColor: _mascotKind.subtleBg,
              onSelected: (_) => setState(() => _preferredGame = g.$1),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        const Text('Chủ đề truyện yêu thích:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: LearnerProfile.availableStoryCategories.map((cat) {
            final picked = _favoriteCategories.contains(cat);
            return FilterChip(
              label: Text(cat, style: const TextStyle(fontSize: 12)),
              selected: picked,
              selectedColor: _mascotKind.subtleBg,
              onSelected: (v) {
                setState(() {
                  if (v) {
                    _favoriteCategories.add(cat);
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
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _mascotKind.accentColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _confirmRoutineSchedule,
            child: const Text('Tạo Lộ Trình & Lịch Nhắc ✨', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  Widget _timePill(int targetVal, String label) {
    final selected = _dailyTargetXp == targetVal;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _dailyTargetXp = targetVal),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? _mascotKind.accentColor : AppColors.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? _mascotKind.accentColor : AppColors.borderCard),
          ),
          child: Center(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: selected ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep3SummaryCard() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Lộ trình hằng ngày (${_cefrLevel.code} • Nhắc lúc $_preferredStudyTime)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: _mascotKind.accentColor),
        ),
        const SizedBox(height: 10),
        _routinePreviewRow('1. Khởi động (+10 💎)', '${_gameLabel(_preferredGame)} cấp ${_cefrLevel.code}'),
        _routinePreviewRow('2. Đọc & Lưu từ (+10 💎)', '1 Truyện Song Ngữ (${_favoriteCategories.first})'),
        _routinePreviewRow('3. Phản xạ Nói (+10 💎)', 'Nói cùng ${_mascotKind.displayName} (${_accent.shortLabel})'),
        _routinePreviewRow('🎁 Rương ngày 3/3', 'Nhận thêm +25 💎 để mua Khiên & Trang bị!'),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _isSaving ? null : _finishOnboarding,
            icon: const Icon(Icons.rocket_launch_rounded),
            label: Text(
              _isSaving ? 'Đang lưu...' : 'Bắt đầu ngay cùng ${_mascotKind.displayName} 🚀',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  Widget _routinePreviewRow(String title, String detail) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline_rounded, size: 18, color: _mascotKind.accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                children: [
                  TextSpan(text: '$title: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                  TextSpan(text: detail, style: const TextStyle(color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
