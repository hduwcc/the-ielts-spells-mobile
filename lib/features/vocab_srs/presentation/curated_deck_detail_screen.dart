import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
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
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = _items.where((it) {
      if (_searchQuery.trim().isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return it.term.toLowerCase().contains(q) ||
          it.meaning.toLowerCase().contains(q) ||
          (it.exampleSentence != null &&
              it.exampleSentence!.toLowerCase().contains(q));
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF292528)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Kho từ vựng',
          style: TextStyle(
            color: Color(0xFF292528),
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFC85F78)),
            )
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _buildHeroHeader()),
                SliverToBoxAdapter(child: _buildSearchBar()),
                SliverPadding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  sliver: filteredItems.isEmpty
                      ? const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Text(
                                'Không tìm thấy từ vựng nào.',
                                style: TextStyle(color: Color(0xFF6B7280)),
                              ),
                            ),
                          ),
                        )
                      : SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) =>
                                _buildWordItemCard(filteredItems[index]),
                            childCount: filteredItems.length,
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildHeroHeader() {
    final masteredPct = _deck.masteredPercent;

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: _deck.category == 'BASIC'
                            ? const Color(0xFFEFF6FF)
                            : _deck.category == 'ADVANCED'
                                ? const Color(0xFFFDF2F4)
                                : const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _deck.category,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: _deck.category == 'BASIC'
                              ? const Color(0xFF2563EB)
                              : _deck.category == 'ADVANCED'
                                  ? const Color(0xFFC85F78)
                                  : const Color(0xFFB45309),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _deck.name,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF292528),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_deck.totalWords} từ • ${_deck.description}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Circular Progress
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 58,
                    height: 58,
                    child: CircularProgressIndicator(
                      value: _deck.totalWords > 0
                          ? _deck.masteredCount / _deck.totalWords
                          : 0,
                      strokeWidth: 5,
                      backgroundColor: const Color(0xFFE5E7EB),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        Color(0xFF10B981),
                      ),
                    ),
                  ),
                  Text(
                    '$masteredPct%',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF292528),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC85F78),
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 1,
                  ),
                  onPressed: _startSession,
                  icon: const Icon(Icons.play_arrow, size: 20),
                  label: const Text(
                    'Học tiếp 10 từ →',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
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
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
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
                  icon: const Icon(Icons.headphones, size: 18),
                  label: const Text(
                    'Podcast',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Center(
            child: Text(
              'Mỗi lượt mình sẽ học 10 từ bạn nhé!',
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: TextField(
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: 'Tìm từ trong bộ từ...',
          hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
          prefixIcon:
              const Icon(Icons.search, size: 20, color: Color(0xFF9CA3AF)),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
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
            borderSide: const BorderSide(color: Color(0xFFC85F78)),
          ),
        ),
      ),
    );
  }

  Widget _buildWordItemCard(CuratedVocabItem item) {
    final isSaved = _savedItemIds.contains(item.id);
    final isMastered = item.masteryStatus == 'MASTERED';
    final isFamiliar = item.masteryStatus == 'FAMILIAR';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3E8EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
                  AudioService.speak(item.term);
                },
                icon: const Icon(Icons.volume_up, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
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
                          const SizedBox(width: 6),
                          Text(
                            item.partOfSpeech!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF6B7280),
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (item.phonetic != null && item.phonetic!.isNotEmpty) ...[
                      Text(
                        item.phonetic!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Status Tag
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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
              const SizedBox(width: 4),
              IconButton(
                icon: Icon(
                  isSaved ? Icons.bookmark : Icons.bookmark_border,
                  size: 20,
                  color: isSaved
                      ? const Color(0xFFC85F78)
                      : const Color(0xFF9CA3AF),
                ),
                onPressed: () => _handleSaveItem(item.id),
                tooltip: isSaved ? 'Đã lưu' : 'Lưu vào sổ',
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            item.meaning,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFC85F78),
            ),
          ),
          if (item.exampleSentence != null &&
              item.exampleSentence!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              item.exampleSentence!,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF374151),
              ),
            ),
            if (item.exampleSentenceVi != null) ...[
              const SizedBox(height: 2),
              Text(
                item.exampleSentenceVi!.replaceAll(RegExp(r'<[^>]*>'), ''),
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF9CA3AF),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
