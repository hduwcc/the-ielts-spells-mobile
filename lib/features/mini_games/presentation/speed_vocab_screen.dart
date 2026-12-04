import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../gamification/services/economy_service.dart';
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
  final Set<String> _eliminatedOptions = <String>{};
  bool _isUsingHint = false;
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
      _eliminatedOptions.clear();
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

  Future<void> _useHint() async {
    if (!_isReady || _isAnswered || _isUsingHint || _eliminatedOptions.isNotEmpty || _items.isEmpty) {
      return;
    }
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
    final wrongOpts = current.options.where((o) => o != current.correctMeaning).toList()..shuffle(Random());
    HapticService.medium();
    AudioService.playCardFlip();
    setState(() => _eliminatedOptions.addAll(wrongOpts.take(2)));
  }

  void _showHelpSheet() {
    ModeHelpSheet.show(
      context,
      title: 'Hướng dẫn Speed Vocab',
      subtitle: 'Phản xạ từ vựng theo cấp độ ${_activeCefr.code}',
      sections: const [
        ModeHelpSection(
          emoji: '⏱️',
          title: 'Luật chơi 15 giây / từ',
          body: 'Mỗi bộ gồm 10 từ. Bạn có 15 giây để chọn đúng nghĩa tiếng Việt của từ tiếng Anh hiển thị.',
        ),
        ModeHelpSection(
          emoji: '⚡',
          title: 'Cách tính điểm & Thưởng tốc độ',
          body:
              'Trả lời đúng nhận +10 điểm gốc, cộng thêm thưởng Combo (tối đa +20) và +5 điểm Tốc độ nếu chọn trong 4.5 giây đầu.',
        ),
        ModeHelpSection(
          emoji: '🔍',
          title: 'Gợi ý 50/50 từ Cửa hàng',
          body: 'Chạm nút 🔍 50/50 ở góc trên để tiêu 1 Gợi ý và loại bỏ 2 đáp án sai cho câu hiện tại.',
        ),
      ],
    );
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
    final c = AppColors.of(context);
    if (_isLoadingDeck) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(title: Text('Speed Vocab • ${_activeCefr.code}')),
        body: Center(child: CircularProgressIndicator(color: c.accentStrong)),
      );
    }
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(title: const Text('Speed Vocab')),
        body: Center(
          child: Text(
            'Không có từ vựng cho mức độ này.',
            style: TextStyle(color: c.textMuted),
          ),
        ),
      );
    }

    final currentItem = _items[_currentIndex];

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Speed Vocab'),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: c.accentSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _activeCefr.code,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.accentStrong),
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.borderCard),
            ),
            child: Text(
              'Từ ${_currentIndex + 1}/${_items.length}',
              style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ĐIỂM SỐ', style: TextStyle(fontSize: 11, color: c.textMuted)),
                            Text(
                              '$_score',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: c.accentStrong,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                        if (_isTimedOut)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: c.error.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: c.error),
                            ),
                            child: Text(
                              'Hết giờ!',
                              style: TextStyle(color: c.error, fontWeight: FontWeight.w700),
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ValueListenableBuilder<EconomyWallet>(
                                valueListenable: EconomyService.instance.walletNotifier,
                                builder: (context, wallet, _) {
                                  final canUse = wallet.arenaHints > 0 &&
                                      !_isAnswered &&
                                      _eliminatedOptions.isEmpty &&
                                      !_isUsingHint;
                                  return GestureDetector(
                                    onTap: _useHint,
                                    child: Container(
                                      margin: const EdgeInsets.only(right: 8),
                                      constraints: const BoxConstraints(minHeight: 38),
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: canUse ? c.info.withValues(alpha: 0.14) : c.surfaceMuted,
                                        borderRadius: BorderRadius.circular(18),
                                        border: Border.all(
                                          color: canUse ? c.info : c.borderSoft,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.search_rounded,
                                            size: 15,
                                            color: canUse ? c.info : c.textSoft,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '50/50 (${wallet.arenaHints})',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: canUse ? c.info : c.textSoft,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                              if (_combo > 1)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: c.warning.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: c.warning),
                                  ),
                                  child: Text(
                                    'Combo x$_combo',
                                    style: TextStyle(color: c.warning, fontWeight: FontWeight.w700),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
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
                                  backgroundColor: c.surfaceMuted,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isUrgent ? c.error : c.primaryAction,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isUrgent ? c.error.withValues(alpha: 0.12) : c.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isUrgent ? c.error : c.borderCard,
                                ),
                              ),
                              child: Text(
                                '${remainingSeconds}s',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: isUrgent ? c.error : c.textPrimary,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 28),
                    Center(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: c.borderCard),
                        ),
                        child: Column(
                          children: [
                            Text(
                              currentItem.word,
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${currentItem.phonetic} • (${currentItem.pos})',
                              style: TextStyle(
                                fontSize: 14,
                                color: c.accentStrong,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    ...currentItem.options.map((option) {
                      final isCorrectOption = option == currentItem.correctMeaning;
                      final isSelected = option == _selectedOption;
                      final isEliminated = _eliminatedOptions.contains(option);

                      Color btnBg = isEliminated ? c.surfaceMuted : c.surface;
                      Color borderClr = isEliminated ? c.borderSoft : c.borderCard;

                      if (_isAnswered && !isEliminated) {
                        if (isCorrectOption) {
                          btnBg = c.success.withValues(alpha: 0.16);
                          borderClr = c.success;
                        } else if (isSelected && !isCorrectOption) {
                          btnBg = c.error.withValues(alpha: 0.16);
                          borderClr = c.error;
                        }
                      }

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Material(
                          color: btnBg,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            onTap: (_isAnswered || !_isReady || isEliminated)
                                ? null
                                : () => _onOptionSelected(option),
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
                                        color: isEliminated
                                            ? c.textSoft
                                            : ((_isAnswered && isCorrectOption)
                                                ? c.success
                                                : c.textPrimary),
                                        decoration: isEliminated
                                            ? TextDecoration.lineThrough
                                            : TextDecoration.none,
                                      ),
                                    ),
                                  ),
                                  if (_isAnswered && isCorrectOption)
                                    Icon(Icons.check_circle_rounded, color: c.success, size: 20),
                                  if (_isAnswered && isSelected && !isCorrectOption)
                                    Icon(Icons.cancel_rounded, color: c.error, size: 20),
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
                    Icon(Icons.flash_on_rounded, size: 60, color: c.gold),
                    const SizedBox(height: 20),
                    Text(
                      'Sẵn sàng phản xạ...',
                      style: TextStyle(fontSize: 18, color: c.textMuted, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$_countdown',
                      style: TextStyle(
                        fontSize: 68,
                        fontWeight: FontWeight.w700,
                        color: c.accentStrong,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Chọn đúng nghĩa tiếng Việt trong $_secondsPerWord giây!',
                      style: TextStyle(fontSize: 14, color: c.textSoft),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
