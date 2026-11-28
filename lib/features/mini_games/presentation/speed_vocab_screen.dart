import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../gamification/services/quest_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';
import '../models/game_models.dart';
import 'game_result_dialog.dart';

class SpeedVocabScreen extends StatefulWidget {
  final GameDifficulty difficulty;
  final CefrLevel? cefrLevel;
  const SpeedVocabScreen({
    super.key,
    this.difficulty = GameDifficulty.medium,
    this.cefrLevel,
  });

  @override
  State<SpeedVocabScreen> createState() => _SpeedVocabScreenState();
}

class _SpeedVocabScreenState extends State<SpeedVocabScreen> {
  static const int _secondsPerWord = 15;
  static const int _totalQuestionMs = _secondsPerWord * 1000;
  static const int _speedBonusThresholdMs = 4500;

  late final CefrLevel _activeCefr;
  List<SpeedVocabItem> _items = [];
  bool _isLoadingDeck = true;

  int _currentIndex = 0;
  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;

  DateTime? _gameStartTime;
  DateTime? _questionStartTime;
  Timer? _questionTimer;
  int _remainingMs = _totalQuestionMs;
  int _questionGeneration = 0;

  String? _selectedOption;
  bool _isAnswered = false;
  bool _isTimedOut = false;

  // Ready countdown
  bool _isReady = false;
  int _countdown = 3;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _activeCefr = widget.cefrLevel ?? widget.difficulty.defaultCefr;
    _loadQuestionsAndStart();
  }

  Future<void> _loadQuestionsAndStart() async {
    final raw = await MiniGamesDataset.loadSpeedVocabByCefr(_activeCefr, count: 10);
    if (!mounted) return;
    setState(() {
      _items = raw.map((s) => SpeedVocabItem.fromJson(s)).toList();
      _isLoadingDeck = false;
    });
    _startCountdown();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _questionTimer?.cancel();
    _questionGeneration++;
    _countdown = 3;
    _isReady = false;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdown > 1) {
        setState(() {
          _countdown--;
        });
      } else {
        timer.cancel();
        setState(() {
          _isReady = true;
          _gameStartTime ??= DateTime.now();
        });
        _startQuestion();
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _questionTimer?.cancel();
    super.dispose();
  }

  void _startQuestion() {
    if (!mounted) return;
    _questionTimer?.cancel();
    _questionGeneration++;
    final activeGen = _questionGeneration;

    setState(() {
      _isAnswered = false;
      _isTimedOut = false;
      _selectedOption = null;
      _remainingMs = _totalQuestionMs;
    });
    _questionStartTime = DateTime.now();

    _questionTimer = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      if (!mounted || activeGen != _questionGeneration || _isAnswered) {
        timer.cancel();
        return;
      }
      final elapsedMs = DateTime.now().difference(_questionStartTime!).inMilliseconds;
      final leftMs = (_totalQuestionMs - elapsedMs).clamp(0, _totalQuestionMs);
      if (leftMs <= 0) {
        timer.cancel();
        _handleTimeOut(activeGen);
      } else {
        setState(() {
          _remainingMs = leftMs;
        });
      }
    });
  }

  void _handleTimeOut(int gen) {
    if (_isAnswered || !_isReady || gen != _questionGeneration) return;
    _questionTimer?.cancel();

    AudioService.playError();
    HapticService.error();
    if (_currentIndex < _items.length) {
      final item = _items[_currentIndex];
      LearningMemoryService.instance.recordMistake(
        word: item.word,
        meaningVi: item.correctMeaning,
        source: 'SPEED_VOCAB',
        cefr: _activeCefr.code,
      );
    }

    setState(() {
      _remainingMs = 0;
      _isAnswered = true;
      _isTimedOut = true;
      _combo = 0;
    });

    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && gen == _questionGeneration) _nextWord();
    });
  }

  void _onOptionSelected(String option) {
    if (_isAnswered || !_isReady) return;

    _questionTimer?.cancel();
    final activeGen = _questionGeneration;
    final elapsedMs = _questionStartTime != null
        ? DateTime.now().difference(_questionStartTime!).inMilliseconds
        : _totalQuestionMs;
    final currentItem = _items[_currentIndex];
    final bool isCorrect = option == currentItem.correctMeaning;

    setState(() {
      _isAnswered = true;
      _isTimedOut = false;
      _selectedOption = option;
    });

    if (isCorrect) {
      final newCombo = _combo + 1;
      final newMaxCombo = newCombo > _maxCombo ? newCombo : _maxCombo;
      final bool isSpeedBonus = elapsedMs <= _speedBonusThresholdMs;
      final int addedScore = 10 + (isSpeedBonus ? 5 : 0);

      AudioService.playComboHit(newCombo);
      HapticService.comboHit(newCombo);
      LearningMemoryService.instance.recordCorrect(
        word: currentItem.word,
        source: 'SPEED_VOCAB',
      );

      setState(() {
        _combo = newCombo;
        _maxCombo = newMaxCombo;
        _score += addedScore;
      });

      if (isSpeedBonus) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚡ TỐC ĐỘ CHỚP NHOÁNG! (+Điểm Thưởng Tốc Độ)'),
            duration: Duration(milliseconds: 600),
            backgroundColor: AppColors.gold,
          ),
        );
      }
    } else {
      AudioService.playError();
      HapticService.error();
      LearningMemoryService.instance.recordMistake(
        word: currentItem.word,
        meaningVi: currentItem.correctMeaning,
        source: 'SPEED_VOCAB',
        cefr: _activeCefr.code,
      );

      setState(() {
        _combo = 0;
      });
    }

    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && activeGen == _questionGeneration) _nextWord();
    });
  }

  void _nextWord() {
    if (_currentIndex < _items.length - 1) {
      setState(() {
        _currentIndex++;
      });
      _startQuestion();
    } else {
      _endGame();
    }
  }

  Future<void> _endGame() async {
    _questionTimer?.cancel();
    final elapsedSeconds = _gameStartTime != null
        ? DateTime.now().difference(_gameStartTime!).inSeconds.clamp(1, 3600)
        : _items.length * 5;
    final result = await ApiClient.submitGameResult(
      gameType: 'SPEED_VOCAB',
      score: _score,
      maxCombo: _maxCombo,
      timeSpentSeconds: elapsedSeconds,
    );

    if (_maxCombo >= 5) {
      await QuestService.incrementQuest('quest_mini_game', _maxCombo);
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameResultDialog(
        gameTitle: 'Speed Vocab',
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
            _isLoadingDeck = true;
          });
          _loadQuestionsAndStart();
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
    if (_isLoadingDeck) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(title: Text('Speed Vocab • ${_activeCefr.code}')),
        body: const Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }
    if (_items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Speed Vocab')),
        body: const Center(child: Text('Không có từ vựng cho mức độ này.')),
      );
    }

    final currentItem = _items[_currentIndex];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Speed Vocab'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFFE8EE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _activeCefr.code,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary),
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'Từ ${_currentIndex + 1}/${_items.length}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _isReady
            ? Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Score & Fast Progress Bar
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
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryLight,
                              ),
                            ),
                          ],
                        ),
                        if (_isTimedOut)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.error.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.error),
                            ),
                            child: const Text(
                              '⏰ Hết giờ!',
                              style: TextStyle(color: AppColors.error, fontWeight: FontWeight.bold),
                            ),
                          )
                        else if (_combo > 1)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.flameOrange.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppColors.flameOrange),
                            ),
                            child: Text(
                              '🔥 Combo x$_combo',
                              style: const TextStyle(color: AppColors.flameOrange, fontWeight: FontWeight.bold),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Linear Timer Bar + Remaining Seconds Indicator (Wall-Clock Accurate)
                    Builder(
                      builder: (context) {
                        final remaining = (_remainingMs / _totalQuestionMs).clamp(0.0, 1.0);
                        final remainingSeconds = (_remainingMs / 1000).ceil().clamp(0, _secondsPerWord);
                        final isUrgent = remainingSeconds <= 4;
                        return Row(
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: remaining,
                                  minHeight: 7,
                                  backgroundColor: AppColors.surface,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isUrgent ? AppColors.error : AppColors.primary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isUrgent ? AppColors.error.withOpacity(0.12) : AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isUrgent ? AppColors.error : AppColors.border,
                                ),
                              ),
                              child: Text(
                                '⏱ ${remainingSeconds}s',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isUrgent ? AppColors.error : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    // Main Vocab Card
                    Center(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          children: [
                            Text(
                              currentItem.word,
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${currentItem.phonetic} • (${currentItem.pos})',
                              style: const TextStyle(
                                fontSize: 14,
                                color: AppColors.primaryLight,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    // 4 Choice Options
                    ...currentItem.options.map((option) {
                      final isCorrectOption = option == currentItem.correctMeaning;
                      final isSelected = option == _selectedOption;

                      Color btnBg = AppColors.surface;
                      Color borderClr = AppColors.border;

                      if (_isAnswered) {
                        if (isCorrectOption) {
                          btnBg = AppColors.success.withOpacity(0.2);
                          borderClr = AppColors.success;
                        } else if (isSelected && !isCorrectOption) {
                          btnBg = AppColors.error.withOpacity(0.2);
                          borderClr = AppColors.error;
                        }
                      }

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Material(
                          color: btnBg,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: (_isAnswered || !_isReady) ? null : () => _onOptionSelected(option),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: borderClr, width: 1.5),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      option,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: (_isAnswered && isCorrectOption)
                                            ? AppColors.success
                                            : AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  if (_isAnswered && isCorrectOption)
                                    const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 20),
                                  if (_isAnswered && isSelected && !isCorrectOption)
                                    const Icon(Icons.cancel_rounded, color: AppColors.error, size: 20),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 12),
                  ],
                ),
              )
            : Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.flash_on_rounded, size: 60, color: AppColors.gold),
                    const SizedBox(height: 20),
                    const Text(
                      'Sẵn sàng phản xạ...',
                      style: TextStyle(fontSize: 18, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$_countdown',
                      style: const TextStyle(
                        fontSize: 68,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Chọn đúng nghĩa tiếng Việt trong $_secondsPerWord giây!',
                      style: TextStyle(fontSize: 14, color: AppColors.textTertiary),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
