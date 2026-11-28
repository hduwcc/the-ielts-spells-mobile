import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/mock_data.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/speaking_models.dart';
import 'ai_feedback_sheet.dart';
import 'live_waveform_painter.dart';

class QuickSpeakingScreen extends StatefulWidget {
  const QuickSpeakingScreen({super.key});

  @override
  State<QuickSpeakingScreen> createState() => _QuickSpeakingScreenState();
}

class _QuickSpeakingScreenState extends State<QuickSpeakingScreen> {
  static final List<SpeakingPrompt> _promptBank = [
    SpeakingPrompt.fromJson(MockData.quickSpeakingDailyPrompt),
    SpeakingPrompt(
      id: 'qs_a2_routine',
      topicCategory: 'A2 • Đời sống hàng ngày',
      questionPrompt: 'Describe your favorite time of day and what you usually do then.',
      targetTimeSeconds: 45,
      suggestedKeywords: ['morning routine', 'refreshing', 'peaceful', 'energized'],
    ),
    SpeakingPrompt(
      id: 'qs_b1_tech',
      topicCategory: 'B1 • Công nghệ & Học tập',
      questionPrompt: 'How has technology changed the way young people learn English today?',
      targetTimeSeconds: 45,
      suggestedKeywords: ['interactive apps', 'instant feedback', 'accessible', 'micro-learning'],
    ),
    SpeakingPrompt(
      id: 'qs_b2_travel',
      topicCategory: 'B2 • Du lịch & Văn hóa',
      questionPrompt: 'Do you prefer traveling alone or with friends? Explain your reasons.',
      targetTimeSeconds: 45,
      suggestedKeywords: ['spontaneous', 'broaden horizons', 'shared memories', 'flexibility'],
    ),
    SpeakingPrompt(
      id: 'qs_c1_work',
      topicCategory: 'C1 • Nghề nghiệp & Xã hội',
      questionPrompt: 'Should companies prioritize remote work flexibility or in-person collaboration?',
      targetTimeSeconds: 45,
      suggestedKeywords: ['work-life balance', 'synergy', 'autonomous', 'hybrid model'],
    ),
  ];

  int _promptIndex = 0;
  SpeakingPrompt get _prompt => _promptBank[_promptIndex];

  final TextEditingController _speechController = TextEditingController();
  bool _isRecording = false;
  bool _isEvaluating = false;
  int _secondsRecorded = 0;
  Timer? _recordTimer;

  @override
  void initState() {
    super.initState();
    final cefr = LearnerProfileService.instance.current.cefrLevel;
    switch (cefr) {
      case CefrLevel.a1:
      case CefrLevel.a2:
        _promptIndex = 1;
        break;
      case CefrLevel.b1:
        _promptIndex = 2;
        break;
      case CefrLevel.b2:
        _promptIndex = 3;
        break;
      case CefrLevel.c1:
      case CefrLevel.c2:
        _promptIndex = 4;
        break;
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _speechController.dispose();
    super.dispose();
  }

  void _toggleRecording() {
    if (_isRecording) {
      _stopRecordingAndEvaluate();
    } else {
      _startRecording();
    }
  }

  void _startRecording() {
    HapticService.heavy();
    AudioService.playComboHit(1);

    setState(() {
      _isRecording = true;
      _secondsRecorded = 0;
    });

    _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsRecorded < _prompt.targetTimeSeconds) {
        setState(() {
          _secondsRecorded++;
        });
      } else {
        _stopRecordingAndEvaluate();
      }
    });
  }

  Future<void> _stopRecordingAndEvaluate() async {
    _recordTimer?.cancel();
    HapticService.medium();

    final customSpeech = _speechController.text.trim();
    if (_secondsRecorded < 3 && customSpeech.isEmpty) {
      setState(() {
        _isRecording = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bài nói quá ngắn! Vui lòng nói tối thiểu 3 giây hoặc nhập nội dung bài nói.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() {
      _isRecording = false;
      _isEvaluating = true;
    });

    try {
      final response = await ApiClient.evaluateQuickSpeaking(
        questionPrompt: _prompt.questionPrompt,
        audioPath: 'user_recording.m4a',
        durationSeconds: _secondsRecorded > 0 ? _secondsRecorded : 30,
        speechText: customSpeech.isNotEmpty ? customSpeech : null,
      );

      final feedback = SpeakingAiFeedback.fromJson(response);
      await DailyRoutineService.instance.markStepCompleted('SPEAK');

      if (!mounted) return;
      setState(() {
        _isEvaluating = false;
      });

      AudioService.playLevelUp();
      HapticService.heavy();

      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => AiFeedbackSheet(
          feedback: feedback,
          onClose: () {
            Navigator.pop(context); // close sheet
            Navigator.pop(context); // close speaking screen back to home
          },
        ),
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _isEvaluating = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không thể kết nối dịch vụ Gemini AI. Vui lòng thử lại!'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Luyện Nói Phản Xạ'),
        actions: [
          TextButton.icon(
            onPressed: () {
              HapticService.selection();
              setState(() {
                _promptIndex = (_promptIndex + 1) % _promptBank.length;
                _speechController.clear();
              });
            },
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            label: const Text('Đổi đề'),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Topic Category Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primarySubtle.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _prompt.topicCategory,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryLight,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Daily Question Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.border),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withOpacity(0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder<LearnerProfile>(
                      valueListenable: LearnerProfileService.instance.profileNotifier,
                      builder: (_, profile, __) {
                        final mentor = profile.mentor;
                        return Row(
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: profile.mascotKind.subtleBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Center(
                                child: SpellieMascotWidget(
                                  kind: profile.mascotKind,
                                  pose: (_isRecording || _isEvaluating)
                                      ? MascotPose.speaking
                                      : MascotPose.ieltsListening,
                                  size: 46,
                                  animateFloat: false,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${mentor.name} • Luyện nói (${mentor.accentLabel})',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: mentor.accentColor,
                                    ),
                                  ),
                                  const Text(
                                    'Câu hỏi hôm nay (Part 1):',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _prompt.questionPrompt,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        height: 1.4,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Từ khóa gợi ý Band 7.0+:',
                      style: TextStyle(fontSize: 12, color: AppColors.gold, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _prompt.suggestedKeywords.map((kw) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.gold.withOpacity(0.3)),
                          ),
                          child: Text(
                            kw,
                            style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Speech content input / editor
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: TextField(
                  controller: _speechController,
                  maxLines: 2,
                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    hintText: 'Nội dung bài nói (nói qua micro hoặc nhập để chấm điểm)',
                    hintStyle: TextStyle(fontSize: 12.5, color: AppColors.textTertiary),
                    icon: Icon(Icons.record_voice_over_rounded, color: AppColors.primary, size: 20),
                  ),
                ),
              ),
              const Spacer(),
              // Waveform Display
              Center(
                child: LiveWaveformWidget(isRecording: _isRecording),
              ),
              const SizedBox(height: 16),
              // Timer & Status Text
              Center(
                child: Column(
                  children: [
                    Text(
                      _isEvaluating
                          ? 'Đang phân tích phát âm & độ trôi chảy...'
                          : _isRecording
                              ? '00:${_secondsRecorded.toString().padLeft(2, '0')} / 00:${_prompt.targetTimeSeconds}'
                              : 'Chạm micro để bắt đầu nói (${_prompt.targetTimeSeconds}s)',
                      style: TextStyle(
                        fontSize: _isRecording ? 20 : 14,
                        fontWeight: _isRecording ? FontWeight.bold : FontWeight.w500,
                        color: _isRecording ? AppColors.primaryLight : AppColors.textSecondary,
                      ),
                    ),
                    if (_isRecording)
                      const Padding(
                        padding: EdgeInsets.only(top: 4.0),
                        child: Text(
                          'Chạm lại để hoàn tất và nhận nhận xét',
                          style: TextStyle(fontSize: 12, color: AppColors.textTertiary),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              // Mic Button
              Center(
                child: _isEvaluating
                    ? const SizedBox(
                        width: 72,
                        height: 72,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                        ),
                      )
                    : GestureDetector(
                        onTap: _toggleRecording,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _isRecording ? AppColors.primaryDark : AppColors.primary,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.primary.withOpacity(_isRecording ? 0.6 : 0.3),
                                blurRadius: _isRecording ? 24 : 12,
                                spreadRadius: _isRecording ? 6 : 2,
                              ),
                            ],
                          ),
                          child: Icon(
                            _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
