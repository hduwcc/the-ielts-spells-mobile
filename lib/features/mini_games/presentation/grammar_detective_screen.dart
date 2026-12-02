import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../gamification/services/economy_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';
import '../models/game_models.dart';
import 'game_result_dialog.dart';

class GrammarDetectiveScreen extends StatefulWidget {
  final GameDifficulty difficulty;
  final CefrLevel? cefrLevel;
  const GrammarDetectiveScreen({
    super.key,
    this.difficulty = GameDifficulty.medium,
    this.cefrLevel,
  });

  @override
  State<GrammarDetectiveScreen> createState() => _GrammarDetectiveScreenState();
}

class _GrammarDetectiveScreenState extends State<GrammarDetectiveScreen> {
  static const int _secondsPerQuestion = 10;
  int _secondsRemaining = _secondsPerQuestion;
  Timer? _countdownTimer;

  late final CefrLevel _activeCefr;
  late final List<GrammarDetectiveItem> _items;

  int _currentIndex = 0;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;

  bool _isAnswered = false;
  int? _selectedTokenIndex;
  final Set<int> _eliminatedIndices = <int>{};
  bool _isUsingHint = false;
  bool _isCorrectChoice = false;

  @override
  void initState() {
    super.initState();
    _activeCefr = widget.cefrLevel ?? widget.difficulty.defaultCefr;
    _items = MiniGamesDataset.getGrammarItemsByCefr(_activeCefr)
        .map((g) => GrammarDetectiveItem.fromJson(g))
        .toList();
    _startQuestionTimer();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startQuestionTimer() {
    _secondsRemaining = _secondsPerQuestion;
    _isAnswered = false;
    _selectedTokenIndex = null;
    _eliminatedIndices.clear();
    _countdownTimer?.cancel();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        _handleTimeOut();
      }
    });
  }

  void _handleTimeOut() {
    _countdownTimer?.cancel();
    if (_isAnswered) return;

    AudioService.playError();
    HapticService.error();

    setState(() {
      _isAnswered = true;
      _combo = 0;
      _isCorrectChoice = false;
    });
  }

  void _onTokenSelected(int index) {
    if (_isAnswered) return;

    _countdownTimer?.cancel();
    final currentItem = _items[_currentIndex];
    final bool isCorrect = index == currentItem.errorIndex;

    setState(() {
      _isAnswered = true;
      _selectedTokenIndex = index;
      _isCorrectChoice = isCorrect;
    });

    if (isCorrect) {
      final newCombo = _combo + 1;
      final newMaxCombo = newCombo > _maxCombo ? newCombo : _maxCombo;
      final int addedScore = 15 + (_secondsRemaining * 2);

      AudioService.playComboHit(newCombo);
      HapticService.comboHit(newCombo);
      LearningMemoryService.instance.recordCorrect(
        word: currentItem.category,
        source: 'GRAMMAR',
      );

      setState(() {
        _combo = newCombo;
        _maxCombo = newMaxCombo;
        _score += addedScore;
      });
    } else {
      AudioService.playError();
      HapticService.error();
      final wrongToken = currentItem.errorIndex < currentItem.tokens.length
          ? currentItem.tokens[currentItem.errorIndex]
          : currentItem.category;
      LearningMemoryService.instance.recordMistake(
        word: '$wrongToken → ${currentItem.correctedToken.isEmpty ? '(bỏ từ)' : currentItem.correctedToken}',
        meaningVi: currentItem.category,
        source: 'GRAMMAR',
        cefr: _activeCefr.code,
      );

      setState(() {
        _combo = 0;
      });
    }
  }

  void _nextQuestion() {
    if (_currentIndex < _items.length - 1) {
      setState(() {
        _currentIndex++;
      });
      _startQuestionTimer();
    } else {
      _endGame();
    }
  }

  Future<void> _useHint() async {
    if (_isAnswered || _isUsingHint || _eliminatedIndices.isNotEmpty || _items.isEmpty) return;
    setState(() => _isUsingHint = true);
    final err = await EconomyService.instance.useArenaHint();
    if (!mounted) return;
    setState(() => _isUsingHint = false);
    if (err != null) {
      AudioService.playError();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.error),
      );
      return;
    }
    final current = _items[_currentIndex];
    final wrongIdx = <int>[
      for (int i = 0; i < current.tokens.length; i++)
        if (i != current.errorIndex) i,
    ]..shuffle(Random());
    final eliminateCount = min(max(2, wrongIdx.length ~/ 2), wrongIdx.length);
    HapticService.medium();
    AudioService.playCardFlip();
    setState(() => _eliminatedIndices.addAll(wrongIdx.take(eliminateCount)));
  }

  void _showHelpSheet() {
    ModeHelpSheet.show(
      context,
      title: 'Hướng dẫn Grammar Detective',
      subtitle: 'Thám tử tìm lỗi sai ngữ pháp • Cấp độ ${_activeCefr.code}',
      sections: const [
        ModeHelpSection(
          emoji: '🕵️',
          title: 'Cách chơi (10 giây / câu)',
          body: 'Đọc câu tiếng Anh và chạm trực tiếp vào từ bị sai ngữ pháp trước khi hết giờ.',
        ),
        ModeHelpSection(
          emoji: '💯',
          title: 'Tính điểm & Combo',
          body: 'Tìm đúng lỗi nhận điểm cộng + chuỗi Combo; chọn nhầm hoặc hết giờ sẽ ngắt Combo và ghi từ vào Ôn Từ Yếu.',
        ),
        ModeHelpSection(
          emoji: '🔍',
          title: 'Gợi ý 50/50 từ Cửa hàng',
          body: 'Bấm 🔍 50/50 để loại bỏ các từ đúng trong câu, thu hẹp phạm vi nghi vấn.',
        ),
      ],
    );
  }

  Future<void> _endGame() async {
    _countdownTimer?.cancel();
    final result = await ApiClient.submitGameResult(
      gameType: 'GRAMMAR_DETECTIVE',
      score: _score,
      maxCombo: _maxCombo,
      timeSpentSeconds: 40,
    );

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameResultDialog(
        gameTitle: 'Grammar Detective',
        score: _score,
        maxCombo: _maxCombo,
        xpEarned: result['xpEarned'] ?? 30,
        onPlayAgain: () {
          Navigator.pop(context);
          setState(() {
            _currentIndex = 0;
            _score = 0;
            _combo = 0;
            _maxCombo = 0;
          });
          _startQuestionTimer();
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
    final currentItem = _items[_currentIndex];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Grammar Detective'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _activeCefr.code,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFB45309)),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Hướng dẫn & Tính điểm',
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: _showHelpSheet,
          ),
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'Câu ${_currentIndex + 1}/${_items.length}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Timer & Score header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('ĐIỂM SỐ', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                      Text(
                        '$_score',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ValueListenableBuilder<EconomyWallet>(
                        valueListenable: EconomyService.instance.walletNotifier,
                        builder: (context, wallet, _) {
                          final canUse = wallet.arenaHints > 0 &&
                              !_isAnswered &&
                              _eliminatedIndices.isEmpty &&
                              !_isUsingHint;
                          return GestureDetector(
                            onTap: _useHint,
                            child: Container(
                              margin: const EdgeInsets.only(right: 10),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: canUse ? const Color(0xFFE0F2FE) : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: canUse ? const Color(0xFF0284C7) : Colors.grey.shade300,
                                ),
                              ),
                              child: Text(
                                '🔍 50/50 (${wallet.arenaHints})',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: canUse ? const Color(0xFF0369A1) : Colors.grey,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      // Circular Countdown Indicator
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 50,
                            height: 50,
                            child: CircularProgressIndicator(
                              value: _secondsRemaining / _secondsPerQuestion,
                              strokeWidth: 4,
                              backgroundColor: AppColors.border,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _secondsRemaining <= 3 ? AppColors.error : AppColors.primary,
                              ),
                            ),
                          ),
                          Text(
                            '$_secondsRemaining',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: _secondsRemaining <= 3 ? AppColors.error : AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 24),
              // Category Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primarySubtle.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  currentItem.category,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryLight,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Chạm trực tiếp vào từ bị lỗi ngữ pháp trong câu sau:',
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 24),
              // Sentence Action Chips
              Wrap(
                spacing: 8,
                runSpacing: 12,
                children: List.generate(currentItem.tokens.length, (index) {
                  final token = currentItem.tokens[index];
                  final isErrorToken = index == currentItem.errorIndex;
                  final isSelected = index == _selectedTokenIndex;
                  final isEliminated = _eliminatedIndices.contains(index);

                  Color chipColor = isEliminated ? Colors.grey.shade100 : AppColors.surface;
                  Color borderColor = isEliminated ? Colors.grey.shade300 : AppColors.border;
                  Color textColor = isEliminated ? Colors.grey.shade400 : AppColors.textPrimary;

                  if (_isAnswered && !isEliminated) {
                    if (isErrorToken) {
                      chipColor = AppColors.error.withOpacity(0.2);
                      borderColor = AppColors.error;
                      textColor = AppColors.error;
                    } else if (isSelected && !isErrorToken) {
                      chipColor = AppColors.border;
                      borderColor = AppColors.borderLight;
                    }
                  }

                  return GestureDetector(
                    onTap: isEliminated ? null : () => _onTokenSelected(index),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: chipColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor, width: 1.5),
                      ),
                      child: Text(
                        token,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: textColor,
                          decoration: isEliminated ? TextDecoration.lineThrough : TextDecoration.none,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              const Spacer(),
              // Instant Explanation Drawer
              if (_isAnswered) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _isCorrectChoice
                        ? AppColors.success.withOpacity(0.12)
                        : AppColors.error.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: _isCorrectChoice ? AppColors.success : AppColors.error,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _isCorrectChoice ? Icons.check_circle_rounded : Icons.cancel_rounded,
                            color: _isCorrectChoice ? AppColors.success : AppColors.error,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _isCorrectChoice ? 'Chính xác!' : 'Chưa đúng!',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: _isCorrectChoice ? AppColors.success : AppColors.error,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sửa đúng: "${currentItem.correctedToken.isEmpty ? '[Bỏ từ này]' : currentItem.correctedToken}"',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        currentItem.explanationVi,
                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _nextQuestion,
                    child: Text(_currentIndex < _items.length - 1 ? 'Câu tiếp theo' : 'Xem kết quả'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
