import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../notifications/services/notification_center_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';

class _ReviewQuestion {
  final WeakWordEntry entry;
  final List<String> options;

  const _ReviewQuestion({
    required this.entry,
    required this.options,
  });
}

class _SessionWordOutcome {
  final String word;
  final bool wasCorrect;
  final bool graduated;
  final int nextStreak;

  const _SessionWordOutcome({
    required this.word,
    required this.wasCorrect,
    required this.graduated,
    required this.nextStreak,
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
  int _correctCount = 0;
  bool _isMistakeDrillMode = false;
  final List<WeakWordEntry> _wrongEntries = [];
  final Set<String> _graduatedWords = {};
  final List<_SessionWordOutcome> _outcomes = [];
  String? _pickedOption;
  bool _answered = false;
  late DateTime _startedAt;

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    _loadDeck();
  }

  Future<List<_ReviewQuestion>> _buildQuestionsFromEntries(
    List<WeakWordEntry> targetEntries,
  ) async {
    final allWeak = await _memory.getActiveWeakWords(limit: 30);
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
    for (final entry in targetEntries) {
      final correct = entry.meaningVi.trim();
      if (correct.isEmpty) continue;
      final candidates = <String>{
        ...allWeak
            .where((other) => other.word != entry.word && _isValidVocabReviewEntry(other))
            .map((other) => other.meaningVi.trim()),
        ...fallbackDistractors,
      }..remove(correct);

      final distractors = candidates.toList()..shuffle(rnd);
      final opts = <String>[correct, ...distractors.take(3)]..shuffle(rnd);
      built.add(_ReviewQuestion(entry: entry, options: opts));
    }
    return built;
  }

  bool _isValidVocabReviewEntry(WeakWordEntry e) {
    final src = e.source.toUpperCase();
    if (src == 'GRAMMAR') return false;
    final meaning = e.meaningVi.trim();
    if (meaning.isEmpty) return false;
    if (meaning == 'Cụm từ cố định (Collocation)') return false;
    if (e.word.contains('→')) return false;
    return true;
  }

  Future<void> _loadDeck() async {
    setState(() => _isLoading = true);
    final rawWeak = await _memory.getActiveWeakWords(limit: 30);
    final weakWords = rawWeak.where(_isValidVocabReviewEntry).take(10).toList();
    final built = await _buildQuestionsFromEntries(weakWords);
    if (!mounted) return;
    _resetSessionState(built, mistakeDrill: false);
  }

  Future<void> _startMistakeDrill(List<WeakWordEntry> missedEntries) async {
    setState(() => _isLoading = true);
    final built = await _buildQuestionsFromEntries(missedEntries);
    if (!mounted) return;
    _resetSessionState(built, mistakeDrill: true);
  }

  void _resetSessionState(List<_ReviewQuestion> built, {required bool mistakeDrill}) {
    setState(() {
      _questions = built;
      _index = 0;
      _score = 0;
      _combo = 0;
      _maxCombo = 0;
      _correctCount = 0;
      _isMistakeDrillMode = mistakeDrill;
      _wrongEntries.clear();
      _graduatedWords.clear();
      _outcomes.clear();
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
      final graduatedNow = await _memory.recordCorrect(
        word: q.entry.word,
        source: 'SMART_REVIEW',
      );
      final nextStreak = (q.entry.streakCorrect + 1).clamp(1, 3);
      if (graduatedNow || nextStreak >= 3) {
        _graduatedWords.add(q.entry.word);
      }
      _outcomes.add(
        _SessionWordOutcome(
          word: q.entry.word,
          wasCorrect: true,
          graduated: graduatedNow || nextStreak >= 3,
          nextStreak: nextStreak,
        ),
      );
      setState(() {
        _correctCount++;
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
      final alreadyQueued = _wrongEntries.any(
        (e) => e.word.toLowerCase() == q.entry.word.toLowerCase(),
      );
      if (!alreadyQueued) {
        _wrongEntries.add(q.entry.copyWith(streakCorrect: 0));
      }
      _outcomes.add(
        _SessionWordOutcome(
          word: q.entry.word,
          wasCorrect: false,
          graduated: false,
          nextStreak: 0,
        ),
      );
      setState(() => _combo = 0);
    }

    await Future.delayed(const Duration(milliseconds: 900));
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
    await ApiClient.submitGameResult(
      gameType: 'SMART_REVIEW',
      score: _score,
      maxCombo: _maxCombo,
      timeSpentSeconds: secs,
    );
    await DailyRoutineService.instance.markStepCompleted('GAME');

    final remainingWeak = await _memory.getActiveWeakWords(limit: 50);
    final schedule = await NotificationCenterService.instance.getSchedule();
    final missedSnapshot = List<WeakWordEntry>.from(_wrongEntries);
    final outcomesSnapshot = List<_SessionWordOutcome>.from(_outcomes);
    final graduatedCount = _graduatedWords.length;

    if (!mounted) return;
    AudioService.playLevelUp();
    HapticService.heavy();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => _SmartReviewWrapUpDialog(
        isMistakeDrillMode: _isMistakeDrillMode,
        totalQuestions: _questions.length,
        correctCount: _correctCount,
        graduatedCount: graduatedCount,
        remainingWeakCount: remainingWeak.length,
        missedEntries: missedSnapshot,
        outcomes: outcomesSnapshot,
        reminderTime: schedule.preferredStudyTime,
        onDrillMissed: missedSnapshot.isEmpty
            ? null
            : () {
                Navigator.pop(dialogCtx);
                _startMistakeDrill(missedSnapshot);
              },
        onContinueNextRound: remainingWeak.isEmpty
            ? null
            : () {
                Navigator.pop(dialogCtx);
                _loadDeck();
              },
        onExit: () {
          Navigator.pop(dialogCtx);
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
        title: Text(_isMistakeDrillMode ? 'Sửa lỗi tức thì' : 'Phòng Ôn Từ Yếu (Smart Review)'),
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
                            Row(
                              children: [
                                if (_isMistakeDrillMode) ...[
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    margin: const EdgeInsets.only(right: 8),
                                    decoration: BoxDecoration(
                                      color: c.warningSoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      'Sửa lỗi',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: c.warning,
                                      ),
                                    ),
                                  ),
                                ],
                                Text(
                                  'Câu ${_index + 1}/${_questions.length}',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.textPrimary),
                                ),
                              ],
                            ),
                            Text(
                              'Đúng: $_correctCount • Combo x$_combo',
                              style: AppTypography.tabularStyle(
                                TextStyle(
                                  color: c.accentStrong,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: (_index + 1) / _questions.length,
                          backgroundColor: c.borderSoft,
                          color: _isMistakeDrillMode ? c.warning : c.primaryAction,
                          minHeight: 7,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        const SizedBox(height: 22),
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: c.surface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                          ),
                          child: Column(
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.warningSoft,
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
                          Color border = c.isDark ? c.borderSubtle : c.borderCard;
                          if (_answered) {
                            if (isRight) {
                              bg = c.successSoft;
                              border = c.success;
                            } else if (isPicked) {
                              bg = c.errorSoft;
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

class _SmartReviewWrapUpDialog extends StatelessWidget {
  final bool isMistakeDrillMode;
  final int totalQuestions;
  final int correctCount;
  final int graduatedCount;
  final int remainingWeakCount;
  final List<WeakWordEntry> missedEntries;
  final List<_SessionWordOutcome> outcomes;
  final String reminderTime;
  final VoidCallback? onDrillMissed;
  final VoidCallback? onContinueNextRound;
  final VoidCallback onExit;

  const _SmartReviewWrapUpDialog({
    required this.isMistakeDrillMode,
    required this.totalQuestions,
    required this.correctCount,
    required this.graduatedCount,
    required this.remainingWeakCount,
    required this.missedEntries,
    required this.outcomes,
    required this.reminderTime,
    required this.onDrillMissed,
    required this.onContinueNextRound,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final profile = LearnerProfileService.instance.current;
    final mentor = profile.mentor;
    final hasMistakes = missedEntries.isNotEmpty;
    final pose = (hasMistakes && correctCount < totalQuestions)
        ? MascotPose.encouraging
        : MascotPose.celebration;

    final String title;
    if (remainingWeakCount == 0) {
      title = 'Tuyệt vời! Sạch bóng từ yếu';
    } else if (isMistakeDrillMode && !hasMistakes) {
      title = 'Đã sửa xong các từ nhầm!';
    } else if (hasMistakes) {
      title = 'Còn ${missedEntries.length} từ cần sửa ngay';
    } else {
      title = 'Hoàn thành vòng ôn tập!';
    }

    final String guidanceText;
    if (remainingWeakCount == 0) {
      guidanceText =
          'Toàn bộ từ yếu đã đạt mốc 3/3 đúng liên tiếp. Bạn có thể chuyển sang bước tiếp theo trong Lộ trình ngày.';
    } else if (hasMistakes) {
      guidanceText =
          'Theo cơ chế sửa lỗi tức thì, bạn nên ôn lại ngay ${missedEntries.length} từ vừa nhầm để não ghi nhớ chuẩn nghĩa.';
    } else {
      guidanceText =
          'Các từ chưa tốt nghiệp đã tiến thêm 1 bậc (1/3 hoặc 2/3). Bạn có thể làm tiếp lượt mới hoặc để ${mentor.name} nhắc lúc $reminderTime.';
    }

    return PopScope(
      canPop: false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        backgroundColor: c.surface,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: SpellieMascotWidget(kind: profile.mascotKind, pose: pose, size: 88),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18.5,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 14),
              AppStatStrip(
                items: [
                  AppStatItem(
                    label: 'Đúng phiên này',
                    value: '$correctCount/$totalQuestions',
                    accent: c.success,
                  ),
                  AppStatItem(
                    label: 'Tốt nghiệp 3/3',
                    value: '$graduatedCount từ',
                    accent: c.accentStrong,
                  ),
                  AppStatItem(
                    label: 'Còn củng cố',
                    value: '$remainingWeakCount từ',
                    accent: remainingWeakCount == 0 ? c.success : c.warning,
                  ),
                ],
              ),
              if (outcomes.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Tiến độ ghi nhớ trong lượt vừa rồi:',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textMuted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: outcomes.take(6).map((item) {
                    final Color pillBg;
                    final Color pillFg;
                    final String suffix;
                    if (!item.wasCorrect) {
                      pillBg = c.errorSoft;
                      pillFg = c.error;
                      suffix = 'Nhầm · 0/3';
                    } else if (item.graduated) {
                      pillBg = c.successSoft;
                      pillFg = c.success;
                      suffix = 'Đã thuộc 3/3';
                    } else {
                      pillBg = c.accentSoft;
                      pillFg = c.accentStrong;
                      suffix = '${item.nextStreak}/3';
                    }
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: pillBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${item.word} ($suffix)',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: pillFg,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: hasMistakes ? c.warningSoft : c.canvas,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: hasMistakes ? c.warning.withValues(alpha: 0.4) : c.borderSubtle,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      hasMistakes
                          ? Icons.replay_circle_filled_rounded
                          : (remainingWeakCount == 0
                              ? Icons.verified_rounded
                              : Icons.notifications_active_outlined),
                      size: 18,
                      color: hasMistakes
                          ? c.warning
                          : (remainingWeakCount == 0 ? c.success : c.accentStrong),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        guidanceText,
                        style: TextStyle(fontSize: 12, color: c.textPrimary, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (onDrillMissed != null) ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: c.warning, foregroundColor: const Color(0xFF1E1B18)),
                  onPressed: onDrillMissed,
                  icon: const Icon(Icons.replay_rounded, size: 19),
                  label: Text('Ôn ngay ${missedEntries.length} từ vừa sai'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: onExit,
                  child: Text('Về trang chủ · Còn $remainingWeakCount từ'),
                ),
              ] else if (onContinueNextRound != null) ...[
                ElevatedButton.icon(
                  onPressed: onContinueNextRound,
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: Text('Ôn tiếp lượt mới ($remainingWeakCount từ)'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: onExit,
                  child: Text('Hoàn tất · Nhắc lại lúc $reminderTime'),
                ),
              ] else ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: c.success),
                  onPressed: onExit,
                  icon: const Icon(Icons.check_circle_rounded, size: 19),
                  label: const Text('Hoàn tất · Về trang chủ'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
