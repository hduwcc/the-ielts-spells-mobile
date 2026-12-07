import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../dictionary/presentation/widgets/quick_lookup_sheet.dart';
import '../models/curated_vocab_models.dart';
import 'curated_deck_detail_screen.dart';
import 'curated_study_session_screen.dart';
import 'hands_free_podcast_screen.dart';

class SrsDeckScreen extends StatefulWidget {
  const SrsDeckScreen({super.key});

  @override
  State<SrsDeckScreen> createState() => _SrsDeckScreenState();
}

class _SrsDeckScreenState extends State<SrsDeckScreen> {
  int _activeTab = 1; // 0: Sổ từ của tôi, 1: Kho từ vựng tuyển chọn
  bool _isLoading = true;

  // Curated decks state
  List<CuratedDeckSummary> _curatedDecks = [];
  String _selectedCategory = 'ALL'; // ALL, BASIC, ADVANCED, INTENSIVE
  String _curatedSearchQuery = '';
  String? _loadingDeckId;

  // Personal notebook state
  List<Map<String, dynamic>> _personalCards = [];
  List<Map<String, dynamic>> _personalTopics = [];
  String _personalSearchQuery = '';
  String? _activeTopicId;

  // Personal SRS Study Mode
  bool _isPersonalStudyMode = false;
  int _studyIndex = 0;
  bool _isStudyCardFlipped = false;

  // Overall metrics
  int _totalWordsCount = 0;
  int _notLearnedCount = 0;
  int _familiarCount = 0;
  int _masteredCount = 0;

  @override
  void initState() {
    super.initState();
    _loadAllData();
  }

  Future<void> _loadAllData() async {
    setState(() => _isLoading = true);

    // 1. Load Personal Notebook
    final notebook = await ApiClient.getStudentVocabularyNotebook();
    final summary = notebook['summary'] as Map<String, dynamic>? ?? {};
    _personalCards = List<Map<String, dynamic>>.from(
      (notebook['cards'] as List? ?? [])
          .map((c) => Map<String, dynamic>.from(c as Map)),
    );
    _personalTopics = List<Map<String, dynamic>>.from(
      (notebook['topics'] as List? ?? [])
          .map((t) => Map<String, dynamic>.from(t as Map)),
    );

    // 2. Load Curated Decks
    final rawDecks = await ApiClient.getCuratedDecks();
    _curatedDecks =
        rawDecks.map((d) => CuratedDeckSummary.fromJson(d)).toList();

    // 3. Compute Metrics
    int notLearned = (summary['notLearned'] as num?)?.toInt() ?? 0;
    int familiar = (summary['familiar'] as num?)?.toInt() ?? 0;
    int mastered = (summary['mastered'] as num?)?.toInt() ?? 0;
    int total = (summary['total'] as num?)?.toInt() ?? _personalCards.length;

    // If personal notebook has 0 cards, show curated sum metrics
    if (total == 0 && _curatedDecks.isNotEmpty) {
      for (final d in _curatedDecks) {
        total += d.totalWords;
        notLearned += d.notLearnedCount;
        familiar += d.familiarCount;
        mastered += d.masteredCount;
      }
    }

    setState(() {
      _totalWordsCount = total;
      _notLearnedCount = notLearned;
      _familiarCount = familiar;
      _masteredCount = mastered;
      _isLoading = false;
    });
  }

  // Start Curated 10-word Study Session
  Future<void> _startCuratedSession(CuratedDeckSummary deck) async {
    HapticService.selection();
    setState(() => _loadingDeckId = deck.id);

    final sessionData = await ApiClient.getCuratedDeckSession(deck.id);
    final rawItems = (sessionData['items'] as List? ?? []);
    final sessionItems = rawItems
        .map((it) =>
            CuratedVocabItem.fromJson(Map<String, dynamic>.from(it as Map)))
        .toList();

    setState(() => _loadingDeckId = null);

    if (!mounted) return;

    if (sessionItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bộ từ này chưa có session từ vựng')),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CuratedStudySessionScreen(
          deckId: deck.id,
          deckName: deck.name,
          items: sessionItems,
          onSessionComplete: () {
            _loadAllData();
          },
        ),
      ),
    );

    _loadAllData();
  }

  // Open Curated Deck Details ("Xem từ")
  Future<void> _openCuratedDeckDetail(CuratedDeckSummary deck) async {
    HapticService.light();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CuratedDeckDetailScreen(
          deck: deck,
          onDeckUpdated: () {
            _loadAllData();
          },
        ),
      ),
    );
    _loadAllData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isPersonalStudyMode) {
      return _buildPersonalStudyModeScreen();
    }

    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeaderWithMetrics(),
            _buildTabNav(),
            Expanded(
              child: _isLoading
                  ? Center(
                      child: CircularProgressIndicator(color: c.accentStrong),
                    )
                  : _activeTab == 1
                      ? _buildCuratedVocabTab()
                      : _buildPersonalNotebookTab(),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // 1. HEADER & SUMMARY METRICS
  // ==========================================
  Widget _buildHeaderWithMetrics() {
    final c = AppColors.of(context);
    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: Icon(Icons.arrow_back_rounded, color: c.textPrimary),
                onPressed: () => Navigator.pop(context),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Icon(
                    Icons.auto_stories_rounded,
                    size: 20,
                    color: c.accentStrong,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sổ từ vựng',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      'Lưu từ mới và ôn lại bằng flashcard SRS',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.textMuted,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tra từ nhanh',
                onPressed: () => QuickLookupSheet.show(context),
                icon: Icon(Icons.translate_rounded, color: c.accentStrong),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppStatStrip(
            items: [
              AppStatItem(
                label: 'Tổng từ',
                value: '$_totalWordsCount',
                accent: c.accentStrong,
              ),
              AppStatItem(
                label: 'Chưa thuộc',
                value: '$_notLearnedCount',
                accent: c.textMuted,
              ),
              AppStatItem(
                label: 'Nhớ sơ',
                value: '$_familiarCount',
                accent: c.warning,
              ),
              AppStatItem(
                label: 'Đã thuộc',
                value: '$_masteredCount',
                accent: c.success,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 2. TAB NAVIGATOR (Sổ từ của tôi / Kho từ vựng)
  // ==========================================
  Widget _buildTabNav() {
    final c = AppColors.of(context);
    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        children: [
          _buildDeckTabPill(
            c: c,
            index: 0,
            icon: Icons.book_outlined,
            label: 'Sổ từ của tôi',
            badge: '${_personalCards.length}',
          ),
          const SizedBox(width: 8),
          _buildDeckTabPill(
            c: c,
            index: 1,
            icon: Icons.dashboard_outlined,
            label: 'Kho từ vựng',
            badge: '${_curatedDecks.length} bộ',
          ),
        ],
      ),
    );
  }

  Widget _buildDeckTabPill({
    required AppSemanticColors c,
    required int index,
    required IconData icon,
    required String label,
    required String badge,
  }) {
    final active = _activeTab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticService.selection();
          setState(() => _activeTab = index);
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 42),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active ? c.accentSoft : c.surfaceMuted,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? c.borderHighlight : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? c.accentStrong : c.textMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? c.accentStrong : c.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: active ? c.primaryAction : c.borderSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge,
                  style: AppTypography.tabularStyle(
                    TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : c.textMuted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 3. TAB: KHO TỪ VỰNG TUYỂN CHỌN (CURATED HUB)
  // ==========================================
  Widget _buildCuratedVocabTab() {
    final c = AppColors.of(context);
    final filteredDecks = _curatedDecks.where((deck) {
      final matchCat =
          _selectedCategory == 'ALL' || deck.category == _selectedCategory;
      final q = _curatedSearchQuery.trim().toLowerCase();
      final matchSearch = q.isEmpty ||
          deck.name.toLowerCase().contains(q) ||
          deck.description.toLowerCase().contains(q);
      return matchCat && matchSearch;
    }).toList();

    return Column(
      children: [
        Container(
          color: c.surface,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildCategoryPill(
                        'ALL', 'Tất cả bộ từ (${_curatedDecks.length})'),
                    const SizedBox(width: 8),
                    _buildCategoryPill('BASIC', 'Basic (Cơ bản)'),
                    const SizedBox(width: 8),
                    _buildCategoryPill('ADVANCED', 'Advanced (Nâng cao)'),
                    const SizedBox(width: 8),
                    _buildCategoryPill('INTENSIVE', 'Khóa chuyên sâu'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                onChanged: (val) => setState(() => _curatedSearchQuery = val),
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Tìm theo chủ đề, từ khóa...',
                  hintStyle: TextStyle(fontSize: 13, color: c.textSoft),
                  prefixIcon:
                      Icon(Icons.search_rounded, size: 18, color: c.textSoft),
                  filled: true,
                  fillColor: c.canvas,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
            ],
          ),
        ),
        Expanded(
          child: filteredDecks.isEmpty
              ? const AppEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Không tìm thấy bộ từ phù hợp',
                  subtitle: 'Thử đổi bộ lọc cấp độ hoặc từ khóa tìm kiếm.',
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: filteredDecks.length,
                  itemBuilder: (context, idx) =>
                      _buildCuratedDeckCard(filteredDecks[idx]),
                ),
        ),
      ],
    );
  }

  Widget _buildCategoryPill(String categoryKey, String label) {
    final c = AppColors.of(context);
    final isSelected = _selectedCategory == categoryKey;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() => _selectedCategory = categoryKey);
      },
      child: Container(
        constraints: const BoxConstraints(minHeight: 38),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? c.primaryAction : c.surfaceMuted,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? c.primaryAction : c.borderCard,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : c.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildCuratedDeckCard(CuratedDeckSummary deck) {
    final c = AppColors.of(context);
    final isDeckLoading = _loadingDeckId == deck.id;
    final pct = deck.masteredPercent;
    final badgeAccent = deck.category == 'BASIC'
        ? c.info
        : deck.category == 'ADVANCED'
            ? c.accentStrong
            : c.gold;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  deck.category,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: badgeAccent,
                  ),
                ),
              ),
              Text(
                '${deck.totalWords} từ',
                style: AppTypography.tabularStyle(
                  TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.textSoft,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            deck.name,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            deck.description,
            style: TextStyle(
              fontSize: 12.5,
              color: c.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: CircularProgressIndicator(
                      value: deck.totalWords > 0
                          ? deck.masteredCount / deck.totalWords
                          : 0,
                      strokeWidth: 4,
                      backgroundColor: c.borderSoft,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(c.primaryAction),
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: AppTypography.tabularStyle(
                      TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${deck.masteredCount} / ${deck.totalWords} từ dùng được',
                      style: AppTypography.tabularStyle(
                        TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${deck.familiarCount} từ cần xem lại • ${deck.notLearnedCount} từ mới',
                      style: AppTypography.tabularStyle(
                        TextStyle(
                          fontSize: 11.5,
                          color: c.textMuted,
                        ),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tra từ nhanh',
                onPressed: () => QuickLookupSheet.show(context),
                icon: Icon(Icons.translate_rounded, color: c.accentStrong),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primaryAction,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed:
                      isDeckLoading ? null : () => _startCuratedSession(deck),
                  icon: isDeckLoading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text(
                    'Học tiếp 10 từ →',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.textPrimary,
                    minimumSize: const Size(double.infinity, 44),
                    side: BorderSide(color: c.borderCard),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed:
                      isDeckLoading ? null : () => _openCuratedDeckDetail(deck),
                  child: const Text(
                    'Xem từ',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 4. TAB: SỔ TỪ CỦA TÔI (PERSONAL NOTEBOOK)
  // ==========================================
  Widget _buildPersonalNotebookTab() {
    final c = AppColors.of(context);
    final filtered = _personalCards.where((card) {
      if (_activeTopicId != null && card['topicId'] != _activeTopicId) {
        return false;
      }
      final q = _personalSearchQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final term = (card['term'] ?? '').toString().toLowerCase();
      final meaning = (card['meaning'] ?? '').toString().toLowerCase();
      return term.contains(q) || meaning.contains(q);
    }).toList();

    return Column(
      children: [
        Container(
          color: c.surface,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            children: [
              if (_personalTopics.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _activeTopicId = null),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 38),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: _activeTopicId == null
                                ? c.primaryAction
                                : c.surfaceMuted,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Tất cả (${_personalCards.length})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: _activeTopicId == null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _activeTopicId == null
                                  ? Colors.white
                                  : c.textMuted,
                            ),
                          ),
                        ),
                      ),
                      ..._personalTopics.map((top) {
                        final isSel = _activeTopicId == top['id'];
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: GestureDetector(
                            onTap: () =>
                                setState(() => _activeTopicId = top['id']),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 38),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: isSel ? c.primaryAction : c.surfaceMuted,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                top['name'] ?? 'Chủ đề',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight:
                                      isSel ? FontWeight.w700 : FontWeight.w500,
                                  color: isSel ? Colors.white : c.textMuted,
                                ),
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                onChanged: (val) => setState(() => _personalSearchQuery = val),
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Tìm từ trong sổ cá nhân...',
                  hintStyle: TextStyle(fontSize: 13, color: c.textSoft),
                  prefixIcon:
                      Icon(Icons.search_rounded, size: 18, color: c.textSoft),
                  filled: true,
                  fillColor: c.canvas,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
            ],
          ),
        ),
        if (filtered.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primaryAction,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      HapticService.selection();
                      setState(() {
                        _isPersonalStudyMode = true;
                        _studyIndex = 0;
                        _isStudyCardFlipped = false;
                      });
                    },
                    icon: const Icon(Icons.style_rounded, size: 18),
                    label: Text(
                      'Ôn tập ${filtered.length} từ →',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.accentStrong,
                      side: BorderSide(color: c.borderHighlight),
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      HapticService.selection();
                      final podcastItems = filtered
                          .map((item) => CuratedVocabItem(
                                id: item['id']?.toString() ?? '',
                                deckId: 'personal',
                                term: item['term']?.toString() ?? '',
                                partOfSpeech: item['partOfSpeech']?.toString(),
                                meaning: item['meaning']?.toString() ?? '',
                                exampleSentence:
                                    item['exampleSentence']?.toString(),
                                collocations: const [],
                                masteryStatus:
                                    (item['masteryStatus'] ?? 'NOT_LEARNED')
                                        .toString(),
                                savedInNotebook: true,
                              ))
                          .toList();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => HandsFreePodcastScreen(
                            deckName: 'Sổ từ cá nhân',
                            items: podcastItems,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.headphones_rounded, size: 18),
                    label: const Text(
                      'Podcast',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        Expanded(
          child: filtered.isEmpty
              ? const AppEmptyState(
                  icon: Icons.menu_book_rounded,
                  title: 'Chưa có từ vựng nào trong Sổ cá nhân',
                  subtitle:
                      'Lưu từ khi đọc truyện, tra từ điển hoặc từ Kho từ vựng nhé.',
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) =>
                      _buildPersonalCardItem(filtered[idx]),
                ),
        ),
      ],
    );
  }

  Widget _buildPersonalCardItem(Map<String, dynamic> card) {
    final c = AppColors.of(context);
    final term = card['term'] ?? '';
    final meaning = card['meaning'] ?? '';
    final pos = card['partOfSpeech'];
    final status =
        (card['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
    final isMastered = status == 'MASTERED';
    final isFamiliar = status == 'FAMILIAR';
    final statusColor = isMastered
        ? c.success
        : isFamiliar
            ? c.warning
            : c.textMuted;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderCard),
      ),
      child: Row(
        children: [
          IconButton(
            style: IconButton.styleFrom(
              backgroundColor: c.accentSoft,
              foregroundColor: c.accentStrong,
              padding: EdgeInsets.zero,
              minimumSize: const Size(40, 40),
            ),
            onPressed: () {
              HapticService.light();
              AudioService.speak(term);
            },
            icon: const Icon(Icons.volume_up_rounded, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        term,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (pos != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '[$pos]',
                        style: TextStyle(
                          fontSize: 12,
                          color: c.textMuted,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  meaning,
                  style: TextStyle(
                    fontSize: 13,
                    color: c.accentStrong,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              isMastered
                  ? 'Đã thuộc'
                  : isFamiliar
                      ? 'Nhớ sơ sơ'
                      : 'Chưa thuộc',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: statusColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 5. PERSONAL STUDY MODE (FLASHCARD SRS)
  // ==========================================
  Widget _buildPersonalStudyModeScreen() {
    final c = AppColors.of(context);
    if (_personalCards.isEmpty || _studyIndex >= _personalCards.length) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(title: const Text('Hoàn thành ôn tập')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.check_circle_rounded, color: c.success, size: 64),
                const SizedBox(height: 16),
                Text(
                  'Bạn đã ôn hết các từ trong sổ cá nhân!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primaryAction,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    setState(() => _isPersonalStudyMode = false);
                    _loadAllData();
                  },
                  child: const Text('Quay lại sổ từ'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final card = _personalCards[_studyIndex];
    final term = card['term'] ?? '';
    final meaning = card['meaning'] ?? '';
    final exampleEn = card['exampleSentence'] ?? '';
    final pos = card['partOfSpeech'] ?? '';

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: Text('Ôn tập ${_studyIndex + 1}/${_personalCards.length}'),
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          onPressed: () => setState(() => _isPersonalStudyMode = false),
        ),
      ),
      body: Column(
        children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                      value: (_studyIndex + 1) / _personalCards.length,
                      minHeight: 6,
                      backgroundColor: c.borderSubtle,
                      color: c.primaryAction))),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: GestureDetector(
                onTap: () {
                  HapticService.selection();
                  AudioService.playCardFlip();
                  setState(() => _isStudyCardFlipped = !_isStudyCardFlipped);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [c.surface, c.surfaceRaised],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: c.borderCard),
                  ),
                  child: Center(
                    child: SingleChildScrollView(
                        child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!_isStudyCardFlipped) ...[
                          Text(
                            term,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                          if (pos.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              '[$pos]',
                              style: TextStyle(
                                fontSize: 14,
                                color: c.textMuted,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.accentSoft,
                              foregroundColor: c.accentStrong,
                              elevation: 0,
                            ),
                            onPressed: () => AudioService.speak(term),
                            icon: const Icon(Icons.volume_up_rounded, size: 20),
                            label: const Text('Phát âm'),
                          ),
                          const SizedBox(height: 30),
                          Text(
                            'Chạm để lật xem nghĩa',
                            style: TextStyle(fontSize: 13, color: c.textSoft),
                          ),
                        ] else ...[
                          Text(
                            term,
                            style: TextStyle(
                              fontSize: 16,
                              color: c.textSoft,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            meaning,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: c.accentStrong,
                            ),
                          ),
                          if (exampleEn.isNotEmpty) ...[
                            const SizedBox(height: 20),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: c.canvas,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: c.borderCard),
                              ),
                              child: Text(
                                exampleEn,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontStyle: FontStyle.italic,
                                  color: c.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    )),
                  ),
                ),
              ),
            ),
          ),
          AppBottomActionDock(
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: c.error),
                      foregroundColor: c.error,
                    ),
                    onPressed: () async {
                      HapticService.selection();
                      await ApiClient.updatePersonalVocabularyMastery(
                        cardId: card['id'],
                        masteryStatus: 'NOT_LEARNED',
                      );
                      _nextStudyCard();
                    },
                    child: const Text('Quên',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: c.warning),
                      foregroundColor: c.warning,
                    ),
                    onPressed: () async {
                      HapticService.selection();
                      await ApiClient.updatePersonalVocabularyMastery(
                        cardId: card['id'],
                        masteryStatus: 'FAMILIAR',
                      );
                      _nextStudyCard();
                    },
                    child: const Text('Nhớ sơ sơ',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () async {
                      HapticService.selection();
                      AudioService.playSuccess();
                      await ApiClient.updatePersonalVocabularyMastery(
                        cardId: card['id'],
                        masteryStatus: 'MASTERED',
                      );
                      _nextStudyCard();
                    },
                    child: const Text('Đã thuộc',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _nextStudyCard() {
    setState(() {
      _studyIndex++;
      _isStudyCardFlipped = false;
    });
  }
}
