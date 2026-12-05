import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../models/curated_vocab_models.dart';
import 'curated_study_session_screen.dart';
import 'hands_free_podcast_screen.dart';

class CuratedDeckDetailScreen extends StatefulWidget {
  final CuratedDeckSummary deck;
  final VoidCallback onDeckUpdated;

  const CuratedDeckDetailScreen({
    super.key,
    required this.deck,
    required this.onDeckUpdated,
  });

  @override
  State<CuratedDeckDetailScreen> createState() =>
      _CuratedDeckDetailScreenState();
}

class _CuratedDeckDetailScreenState extends State<CuratedDeckDetailScreen> {
  late CuratedDeckSummary _deck;
  List<CuratedVocabItem> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';
  final Set<String> _savedItemIds = {};
  String? _savingItemId;

  @override
  void initState() {
    super.initState();
    _deck = widget.deck;
    _loadDeckDetail();
  }

  Future<void> _loadDeckDetail() async {
    setState(() => _isLoading = true);
    final detail = await ApiClient.getCuratedDeckDetail(_deck.id);
    final rawItems = (detail['items'] as List? ?? []);

    if (detail['deck'] != null && detail['deck'] is Map) {
      _deck = CuratedDeckSummary.fromJson(
          Map<String, dynamic>.from(detail['deck'] as Map));
    }

    _items = rawItems
        .map((it) =>
            CuratedVocabItem.fromJson(Map<String, dynamic>.from(it as Map)))
        .toList();

    _savedItemIds.clear();
    for (final it in _items) {
      if (it.savedInNotebook) {
        _savedItemIds.add(it.id);
      }
    }

    setState(() => _isLoading = false);
  }

  Future<void> _startSession() async {
    HapticService.selection();
    // Load session items (10 words)
    final sessionData = await ApiClient.getCuratedDeckSession(_deck.id);
    final rawItems = (sessionData['items'] as List? ?? []);
    final sessionItems = rawItems
        .map((it) =>
            CuratedVocabItem.fromJson(Map<String, dynamic>.from(it as Map)))
        .toList();

    if (!mounted) return;

    if (sessionItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Bộ từ này chưa có bài học từ vựng')),
      );
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CuratedStudySessionScreen(
          deckId: _deck.id,
          deckName: _deck.name,
          items: sessionItems,
          onSessionComplete: () {
            _loadDeckDetail();
            widget.onDeckUpdated();
          },
        ),
      ),
    );

    _loadDeckDetail();
    widget.onDeckUpdated();
  }

  Future<void> _handleSaveItem(String itemId) async {
    if (_savedItemIds.contains(itemId) || _savingItemId != null) return;
    HapticService.light();
    setState(() => _savingItemId = itemId);

    final ok = await ApiClient.saveCuratedItemToNotebook(itemId);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _savedItemIds.add(itemId);
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã lưu từ vựng vào Sổ từ cá nhân'),
            duration: Duration(seconds: 2),
            backgroundColor: Color(0xFF15803D),
          ),
        );
      }
    }
    setState(() => _savingItemId = null);
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Chưa lưu được từ vựng. Vui lòng kiểm tra kết nối và thử lại.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final filteredItems = _items.where((it) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return it.term.toLowerCase().contains(q) ||
          it.meaning.toLowerCase().contains(q) ||
          (it.exampleSentence != null &&
              it.exampleSentence!.toLowerCase().contains(q));
    }).toList();

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Kho từ vựng'),
      ),
      bottomNavigationBar: _isLoading
          ? null
          : AppBottomActionDock(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: _startSession,
                          icon: const Icon(Icons.play_arrow_rounded, size: 20),
                          label: const Text('Học tiếp 10 từ →'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            HapticService.selection();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => HandsFreePodcastScreen(
                                  deckName: _deck.name,
                                  items: _items,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.headphones_rounded, size: 18),
                          label: const Text('Podcast'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      body: _isLoading
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                AppSkeletonBox(
                    height: 120,
                    borderRadius: BorderRadius.all(Radius.circular(18))),
                SizedBox(height: 14),
                AppSkeletonBox(
                    height: 48,
                    borderRadius: BorderRadius.all(Radius.circular(14))),
                SizedBox(height: 12),
                AppSkeletonBox(
                    height: 92,
                    borderRadius: BorderRadius.all(Radius.circular(16))),
                SizedBox(height: 12),
                AppSkeletonBox(
                    height: 92,
                    borderRadius: BorderRadius.all(Radius.circular(16))),
              ],
            )
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildHeroHeader(c)),
                SliverToBoxAdapter(child: _buildSearchBar(c)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                  sliver: filteredItems.isEmpty
                      ? const SliverToBoxAdapter(
                          child: AppEmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'Không tìm thấy từ vựng nào',
                            subtitle:
                                'Thử từ khóa khác hoặc xóa bộ lọc tìm kiếm.',
                          ),
                        )
                      : SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) =>
                                _buildWordItemCard(c, filteredItems[index]),
                            childCount: filteredItems.length,
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildHeroHeader(AppSemanticColors c) {
    final masteredPct = _deck.masteredPercent;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.heroStart, c.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _deck.category == 'BASIC'
                        ? c.infoSoft
                        : _deck.category == 'ADVANCED'
                            ? c.accentSoft
                            : c.warningSoft,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    _deck.category,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _deck.category == 'BASIC'
                          ? c.info
                          : _deck.category == 'ADVANCED'
                              ? c.accentStrong
                              : c.warning,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _deck.name,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_deck.totalWords} từ • ${_deck.description}',
                  style:
                      TextStyle(fontSize: 13, color: c.textMuted, height: 1.35),
                ),
                const SizedBox(height: 6),
                Text(
                  'Mỗi lượt học 10 từ theo chu kỳ nhớ sâu',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: c.accentStrong),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Circular Progress Ring
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: CircularProgressIndicator(
                  value: _deck.totalWords > 0
                      ? _deck.masteredCount / _deck.totalWords
                      : 0,
                  strokeWidth: 5.5,
                  backgroundColor: c.surface,
                  valueColor: AlwaysStoppedAnimation<Color>(c.success),
                ),
              ),
              Text(
                '$masteredPct%',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  fontFeatures: AppTypography.tabular,
                  color: c.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar(AppSemanticColors c) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: TextField(
        onChanged: (val) => setState(() => _searchQuery = val),
        style: TextStyle(color: c.textPrimary),
        decoration: InputDecoration(
          hintText: 'Tìm từ trong bộ từ...',
          prefixIcon:
              Icon(Icons.search_rounded, size: 20, color: c.accentStrong),
          filled: true,
          fillColor: c.surface,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _buildWordItemCard(AppSemanticColors c, CuratedVocabItem item) {
    final isSaved = _savedItemIds.contains(item.id);
    final isMastered = item.masteryStatus == 'MASTERED';
    final isFamiliar = item.masteryStatus == 'FAMILIAR';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: c.accentSoft,
                  foregroundColor: c.accentStrong,
                  minimumSize: const Size(40, 40),
                ),
                onPressed: () {
                  HapticService.light();
                  AudioService.speak(item.term);
                },
                icon: const Icon(Icons.volume_up_rounded, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.term,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (item.partOfSpeech != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            item.partOfSpeech!,
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textMuted,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (item.phonetic != null && item.phonetic!.isNotEmpty)
                      Text(
                        item.phonetic!,
                        style: TextStyle(fontSize: 12, color: c.textSoft),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isMastered
                      ? c.successSoft
                      : isFamiliar
                          ? c.warningSoft
                          : c.surfaceSoft,
                  borderRadius: BorderRadius.circular(7),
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
                        ? c.success
                        : isFamiliar
                            ? c.warning
                            : c.textMuted,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 21,
                  color: isSaved ? c.primaryAction : c.textSoft,
                ),
                onPressed: () => _handleSaveItem(item.id),
                tooltip: isSaved ? 'Đã lưu' : 'Lưu vào sổ',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.meaning,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: c.accentStrong,
            ),
          ),
          if (item.exampleSentence != null &&
              item.exampleSentence!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              item.exampleSentence!,
              style: TextStyle(fontSize: 13, color: c.textPrimary, height: 1.4),
            ),
            if (item.exampleSentenceVi != null) ...[
              const SizedBox(height: 2),
              Text(
                item.exampleSentenceVi!.replaceAll(RegExp(r'<[^>]*>'), ''),
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
