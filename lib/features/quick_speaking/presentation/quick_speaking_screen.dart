import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/app_ui_kit.dart';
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

class _QuickSpeakingScreenState extends State<QuickSpeakingScreen>
    with WidgetsBindingObserver {
  static final List<SpeakingPrompt> _promptBank = [
    SpeakingPrompt.fromJson(MockData.quickSpeakingDailyPrompt),
    SpeakingPrompt(
      id: 'qs_a2_routine',
      topicCategory: 'A2 • Đời sống hàng ngày',
      questionPrompt:
          'Describe your favorite time of day and what you usually do then.',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'morning routine',
        'refreshing',
        'peaceful',
        'energized'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_b1_tech',
      topicCategory: 'B1 • Công nghệ & Học tập',
      questionPrompt:
          'How has technology changed the way young people learn English today?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'interactive apps',
        'instant feedback',
        'accessible',
        'micro-learning'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_b2_travel',
      topicCategory: 'B2 • Du lịch & Văn hóa',
      questionPrompt:
          'Do you prefer traveling alone or with friends? Explain your reasons.',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'spontaneous',
        'broaden horizons',
        'shared memories',
        'flexibility'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_c1_work',
      topicCategory: 'C1 • Nghề nghiệp & Xã hội',
      questionPrompt:
          'Should companies prioritize remote work flexibility or in-person collaboration?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'work-life balance',
        'synergy',
        'autonomous',
        'hybrid model'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_a1_hobby',
      topicCategory: 'A1 • Sở thích cuối tuần',
      questionPrompt:
          'What do you usually enjoy doing in your free time on weekends?',
      targetTimeSeconds: 45,
      suggestedKeywords: ['relaxing', 'hang out', 'listen to music', 'outdoor'],
    ),
    SpeakingPrompt(
      id: 'qs_a2_weather',
      topicCategory: 'A2 • Thời tiết & Mùa',
      questionPrompt: 'Which season of the year do you like best and why?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'mild weather',
        'cool breeze',
        'pleasant',
        'outdoor activities'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_b1_music',
      topicCategory: 'B1 • Âm nhạc & Cảm xúc',
      questionPrompt:
          'How does listening to music help people concentrate or reduce stress?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'unwind',
        'uplifting',
        'focus better',
        'emotional balance'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_b2_env',
      topicCategory: 'B2 • Môi trường & Thói quen xanh',
      questionPrompt:
          'What small daily habits can individuals adopt to reduce plastic waste?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'reusable bags',
        'sustainable',
        'carbon footprint',
        'raise awareness'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_c1_ai',
      topicCategory: 'C1 • Trí tuệ nhân tạo & Giáo dục',
      questionPrompt:
          'How can universities ensure AI tools enhance rather than replace genuine learning?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'critical inquiry',
        'academic integrity',
        'augment',
        'pedagogical'
      ],
    ),
    SpeakingPrompt(
      id: 'qs_c2_media',
      topicCategory: 'C2 • Truyền thông & Tư duy phản biện',
      questionPrompt:
          'To what extent do short-form social media videos undermine sustained attention spans?',
      targetTimeSeconds: 45,
      suggestedKeywords: [
        'cognitive fragmentation',
        'instant gratification',
        'deep reading',
        'mitigate'
      ],
    ),
  ];

  int _promptIndex = 0;
  final Set<String> _recentPromptIds = <String>{};
  SpeakingPrompt? _remotePrompt;
  SpeakingPrompt get _prompt => _remotePrompt ?? _promptBank[_promptIndex];

  final TextEditingController _speechController = TextEditingController();
  final AudioRecorder _recorder = AudioRecorder();
  final ValueNotifier<double> _amplitudeNotifier = ValueNotifier<double>(0.0);
  StreamSubscription<Amplitude>? _ampSub;
  String? _lastRecordingPath;
  bool _isRecording = false;
  bool _isEvaluating = false;
  bool _isChangingRecording = false;
  bool _isAppActive = true;
  int _secondsRecorded = 0;
  Timer? _recordTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
    final cefrCode =
        LearnerProfileService.instance.current.cefrLevel.name.toUpperCase();
    final data = await ApiClient.getQuickSpeakingPrompt(
      cefrLevel: cefrCode,
      excludeId: excludeId,
    );
    if (data != null &&
        mounted &&
        !_isRecording &&
        !_isEvaluating &&
        !_isChangingRecording) {
      setState(() {
        _remotePrompt = SpeakingPrompt.fromJson(data);
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  Future<void> _toggleRecording() async {
    if (_isChangingRecording || _isEvaluating || !_isAppActive) return;
    _isChangingRecording = true;
    try {
      if (_isRecording) {
        await _stopRecordingAndEvaluate();
      } else {
        await _startRecording();
      }
    } finally {
      _isChangingRecording = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppActive = true;
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _isAppActive = false;
      if (_isRecording && !_isChangingRecording) {
        unawaited(_interruptRecording());
      }
    }
  }

  Future<void> _interruptRecording() async {
    _isChangingRecording = true;
    _recordTimer?.cancel();
    setState(() => _isRecording = false);
    try {
      await _ampSub?.cancel();
      _ampSub = null;
      if (!AuthService.isTestEnvironment) await _recorder.cancel();
    } catch (_) {
      // The OS may already have released the microphone while backgrounding.
    } finally {
      _isChangingRecording = false;
      if (mounted) {
        _amplitudeNotifier.value = 0.0;
        _showMicError(
            'Thu âm đã dừng khi ứng dụng vào nền. Vui lòng thu lại bài nói.');
      }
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
        if (!mounted || !_isAppActive) return;
        if (!hasPermission) {
          _showMicError('Vui lòng cấp quyền Micro để thu âm bài nói thực tế.');
          return;
        }
        final outPath = await buildQuickSpeakingRecordingPath();
        final encoder = await _resolveRecorderEncoder();
        if (!mounted || !_isAppActive) return;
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
        if (!mounted || !_isAppActive) {
          await _recorder.cancel();
          return;
        }
        _lastRecordingPath = outPath;
        await _ampSub?.cancel();
        if (!mounted || !_isAppActive) {
          await _recorder.cancel();
          return;
        }
        _ampSub = _recorder
            .onAmplitudeChanged(const Duration(milliseconds: 120))
            .listen((amp) {
          if (!mounted || !_isRecording) return;
          final normalized = ((amp.current + 60.0) / 60.0).clamp(0.0, 1.0);
          _amplitudeNotifier.value = normalized;
        });
      } catch (e) {
        _showMicError(
            'Không thể khởi động Micro ($e). Vui lòng kiểm tra thiết bị thu âm.');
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
        unawaited(_toggleRecording());
      }
    });
  }

  Future<void> _stopRecordingAndEvaluate() async {
    _recordTimer?.cancel();
    await _ampSub?.cancel();
    if (!mounted) return;
    _ampSub = null;
    HapticService.medium();

    String? recordedPath = _lastRecordingPath;
    if (!AuthService.isTestEnvironment) {
      try {
        recordedPath = await _recorder.stop() ?? _lastRecordingPath;
      } catch (e) {
        if (mounted) {
          _amplitudeNotifier.value = 0.0;
          setState(() {
            _isRecording = false;
          });
        }
        _showMicError('Lỗi khi dừng ghi âm: $e');
        return;
      }
    }

    if (!mounted) return;
    final customSpeech = _speechController.text.trim();
    if (_secondsRecorded < 2 && customSpeech.isEmpty) {
      _amplitudeNotifier.value = 0.0;
      setState(() {
        _isRecording = false;
      });
      _showMicError(
          'Bài nói quá ngắn! Vui lòng nói tối thiểu 2 giây hoặc nhập nội dung bài nói.');
      return;
    }

    _amplitudeNotifier.value = 0.0;
    setState(() {
      _isRecording = false;
      _isEvaluating = true;
    });

    try {
      final audioPayload = await readQuickSpeakingAudioPayload(recordedPath);
      if (!mounted) return;
      final hasRealAudio = audioPayload.base64Data != null &&
          audioPayload.base64Data!.isNotEmpty;
      if (!AuthService.isTestEnvironment &&
          !hasRealAudio &&
          customSpeech.isEmpty) {
        setState(() => _isEvaluating = false);
        _showMicError(
            'Không thu được dữ liệu âm thanh thực tế từ Micro. Vui lòng nói rõ hơn và thử lại.');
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
        _showMicError(msg.isNotEmpty
            ? msg
            : 'Không thể chấm điểm bài nói từ AI. Vui lòng thử lại!');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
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
            onPressed: _isRecording || _isEvaluating || _isChangingRecording
                ? null
                : () {
                    if (_isRecording || _isEvaluating || _isChangingRecording) {
                      return;
                    }
                    HapticService.selection();
                    _recentPromptIds.add(_prompt.id);
                    if (_recentPromptIds.length > 6) {
                      _recentPromptIds.remove(_recentPromptIds.first);
                    }
                    final excludeArg = _recentPromptIds.join(',');
                    setState(() {
                      _remotePrompt = null;
                      _promptIndex = (_promptIndex + 1) % _promptBank.length;
                      _speechController.clear();
                    });
                    unawaited(_loadRemotePrompt(excludeId: excludeArg));
                  },
            icon: const Icon(Icons.shuffle_rounded, size: 18),
            label: const Text('Đổi đề'),
          ),
        ],
      ),
      bottomNavigationBar: AppBottomActionDock(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              child: ValueListenableBuilder<double>(
                valueListenable: _amplitudeNotifier,
                builder: (_, amp, __) => LiveWaveformWidget(
                  isRecording: _isRecording,
                  amplitudeLevel: amp,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _isEvaluating
                  ? 'Đang phân tích phát âm & độ trôi chảy...'
                  : _isRecording
                      ? '00:${_secondsRecorded.toString().padLeft(2, '0')} / 00:${_prompt.targetTimeSeconds}'
                      : 'Chạm micro để bắt đầu nói (${_prompt.targetTimeSeconds}s)',
              style: TextStyle(
                fontSize: _isRecording ? 19 : 13.5,
                fontWeight: _isRecording ? FontWeight.w700 : FontWeight.w600,
                fontFeatures: AppTypography.tabular,
                color: _isRecording ? c.primaryAction : c.textMuted,
              ),
            ),
            if (_isRecording)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Chạm lại để hoàn tất và nhận nhận xét',
                  style: TextStyle(fontSize: 12, color: c.textSoft),
                ),
              ),
            const SizedBox(height: 12),
            Center(
              child: _isEvaluating
                  ? SizedBox(
                      width: 68,
                      height: 68,
                      child: CircularProgressIndicator(
                        strokeWidth: 3,
                        valueColor:
                            AlwaysStoppedAnimation<Color>(c.primaryAction),
                      ),
                    )
                  : GestureDetector(
                      onTap: _toggleRecording,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              _isRecording ? c.accentStrong : c.primaryAction,
                          boxShadow: [
                            BoxShadow(
                              color: c.primaryAction
                                  .withOpacity(_isRecording ? 0.5 : 0.25),
                              blurRadius: _isRecording ? 22 : 12,
                              spreadRadius: _isRecording ? 4 : 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          _isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                          color: Colors.white,
                          size: 36,
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Topic Category Badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: c.speakingSoft,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _prompt.topicCategory,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: c.speakingAccent,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Daily Question Stage
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder<LearnerProfile>(
                      valueListenable:
                          LearnerProfileService.instance.profileNotifier,
                      builder: (_, profile, __) {
                        final mentor = profile.mentor;
                        return Row(
                          children: [
                            SpellieMascotWidget(
                              kind: profile.mascotKind,
                              pose: (_isRecording || _isEvaluating)
                                  ? MascotPose.speaking
                                  : MascotPose.ieltsListening,
                              size: 46,
                              animateFloat: false,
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
                                      fontWeight: FontWeight.w700,
                                      color: mentor.accentColor,
                                    ),
                                  ),
                                  Text(
                                    'Câu hỏi hôm nay (Part 1)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: c.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _prompt.questionPrompt,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.4,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Từ khóa gợi ý Band 7.0+:',
                      style: TextStyle(
                          fontSize: 12,
                          color: c.gold,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _prompt.suggestedKeywords.map((kw) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: c.goldSoft,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: c.gold.withOpacity(0.35)),
                          ),
                          child: Text(
                            kw,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: c.textPrimary),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Secondary / Accessibility Transcript Input
              TextField(
                controller: _speechController,
                maxLines: 2,
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText:
                      'Hoặc nhập nhanh nội dung câu trả lời (nếu không bật mic)...',
                  hintStyle: TextStyle(fontSize: 12.5, color: c.textSoft),
                  prefixIcon: Icon(Icons.edit_note_rounded,
                      color: c.accentStrong, size: 22),
                  filled: true,
                  fillColor: c.surface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
