import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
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
      (notebook['cards'] as List? ?? []).map((c) => Map<String, dynamic>.from(c as Map)),
    );
    _personalTopics = List<Map<String, dynamic>>.from(
      (notebook['topics'] as List? ?? []).map((t) => Map<String, dynamic>.from(t as Map)),
    );

    // 2. Load Curated Decks
    final rawDecks = await ApiClient.getCuratedDecks();
    _curatedDecks = rawDecks
        .map((d) => CuratedDeckSummary.fromJson(d))
        .toList();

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
        .map((it) => CuratedVocabItem.fromJson(Map<String, dynamic>.from(it as Map)))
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

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F9),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeaderWithMetrics(),
            _buildTabNav(),
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: Color(0xFFC85F78)),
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
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Color(0xFF292528)),
                onPressed: () => Navigator.pop(context),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFFDF2F4),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Icon(
                    Icons.auto_stories,
                    size: 20,
                    color: Color(0xFFC85F78),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sổ từ vựng',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF292528),
                      ),
                    ),
                    Text(
                      'Lưu từ mới trong lúc luyện đề và ôn lại bằng flashcard.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF6B7280),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tra từ nhanh',
                onPressed: () => QuickLookupSheet.show(context),
                icon: const Icon(Icons.translate_rounded, color: Color(0xFFC85F78)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Metric badges row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFF3F4F6)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildMetricDot(
                  color: const Color(0xFFC85F78),
                  label: 'Tổng số từ',
                  count: _totalWordsCount,
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE5E7EB)),
                _buildMetricDot(
                  color: const Color(0xFF6B7280),
                  label: 'Chưa thuộc',
                  count: _notLearnedCount,
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE5E7EB)),
                _buildMetricDot(
                  color: const Color(0xFFF59E0B),
                  label: 'Nhớ sơ sơ',
                  count: _familiarCount,
                ),
                Container(width: 1, height: 24, color: const Color(0xFFE5E7EB)),
                _buildMetricDot(
                  color: const Color(0xFF10B981),
                  label: 'Đã thuộc',
                  count: _masteredCount,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricDot({
    required Color color,
    required String label,
    required int count,
  }) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                color: Color(0xFF6B7280),
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Color(0xFF292528),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // 2. TAB NAVIGATOR (Sổ từ của tôi / Kho từ vựng)
  // ==========================================
  Widget _buildTabNav() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticService.selection();
                setState(() => _activeTab = 0);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _activeTab == 0
                      ? const Color(0xFFFDF2F4)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _activeTab == 0
                        ? const Color(0xFFC85F78).withOpacity(0.3)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.book_outlined,
                      size: 16,
                      color: _activeTab == 0
                          ? const Color(0xFFC85F78)
                          : const Color(0xFF6B7280),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Sổ từ của tôi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _activeTab == 0
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _activeTab == 0
                            ? const Color(0xFFC85F78)
                            : const Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _activeTab == 0
                            ? const Color(0xFFC85F78)
                            : const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_personalCards.length}',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _activeTab == 0
                              ? Colors.white
                              : const Color(0xFF6B7280),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () {
                HapticService.selection();
                setState(() => _activeTab = 1);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: _activeTab == 1
                      ? const Color(0xFFFDF2F4)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _activeTab == 1
                        ? const Color(0xFFC85F78).withOpacity(0.3)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.dashboard_outlined,
                      size: 16,
                      color: _activeTab == 1
                          ? const Color(0xFFC85F78)
                          : const Color(0xFF6B7280),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Kho từ vựng',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _activeTab == 1
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _activeTab == 1
                            ? const Color(0xFFC85F78)
                            : const Color(0xFF6B7280),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _activeTab == 1
                            ? const Color(0xFFC85F78)
                            : const Color(0xFFE5E7EB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_curatedDecks.length} bộ',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _activeTab == 1
                              ? Colors.white
                              : const Color(0xFF6B7280),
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
    );
  }

  // ==========================================
  // 3. TAB: KHO TỪ VỰNG TUYỂN CHỌN (CURATED HUB)
  // ==========================================
  Widget _buildCuratedVocabTab() {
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
        // Category Pills & Search
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              // Horizontal Filter Pills
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _buildCategoryPill('ALL', 'Tất cả bộ từ (${_curatedDecks.length})'),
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
              // Search Input
              TextField(
                onChanged: (val) => setState(() => _curatedSearchQuery = val),
                decoration: InputDecoration(
                  hintText: 'Tìm theo chủ đề, từ khóa...',
                  hintStyle:
                      TextStyle(fontSize: 13, color: Colors.grey.shade400),
                  prefixIcon: const Icon(Icons.search,
                      size: 18, color: Color(0xFF9CA3AF)),
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFC85F78)),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Decks Grid / List
        Expanded(
          child: filteredDecks.isEmpty
              ? const Center(
                  child: Text(
                    'Không tìm thấy bộ từ nào phù hợp.',
                    style: TextStyle(color: Color(0xFF6B7280)),
                  ),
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
    final isSelected = _selectedCategory == categoryKey;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() => _selectedCategory = categoryKey);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFC85F78) : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF4B5563),
          ),
        ),
      ),
    );
  }

  Widget _buildCuratedDeckCard(CuratedDeckSummary deck) {
    final isDeckLoading = _loadingDeckId == deck.id;
    final pct = deck.masteredPercent;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF3E8EC)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Badges
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: deck.category == 'BASIC'
                      ? const Color(0xFFEFF6FF)
                      : deck.category == 'ADVANCED'
                          ? const Color(0xFFFDF2F4)
                          : const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  deck.category,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: deck.category == 'BASIC'
                        ? const Color(0xFF2563EB)
                        : deck.category == 'ADVANCED'
                            ? const Color(0xFFC85F78)
                            : const Color(0xFFB45309),
                  ),
                ),
              ),
              Text(
                '${deck.totalWords} từ',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF8C8288),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            deck.name,
            style: const TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF292528),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            deck.description,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF6B7280),
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),

          // Progress Block with Circular Ring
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
                      backgroundColor: const Color(0xFFE5E5EA),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFFC85F78),
                      ),
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF292528),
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
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1F2937),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${deck.familiarCount} từ cần xem lại • ${deck.notLearnedCount} từ mới',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF6B7280),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Tra từ nhanh',
                onPressed: () => QuickLookupSheet.show(context),
                icon: const Icon(Icons.translate_rounded, color: Color(0xFFC85F78)),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Action Buttons: [Học tiếp 10 từ ->] and [Xem từ]
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC85F78),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 0.5,
                  ),
                  onPressed: isDeckLoading
                      ? null
                      : () => _startCuratedSession(deck),
                  icon: isDeckLoading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.play_arrow, size: 16),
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
                    foregroundColor: const Color(0xFF374151),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: Color(0xFFD1D5DB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: isDeckLoading
                      ? null
                      : () => _openCuratedDeckDetail(deck),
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
    final filtered = _personalCards.where((c) {
      if (_activeTopicId != null && c['topicId'] != _activeTopicId) return false;
      final q = _personalSearchQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final term = (c['term'] ?? '').toString().toLowerCase();
      final meaning = (c['meaning'] ?? '').toString().toLowerCase();
      return term.contains(q) || meaning.contains(q);
    }).toList();

    return Column(
      children: [
        // Topic pills & Search
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: _activeTopicId == null
                                ? const Color(0xFFC85F78)
                                : const Color(0xFFF3F4F6),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Tất cả (${_personalCards.length})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: _activeTopicId == null
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _activeTopicId == null
                                  ? Colors.white
                                  : const Color(0xFF4B5563),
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
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSel
                                    ? const Color(0xFFC85F78)
                                    : const Color(0xFFF3F4F6),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                top['name'] ?? 'Chủ đề',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight:
                                      isSel ? FontWeight.w700 : FontWeight.w500,
                                  color: isSel
                                      ? Colors.white
                                      : const Color(0xFF4B5563),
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
                onChanged: (val) =>
                    setState(() => _personalSearchQuery = val),
                decoration: InputDecoration(
                  hintText: 'Tìm từ trong sổ cá nhân...',
                  hintStyle:
                      TextStyle(fontSize: 13, color: Colors.grey.shade400),
                  prefixIcon: const Icon(Icons.search,
                      size: 18, color: Color(0xFF9CA3AF)),
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: Color(0xFFC85F78)),
                  ),
                ),
              ),
            ],
          ),
        ),

        // Action: Ôn tập Flashcard cá nhân & Nghe Podcast
        if (filtered.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFC85F78),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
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
                    icon: const Icon(Icons.style, size: 18),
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
                      foregroundColor: const Color(0xFFC85F78),
                      side: const BorderSide(color: Color(0xFFC85F78)),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () {
                      HapticService.selection();
                      final podcastItems = filtered
                          .map((c) => CuratedVocabItem(
                                id: c['id']?.toString() ?? '',
                                deckId: 'personal',
                                term: c['term']?.toString() ?? '',
                                partOfSpeech: c['partOfSpeech']?.toString(),
                                meaning: c['meaning']?.toString() ?? '',
                                exampleSentence:
                                    c['exampleSentence']?.toString(),
                                collocations: const [],
                                masteryStatus:
                                    (c['masteryStatus'] ?? 'NOT_LEARNED')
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
                    icon: const Icon(Icons.headphones, size: 18),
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

        // Cards List
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.menu_book,
                          size: 48, color: Colors.grey.shade300),
                      const SizedBox(height: 12),
                      const Text(
                        'Chưa có từ vựng nào trong Sổ cá nhân',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Lưu từ khi đọc bài trên Web hoặc từ Kho từ vựng nhé!',
                        style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                      ),
                    ],
                  ),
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

  Widget _buildPersonalCardItem(Map<String, dynamic> c) {
    final term = c['term'] ?? '';
    final meaning = c['meaning'] ?? '';
    final pos = c['partOfSpeech'];
    final status = (c['masteryStatus'] ?? 'NOT_LEARNED').toString().toUpperCase();
    final isMastered = status == 'MASTERED';
    final isFamiliar = status == 'FAMILIAR';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF3E8EC)),
      ),
      child: Row(
        children: [
          IconButton(
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFFDF2F4),
              foregroundColor: const Color(0xFFC85F78),
              padding: EdgeInsets.zero,
              minimumSize: const Size(36, 36),
            ),
            onPressed: () {
              HapticService.light();
              AudioService.speak(term);
            },
            icon: const Icon(Icons.volume_up, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      term,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF292528),
                      ),
                    ),
                    if (pos != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        '[$pos]',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF6B7280),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  meaning,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFFC85F78),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: isMastered
                  ? const Color(0xFFDCFCE7)
                  : isFamiliar
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFF3F4F6),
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
                color: isMastered
                    ? const Color(0xFF15803D)
                    : isFamiliar
                        ? const Color(0xFFB45309)
                        : const Color(0xFF6B7280),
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
    if (_personalCards.isEmpty || _studyIndex >= _personalCards.length) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hoàn thành ôn tập')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle,
                  color: Color(0xFF15803D), size: 64),
              const SizedBox(height: 16),
              const Text(
                'Bạn đã ôn hết các từ trong sổ cá nhân!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFC85F78),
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
      );
    }

    final card = _personalCards[_studyIndex];
    final term = card['term'] ?? '';
    final meaning = card['meaning'] ?? '';
    final exampleEn = card['exampleSentence'] ?? '';
    final pos = card['partOfSpeech'] ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F9),
      appBar: AppBar(
        title: Text('Ôn tập ${_studyIndex + 1}/${_personalCards.length}'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => setState(() => _isPersonalStudyMode = false),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    HapticService.selection();
                    AudioService.playCardFlip();
                    setState(() => _isStudyCardFlipped = !_isStudyCardFlipped);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFF3E8EC)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (!_isStudyCardFlipped) ...[
                            Text(
                              term,
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF292528),
                              ),
                            ),
                            if (pos.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                '[$pos]',
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: Color(0xFF6B7280),
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFDF2F4),
                                foregroundColor: const Color(0xFFC85F78),
                                elevation: 0,
                              ),
                              onPressed: () => AudioService.speak(term),
                              icon: const Icon(Icons.volume_up, size: 20),
                              label: const Text('Phát âm'),
                            ),
                            const SizedBox(height: 30),
                            const Text(
                              'Chạm để lật xem nghĩa',
                              style: TextStyle(
                                  fontSize: 13, color: Color(0xFF9CA3AF)),
                            ),
                          ] else ...[
                            Text(
                              term,
                              style: const TextStyle(
                                fontSize: 16,
                                color: Color(0xFF8C8288),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              meaning,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFC85F78),
                              ),
                            ),
                            if (exampleEn.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF9FAFB),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  exampleEn,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontStyle: FontStyle.italic,
                                    color: Color(0xFF374151),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // Ratings Row
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Color(0xFFDC2626)),
                        foregroundColor: const Color(0xFFDC2626),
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
                        side: const BorderSide(color: Color(0xFFF59E0B)),
                        foregroundColor: const Color(0xFFD97706),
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
                        backgroundColor: const Color(0xFF15803D),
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
            ],
          ),
        ),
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
