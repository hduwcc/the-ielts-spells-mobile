import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../gamification/services/quest_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';
import '../models/game_models.dart';
import 'game_result_dialog.dart';

class CollocationHunterScreen extends StatefulWidget {
  final GameDifficulty difficulty;
  final CefrLevel? cefrLevel;
  const CollocationHunterScreen({
    super.key,
    this.difficulty = GameDifficulty.medium,
    this.cefrLevel,
  });

  @override
  State<CollocationHunterScreen> createState() => _CollocationHunterScreenState();
}

class _CollocationHunterScreenState extends State<CollocationHunterScreen> {
  static const int _gameDurationSeconds = 30;
  int _secondsRemaining = _gameDurationSeconds;
  Timer? _gameTimer;

  int _score = 0;
  int _combo = 0;
  int _maxCombo = 0;

  late final CefrLevel _activeCefr;
  List<CollocationPair> _allPairs = [];
  bool _isLoadingDeck = true;

  List<_CollocationCard> _leftCards = [];
  List<_CollocationCard> _rightCards = [];
  final Map<String, CollocationPair> _pairLookup = {};
  _CollocationCard? _selectedCard;
  int _pairRoundIndex = 0;

  @override
  void initState() {
    super.initState();
    _activeCefr = widget.cefrLevel ?? widget.difficulty.defaultCefr;
    _initPairs();
  }

  Future<void> _initPairs() async {
    final raw = await MiniGamesDataset.loadCollocationsByCefr(_activeCefr);
    if (!mounted) return;
    setState(() {
      _allPairs = raw.map((p) => CollocationPair.fromJson(p)).toList();
      _isLoadingDeck = false;
    });
    _loadNewCardSet();
    _startTimer();
  }

  @override
  void dispose() {
    _gameTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _gameTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsRemaining > 0) {
        setState(() {
          _secondsRemaining--;
        });
      } else {
        _endGame();
      }
    });
  }

  void _loadNewCardSet() {
    if (_allPairs.isEmpty) return;
    final List<_CollocationCard> leftList = [];
    final List<_CollocationCard> rightList = [];
    const int pairsPerRound = 4;
    final int len = _allPairs.length;
    final int startIdx = (_pairRoundIndex * pairsPerRound) % len;
    final usedLeft = <String>{};
    final usedRight = <String>{};
    final chosen = <CollocationPair>[];

    for (int offset = 0; offset < len && chosen.length < pairsPerRound; offset++) {
      final pair = _allPairs[(startIdx + offset) % len];
      final lKey = pair.left.toLowerCase();
      final rKey = pair.right.toLowerCase();
      if (usedLeft.contains(lKey) || usedRight.contains(rKey)) continue;
      usedLeft.add(lKey);
      usedRight.add(rKey);
      chosen.add(pair);
    }

    for (int i = 0; i < chosen.length; i++) {
      final pair = chosen[i];
      final uid = '${_pairRoundIndex}_$i';
      final pId = 'P_$uid';
      _pairLookup[pId] = pair;
      leftList.add(_CollocationCard(
        id: 'L_$uid',
        text: pair.left,
        isLeft: true,
        pairId: pId,
      ));
      rightList.add(_CollocationCard(
        id: 'R_$uid',
        text: pair.right,
        isLeft: false,
        pairId: pId,
      ));
    }
    leftList.shuffle();
    rightList.shuffle();
    setState(() {
      _leftCards = leftList;
      _rightCards = rightList;
      _selectedCard = null;
      _pairRoundIndex++;
    });
  }

  void _onCardTap(_CollocationCard card) {
    if (card.isMatched || _secondsRemaining <= 0) return;

    HapticService.selection();

    if (_selectedCard == null) {
      setState(() {
        _selectedCard = card;
      });
      return;
    }

    if (_selectedCard!.id == card.id) {
      // Tap same card again to unselect
      setState(() {
        _selectedCard = null;
      });
      return;
    }

    // Check if one is left and one is right with matching pairId
    final bool isMatch = (_selectedCard!.pairId == card.pairId) &&
        (_selectedCard!.isLeft != card.isLeft);

    if (isMatch) {
      // Correct Match!
      final newCombo = _combo + 1;
      final newMaxCombo = newCombo > _maxCombo ? newCombo : _maxCombo;
      final double multiplier = newCombo >= 10
          ? 3.0
          : newCombo >= 6
              ? 2.0
              : newCombo >= 3
                  ? 1.5
                  : 1.0;
      final int addedScore = (10 * multiplier).toInt();

      AudioService.playComboHit(newCombo);
      HapticService.comboHit(newCombo);
      final leftCard = card.isLeft ? card : _selectedCard!;
      final rightCard = card.isLeft ? _selectedCard! : card;
      LearningMemoryService.instance.recordCorrect(
        word: '${leftCard.text} ${rightCard.text}',
        source: 'COLLOCATION',
      );

      setState(() {
        card.isMatched = true;
        _selectedCard!.isMatched = true;
        _selectedCard = null;
        _combo = newCombo;
        _maxCombo = newMaxCombo;
        _score += addedScore;
      });

      // Check if all cards in this round matched
      if (_leftCards.every((c) => c.isMatched) && _rightCards.every((c) => c.isMatched)) {
        HapticService.heavy();
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted && _secondsRemaining > 0) {
            _loadNewCardSet();
          }
        });
      }
    } else {
      // Mismatched — record skill stat without polluting Vocab meaning quizzes
      LearningMemoryService.instance.recordSkillAttempt(
        source: 'COLLOCATION',
        isCorrect: false,
      );
      AudioService.playError();
      HapticService.error();

      setState(() {
        _combo = 0;
        _selectedCard = null;
      });

      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chưa chính xác! Thử lại cụm khác nhé.'),
          duration: Duration(milliseconds: 600),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _endGame() async {
    _gameTimer?.cancel();
    final result = await ApiClient.submitGameResult(
      gameType: 'COLLOCATION_HUNTER',
      score: _score,
      maxCombo: _maxCombo,
      timeSpentSeconds: _gameDurationSeconds,
    );

    if (_maxCombo >= 5) {
      await QuestService.incrementQuest('quest_mini_game', _maxCombo);
    }

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => GameResultDialog(
        gameTitle: 'Collocation Hunter',
        score: _score,
        maxCombo: _maxCombo,
        xpEarned: result['xpEarned'] ?? 35,
        onPlayAgain: () {
          Navigator.pop(context);
          setState(() {
            _secondsRemaining = _gameDurationSeconds;
            _score = 0;
            _combo = 0;
            _maxCombo = 0;
            _pairRoundIndex = 0;
          });
          _loadNewCardSet();
          _startTimer();
        },
        onExit: () {
          Navigator.pop(context); // close dialog
          Navigator.pop(context); // close screen
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bool isFever = _combo >= 10;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Collocation Hunter'),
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
            onPressed: () => ModeHelpSheet.show(
              context,
              title: 'Hướng dẫn Collocation Hunter',
              subtitle: 'Ghép cụm từ cố định • Cấp độ ${_activeCefr.code}',
              sections: const [
                ModeHelpSection(
                  emoji: '🧩',
                  title: 'Luật chơi 30 giây',
                  body: 'Chạm lần lượt 2 thẻ từ để ghép thành cụm từ IELTS tự nhiên (ví dụ: make + decision).',
                ),
                ModeHelpSection(
                  emoji: '🔥',
                  title: 'Tính điểm & Fever Mode',
                  body:
                      'Ghép đúng liên tiếp để tăng Combo và tích điểm nhanh. Đạt Combo ≥ 10 kích hoạt Fever Mode! Ghép sai sẽ ngắt Combo và lưu cụm vào Ôn Từ Yếu.',
                ),
              ],
            ),
          ),
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _secondsRemaining <= 5 ? c.error.withValues(alpha: 0.16) : c.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _secondsRemaining <= 5 ? c.error : c.borderCard,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.timer_outlined,
                  size: 18,
                  color: _secondsRemaining <= 5 ? c.error : c.textPrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  '${_secondsRemaining}s',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _secondsRemaining <= 5 ? c.error : c.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: _isLoadingDeck
          ? Center(child: CircularProgressIndicator(color: c.accentStrong))
          : Container(
              decoration: isFever
                  ? BoxDecoration(
                      border: Border.all(color: c.gold, width: 3),
                    )
                  : null,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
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
                          if (_combo > 1)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: isFever ? c.gold : c.warning.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isFever ? Colors.white : c.warning,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                isFever
                                    ? 'FEVER x3.0 ($_combo)'
                                    : 'COMBO x${(_combo >= 6 ? '2.0' : '1.5')} ($_combo)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  color: isFever ? Colors.white : c.warning,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Chạm 1 nửa cụm từ bên trái và nối với 1 nửa bên phải thích hợp:',
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      'CỘT TRÁI · ĐẦU CỤM',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: c.primaryAction,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  for (final card in _leftCards)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: _buildHalfCard(c, card),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      'CỘT PHẢI · ĐUÔI CỤM',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: c.accentStrong,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  for (final card in _rightCards)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 10),
                                        child: _buildHalfCard(c, card),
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
              ),
            ),
    );
  }

  Widget _buildHalfCard(AppSemanticColors c, _CollocationCard card) {
    final isSelected = _selectedCard?.id == card.id;
    if (card.isMatched) {
      return Container(
        decoration: BoxDecoration(
          color: c.success.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.success.withValues(alpha: 0.35)),
        ),
        child: Center(
          child: Icon(Icons.check_circle_rounded, color: c.success, size: 28),
        ),
      );
    }

    return GestureDetector(
      onTap: () => _onCardTap(card),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? c.accentSoft : c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? c.accentStrong : (c.isDark ? c.borderSubtle : c.borderCard),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            card.text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              color: isSelected ? c.accentStrong : c.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _CollocationCard {
  final String id;
  final String text;
  final bool isLeft;
  final String pairId;
  bool isMatched;

  _CollocationCard({
    required this.id,
    required this.text,
    required this.isLeft,
    required this.pairId,
  }) : isMatched = false;
}
