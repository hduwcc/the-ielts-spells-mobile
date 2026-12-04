import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../models/speaking_models.dart';

class AiFeedbackSheet extends StatefulWidget {
  final SpeakingAiFeedback feedback;
  final VoidCallback onClose;
  final String? recordedAudioUrl;

  const AiFeedbackSheet({
    super.key,
    required this.feedback,
    required this.onClose,
    this.recordedAudioUrl,
  });

  @override
  State<AiFeedbackSheet> createState() => _AiFeedbackSheetState();
}

class _AiFeedbackSheetState extends State<AiFeedbackSheet> {
  final AudioPlayer _playbackPlayer = AudioPlayer();
  StreamSubscription<void>? _completeSub;
  bool _isPlaying = false;
  String? _speakingWord;

  @override
  void initState() {
    super.initState();
    _completeSub = _playbackPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() => _isPlaying = false);
      }
    });
  }

  @override
  void dispose() {
    _completeSub?.cancel();
    unawaited(_playbackPlayer.dispose());
    unawaited(AudioService.stopSpeaking());
    super.dispose();
  }

  Future<void> _pronounceWord(String word) async {
    final clean = word.trim();
    if (clean.isEmpty) return;

    AudioService.unlockOnWebGesture();
    HapticService.selection();

    if (_isPlaying) {
      await _playbackPlayer.stop();
    }
    if (!mounted) return;
    setState(() {
      _isPlaying = false;
      _speakingWord = clean;
    });

    try {
      await AudioService.speakAndWait(
        clean,
        interrupt: true,
        awaitCompletion: true,
      );
    } finally {
      if (mounted && _speakingWord == clean) {
        setState(() => _speakingWord = null);
      }
    }
  }

  Future<void> _togglePlayback() async {
    final url = widget.recordedAudioUrl;
    if (url == null || url.isEmpty) return;

    if (_speakingWord != null) {
      unawaited(AudioService.stopSpeaking());
      if (mounted) setState(() => _speakingWord = null);
    }

    if (_isPlaying) {
      await _playbackPlayer.stop();
      if (mounted) setState(() => _isPlaying = false);
      return;
    }

    try {
      setState(() => _isPlaying = true);
      final source = (kIsWeb || url.startsWith('http') || url.startsWith('blob:'))
          ? UrlSource(url)
          : DeviceFileSource(url);
      await _playbackPlayer.play(source);
    } catch (_) {
      if (mounted) setState(() => _isPlaying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final feedback = widget.feedback;
    final hasRecordedAudio =
        widget.recordedAudioUrl != null && widget.recordedAudioUrl!.trim().isNotEmpty;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: c.borderSoft,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Đánh giá AI Speaking',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, color: c.textMuted),
              ),
            ],
          ),
          const SizedBox(height: 14),
          AppStatStrip(
            items: [
              AppStatItem(
                label: 'TỔNG ĐIỂM',
                value: feedback.overallScore.toStringAsFixed(1),
                accent: c.speakingAccent,
              ),
              AppStatItem(
                label: 'PHÁT ÂM',
                value: feedback.pronunciationScore.toStringAsFixed(1),
                accent: c.gold,
              ),
              AppStatItem(
                label: 'TRÔI CHẢY',
                value: feedback.fluencyScore.toStringAsFixed(1),
                accent: c.success,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: ListView(
              children: [
                if (hasRecordedAudio) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: c.speakingAccent.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.speakingAccent.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: _togglePlayback,
                          icon: Icon(
                            _isPlaying ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                            color: c.speakingAccent,
                            size: 32,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _isPlaying ? 'Đang phát lại bài nói của bạn...' : 'Nghe lại bản ghi âm của bạn',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                Text(
                  'Bản gỡ băng bài nói của bạn:',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.canvas,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.borderCard),
                  ),
                  child: Text(
                    '"${feedback.transcript}"',
                    style: TextStyle(
                      fontSize: 14,
                      fontStyle: FontStyle.italic,
                      height: 1.45,
                      color: c.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                if (feedback.mispronouncedWords.isNotEmpty) ...[
                  Text(
                    'Từ cần sửa phát âm:',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: c.error,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...feedback.mispronouncedWords.map((item) {
                    final isSpeakingThis = _speakingWord == item.word.trim();
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.error.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSpeakingThis
                              ? c.error
                              : c.error.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconButton(
                            onPressed: () => _pronounceWord(item.word),
                            tooltip: 'Nghe phát âm mẫu',
                            padding: const EdgeInsets.all(6),
                            constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                            style: IconButton.styleFrom(
                              backgroundColor: c.error.withValues(alpha: isSpeakingThis ? 0.2 : 0.1),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: Icon(
                              isSpeakingThis ? Icons.graphic_eq_rounded : Icons.volume_up_rounded,
                              color: c.error,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      item.word,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                        color: c.error,
                                      ),
                                    ),
                                    Text(
                                      item.ipa,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.tip,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 14),
                ],
                Text(
                  'Nhận xét của AI:',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  feedback.shortFeedbackVi,
                  style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.4),
                ),
                const SizedBox(height: 18),
                if (feedback.upgradedSampleBand75.trim().isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.gold.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.gold.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.stars_rounded, color: c.gold, size: 20),
                            const SizedBox(width: 6),
                            Text(
                              'Gợi ý nâng cấp Band 7.5+:',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: c.gold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          feedback.upgradedSampleBand75,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontStyle: FontStyle.italic,
                            height: 1.4,
                            color: c.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: widget.onClose,
              child: const Text('Hoàn tất bài luyện nói'),
            ),
          ),
        ],
      ),
    );
  }
}
