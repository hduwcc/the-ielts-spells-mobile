import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../gamification/services/quest_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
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
  String? _writeOwnFeedback;
  bool _showIdeaHint = false;

  // Session Completed
  bool _isSessionFinished = false;
  bool _savingProgress = false;

  void _onTextInputChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _drillController.addListener(_onTextInputChanged);
    _translateController.addListener(_onTextInputChanged);
    _writeOwnController.addListener(_onTextInputChanged);
    for (final it in widget.items) {
      if (it.savedInNotebook) {
        _bookmarkedIds.add(it.id);
      }
    }
  }

  @override
  void dispose() {
    _drillController.removeListener(_onTextInputChanged);
    _translateController.removeListener(_onTextInputChanged);
    _writeOwnController.removeListener(_onTextInputChanged);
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
      _writeOwnFeedback = null;
      _showIdeaHint = false;
    });
  }

  Future<void> _finishCurrentWord(bool isMastered) async {
    final item = _currentItem;
    if (item == null || _savingProgress || _completedWordIds.contains(item.id)) {
      return;
    }

    final status = isMastered ? 'MASTERED' : 'FAMILIAR';
    _savingProgress = true;
    bool saved;
    try {
      saved = await ApiClient.updateCuratedProgress(
        deckId: widget.deckId,
        itemId: item.id,
        masteryStatus: status,
      );
    } catch (_) {
      saved = false;
    } finally {
      _savingProgress = false;
    }
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Chưa lưu được tiến độ. Vui lòng thử lại.'),
      ));
      return;
    }
    item.masteryStatus = status;
    _completedWordIds.add(item.id);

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
      if (!mounted) return;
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
    if (!mounted) return;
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
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Chưa lưu được từ vựng. Vui lòng kiểm tra kết nối và thử lại.')));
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
      _writeOwnFeedback = null;
      _showIdeaHint = false;
    });
  }

  bool _containsTargetWordOrInflection(String sentenceLower, String baseTerm) {
    final clean = baseTerm.trim().toLowerCase();
    if (clean.isEmpty) return true;
    final stem = clean.endsWith('e') && clean.length > 3
        ? clean.substring(0, clean.length - 1)
        : clean;
    final pattern = RegExp(
      '\\b(${RegExp.escape(clean)}(?:s|es|ed|ing)?|${RegExp.escape(stem)}(?:ed|ing|es))\\b',
    );
    return pattern.hasMatch(sentenceLower) || sentenceLower.contains(clean);
  }

  List<Map<String, String>> _diagnoseEnglishGrammar(String sentence) {
    final issues = <Map<String, String>>[];
    final lower = sentence.toLowerCase();

    // 1. Plural subject paired with singular verb/auxiliary ("marks doesn't", "grades is", "they doesn't")
    final pluralMismatch = RegExp(
      r"\b(they|we|you|these|those|people|students|children|friends|books|marks|grades|scores|things|problems|results|skills|words|facts|[a-z]{3,}[^siu]s)\s+(doesn't|does\s+not|is|isn't|is\s+not|was|wasn't|was\s+not|has|hasn't)\b",
    ).firstMatch(lower);
    if (pluralMismatch != null) {
      final subj = pluralMismatch.group(1) ?? '';
      final verb = pluralMismatch.group(2) ?? '';
      if (subj != 'this' &&
          subj != 'his' &&
          subj != 'news' &&
          subj != 'always' &&
          subj != 'perhaps') {
        issues.add({
          'token': '$subj $verb',
          'explanation':
              'Hòa hợp chủ ngữ – động từ: chủ ngữ số nhiều "$subj" phải đi với "don\'t / do not / are / were / have", không dùng "$verb".',
        });
      }
    }

    // 2. Pronoun "I" paired with is/are/doesn't or 3rd-person singular with don't/are
    final iMismatch =
        RegExp(r"\bi\s+(is|isn't|are|aren't|doesn't|does\s+not)\b")
            .firstMatch(lower);
    if (iMismatch != null) {
      issues.add({
        'token': 'I ${iMismatch.group(1)}',
        'explanation':
            'Chủ ngữ "I" dùng với "am / don\'t / do not", không dùng "${iMismatch.group(1)}".',
      });
    }
    final heSheItMismatch = RegExp(
      r"\b(he|she|it)\s+(don't|do\s+not|are|aren't|were|weren't|have)\b",
    ).firstMatch(lower);
    if (heSheItMismatch != null) {
      issues.add({
        'token': '${heSheItMismatch.group(1)} ${heSheItMismatch.group(2)}',
        'explanation':
            'Ngôi thứ 3 số ít "${heSheItMismatch.group(1)}" phải đi với "doesn\'t / is / was / has".',
      });
    }

    // 3. Broken comparative using "than" without comparative form ("matter than" instead of "matter as much as" / "more ... than")
    if (RegExp(r'\bthan\b').hasMatch(lower)) {
      final hasComparativeWord = RegExp(
        r'\b(more|less|fewer|rather|other|better|worse|earlier|later|higher|lower|faster|slower|bigger|smaller|easier|harder|greater|larger|stronger|weaker|cheaper|richer|poorer|[a-z]+er)\b',
      ).hasMatch(lower.split(RegExp(r'\bthan\b')).first);
      if (!hasComparativeWord) {
        issues.add({
          'token': 'than',
          'explanation':
              'Cấu trúc so sánh chưa chuẩn với "than": nếu diễn đạt "không ... bằng", hãy dùng "not ... as much as" (hoặc thêm "more / -er" trước "than").',
        });
      }
    }

    return issues;
  }

  // Stage 3 Check
  void _checkWriteOwn() {
    final item = _currentItem;
    final raw = _writeOwnController.text.trim();
    if (item == null || raw.isEmpty) return;

    final lower = raw.toLowerCase();
    final words = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final hasTarget = _containsTargetWordOrInflection(lower, item.term);
    final grammarIssues = _diagnoseEnglishGrammar(raw);

    String? feedback;
    bool passed = true;
    if (!hasTarget) {
      passed = false;
      feedback = 'Đừng quên sử dụng từ "${item.term}" trong câu của bạn nhé!';
    } else if (words.length < 4) {
      passed = false;
      feedback =
          'Hãy viết thành câu hoàn chỉnh tối thiểu 4 từ có chủ ngữ và vị ngữ.';
    } else if (grammarIssues.isNotEmpty) {
      passed = false;
      feedback = grammarIssues.first['explanation'];
    } else {
      feedback = 'Rất tốt! Câu đúng ngữ pháp và dùng chuẩn từ "${item.term}".';
    }

    setState(() {
      _writeOwnChecked = true;
      _writeOwnPassed = passed;
      _writeOwnFeedback = feedback;
    });

    if (passed) {
      AudioService.playSuccess();
      HapticService.medium();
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
      return {
        'mistakes': <Map<String, String>>[],
        'corrected': '',
        'isExactOrClose': false
      };
    }

    final userText = _translateController.text.trim();
    final modelText = _activeTranslateExercise.en.trim();
    final userLower = userText.toLowerCase();
    final modelLower = modelText.toLowerCase();

    final List<Map<String, String>> mistakes = [];

    // 1. Missing target term or its valid inflection
    if (!_containsTargetWordOrInflection(userLower, item.term)) {
      mistakes.add({
        'token': item.term,
        'explanation': 'Thiếu từ trọng tâm "${item.term}" trong câu.',
      });
    }

    // 2. Grammar & comparative structure checks (Subject-Verb agreement, broken "than")
    mistakes.addAll(_diagnoseEnglishGrammar(userText));

    // 3. Negation parity check (e.g. model uses "do not / doesn't / never" while learner omitted negation)
    final modelHasNeg = RegExp(r"\b(not|n't|never|no)\b").hasMatch(modelLower);
    final userHasNeg = RegExp(r"\b(not|n't|never|no)\b").hasMatch(userLower);
    if (modelHasNeg && !userHasNeg) {
      mistakes.add({
        'token': 'not',
        'explanation':
            'Câu gốc mang nghĩa phủ định — bạn đang thiếu từ phủ định (not / don\'t / doesn\'t).',
      });
    }

    // 4. Preposition & collocation checks
    if (item.chunk != null &&
        item.chunk!.contains(' to ') &&
        userLower.contains(' for ')) {
      mistakes.add({
        'token': 'for',
        'explanation': 'Dùng giới từ "to" theo cấu trúc "${item.chunk}".',
      });
    }
    if (userLower.contains('do exercise')) {
      mistakes.add({
        'token': 'do exercise',
        'explanation': 'Dùng "exercise" trực tiếp thay vì "do exercise".',
      });
    }

    // 5. Semantic closeness (honest feedback even when synonym like "marks" vs "grades" is used)
    const synonyms = <String, String>{
      'marks': 'grades',
      'scores': 'grades',
      'mark': 'grade',
      'score': 'grade',
      'genuine': 'real',
      'true': 'real',
      'significant': 'important',
      'kids': 'children',
    };
    Set<String> extractContentTokens(String s) {
      const stop = {
        'the',
        'a',
        'an',
        'is',
        'are',
        'am',
        'to',
        'of',
        'in',
        'on',
        'at',
        'do',
        'does',
        'did',
        'not'
      };
      return s
          .replaceAll(RegExp(r"[^\w\s']"), ' ')
          .split(RegExp(r'\s+'))
          .map((t) => synonyms[t] ?? t)
          .where((t) => t.length > 1 && !stop.contains(t))
          .toSet();
    }

    final userTokens = extractContentTokens(userLower);
    final modelTokens = extractContentTokens(modelLower);
    final overlap = modelTokens.isEmpty
        ? 1.0
        : userTokens.intersection(modelTokens).length / modelTokens.length;

    if (mistakes.isEmpty && overlap < 0.45) {
      mistakes.add({
        'token': 'meaning',
        'explanation':
            'Nghĩa câu còn hơi lệch so với câu gợi ý — hãy đối chiếu cấu trúc mẫu bên dưới.',
      });
    }

    return {
      'mistakes': mistakes,
      'corrected': modelText,
      'isExactOrClose': mistakes.isEmpty && overlap >= 0.75,
    };
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.deckName)),
        body: const AppEmptyState(
          icon: Icons.auto_stories_outlined,
          title: 'Bộ từ này chưa có dữ liệu từ vựng.',
        ),
      );
    }

    if (_isSessionFinished) {
      return _buildCelebrationScreen();
    }

    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: _buildTopNav(c),
      body: SafeArea(
        child: Column(
          children: [
            _buildProgressBarAndStepper(c),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: _buildCurrentStageView(c),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TOP NAVIGATION
  PreferredSizeWidget _buildTopNav(AppSemanticColors c) {
    return AppBar(
      backgroundColor: c.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_rounded, color: c.textPrimary),
        onPressed: _showExitConfirmation,
      ),
      title: Text(
        widget.deckName,
        style: TextStyle(
          color: c.textPrimary,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        TextButton.icon(
          onPressed: _handleSkipKnown,
          icon: Icon(Icons.skip_next_rounded, size: 18, color: c.accentStrong),
          label: Text(
            'Đã biết, bỏ qua →',
            style: TextStyle(
              color: c.accentStrong,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  void _showExitConfirmation() {
    final c = AppColors.of(context);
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
              backgroundColor: c.primaryAction,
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
  Widget _buildProgressBarAndStepper(AppSemanticColors c) {
    final currentStepNum =
        (_subStep == SubStep.flashcard || _subStep == SubStep.dictation)
            ? 1
            : _subStep == SubStep.translate
                ? 2
                : 3;

    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        final stagePose = switch (_subStep) {
          SubStep.flashcard => MascotPose.reading,
          SubStep.dictation =>
            _drillIsCorrect ? MascotPose.celebration : MascotPose.thinking,
          SubStep.translate =>
            _translateChecked ? MascotPose.encouraging : MascotPose.writing,
          SubStep.writeOwn =>
            _writeOwnChecked ? MascotPose.celebration : MascotPose.writing,
        };
        final stagePrompt = switch (_subStep) {
          SubStep.flashcard =>
            'Nghe phát âm & ghi nhớ ngữ cảnh cùng ${mentor.name}!',
          SubStep.dictation => _drillIsCorrect
              ? 'Chuẩn chính tả rồi! Tiếp tục sang bước dịch câu nhé.'
              : 'Nghe thật kỹ từng âm tiết và gõ lại từ vựng.',
          SubStep.translate =>
            'Dịch tự nhiên sang tiếng Anh và dùng từ mục tiêu nhé.',
          SubStep.writeOwn => 'Tự đặt 1 câu mang dấu ấn của riêng bạn nào!',
        };

        return Container(
          color: c.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              Row(
                children: [
                  SpellieMascotWidget(
                    kind: profile.mascotKind,
                    pose: stagePose,
                    size: 52,
                    animateFloat: false,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Từ ${_currentIndex + 1} / ${widget.items.length}',
                              style: AppTypography.tabularStyle(
                                TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Row(
                                children:
                                    List.generate(widget.items.length, (idx) {
                                  final isDone = idx < _currentIndex;
                                  final isActive = idx == _currentIndex;
                                  return Expanded(
                                    child: Container(
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 2),
                                      decoration: BoxDecoration(
                                        color: isDone
                                            ? c.success
                                            : isActive
                                                ? c.primaryAction
                                                : c.borderSoft,
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          stagePrompt,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: mentor.accentColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildStepperItem(
                    c: c,
                    stepNum: 1,
                    label: 'Hiểu nghĩa',
                    isActive: currentStepNum == 1,
                    isDone: currentStepNum > 1,
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: c.textSoft),
                  _buildStepperItem(
                    c: c,
                    stepNum: 2,
                    label: 'Dịch câu',
                    isActive: currentStepNum == 2,
                    isDone: currentStepNum > 2,
                  ),
                  Icon(Icons.chevron_right_rounded,
                      size: 16, color: c.textSoft),
                  _buildStepperItem(
                    c: c,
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
      },
    );
  }

  Widget _buildStepperItem({
    required AppSemanticColors c,
    required int stepNum,
    required String label,
    required bool isActive,
    required bool isDone,
  }) {
    return Expanded(
      child: Padding(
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
                    ? c.success
                    : isActive
                        ? c.primaryAction
                        : c.borderSoft,
              ),
              child: Center(
                child: isDone
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : Text(
                        '$stepNum',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isActive ? Colors.white : c.textMuted,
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
                      ? c.accentStrong
                      : isDone
                          ? c.success
                          : c.textMuted,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStageView(AppSemanticColors c) {
    switch (_subStep) {
      case SubStep.flashcard:
        return _buildStage1Flashcard(c);
      case SubStep.dictation:
        return _buildStage1Dictation(c);
      case SubStep.translate:
        return _buildStage2Translate(c);
      case SubStep.writeOwn:
        return _buildStage3WriteOwn(c);
    }
  }

  Widget _buildWordContextBar(AppSemanticColors c, CuratedVocabItem item) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderCard),
      ),
      child: Row(
        children: [
          Text(
            item.term,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          if (item.partOfSpeech != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: c.info.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                item.partOfSpeech!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: c.info,
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item.meaning,
              style: TextStyle(fontSize: 13, color: c.textMuted),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageHeaderWithBookmark(
    AppSemanticColors c,
    String title,
    CuratedVocabItem item,
  ) {
    final isBookmarked = _bookmarkedIds.contains(item.id);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: c.accentStrong,
            letterSpacing: 0.8,
          ),
        ),
        IconButton(
          icon: Icon(
            isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            color: isBookmarked ? c.accentStrong : c.textSoft,
            size: 21,
          ),
          onPressed: () => _handleSaveToNotebook(item.id),
          tooltip: isBookmarked ? 'Đã lưu' : 'Lưu vào sổ',
        ),
      ],
    );
  }

  // ==========================================
  // STAGE 1.1: FLASHCARD
  // ==========================================
  Widget _buildStage1Flashcard(AppSemanticColors c) {
    final item = _currentItem!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              gradient: LinearGradient(
                colors: [
                  c.surface,
                  c.isDark ? c.surfaceRaised : const Color(0xFFFFF8FA),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: _isFlipped ? c.borderHighlight : c.borderCard,
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: c.primaryAction.withValues(alpha: c.isDark ? 0.18 : 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                if (!_isFlipped) ...[
                  const SizedBox(height: 16),
                  Text(
                    item.term,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 33,
                      fontWeight: FontWeight.w800,
                      color: c.primaryAction,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: c.accentSoft,
                          foregroundColor: c.accentStrong,
                        ),
                        onPressed: () {
                          HapticService.light();
                          AudioService.speak(item.term);
                        },
                        icon: const Icon(Icons.volume_up_rounded, size: 22),
                      ),
                      if (item.phonetic != null && item.phonetic!.isNotEmpty)
                        Text(
                          item.phonetic!,
                          style: TextStyle(
                            fontSize: 16,
                            color: c.textMuted,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      if (item.partOfSpeech != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: c.info.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item.partOfSpeech!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: c.info,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.touch_app_outlined,
                          size: 16, color: c.textSoft),
                      const SizedBox(width: 4),
                      Text(
                        'Chạm vào thẻ để lật xem nghĩa',
                        style: TextStyle(
                          fontSize: 13,
                          color: c.textSoft,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ] else ...[
                  Text(
                    item.term,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: c.textSoft,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.meaning,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: c.accentStrong,
                    ),
                  ),
                  if (item.exampleSentence != null &&
                      item.exampleSentence!.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderCard),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.exampleSentence!,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                          if (item.exampleSentenceVi != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              item.exampleSentenceVi!
                                  .replaceAll(RegExp(r'<[^>]*>'), ''),
                              style: TextStyle(
                                fontSize: 13,
                                color: c.textMuted,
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
                      color: c.textSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_isFlipped) ...[
          const SizedBox(height: 16),
          if (item.chunk != null && item.chunk!.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.warning.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.warning.withValues(alpha: 0.35)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CÔNG THỨC (CHUNK)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: c.warning,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.chunk!,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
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
                color: c.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.borderCard),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'COLLOCATIONS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: c.textMuted,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: item.collocations.map((col) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: c.borderHighlight),
                        ),
                        child: Text(
                          col,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: c.accentStrong,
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
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: c.primaryAction,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          onPressed: _proceedToDictation,
          child: const Text(
            'Luyện từ →',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // STAGE 1.2: DICTATION DRILL
  // ==========================================
  Widget _buildStage1Dictation(AppSemanticColors c) {
    final item = _currentItem!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            'CHÉP CHÍNH TẢ',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: c.accentStrong,
              letterSpacing: 0.8,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.borderCard),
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
                        color: c.info.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.partOfSpeech!,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: c.info,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      item.meaning,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Nghe rồi gõ lại đúng từ bạn vừa nghe:',
                style: TextStyle(fontSize: 13, color: c.textMuted),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accentSoft,
                  foregroundColor: c.accentStrong,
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
                icon: const Icon(Icons.volume_up_rounded, size: 20),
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
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Gõ từ bạn nghe được...',
                    hintStyle: TextStyle(
                      fontSize: 15,
                      color: c.textSoft,
                      fontWeight: FontWeight.w400,
                    ),
                    filled: true,
                    fillColor: c.canvas,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.borderCard),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.borderCard),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: c.accentStrong, width: 1.5),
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
                        backgroundColor: c.primaryAction,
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
                    color: c.error.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.error.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          color: c.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Chưa chính xác, hãy nghe lại hoặc dùng gợi ý nhé!',
                          style: TextStyle(
                            fontSize: 13,
                            color: c.error,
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
        if (_drillChecked && _drillIsCorrect) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.success.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.success.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: c.success.withValues(alpha: 0.2),
                        foregroundColor: c.success,
                      ),
                      onPressed: () {
                        HapticService.light();
                        AudioService.speak(item.term);
                      },
                      icon: const Icon(Icons.volume_up_rounded, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'CHÍNH XÁC: ',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: c.success,
                                ),
                              ),
                              Flexible(
                                child: Text(
                                  item.term,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: c.success,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Nghĩa: ${item.meaning}',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (item.exampleSentence != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Ví dụ: ${item.exampleSentence}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: c.textMuted,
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
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _proceedToTranslate,
                    child: const Text(
                      'Viết câu →',
                      style:
                          TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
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
  Widget _buildStage2Translate(AppSemanticColors c) {
    final item = _currentItem!;
    final ex = _activeTranslateExercise;
    final analysis = _analyzeTranslation();
    final mistakes = analysis['mistakes'] as List<Map<String, String>>;
    final bool isExactOrClose = analysis['isExactOrClose'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStageHeaderWithBookmark(c, 'DỊCH CÂU CÓ SẴN', item),
        const SizedBox(height: 6),
        _buildWordContextBar(c, item),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.borderCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DỊCH CÂU NÀY SANG TIẾNG ANH',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: c.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 10),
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
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? c.accentSoft
                              : isTarget
                                  ? c.warning.withValues(alpha: 0.14)
                                  : c.canvas,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? c.accentStrong
                                : isTarget
                                    ? c.warning
                                    : c.borderCard,
                          ),
                        ),
                        child: Text(
                          chunk.vi,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight:
                                isTarget ? FontWeight.w700 : FontWeight.w500,
                            color: c.textPrimary,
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
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.lightbulb_rounded,
                            size: 16, color: c.accentStrong),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Gợi ý: "${ex.chunks[_selectedChunkIndex!].en}"',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: c.accentStrong,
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
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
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
                _isHardMode
                    ? Icons.arrow_back_rounded
                    : Icons.arrow_forward_rounded,
                size: 14,
                color: c.accentStrong,
              ),
              label: Text(
                _isHardMode ? 'Viết câu dễ hơn' : 'Viết câu khó hơn',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.accentStrong,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (!_translateChecked) ...[
          TextField(
            controller: _translateController,
            maxLines: 3,
            style: TextStyle(fontSize: 15, color: c.textPrimary),
            decoration: InputDecoration(
              hintText: 'Dịch câu sang tiếng Anh...',
              hintStyle: TextStyle(fontSize: 14, color: c.textSoft),
              filled: true,
              fillColor: c.surface,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.borderCard),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.borderCard),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.accentStrong, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.primaryAction,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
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
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (mistakes.isNotEmpty ? c.warning : c.success)
                  .withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (mistakes.isNotEmpty ? c.warning : c.success)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  mistakes.isNotEmpty
                      ? Icons.lightbulb_rounded
                      : Icons.check_circle_rounded,
                  color: mistakes.isNotEmpty ? c.warning : c.success,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    mistakes.isNotEmpty
                        ? 'Mình soát thấy ${mistakes.length} lỗi cần chỉnh sửa bên dưới:'
                        : (isExactOrClose
                            ? 'Câu của bạn rất chuẩn xác! Tuyệt vời!'
                            : 'Đúng ngữ pháp & sát nghĩa! Tham khảo thêm câu mẫu tự nhiên bên dưới.'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.borderCard),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CÂU CỦA BẠN',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _translateController.text,
                  style: TextStyle(
                    fontSize: 15,
                    color: c.textPrimary,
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
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                Divider(height: 24, thickness: 1, color: c.borderSoft),
                Text(
                  'MÌNH SỬA LẠI (ĐÁP ÁN MẪU)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: c.success,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  ex.en,
                  style: TextStyle(
                    fontSize: 15,
                    color: c.success,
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
                    minimumSize: const Size(double.infinity, 48),
                    side: BorderSide(color: c.borderCard),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _rewriteTranslation,
                  icon: Icon(Icons.refresh_rounded,
                      size: 18, color: c.textPrimary),
                  label: Text(
                    'Viết lại',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primaryAction,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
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
  Widget _buildStage3WriteOwn(AppSemanticColors c) {
    final item = _currentItem!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStageHeaderWithBookmark(c, 'VIẾT CÂU CỦA BẠN', item),
        const SizedBox(height: 6),
        _buildWordContextBar(c, item),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.accentSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.borderHighlight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ĐẾN LƯỢT BẠN',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: c.accentStrong,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Viết một câu tiếng Anh của riêng bạn với từ vựng này:',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ),
        if (item.chunk != null && item.chunk!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.warning.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Text(
                  'DÙNG CỤM: ',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: c.warning,
                  ),
                ),
                Expanded(
                  child: Text(
                    item.chunk!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _writeOwnController,
          maxLines: 3,
          style: TextStyle(fontSize: 15, color: c.textPrimary),
          decoration: InputDecoration(
            hintText: 'Viết một câu tiếng Anh...',
            hintStyle: TextStyle(fontSize: 14, color: c.textSoft),
            filled: true,
            fillColor: c.surface,
            contentPadding: const EdgeInsets.all(14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.borderCard),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.borderCard),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.accentStrong, width: 1.5),
            ),
          ),
        ),
        if (_showIdeaHint && _activeWriteOwnHint != null) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.info.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.info.withValues(alpha: 0.35)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Gợi ý ý tưởng: ${_activeWriteOwnHint!.vi.replaceAll(RegExp(r'<[^>]*>'), '')}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c.info,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cấu trúc tham khảo: ${_activeWriteOwnHint!.en}',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (_writeOwnChecked) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (_writeOwnPassed ? c.success : c.error)
                  .withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (_writeOwnPassed ? c.success : c.error)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _writeOwnPassed
                      ? Icons.check_circle_rounded
                      : Icons.warning_amber_rounded,
                  color: _writeOwnPassed ? c.success : c.error,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _writeOwnFeedback ??
                        (_writeOwnPassed
                            ? 'Rất tốt! Bạn đã sử dụng thành công từ "${item.term}" trong câu của mình.'
                            : 'Đừng quên sử dụng từ "${item.term}" trong câu của bạn nhé!'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: c.textPrimary,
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
              icon: Icon(Icons.lightbulb_outline_rounded,
                  size: 16, color: c.warning),
              label: Text(
                'Bí ý? Gợi ý câu tiếng Việt',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.warning,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: _writeOwnChecked && _writeOwnPassed
                    ? c.success
                    : c.primaryAction,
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
                        : 'Hoàn thành bài học')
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
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: const Text('Tổng kết phiên học'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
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
              Center(
                child: SpellieMascotWidget(
                  kind: LearnerProfileService.instance.current.mascotKind,
                  pose: MascotPose.celebration,
                  size: 116,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Hoàn thành bài học 10 từ!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Bạn vừa hoàn thành trọn vẹn cả 3 bước (Hiểu nghĩa, Dịch câu, Viết câu) cho bài học từ vựng "${widget.deckName}". Tuyệt vời lắm!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: c.textMuted,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 28),
              AppStatStrip(
                items: [
                  AppStatItem(
                    label: 'Từ đã học',
                    value: '${_completedWordIds.length}',
                    accent: c.success,
                  ),
                  AppStatItem(
                    label: 'Mục tiêu',
                    value: '${widget.items.length}',
                    accent: c.accentStrong,
                  ),
                  AppStatItem(
                    label: 'Trạng thái',
                    value: '100%',
                    accent: c.gold,
                  ),
                ],
              ),
              const Spacer(),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.primaryAction,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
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
                  minimumSize: const Size(double.infinity, 48),
                  side: BorderSide(color: c.borderCard),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  widget.onSessionComplete();
                  Navigator.pop(context);
                },
                child: Text(
                  'Quay lại danh sách bộ từ',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
