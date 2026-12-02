import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/app_navigation.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../dictionary/presentation/widgets/quick_lookup_sheet.dart';
import '../../ai_mentor/models/ai_mentor_models.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/bilingual_story_repository.dart';
import '../models/bilingual_story_models.dart';
import 'story_library_screen.dart';
import 'widgets/story_theme_helper.dart';

class StoryReaderScreen extends StatefulWidget {
  final BilingualStory story;
  final bool openedFromLibrary;

  const StoryReaderScreen({
    super.key,
    required this.story,
    this.openedFromLibrary = false,
  });

  @override
  State<StoryReaderScreen> createState() => _StoryReaderScreenState();
}

class _StoryReaderScreenState extends State<StoryReaderScreen> {
  final BilingualStoryRepository _repo = BilingualStoryRepository.instance;
  final ScrollController _scrollController = ScrollController();
  final List<TapGestureRecognizer> _tapRecognizers = [];
  final ValueNotifier<int?> _playingIndexNotifier = ValueNotifier<int?>(null);
  final ValueNotifier<bool> _isPlayingAllNotifier = ValueNotifier<bool>(false);
  late final List<GlobalKey> _sentenceKeys;

  bool _showVietnamese = true;
  bool _highlightVocab = true;
  double _fontScale = 1.0;
  bool _isBookmarked = false;
  bool _isCompleted = false;
  int _playbackSessionId = 0;

  final Set<int> _revealedSentenceIndices = {};
  final Map<int, int> _selectedQuizAnswers = {};
  late final Set<String> _highlightWordSet;
  Set<String> _weakWordSet = const {};
  late final DateTime _openedAt;

  @override
  void initState() {
    super.initState();
    _openedAt = DateTime.now();
    _sentenceKeys = List.generate(widget.story.sentences.length, (_) => GlobalKey());
    _highlightWordSet = widget.story.highlights
        .map((h) => h.word.toLowerCase().trim())
        .where((w) => w.isNotEmpty)
        .toSet();
    AudioService.init();
    _loadPrefs();
  }

  @override
  void dispose() {
    _playbackSessionId++;
    AudioService.stopSpeaking();
    _scrollController.dispose();
    _playingIndexNotifier.dispose();
    _isPlayingAllNotifier.dispose();
    _disposeTapRecognizers();
    super.dispose();
  }

  void _disposeTapRecognizers() {
    for (final rec in _tapRecognizers) {
      rec.dispose();
    }
    _tapRecognizers.clear();
  }

  Future<void> _loadPrefs() async {
    final bookmarks = await _repo.getBookmarkedIds();
    final completed = await _repo.getCompletedIds();
    final scale = await _repo.getFontScale();
    final showVi = await _repo.getShowTranslationDefault();
    final weakSet = await LearningMemoryService.instance.getWeakWordSetLower();
    if (!mounted) return;
    setState(() {
      _isBookmarked = bookmarks.contains(widget.story.id);
      _isCompleted = completed.contains(widget.story.id);
      _fontScale = scale;
      _showVietnamese = showVi;
      _weakWordSet = weakSet;
    });
  }

  Future<void> _toggleBookmark() async {
    HapticService.selection();
    final added = await _repo.toggleBookmark(widget.story.id);
    if (!mounted) return;
    setState(() => _isBookmarked = added);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(added ? 'Đã lưu truyện vào mục Yêu thích' : 'Đã bỏ lưu truyện'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _scrollToSentence(int index) {
    if (!mounted || index < 0 || index >= _sentenceKeys.length) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _sentenceKeys[index].currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
        alignment: 0.28,
      );
    });
  }

  Future<void> _speakSentence(int index) async {
    final sessionId = ++_playbackSessionId;
    _isPlayingAllNotifier.value = false;
    _playingIndexNotifier.value = index;
    _scrollToSentence(index);
    await AudioService.speakAndWait(
      widget.story.sentences[index].en,
      interrupt: true,
    );
    if (mounted && sessionId == _playbackSessionId && _playingIndexNotifier.value == index) {
      _playingIndexNotifier.value = null;
    }
  }

  Future<void> _togglePlayAll() async {
    if (_isPlayingAllNotifier.value) {
      _playbackSessionId++;
      _isPlayingAllNotifier.value = false;
      _playingIndexNotifier.value = null;
      await AudioService.stopSpeaking();
      return;
    }

    final sessionId = ++_playbackSessionId;
    _isPlayingAllNotifier.value = true;

    for (int i = 0; i < widget.story.sentences.length; i++) {
      if (!mounted || sessionId != _playbackSessionId) return;
      _playingIndexNotifier.value = i;
      _scrollToSentence(i);
      await AudioService.speakAndWait(
        widget.story.sentences[i].en,
        interrupt: i == 0,
      );
      if (!mounted || sessionId != _playbackSessionId) return;
      if (i < widget.story.sentences.length - 1) {
        await Future.delayed(const Duration(milliseconds: 140));
      }
    }

    if (!mounted || sessionId != _playbackSessionId) return;
    _isPlayingAllNotifier.value = false;
    _playingIndexNotifier.value = null;
  }

  void _goToStoryLibrary() {
    HapticService.selection();
    if (!mounted) return;
    if (widget.openedFromLibrary) {
      Navigator.of(context).pop(true);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const StoryLibraryScreen()),
    );
  }

  void _goToHome() {
    HapticService.selection();
    if (!mounted) return;
    AppNavigation.switchHomeTab(0);
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _completeReading() async {
    HapticService.heavy();
    final isFirst = await _repo.markCompleted(widget.story.id);
    await DailyRoutineService.instance.markStepCompleted('STORY');
    final elapsedSeconds = DateTime.now().difference(_openedAt).inSeconds.clamp(10, 1800);
    if (isFirst) {
      await ApiClient.submitGameResult(
        gameType: 'BILINGUAL_STORY',
        score: 20,
        maxCombo: 1,
        timeSpentSeconds: elapsedSeconds,
      );
      AudioService.playSuccess();
    }
    if (!mounted) return;
    setState(() => _isCompleted = true);
    _showCompletionSheet(isFirst: isFirst);
  }

  void _showCompletionSheet({required bool isFirst}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: AppColors.borderLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.success.withOpacity(0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.task_alt_rounded,
                    color: AppColors.success,
                    size: 36,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isFirst ? 'Hoàn thành bài đọc!' : 'Đã hoàn thành truyện này!',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isFirst
                      ? 'Đã ghi nhận tiến độ đọc truyện hôm nay cho "${widget.story.titleEn}".'
                      : 'Bạn muốn tiếp tục chọn truyện mới hay quay về trang chủ?',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _goToStoryLibrary();
                    },
                    icon: const Icon(Icons.menu_book_rounded),
                    label: const Text(
                      'Chọn truyện khác để đọc',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _goToHome();
                    },
                    icon: const Icon(Icons.home_rounded),
                    label: const Text(
                      'Về trang chủ',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  child: const Text('Ở lại trang đọc truyện'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openWordLookup(String word) {
    final clean = word.replaceAll(RegExp(r"[^A-Za-z'\-]"), '').trim();
    if (clean.length < 2) return;
    HapticService.selection();
    QuickLookupSheet.show(context, initialWord: clean);
  }

  void _showReaderSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Cài đặt hiển thị đọc truyện',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hiển thị dịch song ngữ (Tiếng Việt)'),
                    subtitle: const Text('Tắt để luyện đọc hiểu thuần tiếng Anh'),
                    activeColor: AppColors.primary,
                    value: _showVietnamese,
                    onChanged: (val) {
                      setModalState(() {});
                      setState(() => _showVietnamese = val);
                      _repo.setShowTranslationDefault(val);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Highlight từ vựng trọng tâm CEFR'),
                    subtitle: const Text('Tô nổi bật từ vựng quan trọng trong câu'),
                    activeColor: AppColors.primary,
                    value: _highlightVocab,
                    onChanged: (val) {
                      setModalState(() {});
                      setState(() => _highlightVocab = val);
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Cỡ chữ bài đọc', style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('${(_fontScale * 100).round()}%', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  Slider(
                    value: _fontScale,
                    min: 0.85,
                    max: 1.45,
                    divisions: 6,
                    activeColor: AppColors.primary,
                    onChanged: (v) {
                      setModalState(() {});
                      setState(() => _fontScale = v);
                      _repo.setFontScale(v);
                    },
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<InlineSpan> _buildInteractiveSentenceSpans(String text, TextStyle baseStyle) {
    final matches = RegExp(r"[A-Za-z]+(?:'[A-Za-z]+)?|[^A-Za-z]+").allMatches(text);
    final spans = <InlineSpan>[];

    for (final m in matches) {
      final token = m.group(0) ?? '';
      final isWord = RegExp(r'^[A-Za-z]').hasMatch(token);
      if (!isWord) {
        spans.add(TextSpan(text: token, style: baseStyle));
        continue;
      }

      final lower = token.toLowerCase();
      final isWeakWord = _highlightVocab && _weakWordSet.contains(lower);
      final isHighlight = _highlightVocab && _highlightWordSet.contains(lower);
      final rec = TapGestureRecognizer()..onTap = () => _openWordLookup(token);
      _tapRecognizers.add(rec);

      spans.add(
        TextSpan(
          text: token,
          recognizer: rec,
          style: baseStyle.copyWith(
            backgroundColor: isWeakWord
                ? const Color(0xFFFEF3C7)
                : (isHighlight ? const Color(0xFFCCFBF1) : null),
            color: isWeakWord
                ? const Color(0xFF92400E)
                : (isHighlight ? const Color(0xFF065F46) : baseStyle.color),
            fontWeight: (isWeakWord || isHighlight) ? FontWeight.w600 : baseStyle.fontWeight,
          ),
        ),
      );
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    _disposeTapRecognizers();
    final story = widget.story;
    final cefrStyle = StoryThemeMeta.cefrColors(story.cefr);
    final visual = StoryThemeMeta.categoryVisual(story.category);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: cefrStyle.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                story.cefr,
                style: TextStyle(
                  color: cefrStyle.text,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text('Đọc truyện song ngữ', overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: _isPlayingAllNotifier,
            builder: (_, isPlayingAll, __) => IconButton(
              tooltip: isPlayingAll ? 'Dừng đọc' : 'Nghe toàn bài',
              onPressed: _togglePlayAll,
              icon: Icon(
                isPlayingAll ? Icons.stop_circle_rounded : Icons.play_circle_fill_rounded,
                color: isPlayingAll ? AppColors.error : AppColors.primary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Cài đặt hiển thị',
            onPressed: _showReaderSettingsSheet,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Lưu truyện',
            onPressed: _toggleBookmark,
            icon: Icon(
              _isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              color: _isBookmarked ? AppColors.primary : null,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title Block (inspired by 4English reader layout)
                  Text(
                    story.titleEn,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: AppColors.textPrimary,
                      height: 1.25,
                    ),
                  ),
                  if (story.titleVi.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      story.titleVi,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontStyle: FontStyle.italic,
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Action Strip: Song ngữ | Cài đặt | Nghe toàn bài | Yêu thích
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildActionPill(
                        icon: _showVietnamese ? Icons.translate_rounded : Icons.visibility_off_rounded,
                        label: _showVietnamese ? 'Đang bật Song ngữ' : 'Ẩn tiếng Việt',
                        active: _showVietnamese,
                        onTap: () {
                          HapticService.selection();
                          final next = !_showVietnamese;
                          setState(() => _showVietnamese = next);
                          _repo.setShowTranslationDefault(next);
                        },
                      ),
                      _buildActionPill(
                        icon: Icons.format_size_rounded,
                        label: 'Cỡ chữ ${(_fontScale * 100).round()}%',
                        onTap: _showReaderSettingsSheet,
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable: _isPlayingAllNotifier,
                        builder: (_, isPlayingAll, __) => _buildActionPill(
                          icon: isPlayingAll ? Icons.stop_rounded : Icons.headphones_rounded,
                          label: isPlayingAll ? 'Dừng đọc' : 'Nghe toàn bài',
                          active: isPlayingAll,
                          onTap: _togglePlayAll,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Story Visual Motif Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: visual.gradient,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: visual.gradient.last.withOpacity(0.28),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: ValueListenableBuilder<LearnerProfile>(
                            valueListenable: LearnerProfileService.instance.profileNotifier,
                            builder: (_, profile, __) => ValueListenableBuilder<bool>(
                              valueListenable: _isPlayingAllNotifier,
                              builder: (_, isPlayingAll, __) => Center(
                                child: SpellieMascotWidget(
                                  kind: profile.mascotKind,
                                  pose: isPlayingAll
                                      ? MascotPose.ieltsListening
                                      : MascotPose.reading,
                                  size: 52,
                                  animateFloat: false,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${story.category} • Trình độ ${story.cefr}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${story.sentences.length} câu • ~${story.readingMinutes} phút đọc • ${story.wordCount} từ',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 12,
                                ),
                              ),
                              if (story.source.isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Nguồn: ${story.source}',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.75),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Highlighted Key Vocabulary Strip
                  if (story.highlights.isNotEmpty) ...[
                    const Text(
                      'Từ vựng nổi bật (chạm để tra & lưu ôn tập):',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: story.highlights.map((h) {
                        return ActionChip(
                          backgroundColor: const Color(0xFFECFDF5),
                          side: const BorderSide(color: Color(0xFFA7F3D0)),
                          onPressed: () => _openWordLookup(h.word),
                          label: Text(
                            '${h.word} (${h.cefr}): ${h.meaningVi}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF065F46),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Tap-word tip
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.primarySubtle,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.touch_app_rounded, size: 16, color: AppColors.primary),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Mẹo: Chạm vào bất kỳ từ tiếng Anh nào để tra từ điển tức thì & lưu vào Sổ từ!',
                            style: TextStyle(fontSize: 12, color: AppColors.primaryDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Bilingual Sentences Container
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.borderCard),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: List.generate(story.sentences.length, (idx) {
                        final sentence = story.sentences[idx];
                        final showThisVi = _showVietnamese || _revealedSentenceIndices.contains(idx);

                        final enStyle = TextStyle(
                          fontSize: 16.5 * _fontScale,
                          height: 1.55,
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w400,
                        );

                        final richTextWidget = Text.rich(
                          TextSpan(
                            children: _buildInteractiveSentenceSpans(sentence.en, enStyle),
                          ),
                        );

                        return ValueListenableBuilder<int?>(
                          valueListenable: _playingIndexNotifier,
                          child: richTextWidget,
                          builder: (_, playingIdx, cachedRichText) {
                            final isPlaying = playingIdx == idx;
                            return AnimatedContainer(
                              key: _sentenceKeys[idx],
                              duration: const Duration(milliseconds: 220),
                              margin: EdgeInsets.only(bottom: idx == story.sentences.length - 1 ? 0 : 16),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isPlaying ? AppColors.primarySubtle : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                                border: isPlaying
                                    ? Border.all(color: AppColors.primary.withOpacity(0.55), width: 1.5)
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: cachedRichText!),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        borderRadius: BorderRadius.circular(20),
                                        onTap: () => _speakSentence(idx),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: Icon(
                                            isPlaying ? Icons.graphic_eq_rounded : Icons.volume_up_rounded,
                                            size: 19,
                                            color: isPlaying ? AppColors.primary : AppColors.textTertiary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (sentence.vi.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    if (showThisVi)
                                      Text(
                                        sentence.vi,
                                        style: TextStyle(
                                          fontSize: 14 * _fontScale,
                                          fontStyle: FontStyle.italic,
                                          color: AppColors.textSecondary,
                                          height: 1.45,
                                        ),
                                      )
                                    else
                                      GestureDetector(
                                        onTap: () => setState(() => _revealedSentenceIndices.add(idx)),
                                        child: const Text(
                                          'Chạm để xem nghĩa tiếng Việt',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: AppColors.primary,
                                            decoration: TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            );
                          },
                        );
                      }),
                    ),
                  ),

                  // Moral Card (if fable has a moral)
                  if (story.moralEn != null && story.moralEn!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.goldCardBgStart,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.goldCardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.lightbulb_rounded, color: AppColors.gold, size: 20),
                              SizedBox(width: 6),
                              Text(
                                'Bài học rút ra (Moral)',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.goldCardText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            story.moralEn!,
                            style: TextStyle(
                              fontSize: 14.5 * _fontScale,
                              fontWeight: FontWeight.w600,
                              color: AppColors.goldCardText,
                            ),
                          ),
                          if ((story.moralVi ?? '').isNotEmpty && _showVietnamese) ...[
                            const SizedBox(height: 4),
                            Text(
                              story.moralVi!,
                              style: TextStyle(
                                fontSize: 13.5 * _fontScale,
                                fontStyle: FontStyle.italic,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],

                  // Comprehension Quiz Section
                  if (story.questions.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text(
                      'Kiểm tra đọc hiểu nhanh',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...List.generate(story.questions.length, (qIdx) {
                      final q = story.questions[qIdx];
                      final picked = _selectedQuizAnswers[qIdx];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.borderCard),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Câu ${qIdx + 1}: ${q.promptEn}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                            ),
                            if (q.promptVi.isNotEmpty && _showVietnamese) ...[
                              const SizedBox(height: 3),
                              Text(
                                q.promptVi,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontStyle: FontStyle.italic,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            ...List.generate(q.choices.length, (cIdx) {
                              final isPicked = picked == cIdx;
                              final isRight = cIdx == q.correctIndex;
                              Color bg = AppColors.background;
                              Color border = AppColors.borderCard;
                              if (picked != null) {
                                if (isRight) {
                                  bg = const Color(0xFFECFDF5);
                                  border = AppColors.success;
                                } else if (isPicked) {
                                  bg = const Color(0xFFFEF2F2);
                                  border = AppColors.error;
                                }
                              }
                              final choiceVi = cIdx < q.choicesVi.length ? q.choicesVi[cIdx] : '';

                              return GestureDetector(
                                onTap: picked == null
                                    ? () {
                                        HapticService.selection();
                                        setState(() => _selectedQuizAnswers[qIdx] = cIdx);
                                      }
                                    : null,
                                child: Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        q.choices[cIdx],
                                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                                      ),
                                      if (choiceVi.isNotEmpty && _showVietnamese)
                                        Text(
                                          choiceVi,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontStyle: FontStyle.italic,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                            if (picked != null && q.explanationVi.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                '💡 ${q.explanationVi}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ],

                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: const BorderSide(color: AppColors.primary),
                        backgroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        HapticService.selection();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AiMentorScreen(
                              initialMode: MentorMode.roleplay,
                              storyContext: story,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.auto_awesome_rounded, color: AppColors.primary),
                      label: const Text(
                        'Nhập vai / Luyện đọc theo truyện cùng bạn đồng hành',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _isCompleted ? AppColors.success : AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _completeReading,
                      icon: Icon(_isCompleted ? Icons.check_circle_rounded : Icons.task_alt_rounded),
                      label: Text(
                        _isCompleted ? 'Đã hoàn thành truyện này ✓' : 'Hoàn thành bài đọc',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                  ),
                  if (_isCompleted) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primaryDark,
                              side: const BorderSide(color: AppColors.primary),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _goToStoryLibrary,
                            icon: const Icon(Icons.menu_book_rounded, size: 18),
                            label: const Text(
                              'Chọn truyện khác',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.textPrimary,
                              side: const BorderSide(color: AppColors.border),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _goToHome,
                            icon: const Icon(Icons.home_rounded, size: 18),
                            label: const Text(
                              'Về trang chủ',
                              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionPill({
    required IconData icon,
    required String label,
    bool active = false,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppColors.primarySubtle : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? AppColors.primary : AppColors.borderCard),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: active ? AppColors.primary : AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active ? AppColors.primary : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
