import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';
import 'game_result_dialog.dart';

class _ReviewQuestion {
  final WeakWordEntry entry;
  final List<String> options;

  const _ReviewQuestion({
    required this.entry,
    required this.options,
  });
}

class SmartReviewScreen extends StatefulWidget {
  const SmartReviewScreen({super.key});

  @override
  State<SmartReviewScreen> createState() => _SmartReviewScreenState();
}

class _SmartReviewScreenState extends State<SmartReviewScreen> {
  final LearningMemoryService _memory = LearningMemoryService.instance;
  bool _isLoading = true;
  List<_ReviewQuestion> _questions = const [];
  int _index = 0;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;
  String? _pickedOption;
  bool _answered = false;
  late DateTime _startedAt;

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    _loadDeck();
  }

  Future<void> _loadDeck() async {
    setState(() => _isLoading = true);
    final weakWords = await _memory.getActiveWeakWords(limit: 12);
    final cefr = LearnerProfileService.instance.current.cefrLevel;
    final pool = await MiniGamesDataset.loadSpeedVocabByCefr(cefr, count: 25);

    final fallbackDistractors = <String>[
      for (final p in pool)
        if ((p['meaning'] ?? '').toString().trim().isNotEmpty)
          (p['meaning'] ?? '').toString().trim(),
      'giải quyết vấn đề',
      'nâng cao nhận thức',
      'phát triển bền vững',
      'thích nghi với thay đổi',
      'trao đổi thông tin',
      'kinh nghiệm thực tế',
    ];

    final rnd = Random();
    final built = <_ReviewQuestion>[];
    for (final entry in weakWords.take(10)) {
      final correct = entry.meaningVi.trim();
      if (correct.isEmpty) continue;
      final candidates = <String>{
        ...weakWords
            .where((other) => other.word != entry.word && other.meaningVi.trim().isNotEmpty)
            .map((other) => other.meaningVi.trim()),
        ...fallbackDistractors,
      }..remove(correct);

      final distractors = candidates.toList()..shuffle(rnd);
      final opts = <String>[correct, ...distractors.take(3)]..shuffle(rnd);
      built.add(_ReviewQuestion(entry: entry, options: opts));
    }

    if (!mounted) return;
    setState(() {
      _questions = built;
      _index = 0;
      _score = 0;
      _combo = 0;
      _maxCombo = 0;
      _pickedOption = null;
      _answered = false;
      _isLoading = false;
      _startedAt = DateTime.now();
    });
  }

  Future<void> _pickOption(String opt) async {
    if (_answered) return;
    final q = _questions[_index];
    final isRight = opt == q.entry.meaningVi.trim();

    setState(() {
      _pickedOption = opt;
      _answered = true;
    });

    if (isRight) {
      final nextCombo = _combo + 1;
      AudioService.playComboHit(nextCombo);
      HapticService.comboHit(nextCombo);
      await _memory.recordCorrect(word: q.entry.word, source: 'SMART_REVIEW');
      setState(() {
        _combo = nextCombo;
        if (nextCombo > _maxCombo) _maxCombo = nextCombo;
        _score += 15;
      });
    } else {
      AudioService.playError();
      HapticService.error();
      await _memory.recordMistake(
        word: q.entry.word,
        meaningVi: q.entry.meaningVi,
        source: q.entry.source,
        cefr: q.entry.cefr,
      );
      setState(() => _combo = 0);
    }

    await Future.delayed(const Duration(milliseconds: 950));
    if (!mounted) return;
    if (_index < _questions.length - 1) {
      setState(() {
        _index++;
        _pickedOption = null;
        _answered = false;
      });
    } else {
      _finishSession();
    }
  }

  Future<void> _finishSession() async {
    final secs = DateTime.now().difference(_startedAt).inSeconds.clamp(5, 1800);
    final res = await ApiClient.submitGameResult(
      gameType: 'SMART_REVIEW',
      score: _score,
      maxCombo: _maxCombo,
      timeSpentSeconds: secs,
    );
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameResultDialog(
        gameTitle: 'Phòng Ôn Từ Yếu',
        score: _score,
        maxCombo: _maxCombo,
        xpEarned: res['xpEarned'] ?? 20,
        onPlayAgain: () {
          Navigator.pop(context);
          _loadDeck();
        },
        onExit: () {
          Navigator.pop(context);
          Navigator.pop(context);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: const Text('Phòng Ôn Từ Yếu (Smart Review)'),
        actions: [
          IconButton(
            tooltip: 'Hướng dẫn ôn tập',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: () => ModeHelpSheet.show(
              context,
              title: 'Hướng dẫn Phòng Ôn Từ Yếu',
              subtitle: 'Hệ thống lặp lại ngắt quãng (SRS) tự động',
              sections: const [
                ModeHelpSection(
                  emoji: '🧠',
                  title: 'Nguồn từ vựng',
                  body: 'Tổng hợp các từ bạn đã chọn nhầm trong Mini-Game hoặc bấm lưu từ mới ở Truyện Song Ngữ.',
                ),
                ModeHelpSection(
                  emoji: '🎓',
                  title: 'Quy tắc Tốt nghiệp từ',
                  body:
                      'Trả lời đúng cùng 1 từ đủ 3 lần liên tiếp để đánh dấu "Đã thuộc vững" và đưa ra khỏi danh sách từ yếu.',
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: c.accentStrong))
          : _questions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified_rounded, size: 64, color: c.success),
                        const SizedBox(height: 14),
                        Text(
                          'Kho từ yếu của bạn đang trống!',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.textPrimary),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Hãy chơi Speed Vocab, Collocation Hunter hoặc bấm lưu từ mới trong Truyện Song Ngữ — mọi từ bạn hay nhầm hoặc quan tâm sẽ tự động tập hợp tại đây để ôn tập.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textMuted, height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Quay lại'),
                        ),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Câu ${_index + 1}/${_questions.length}',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.textPrimary),
                            ),
                            Text(
                              'Điểm: $_score • Combo x$_combo',
                              style: TextStyle(
                                color: c.accentStrong,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: (_index + 1) / _questions.length,
                          backgroundColor: c.borderSoft,
                          color: c.primaryAction,
                          minHeight: 7,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: c.borderCard),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.warning.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Nguồn: ${_questions[_index].entry.source} • ${_questions[_index].entry.cefr}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: c.warning,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(Icons.volume_up_rounded, color: c.accentStrong),
                                    onPressed: () => AudioService.speak(_questions[_index].entry.word),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                _questions[_index].entry.word,
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Đúng ${_questions[_index].entry.streakCorrect}/3 lần để tốt nghiệp từ này',
                                style: TextStyle(fontSize: 12, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        ..._questions[_index].options.map((opt) {
                          final isRight = opt == _questions[_index].entry.meaningVi.trim();
                          final isPicked = opt == _pickedOption;
                          Color bg = c.surface;
                          Color border = c.borderCard;
                          if (_answered) {
                            if (isRight) {
                              bg = c.success.withValues(alpha: 0.14);
                              border = c.success;
                            } else if (isPicked) {
                              bg = c.error.withValues(alpha: 0.14);
                              border = c.error;
                            }
                          }
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _pickOption(opt),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: border, width: 1.4),
                                ),
                                child: Text(
                                  opt,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
    );
  }
}
