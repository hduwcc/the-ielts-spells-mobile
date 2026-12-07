import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/illustrated_surface.dart';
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
  String _studyFilter = 'ALL'; // ALL, REVIEW, NEW, MASTERED
  bool _showMeaningDirectly = true;
  final Set<String> _starredCardIds = {};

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
    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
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
      ),
    );
  }

  // ==========================================
  // 1. HEADER & SUMMARY METRICS
  // ==========================================
  Widget _buildHeaderWithMetrics() {
    final c = AppColors.of(context);
    return Container(
      color: c.surface.withValues(alpha: c.isDark ? 0.72 : 0.78),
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
                      final hasDue = _personalCards.any((card) {
                        final st = (card['masteryStatus'] ?? 'NOT_LEARNED')
                            .toString()
                            .toUpperCase();
                        return st == 'FAMILIAR' || st == 'NOT_LEARNED';
                      });
                      setState(() {
                        _isPersonalStudyMode = true;
                        _studyFilter = hasDue ? 'REVIEW' : 'ALL';
                        _studyIndex = 0;
                        _isStudyCardFlipped = _showMeaningDirectly;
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
  List<Map<String, dynamic>> get _filteredStudyCards {
    return _personalCards.where((card) {
      final st =
          (card['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      switch (_studyFilter) {
        case 'REVIEW':
          return st == 'FAMILIAR' || st == 'NOT_LEARNED';
        case 'NEW':
          return st == 'NOT_LEARNED';
        case 'MASTERED':
          return st == 'MASTERED';
        case 'ALL':
        default:
          return true;
      }
    }).toList();
  }

  void _showStudySettingsSheet() {
    HapticService.selection();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final c = AppColors.of(ctx);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tùy chỉnh Flashcard SRS',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _showMeaningDirectly,
                    activeTrackColor: c.primaryAction,
                    title: Text(
                      'Hiển thị nghĩa & ví dụ ngay',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      'Tắt để ẩn nghĩa và chạm thẻ để lật mặt sau',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    onChanged: (val) {
                      setSheetState(() {});
                      setState(() {
                        _showMeaningDirectly = val;
                        _isStudyCardFlipped = val;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        setState(() {
                          _studyFilter = 'ALL';
                          _studyIndex = 0;
                          _isStudyCardFlipped = _showMeaningDirectly;
                        });
                      },
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Học lại từ đầu danh sách'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showSrsStatsSheet() {
    HapticService.selection();
    final reviewCount = _personalCards.where((c) {
      final st = (c['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'FAMILIAR' || st == 'NOT_LEARNED';
    }).length;
    final newCount = _personalCards.where((c) {
      final st = (c['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'NOT_LEARNED';
    }).length;
    final masteredCount = _personalCards.where((c) {
      final st = (c['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'MASTERED';
    }).length;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Thống kê Sổ từ SRS',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 14),
                AppStatStrip(
                  items: [
                    AppStatItem(
                      label: 'Cần ôn tập',
                      value: '$reviewCount',
                      accent: c.primaryAction,
                    ),
                    AppStatItem(
                      label: 'Học mới',
                      value: '$newCount',
                      accent: c.warning,
                    ),
                    AppStatItem(
                      label: 'Đã thuộc',
                      value: '$masteredCount',
                      accent: c.success,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPersonalStudyModeScreen() {
    final c = AppColors.of(context);
    final reviewCount = _personalCards.where((card) {
      final st =
          (card['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'FAMILIAR' || st == 'NOT_LEARNED';
    }).length;
    final newCount = _personalCards.where((card) {
      final st =
          (card['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'NOT_LEARNED';
    }).length;
    final masteredCount = _personalCards.where((card) {
      final st =
          (card['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
      return st == 'MASTERED';
    }).length;
    final studyList = _filteredStudyCards;

    Widget buildFilterBar() => Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStudyFilterChip(
                  c: c,
                  keyId: 'REVIEW',
                  label: 'Ôn tập ($reviewCount)',
                ),
                const SizedBox(width: 8),
                _buildStudyFilterChip(
                  c: c,
                  keyId: 'NEW',
                  label: 'Học mới ($newCount)',
                ),
                const SizedBox(width: 8),
                _buildStudyFilterChip(
                  c: c,
                  keyId: 'MASTERED',
                  label: 'Đã thuộc ($masteredCount)',
                ),
              ],
            ),
          ),
        );

    if (studyList.isEmpty || _studyIndex >= studyList.length) {
      return MagicalBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            centerTitle: true,
            title: const Text('Flashcard SRS'),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => setState(() => _isPersonalStudyMode = false),
            ),
            actions: [
              IconButton(
                tooltip: 'Cài đặt thẻ',
                icon: const Icon(Icons.settings_outlined),
                onPressed: _showStudySettingsSheet,
              ),
              IconButton(
                tooltip: 'Thống kê',
                icon: const Icon(Icons.bar_chart_rounded),
                onPressed: _showSrsStatsSheet,
              ),
            ],
          ),
          body: Column(
            children: [
              buildFilterBar(),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            color: c.success, size: 64),
                        const SizedBox(height: 16),
                        Text(
                          _personalCards.isEmpty
                              ? 'Sổ từ cá nhân hiện chưa có thẻ nào'
                              : 'Bạn đã ôn hết các từ trong mục này!',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary),
                        ),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            if (_studyFilter != 'ALL')
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  _studyFilter = 'ALL';
                                  _studyIndex = 0;
                                  _isStudyCardFlipped = _showMeaningDirectly;
                                }),
                                child: const Text('Xem tất cả thẻ'),
                              ),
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
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final card = studyList[_studyIndex];
    final cardId = (card['id'] ?? '').toString();
    final term = (card['term'] ?? '').toString();
    final phonetic = (card['phonetic'] ?? '').toString();
    final meaning = (card['meaning'] ?? '').toString();
    final exampleEn = (card['exampleSentence'] ?? '').toString();
    final pos = (card['partOfSpeech'] ?? '').toString();
    final isStarred = _starredCardIds.contains(cardId);
    final showBack = _showMeaningDirectly || _isStudyCardFlipped;

    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          centerTitle: true,
          title: const Text('Flashcard SRS'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            onPressed: () => setState(() => _isPersonalStudyMode = false),
          ),
          actions: [
            IconButton(
              tooltip: 'Cài đặt thẻ',
              icon: const Icon(Icons.settings_outlined),
              onPressed: _showStudySettingsSheet,
            ),
            IconButton(
              tooltip: 'Thống kê',
              icon: const Icon(Icons.bar_chart_rounded),
              onPressed: _showSrsStatsSheet,
            ),
          ],
        ),
        body: Column(
          children: [
            buildFilterBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
              child: Column(
                children: [
                  Text(
                    '${_studyIndex + 1} / ${studyList.length}',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: (_studyIndex + 1) / studyList.length,
                      minHeight: 6,
                      backgroundColor:
                          c.surface.withValues(alpha: c.isDark ? 0.35 : 0.7),
                      color: c.primaryAction,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomCenter,
                        children: [
                          Positioned(
                            bottom: -82,
                            left: -6,
                            right: -6,
                            child: IgnorePointer(
                              child: Opacity(
                                opacity: c.isDark ? 0.65 : 1.0,
                                child: Image.asset(
                                  StudyArt.flashcardBookBase,
                                  height: 102,
                                  fit: BoxFit.contain,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: 236,
                              maxHeight: 332,
                            ),
                            child: GestureDetector(
                          onTap: () {
                            HapticService.selection();
                            AudioService.playCardFlip();
                            setState(() {
                              if (_showMeaningDirectly) {
                                _showMeaningDirectly = false;
                                _isStudyCardFlipped = false;
                              } else {
                                _isStudyCardFlipped = !_isStudyCardFlipped;
                              }
                            });
                          },
                          child: Container(
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  c.isDark
                                      ? c.surface.withValues(alpha: 0.94)
                                      : const Color(0xFFFFFEFC)
                                          .withValues(alpha: 0.97),
                                  c.isDark
                                      ? c.surfaceRaised.withValues(alpha: 0.92)
                                      : const Color(0xFFFFF7FA)
                                          .withValues(alpha: 0.96),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                              borderRadius: BorderRadius.circular(26),
                              border: Border.all(
                                color: c.isDark
                                    ? c.border
                                    : Colors.white.withValues(alpha: 0.98),
                                width: 2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: c.isDark
                                      ? Colors.black45
                                      : c.primaryAction.withValues(alpha: .15),
                                  blurRadius: 26,
                                  offset: const Offset(0, 10),
                                ),
                              ],
                            ),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: Padding(
                                    padding: const EdgeInsets.all(7),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        borderRadius:
                                            BorderRadius.circular(20),
                                        border: Border.all(
                                          color: c.borderSubtle.withValues(
                                              alpha: c.isDark ? 0.6 : 0.92),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: IconButton(
                                    tooltip: isStarred
                                        ? 'Bỏ đánh dấu'
                                        : 'Đánh dấu từ',
                                    onPressed: () {
                                      HapticService.light();
                                      setState(() {
                                        if (isStarred) {
                                          _starredCardIds.remove(cardId);
                                        } else {
                                          _starredCardIds.add(cardId);
                                        }
                                      });
                                    },
                                    icon: Icon(
                                      isStarred
                                          ? Icons.star_rounded
                                          : Icons.star_outline_rounded,
                                      color: const Color(0xFFF5B727),
                                      size: 24,
                                    ),
                                  ),
                                ),
                                Center(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.fromLTRB(
                                        18, 22, 18, 18),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          term,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 31,
                                            fontWeight: FontWeight.w800,
                                            color: c.primaryAction,
                                            letterSpacing: -0.6,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (phonetic.isNotEmpty) ...[
                                              Text(
                                                phonetic,
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  color: c.textMuted,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                            ],
                                            InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              onTap: () {
                                                HapticService.light();
                                                AudioService.speak(term);
                                              },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.all(5),
                                                decoration: BoxDecoration(
                                                  color: c.accentSoft,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: Icon(
                                                    Icons.volume_up_rounded,
                                                    size: 18,
                                                    color: c.primaryAction),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (pos.isNotEmpty) ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: c.accentSoft
                                                  .withValues(alpha: 0.78),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Text(
                                              pos.endsWith('.') ? pos : '$pos.',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: c.primaryAction,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        if (showBack) ...[
                                          Text(
                                            meaning,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: 16.5,
                                              fontWeight: FontWeight.w700,
                                              color: c.textPrimary,
                                              height: 1.32,
                                            ),
                                          ),
                                          if (exampleEn.isNotEmpty) ...[
                                            const SizedBox(height: 14),
                                            Container(
                                              width: double.infinity,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 11),
                                              decoration: BoxDecoration(
                                                color: c.isDark
                                                    ? c.surfaceSoft
                                                        .withValues(alpha: 0.5)
                                                    : const Color(0xFFFCEEF5),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                border: Border.all(
                                                    color: c.isDark
                                                        ? c.borderSubtle
                                                        : const Color(
                                                            0xFFF7DCEB)),
                                              ),
                                              child: _buildHighlightedExample(
                                                  c, exampleEn, term),
                                            ),
                                          ],
                                        ] else ...[
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 14, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: c.surfaceSoft,
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.touch_app_outlined,
                                                    size: 15,
                                                    color: c.accentStrong),
                                                const SizedBox(width: 6),
                                                Text(
                                                  'Chạm vào thẻ để xem nghĩa',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: c.accentStrong,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      ],
                    ),
                    const SizedBox(height: 82),
                  ],
                ),
              ),
            ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: _buildSrsRatingButton(
                        c: c,
                        icon: Icons.close_rounded,
                        title: 'Học lại',
                        intervalHint: '(< 1 ngày)',
                        bg: c.isDark
                            ? c.errorSoft
                            : const Color(0xFFFFF4F6).withValues(alpha: 0.94),
                        ink: c.error,
                        onTap: () async {
                          HapticService.selection();
                          await ApiClient.updatePersonalVocabularyMastery(
                            cardId: card['id'],
                            masteryStatus: 'NOT_LEARNED',
                          );
                          _nextStudyCard();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildSrsRatingButton(
                        c: c,
                        icon: Icons.waves_rounded,
                        title: 'Khá',
                        intervalHint: '(1 ngày)',
                        bg: c.isDark
                            ? c.warningSoft
                            : const Color(0xFFFFF8EE).withValues(alpha: 0.94),
                        ink: c.warning,
                        customSymbol: '~',
                        onTap: () async {
                          HapticService.selection();
                          await ApiClient.updatePersonalVocabularyMastery(
                            cardId: card['id'],
                            masteryStatus: 'FAMILIAR',
                          );
                          _nextStudyCard();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildSrsRatingButton(
                        c: c,
                        icon: Icons.check_rounded,
                        title: 'Tốt',
                        intervalHint: '(3 ngày)',
                        bg: c.isDark
                            ? c.successSoft
                            : const Color(0xFFF0FAF5).withValues(alpha: 0.94),
                        ink: c.success,
                        onTap: () async {
                          HapticService.selection();
                          AudioService.playSuccess();
                          await ApiClient.updatePersonalVocabularyMastery(
                            cardId: card['id'],
                            masteryStatus: 'MASTERED',
                          );
                          _nextStudyCard();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudyFilterChip({
    required AppSemanticColors c,
    required String keyId,
    required String label,
  }) {
    final selected = _studyFilter == keyId;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() {
          _studyFilter = selected ? 'ALL' : keyId;
          _studyIndex = 0;
          _isStudyCardFlipped = _showMeaningDirectly;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.primaryAction : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? c.primaryAction : c.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : c.textPrimary,
          ),
        ),
      ),
    );
  }

  Widget _buildHighlightedExample(
      AppSemanticColors c, String sentence, String term) {
    final lowerSentence = sentence.toLowerCase();
    final lowerTerm = term.trim().toLowerCase();
    final idx = lowerTerm.isEmpty ? -1 : lowerSentence.indexOf(lowerTerm);
    if (idx < 0) {
      return Text(
        sentence,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14,
          color: c.textPrimary,
          height: 1.45,
        ),
      );
    }
    return Text.rich(
      TextSpan(
        style: TextStyle(fontSize: 14, color: c.textPrimary, height: 1.45),
        children: [
          TextSpan(text: sentence.substring(0, idx)),
          TextSpan(
            text: sentence.substring(idx, idx + lowerTerm.length),
            style: TextStyle(
              color: c.primaryAction,
              fontWeight: FontWeight.w800,
            ),
          ),
          TextSpan(text: sentence.substring(idx + lowerTerm.length)),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }

  Widget _buildSrsRatingButton({
    required AppSemanticColors c,
    required IconData icon,
    required String title,
    required String intervalHint,
    required Color bg,
    required Color ink,
    String? customSymbol,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: c.isDark
              ? ink.withValues(alpha: .28)
              : Colors.white.withValues(alpha: 0.96),
          width: 1.5,
        ),
        boxShadow: c.isDark
            ? null
            : [
                BoxShadow(
                  color: c.primaryAction.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                customSymbol != null
                    ? SizedBox(
                        height: 22,
                        child: Center(
                          child: Text(
                            customSymbol,
                            style: TextStyle(
                              fontSize: 22,
                              height: 1.0,
                              fontWeight: FontWeight.w800,
                              color: ink,
                            ),
                          ),
                        ),
                      )
                    : Icon(icon, color: ink, size: 22),
                const SizedBox(height: 3),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  intervalHint,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _nextStudyCard() {
    setState(() {
      _studyIndex++;
      _isStudyCardFlipped = _showMeaningDirectly;
    });
  }
}
