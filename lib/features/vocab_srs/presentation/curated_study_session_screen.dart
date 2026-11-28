import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../gamification/services/quest_service.dart';
import '../models/curated_vocab_models.dart';

class CuratedStudySessionScreen extends StatefulWidget {
  final String deckId;
  final String deckName;
  final List<CuratedVocabItem> items;
  final VoidCallback onSessionComplete;

  const CuratedStudySessionScreen({
    super.key,
    required this.deckId,
    required this.deckName,
    required this.items,
    required this.onSessionComplete,
  });

  @override
  State<CuratedStudySessionScreen> createState() =>
      _CuratedStudySessionScreenState();
}

enum SubStep { flashcard, dictation, translate, writeOwn }

class _CuratedStudySessionScreenState extends State<CuratedStudySessionScreen> {
  int _currentIndex = 0;
  SubStep _subStep = SubStep.flashcard;
  bool _isFlipped = false;
  final Set<String> _bookmarkedIds = {};
  final Set<String> _completedWordIds = {};

  // Stage 1.2: Dictation
  final TextEditingController _drillController = TextEditingController();
  bool _drillChecked = false;
  bool _drillIsCorrect = false;
  int _hintCount = 0;

  // Stage 2: Translation
  final TextEditingController _translateController = TextEditingController();
  bool _translateChecked = false;
  bool _isHardMode = false;
  int? _selectedChunkIndex;

  // Stage 3: Write Own
  final TextEditingController _writeOwnController = TextEditingController();
  bool _writeOwnChecked = false;
  bool _writeOwnPassed = false;
  bool _showIdeaHint = false;

  // Session Completed
  bool _isSessionFinished = false;

  @override
  void initState() {
    super.initState();
    for (final it in widget.items) {
      if (it.savedInNotebook) {
        _bookmarkedIds.add(it.id);
      }
    }
  }

  @override
  void dispose() {
    _drillController.dispose();
    _translateController.dispose();
    _writeOwnController.dispose();
    super.dispose();
  }

  CuratedVocabItem? get _currentItem =>
      _currentIndex < widget.items.length ? widget.items[_currentIndex] : null;

  SentenceExercise get _activeTranslateExercise {
    final item = _currentItem;
    if (item == null) {
      return SentenceExercise(vi: '', en: '', chunks: []);
    }
    if (_isHardMode && item.cwh != null) return item.cwh!;
    if (item.cwe != null) return item.cwe!;

    // Fallback exercise if not explicitly provided
    return SentenceExercise(
      vi: (item.exampleSentenceVi ?? 'Luyện tập với từ ${item.term}')
          .replaceAll(RegExp(r'<[^>]*>'), ''),
      en: item.exampleSentence ?? item.term,
      chunks: [
        SentenceChunk(vi: item.meaning, en: item.term),
      ],
    );
  }

  SentenceExercise? get _activeWriteOwnHint {
    final item = _currentItem;
    if (item == null) return null;
    return item.w3e ?? item.w3h;
  }

  void _resetForNextWord() {
    setState(() {
      _subStep = SubStep.flashcard;
      _isFlipped = false;

      _drillController.clear();
      _drillChecked = false;
      _drillIsCorrect = false;
      _hintCount = 0;

      _translateController.clear();
      _translateChecked = false;
      _isHardMode = false;
      _selectedChunkIndex = null;

      _writeOwnController.clear();
      _writeOwnChecked = false;
      _writeOwnPassed = false;
      _showIdeaHint = false;
    });
  }

  Future<void> _finishCurrentWord(bool isMastered) async {
    final item = _currentItem;
    if (item == null) return;

    final status = isMastered ? 'MASTERED' : 'FAMILIAR';
    item.masteryStatus = status;
    _completedWordIds.add(item.id);

    // Call backend
    await ApiClient.updateCuratedProgress(
      deckId: widget.deckId,
      itemId: item.id,
      masteryStatus: status,
    );

    if (_currentIndex + 1 < widget.items.length) {
      setState(() {
        _currentIndex++;
        _resetForNextWord();
      });
    } else {
      // Award real XP & Streak for completing 10-word session
      await ApiClient.submitGameResult(
        gameType: 'CURATED_VOCAB_SESSION',
        score: _completedWordIds.length * 10,
        maxCombo: _completedWordIds.length,
        timeSpentSeconds: 120,
      );
      // Increment daily quest
      await QuestService.incrementQuest('quest_curated_session', 1);
      AudioService.playLevelUp();
      HapticService.selection();
      setState(() {
        _isSessionFinished = true;
      });
    }
  }

  void _handleSkipKnown() {
    HapticService.light();
    _finishCurrentWord(true);
  }

  Future<void> _handleSaveToNotebook(String itemId) async {
    if (_bookmarkedIds.contains(itemId)) return;
    HapticService.medium();
    final ok = await ApiClient.saveCuratedItemToNotebook(itemId);
    if (ok) {
      setState(() {
        _bookmarkedIds.add(itemId);
        _currentItem?.savedInNotebook = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu từ vựng vào Sổ từ cá nhân'),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF15803D),
        ),
      );
    }
  }

  // Stage 1.1 -> 1.2
  void _proceedToDictation() {
    HapticService.selection();
    AudioService.playCardFlip();
    setState(() {
      _subStep = SubStep.dictation;
      _drillController.clear();
      _drillChecked = false;
      _drillIsCorrect = false;
      _hintCount = 0;
    });
    final word = _currentItem?.term;
    if (word != null) {
      Future.delayed(const Duration(milliseconds: 300), () {
        AudioService.speak(word);
      });
    }
  }

  // Stage 1.2 Check
  void _checkDictation() {
    final item = _currentItem;
    if (item == null) return;
    final userVal = _drillController.text.trim().toLowerCase();
    final targetVal = item.term.trim().toLowerCase();

    final isMatch = userVal == targetVal;
    setState(() {
      _drillChecked = true;
      _drillIsCorrect = isMatch;
    });

    if (isMatch) {
      AudioService.playSuccess();
      HapticService.medium();
      AudioService.speak(item.term);
    } else {
      AudioService.playError();
      HapticService.heavy();
    }
  }

  void _giveHint() {
    final item = _currentItem;
    if (item == null || _hintCount >= 3) return;
    HapticService.light();
    setState(() {
      _hintCount++;
      final target = item.term.trim();
      if (_hintCount == 1) {
        _drillController.text = target.substring(0, 1);
      } else if (_hintCount == 2) {
        _drillController.text =
            target.substring(0, target.length > 3 ? 3 : target.length);
      } else {
        _drillController.text = target;
      }
      _drillController.selection = TextSelection.fromPosition(
        TextPosition(offset: _drillController.text.length),
      );
    });
  }

  // Stage 1.2 -> 2
  void _proceedToTranslate() {
    HapticService.selection();
    setState(() {
      _subStep = SubStep.translate;
      _translateController.clear();
      _translateChecked = false;
      _selectedChunkIndex = null;
    });
  }

  // Stage 2 Check
  void _checkTranslation() {
    if (_translateController.text.trim().isEmpty) return;
    HapticService.medium();
    setState(() {
      _translateChecked = true;
    });
    AudioService.playComboHit(_currentIndex + 1);
  }

  void _rewriteTranslation() {
    HapticService.light();
    setState(() {
      _translateChecked = false;
    });
  }

  // Stage 2 -> 3
  void _proceedToWriteOwn() {
    HapticService.selection();
    setState(() {
      _subStep = SubStep.writeOwn;
      _writeOwnController.clear();
      _writeOwnChecked = false;
      _writeOwnPassed = false;
      _showIdeaHint = false;
    });
  }

  // Stage 3 Check
  void _checkWriteOwn() {
    final item = _currentItem;
    if (item == null || _writeOwnController.text.trim().isEmpty) return;

    final userText = _writeOwnController.text.toLowerCase();
    final targetWord = item.term.toLowerCase();
    final hasTarget = userText.contains(targetWord);

    setState(() {
      _writeOwnChecked = true;
      _writeOwnPassed = hasTarget;
    });

    if (hasTarget) {
      AudioService.playSuccess();
      HapticService.medium();
      // Mark as mastered in background
      ApiClient.updateCuratedProgress(
        deckId: widget.deckId,
        itemId: item.id,
        masteryStatus: 'MASTERED',
      );
    } else {
      AudioService.playError();
      HapticService.heavy();
    }
  }

  // Translation Mistakes Analysis
  Map<String, dynamic> _analyzeTranslation() {
    final item = _currentItem;
    if (item == null ||
        !_translateChecked ||
        _translateController.text.trim().isEmpty) {
      return {'mistakes': <Map<String, String>>[], 'corrected': ''};
    }

    final userText = _translateController.text.trim();
    final modelText = _activeTranslateExercise.en.trim();
    final term = item.term.toLowerCase();
    final userLower = userText.toLowerCase();

    List<Map<String, String>> mistakes = [];

    // 1. Missing target term
    if (!userLower.contains(term)) {
      mistakes.add({
        'token': item.term,
        'explanation': 'Nhớ sử dụng từ trọng tâm "${item.term}" trong câu.',
      });
    }

    // 2. Preposition check
    if (item.chunk != null &&
        item.chunk!.contains(' to ') &&
        userLower.contains(' for ')) {
      mistakes.add({
        'token': 'for',
        'explanation': 'Dùng giới từ "to" theo cấu trúc "${item.chunk}".',
      });
    }

    // 3. Collocation check
    if (userLower.contains('do exercise')) {
      mistakes.add({
        'token': 'do exercise',
        'explanation': 'Dùng "exercise" trực tiếp thay vì "do exercise".',
      });
    }

    return {
      'mistakes': mistakes,
      'corrected': modelText,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.deckName)),
        body: const Center(
          child: Text('Bộ từ này chưa có dữ liệu từ vựng.'),
        ),
      );
    }

    if (_isSessionFinished) {
      return _buildCelebrationScreen();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F9),
      appBar: _buildTopNav(),
      body: SafeArea(
        child: Column(
          children: [
            _buildProgressBarAndStepper(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: _buildCurrentStageView(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TOP NAVIGATION
  PreferredSizeWidget _buildTopNav() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0.5,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Color(0xFF292528)),
        onPressed: () {
          _showExitConfirmation();
        },
      ),
      title: Text(
        widget.deckName,
        style: const TextStyle(
          color: Color(0xFF292528),
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        TextButton.icon(
          onPressed: _handleSkipKnown,
          icon: const Icon(Icons.skip_next, size: 18, color: Color(0xFFC85F78)),
          label: const Text(
            'Đã biết, bỏ qua →',
            style: TextStyle(
              color: Color(0xFFC85F78),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  void _showExitConfirmation() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rời phiên học?'),
        content: const Text(
            'Tiến độ các từ đã hoàn thành sẽ được lưu lại. Bạn có chắc muốn dừng lúc này?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Học tiếp'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC85F78),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            child: const Text('Rời đi'),
          ),
        ],
      ),
    );
  }

  // PROGRESS DASHES & STEPPER
  Widget _buildProgressBarAndStepper() {
    final currentStepNum =
        (_subStep == SubStep.flashcard || _subStep == SubStep.dictation)
            ? 1
            : _subStep == SubStep.translate
                ? 2
                : 3;

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        children: [
          // Row 1: Word Count & Dashes
          Row(
            children: [
              Text(
                'Từ ${_currentIndex + 1} / ${widget.items.length}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF292528),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: List.generate(widget.items.length, (idx) {
                    final isDone = idx < _currentIndex;
                    final isActive = idx == _currentIndex;
                    return Expanded(
                      child: Container(
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: isDone
                              ? const Color(0xFF15803D)
                              : isActive
                                  ? const Color(0xFFC85F78)
                                  : const Color(0xFFE5E7EB),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Row 2: 3-Step Stepper (Hiểu nghĩa -> Dịch câu -> Viết câu)
          Row(
            children: [
              _buildStepperItem(
                stepNum: 1,
                label: 'Hiểu nghĩa',
                isActive: currentStepNum == 1,
                isDone: currentStepNum > 1,
              ),
              const Icon(Icons.chevron_right, size: 16, color: Color(0xFF9CA3AF)),
              _buildStepperItem(
                stepNum: 2,
                label: 'Dịch câu',
                isActive: currentStepNum == 2,
                isDone: currentStepNum > 2,
              ),
              const Icon(Icons.chevron_right, size: 16, color: Color(0xFF9CA3AF)),
              _buildStepperItem(
                stepNum: 3,
                label: 'Viết câu',
                isActive: currentStepNum == 3,
                isDone: false,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStepperItem({
    required int stepNum,
    required String label,
    required bool isActive,
    required bool isDone,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone
                    ? const Color(0xFF15803D)
                    : isActive
                        ? const Color(0xFFC85F78)
                        : const Color(0xFFE5E7EB),
              ),
              child: Center(
                child: isDone
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : Text(
                        '$stepNum',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isActive ? Colors.white : const Color(0xFF6B7280),
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color: isActive
                      ? const Color(0xFFC85F78)
                      : isDone
                          ? const Color(0xFF15803D)
                          : const Color(0xFF6B7280),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStageView() {
    switch (_subStep) {
      case SubStep.flashcard:
        return _buildStage1Flashcard();
      case SubStep.dictation:
        return _buildStage1Dictation();
      case SubStep.translate:
        return _buildStage2Translate();
      case SubStep.writeOwn:
        return _buildStage3WriteOwn();
    }
  }

  // ==========================================
  // STAGE 1.1: FLASHCARD
  // ==========================================
  Widget _buildStage1Flashcard() {
    final item = _currentItem!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Flashcard Box
        GestureDetector(
          onTap: () {
            HapticService.selection();
            AudioService.playCardFlip();
            setState(() => _isFlipped = !_isFlipped);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _isFlipped
                    ? const Color(0xFFC85F78).withOpacity(0.3)
                    : const Color(0xFFF3E8EC),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                if (!_isFlipped) ...[
                  // FRONT
                  const SizedBox(height: 16),
                  Text(
                    item.term,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF292528),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFFFDF2F4),
                          foregroundColor: const Color(0xFFC85F78),
                        ),
                        onPressed: () {
                          HapticService.light();
                          AudioService.speak(item.term);
                        },
                        icon: const Icon(Icons.volume_up, size: 22),
                      ),
                      if (item.phonetic != null && item.phonetic!.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Text(
                          item.phonetic!,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Color(0xFF6B7280),
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                      if (item.partOfSpeech != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.partOfSpeech!,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 36),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.touch_app, size: 16, color: Colors.grey.shade400),
                      const SizedBox(width: 4),
                      Text(
                        'Chạm vào thẻ để lật xem nghĩa',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ] else ...[
                  // BACK
                  Text(
                    item.term,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF8C8288),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.meaning,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFC85F78),
                    ),
                  ),
                  if (item.exampleSentence != null &&
                      item.exampleSentence!.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF3F4F6)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.exampleSentence!,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1F2937),
                            ),
                          ),
                          if (item.exampleSentenceVi != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              item.exampleSentenceVi!
                                  .replaceAll(RegExp(r'<[^>]*>'), ''),
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF6B7280),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Chạm để lật lại',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Deep Details (When flipped)
        if (_isFlipped) ...[
          const SizedBox(height: 16),
          if (item.chunk != null && item.chunk!.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CÔNG THỨC (CHUNK)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFB45309),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.chunk!,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (item.collocations.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF3E8EC)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'COLLOCATIONS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF6B7280),
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: item.collocations.map((c) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDF2F4),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFF9D2DC)),
                        ),
                        child: Text(
                          c,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFC85F78),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],

        const SizedBox(height: 24),
        // Action Button: Luyện từ ->
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFC85F78),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            elevation: 1,
          ),
          onPressed: _proceedToDictation,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Luyện từ →',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // STAGE 1.2: DICTATION DRILL
  // ==========================================
  Widget _buildStage1Dictation() {
    final item = _currentItem!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          alignment: Alignment.centerLeft,
          child: const Text(
            'CHÉP CHÍNH TẢ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFFC85F78),
              letterSpacing: 0.8,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFF3E8EC)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.03),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (item.partOfSpeech != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.partOfSpeech!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.meaning,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF292528),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Nghe rồi gõ lại đúng từ bạn vừa nghe:',
                style: TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFDF2F4),
                  foregroundColor: const Color(0xFFC85F78),
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () {
                  HapticService.light();
                  AudioService.speak(item.term);
                },
                icon: const Icon(Icons.volume_up, size: 20),
                label: const Text(
                  'Nghe lại',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 16),
              if (!(_drillChecked && _drillIsCorrect)) ...[
                TextField(
                  controller: _drillController,
                  autofocus: true,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF292528),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Gõ từ bạn nghe được...',
                    hintStyle: TextStyle(
                      fontSize: 15,
                      color: Colors.grey.shade400,
                      fontWeight: FontWeight.w400,
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: Color(0xFFC85F78), width: 1.5),
                    ),
                  ),
                  onSubmitted: (_) => _checkDictation(),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton.icon(
                      onPressed: _hintCount >= 3 ? null : _giveHint,
                      icon: const Icon(Icons.lightbulb_outline, size: 16),
                      label: Text(
                        'Gợi ý thêm ($_hintCount/3)',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC85F78),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: _drillController.text.trim().isEmpty
                          ? null
                          : _checkDictation,
                      child: const Text(
                        'Kiểm tra',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ],
              if (_drillChecked && !_drillIsCorrect) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: Color(0xFFDC2626), size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Chưa chính xác, hãy nghe lại hoặc dùng gợi ý nhé!',
                          style: TextStyle(
                            fontSize: 13,
                            color: Color(0xFFDC2626),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),

        // Fixed Success Banner (Green Card)
        if (_drillChecked && _drillIsCorrect) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBBF7D0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFDCFCE7),
                        foregroundColor: const Color(0xFF15803D),
                      ),
                      onPressed: () {
                        HapticService.light();
                        AudioService.speak(item.term);
                      },
                      icon: const Icon(Icons.volume_up, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'CHÍNH XÁC: ',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                              Text(
                                item.term,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Nghĩa: ${item.meaning}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFF166534),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (item.exampleSentence != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Ví dụ: ${item.exampleSentence}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF374151),
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF15803D),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _proceedToTranslate,
                    child: const Text(
                      'Viết câu →',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ==========================================
  // STAGE 2: DỊCH CÂU CÓ SẴN (TRANSLATION DRILL)
  // ==========================================
  Widget _buildStage2Translate() {
    final item = _currentItem!;
    final isBookmarked = _bookmarkedIds.contains(item.id);
    final ex = _activeTranslateExercise;
    final analysis = _analyzeTranslation();
    final mistakes = analysis['mistakes'] as List<Map<String, String>>;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'DỊCH CÂU CÓ SẴN',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFFC85F78),
                letterSpacing: 0.8,
              ),
            ),
            IconButton(
              icon: Icon(
                isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: isBookmarked
                    ? const Color(0xFFC85F78)
                    : const Color(0xFF9CA3AF),
                size: 20,
              ),
              onPressed: () => _handleSaveToNotebook(item.id),
              tooltip: isBookmarked ? 'Đã lưu' : 'Lưu vào sổ',
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Word Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF3E8EC)),
          ),
          child: Row(
            children: [
              Text(
                item.term,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF292528),
                ),
              ),
              if (item.partOfSpeech != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    item.partOfSpeech!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.meaning,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Prompt Box with Interactive Chunks
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE5E7EB)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DỊCH CÂU NÀY SANG TIẾNG ANH',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF6B7280),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
              // Chunks display
              if (ex.chunks.isNotEmpty) ...[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(ex.chunks.length, (idx) {
                    final chunk = ex.chunks[idx];
                    final isSelected = _selectedChunkIndex == idx;
                    final isTarget = chunk.en
                        .toLowerCase()
                        .contains(item.term.toLowerCase());

                    return GestureDetector(
                      onTap: () {
                        HapticService.selection();
                        setState(() {
                          _selectedChunkIndex = isSelected ? null : idx;
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFFDF2F4)
                              : isTarget
                                  ? const Color(0xFFFEF3C7)
                                  : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? const Color(0xFFC85F78)
                                : isTarget
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFFD1D5DB),
                          ),
                        ),
                        child: Text(
                          chunk.vi,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: isTarget
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: const Color(0xFF1F2937),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                if (_selectedChunkIndex != null &&
                    _selectedChunkIndex! < ex.chunks.length) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDF2F4),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.lightbulb,
                            size: 16, color: Color(0xFFC85F78)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Gợi ý: "${ex.chunks[_selectedChunkIndex!].en}"',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFC85F78),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ] else ...[
                Text(
                  ex.vi,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F2937),
                  ),
                ),
              ],
            ],
          ),
        ),

        // Easy / Hard mode toggle
        if (!_translateChecked && item.cwh != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () {
                HapticService.light();
                setState(() => _isHardMode = !_isHardMode);
              },
              icon: Icon(
                _isHardMode ? Icons.arrow_back : Icons.arrow_forward,
                size: 14,
                color: const Color(0xFFC85F78),
              ),
              label: Text(
                _isHardMode ? 'Viết câu dễ hơn' : 'Viết câu khó hơn',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC85F78),
                ),
              ),
            ),
          ),
        ],

        const SizedBox(height: 12),
        // Input Textarea or Review
        if (!_translateChecked) ...[
          TextField(
            controller: _translateController,
            maxLines: 3,
            style: const TextStyle(fontSize: 15, color: Color(0xFF1F2937)),
            decoration: InputDecoration(
              hintText: 'Dịch câu sang tiếng Anh...',
              hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade400),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    const BorderSide(color: Color(0xFFC85F78), width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC85F78),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _translateController.text.trim().isEmpty
                ? null
                : _checkTranslation,
            child: const Text(
              'Kiểm tra',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        ] else ...[
          // REVIEW MODE
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: mistakes.isNotEmpty
                  ? const Color(0xFFFFFBEB)
                  : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: mistakes.isNotEmpty
                    ? const Color(0xFFFDE68A)
                    : const Color(0xFFBBF7D0),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  mistakes.isNotEmpty
                      ? Icons.lightbulb
                      : Icons.check_circle,
                  color: mistakes.isNotEmpty
                      ? const Color(0xFFD97706)
                      : const Color(0xFF16A34A),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    mistakes.isNotEmpty
                        ? 'Mình soát thấy ${mistakes.length} chỗ cần chỉnh - sửa lại cho bạn nè.'
                        : 'Câu của bạn rất chuẩn xác! Tuyệt vời!',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: mistakes.isNotEmpty
                          ? const Color(0xFF92400E)
                          : const Color(0xFF166534),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // User Sentence vs Model Sentence
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E7EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CÂU CỦA BẠN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _translateController.text,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF1F2937),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (mistakes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: mistakes.map((m) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          m['explanation'] ?? '',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFFD97706),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const Divider(height: 24, thickness: 1),
                const Text(
                  'MÌNH SỬA LẠI (ĐÁP ÁN MẪU)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF15803D),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  ex.en,
                  style: const TextStyle(
                    fontSize: 15,
                    color: Color(0xFF15803D),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Color(0xFFD1D5DB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _rewriteTranslation,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text(
                    'Viết lại',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF374151),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC85F78),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _proceedToWriteOwn,
                  child: const Text(
                    'Viết câu của bạn →',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ==========================================
  // STAGE 3: VIẾT CÂU CỦA BẠN (WRITE OWN DRILL)
  // ==========================================
  Widget _buildStage3WriteOwn() {
    final item = _currentItem!;
    final isBookmarked = _bookmarkedIds.contains(item.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'VIẾT CÂU CỦA BẠN',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFFC85F78),
                letterSpacing: 0.8,
              ),
            ),
            IconButton(
              icon: Icon(
                isBookmarked ? Icons.bookmark : Icons.bookmark_border,
                color: isBookmarked
                    ? const Color(0xFFC85F78)
                    : const Color(0xFF9CA3AF),
                size: 20,
              ),
              onPressed: () => _handleSaveToNotebook(item.id),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Word Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF3E8EC)),
          ),
          child: Row(
            children: [
              Text(
                item.term,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF292528),
                ),
              ),
              if (item.partOfSpeech != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    item.partOfSpeech!,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.meaning,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Box: Đến lượt bạn
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF2F4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF9D2DC)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ĐẾN LƯỢT BẠN',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFC85F78),
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Viết một câu tiếng Anh của riêng bạn với từ vựng này:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF292528),
                ),
              ),
            ],
          ),
        ),

        // Chunk formula if exists
        if (item.chunk != null && item.chunk!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                const Text(
                  'DÙNG CỤM: ',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFB45309),
                  ),
                ),
                Expanded(
                  child: Text(
                    item.chunk!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),
        // Textarea
        TextField(
          controller: _writeOwnController,
          maxLines: 3,
          style: const TextStyle(fontSize: 15, color: Color(0xFF1F2937)),
          decoration: InputDecoration(
            hintText: 'Viết một câu tiếng Anh...',
            hintStyle: TextStyle(fontSize: 14, color: Colors.grey.shade400),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: Color(0xFFC85F78), width: 1.5),
            ),
          ),
        ),

        // Optional Idea Hint Drawer
        if (_showIdeaHint && _activeWriteOwnHint != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gợi ý ý tưởng: ${_activeWriteOwnHint!.vi.replaceAll(RegExp(r'<[^>]*>'), '')}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cấu trúc tham khảo: ${_activeWriteOwnHint!.en}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: Color(0xFF3B82F6),
                  ),
                ),
              ],
            ),
          ),
        ],

        // Feedback alert
        if (_writeOwnChecked) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _writeOwnPassed
                  ? const Color(0xFFF0FDF4)
                  : const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _writeOwnPassed
                    ? const Color(0xFFBBF7D0)
                    : const Color(0xFFFECACA),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _writeOwnPassed ? Icons.check_circle : Icons.warning_amber,
                  color: _writeOwnPassed
                      ? const Color(0xFF16A34A)
                      : const Color(0xFFDC2626),
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _writeOwnPassed
                        ? 'Rất tốt! Bạn đã sử dụng thành công từ "${item.term}" trong câu của mình.'
                        : 'Đừng quên sử dụng từ "${item.term}" trong câu của bạn nhé!',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _writeOwnPassed
                          ? const Color(0xFF166534)
                          : const Color(0xFFB91C1C),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton.icon(
              onPressed: () {
                HapticService.light();
                setState(() => _showIdeaHint = !_showIdeaHint);
              },
              icon: const Icon(Icons.lightbulb_outline,
                  size: 16, color: Color(0xFFD97706)),
              label: const Text(
                'Bí ý? Gợi ý câu tiếng Việt',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFD97706),
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _writeOwnChecked && _writeOwnPassed
                    ? const Color(0xFF15803D)
                    : const Color(0xFFC85F78),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _writeOwnChecked && _writeOwnPassed
                  ? () => _finishCurrentWord(true)
                  : _writeOwnController.text.trim().isEmpty
                      ? null
                      : _checkWriteOwn,
              child: Text(
                _writeOwnChecked && _writeOwnPassed
                    ? (_currentIndex + 1 < widget.items.length
                        ? 'Từ tiếp theo →'
                        : 'Hoàn thành bài học 🎉')
                    : 'Kiểm tra',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // CELEBRATION / SUMMARY SCREEN
  // ==========================================
  Widget _buildCelebrationScreen() {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Tổng kết phiên học'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () {
            widget.onSessionComplete();
            Navigator.pop(context);
          },
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Trophy Icon
              Center(
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFEF3C7),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.emoji_events,
                      size: 52,
                      color: Color(0xFFD97706),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Hoàn thành bài học 10 từ!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF292528),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Bạn vừa hoàn thành trọn vẹn cả 3 bước (Hiểu nghĩa, Dịch câu, Viết câu) cho bài học từ vựng "${widget.deckName}". Tuyệt vời lắm!',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF6B7280),
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              // Stats Row
              Row(
                children: [
                  _buildStatTile(
                    label: 'Từ đã học',
                    value: '${_completedWordIds.length}',
                    color: const Color(0xFF15803D),
                  ),
                  const SizedBox(width: 12),
                  _buildStatTile(
                    label: 'Mục tiêu bài học',
                    value: '${widget.items.length}',
                    color: const Color(0xFFC85F78),
                  ),
                  const SizedBox(width: 12),
                  _buildStatTile(
                    label: 'Trạng thái',
                    value: '100%',
                    color: const Color(0xFFD97706),
                  ),
                ],
              ),
              const Spacer(),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC85F78),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  widget.onSessionComplete();
                  Navigator.pop(context);
                },
                child: const Text(
                  'Học tiếp 10 từ khác →',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  widget.onSessionComplete();
                  Navigator.pop(context);
                },
                child: const Text(
                  'Quay lại danh sách bộ từ',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF374151),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatTile({
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF6B7280),
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
