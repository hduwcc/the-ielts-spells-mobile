import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../../core/network/mock_data.dart';
import '../../friends/services/challenge_invite_watcher.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/speaking_models.dart';
import '../services/quick_speaking_audio_helper.dart';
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
  SpeakingPrompt? _remotePrompt;
  SpeakingPrompt get _prompt => _remotePrompt ?? _promptBank[_promptIndex];

  final TextEditingController _speechController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final ValueNotifier<double> _amplitudeNotifier = ValueNotifier<double>(0.0);
  StreamSubscription<Amplitude>? _ampSub;
  String? _lastRecordingPath;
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
    unawaited(_loadRemotePrompt());
    ChallengeInviteWatcher.instance.setActivityStatus(
      'IN_PRACTICE',
      autoDeclineReason: 'Mình đang bận luyện nói IELTS, hẹn bạn lúc khác nhé!',
    );
  }

  Future<void> _loadRemotePrompt({String? excludeId}) async {
    if (AuthService.isTestEnvironment || !AuthService.isAuthenticated) return;
    final cefrCode = LearnerProfileService.instance.current.cefrLevel.name.toUpperCase();
    final data = await ApiClient.getQuickSpeakingPrompt(
      cefrLevel: cefrCode,
      excludeId: excludeId,
    );
    if (data != null && mounted) {
      setState(() {
        _remotePrompt = SpeakingPrompt.fromJson(data);
      });
    }
  }

  @override
  void dispose() {
    ChallengeInviteWatcher.instance.setActivityStatus('ONLINE');
    _recordTimer?.cancel();
    _ampSub?.cancel();
    _amplitudeNotifier.dispose();
    _speechController.dispose();
    if (!AuthService.isTestEnvironment) {
      unawaited(_recorder.dispose());
    }
    super.dispose();
  }

  void _toggleRecording() {
    if (_isRecording) {
      _stopRecordingAndEvaluate();
    } else {
      _startRecording();
    }
  }

  void _showMicError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
      ),
    );
  }

  Future<AudioEncoder> _resolveRecorderEncoder() async {
    if (!kIsWeb) {
      return AudioEncoder.aacLc;
    }
    // Prefer native browser MediaRecorder codecs (O(1) Blob chunks) to avoid
    // record_web WavEncoder's O(N^2) per-chunk array copying on long recordings.
    if (await _recorder.isEncoderSupported(AudioEncoder.opus)) {
      return AudioEncoder.opus;
    }
    if (await _recorder.isEncoderSupported(AudioEncoder.aacLc)) {
      return AudioEncoder.aacLc;
    }
    return AudioEncoder.wav;
  }

  Future<void> _startRecording() async {
    _lastRecordingPath = null;
    if (!AuthService.isTestEnvironment) {
      try {
        final hasPermission = await _recorder.hasPermission();
        if (!hasPermission) {
          _showMicError('Vui lòng cấp quyền Micro để thu âm bài nói thực tế.');
          return;
        }
        final outPath = await buildQuickSpeakingRecordingPath();
        final encoder = await _resolveRecorderEncoder();
        await _recorder.start(
          RecordConfig(
            encoder: encoder,
            bitRate: 48000,
            sampleRate: 16000,
            numChannels: 1,
            autoGain: true,
            echoCancel: true,
            noiseSuppress: true,
          ),
          path: outPath,
        );
        _lastRecordingPath = outPath;
        await _ampSub?.cancel();
        _ampSub = _recorder
            .onAmplitudeChanged(const Duration(milliseconds: 120))
            .listen((amp) {
          if (!mounted || !_isRecording) return;
          final normalized = ((amp.current + 60.0) / 60.0).clamp(0.0, 1.0);
          _amplitudeNotifier.value = normalized;
        });
      } catch (e) {
        _showMicError('Không thể khởi động Micro ($e). Vui lòng kiểm tra thiết bị thu âm.');
        return;
      }
    }

    HapticService.heavy();
    AudioService.playComboHit(1);

    if (!mounted) return;
    _amplitudeNotifier.value = 0.0;
    setState(() {
      _isRecording = true;
      _secondsRecorded = 0;
    });

    _recordTimer?.cancel();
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
    await _ampSub?.cancel();
    _ampSub = null;
    HapticService.medium();

    String? recordedPath = _lastRecordingPath;
    if (!AuthService.isTestEnvironment) {
      try {
        recordedPath = await _recorder.stop() ?? _lastRecordingPath;
      } catch (e) {
        _amplitudeNotifier.value = 0.0;
        if (mounted) {
          setState(() {
            _isRecording = false;
          });
        }
        _showMicError('Lỗi khi dừng ghi âm: $e');
        return;
      }
    }

    final customSpeech = _speechController.text.trim();
    if (_secondsRecorded < 2 && customSpeech.isEmpty) {
      _amplitudeNotifier.value = 0.0;
      setState(() {
        _isRecording = false;
      });
      _showMicError('Bài nói quá ngắn! Vui lòng nói tối thiểu 2 giây hoặc nhập nội dung bài nói.');
      return;
    }

    _amplitudeNotifier.value = 0.0;
    setState(() {
      _isRecording = false;
      _isEvaluating = true;
    });

    try {
      final audioPayload = await readQuickSpeakingAudioPayload(recordedPath);
      final hasRealAudio = audioPayload.base64Data != null && audioPayload.base64Data!.isNotEmpty;
      if (!AuthService.isTestEnvironment && !hasRealAudio && customSpeech.isEmpty) {
        setState(() => _isEvaluating = false);
        _showMicError('Không thu được dữ liệu âm thanh thực tế từ Micro. Vui lòng nói rõ hơn và thử lại.');
        return;
      }

      final response = await ApiClient.evaluateQuickSpeaking(
        questionPrompt: _prompt.questionPrompt,
        audioPath: recordedPath ?? '',
        durationSeconds: _secondsRecorded > 0 ? _secondsRecorded : 30,
        speechText: customSpeech.isNotEmpty ? customSpeech : null,
        audioBase64: audioPayload.base64Data,
        audioMimeType: audioPayload.mimeType,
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
          recordedAudioUrl: recordedPath,
          onClose: () {
            Navigator.pop(context); // close sheet
            Navigator.pop(context); // close speaking screen back to home
          },
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isEvaluating = false;
        });
        final msg = e.toString().replaceFirst('Exception: ', '').trim();
        _showMicError(msg.isNotEmpty ? msg : 'Không thể chấm điểm bài nói từ AI. Vui lòng thử lại!');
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
          IconButton(
            tooltip: 'Hướng dẫn chấm điểm AI',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => ModeHelpSheet.show(
              context,
              title: 'Hướng dẫn Luyện Nói Phản Xạ',
              subtitle: 'Đánh giá Band IELTS qua giọng nói thật',
              sections: const [
                ModeHelpSection(
                  emoji: '🎙️',
                  title: 'Ghi âm & Chấm điểm thực',
                  body:
                      'Bấm Micro để trả lời trong ~45 giây (ưu tiên sử dụng ít nhất 2-3 từ khóa gợi ý). Hệ thống AI sẽ bóc băng thật để chấm Độ trôi chảy, Phát âm và Từ vựng.',
                ),
                ModeHelpSection(
                  emoji: '💎',
                  title: 'Lưu ý Micro trên Web',
                  body:
                      'Cấp quyền Micro cho trình duyệt và nói rõ câu trả lời hoàn chỉnh để AI nhận diện chính xác và đề xuất bản nâng cấp Band 7.5+.',
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: () {
              HapticService.selection();
              final currentId = _prompt.id;
              setState(() {
                _remotePrompt = null;
                _promptIndex = (_promptIndex + 1) % _promptBank.length;
                _speechController.clear();
              });
              unawaited(_loadRemotePrompt(excludeId: currentId));
            },
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            label: const Text('Đổi đề'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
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
              const SizedBox(height: 24),
              // Waveform Display
              Center(
                child: RepaintBoundary(
                  child: ValueListenableBuilder<double>(
                    valueListenable: _amplitudeNotifier,
                    builder: (_, amp, __) => LiveWaveformWidget(
                      isRecording: _isRecording,
                      amplitudeLevel: amp,
                    ),
                  ),
                ),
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
