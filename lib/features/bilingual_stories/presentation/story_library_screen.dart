import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../ai_mentor/models/ai_mentor_models.dart';
import '../../ai_mentor/presentation/widgets/ai_mentor_floating_button.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../data/bilingual_story_repository.dart';
import '../models/bilingual_story_models.dart';
import 'story_reader_screen.dart';
import 'widgets/story_theme_helper.dart';

class StoryLibraryScreen extends StatefulWidget {
  const StoryLibraryScreen({super.key});

  @override
  State<StoryLibraryScreen> createState() => _StoryLibraryScreenState();
}

class _StoryLibraryScreenState extends State<StoryLibraryScreen> {
  static const List<String> _cefrOptions = [
    'FOR_YOU',
    'ALL',
    'A1',
    'A2',
    'B1',
    'B2',
    'C1',
    'C2'
  ];

  final BilingualStoryRepository _repo = BilingualStoryRepository.instance;
  final TextEditingController _searchController = TextEditingController();

  List<BilingualStory> _allStories = const [];
  Set<String> _bookmarks = const {};
  Set<String> _completed = const {};
  String _selectedCefr = 'FOR_YOU';
  String _selectedCategory = 'ALL';
  bool _onlyBookmarked = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final results = await Future.wait<dynamic>([
      _repo.loadStories(),
      _repo.getBookmarkedIds(),
      _repo.getCompletedIds(),
    ]);
    if (!mounted) return;
    setState(() {
      _allStories = results[0] as List<BilingualStory>;
      _bookmarks = results[1] as Set<String>;
      _completed = results[2] as Set<String>;
      _isLoading = false;
    });
  }

  Future<void> _refreshStatus() async {
    final bookmarks = await _repo.getBookmarkedIds();
    final completed = await _repo.getCompletedIds();
    if (!mounted) return;
    setState(() {
      _bookmarks = bookmarks;
      _completed = completed;
    });
  }

  List<String> get _categories {
    final set = <String>{};
    for (final s in _allStories) {
      set.add(s.category);
    }
    return ['ALL', ...set];
  }

  List<BilingualStory> get _filteredStories {
    final q = _searchController.text.trim().toLowerCase();
    final profile = LearnerProfileService.instance.current;
    final targetCefr = profile.cefrLevel.name.toUpperCase();
    final favSet = profile.favoriteCategories.toSet();

    final list = _allStories.where((s) {
      if (_selectedCefr == 'FOR_YOU') {
        if (s.cefr != targetCefr) return false;
      } else if (_selectedCefr != 'ALL' && s.cefr != _selectedCefr) {
        return false;
      }
      if (_selectedCategory != 'ALL' && s.category != _selectedCategory) {
        return false;
      }
      if (_onlyBookmarked && !_bookmarks.contains(s.id)) return false;
      if (q.isNotEmpty) {
        final match = s.titleEn.toLowerCase().contains(q) ||
            s.titleVi.toLowerCase().contains(q) ||
            s.summaryVi.toLowerCase().contains(q) ||
            s.category.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    if (_selectedCefr == 'FOR_YOU') {
      list.sort((a, b) {
        final aDone = _completed.contains(a.id) ? 1 : 0;
        final bDone = _completed.contains(b.id) ? 1 : 0;
        if (aDone != bDone) return aDone - bDone;
        final aFav = favSet.contains(a.category) ? 0 : 1;
        final bFav = favSet.contains(b.category) ? 0 : 1;
        return aFav - bFav;
      });
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final stories = _filteredStories;

    return Scaffold(
      backgroundColor: c.canvas,
      floatingActionButton: ModalRoute.of(context)?.canPop == true
          ? const AiMentorFloatingButton(initialMode: MentorMode.recommend)
          : null,
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        title: const Text('Truyện song ngữ'),
        actions: [
          IconButton(
            tooltip: _onlyBookmarked ? 'Xem tất cả truyện' : 'Truyện đã lưu',
            onPressed: () {
              HapticService.selection();
              setState(() => _onlyBookmarked = !_onlyBookmarked);
            },
            icon: Icon(
              _onlyBookmarked
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              color: _onlyBookmarked ? c.primaryAction : c.textPrimary,
            ),
          ),
        ],
      ),
      body: _isLoading
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                AppSkeletonBox(
                    height: 62,
                    borderRadius: BorderRadius.all(Radius.circular(14))),
                SizedBox(height: 12),
                AppSkeletonBox(
                    height: 112,
                    borderRadius: BorderRadius.all(Radius.circular(18))),
                SizedBox(height: 12),
                AppSkeletonBox(
                    height: 112,
                    borderRadius: BorderRadius.all(Radius.circular(18))),
                SizedBox(height: 12),
                AppSkeletonBox(
                    height: 112,
                    borderRadius: BorderRadius.all(Radius.circular(18))),
              ],
            )
          : SafeArea(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Collapsible Summary Banner
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [c.surfaceRaised, c.heroEnd],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.menu_book_rounded,
                                    color: c.primaryAction, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Chạm vào từ bất kỳ khi đọc để tra từ điển & lưu vào Sổ từ vựng.',
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: c.surface,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '${_completed.length}/${_allStories.length} đã đọc',
                                    style: TextStyle(
                                      color: c.primaryAction,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),

                          // Search bar
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(color: c.textPrimary),
                            decoration: InputDecoration(
                              hintText: 'Tìm tên truyện, chủ đề...',
                              prefixIcon: Icon(Icons.search_rounded,
                                  color: c.accentStrong),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: Icon(Icons.close_rounded,
                                          size: 18, color: c.textMuted),
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: c.surface,
                              contentPadding: const EdgeInsets.symmetric(
                                  vertical: 12, horizontal: 14),
                            ),
                          ),
                          const SizedBox(height: 10),

                          // CEFR Filter Pills (>= 40dp comfortable touch height)
                          SizedBox(
                            height: 40,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _cefrOptions.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (_, idx) {
                                final lvl = _cefrOptions[idx];
                                final selected = _selectedCefr == lvl;
                                return Material(
                                  color: selected ? c.primaryAction : c.surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                    side: BorderSide(
                                      color:
                                          selected ? c.primaryAction : c.border,
                                    ),
                                  ),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () {
                                      HapticService.selection();
                                      setState(() => _selectedCefr = lvl);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14),
                                      child: Center(
                                        child: Text(
                                          lvl == 'FOR_YOU'
                                              ? 'Đề xuất (${LearnerProfileService.instance.current.cefrLevel.name.toUpperCase()})'
                                              : (lvl == 'ALL' ? 'Tất cả' : lvl),
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: selected
                                                ? Colors.white
                                                : c.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 8),

                          // Category Pills (>= 38dp interactive height)
                          SizedBox(
                            height: 38,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _categories.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (_, idx) {
                                final cat = _categories[idx];
                                final selected = _selectedCategory == cat;
                                return ChoiceChip(
                                  label: Text(
                                    cat == 'ALL' ? 'Mọi chủ đề' : cat,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: selected
                                          ? c.accentStrong
                                          : c.textMuted,
                                      fontWeight: selected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                    ),
                                  ),
                                  selected: selected,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = cat),
                                  selectedColor: c.accentSoft,
                                  backgroundColor: c.surface,
                                  side: BorderSide(
                                    color:
                                        selected ? c.primaryAction : c.border,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (stories.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Text(
                          _onlyBookmarked
                              ? 'Bạn chưa lưu truyện nào.'
                              : 'Không tìm thấy truyện phù hợp với bộ lọc.',
                          style: TextStyle(color: c.textMuted),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      sliver: SliverList.separated(
                        itemCount: stories.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (_, idx) =>
                            _buildStoryCard(c, stories[idx]),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildStoryCard(AppSemanticColors c, BilingualStory story) {
    final cefrStyle = StoryThemeMeta.cefrColors(story.cefr);
    final visual = StoryThemeMeta.categoryVisual(story.category);
    final isBookmarked = _bookmarks.contains(story.id);
    final isDone = _completed.contains(story.id);

    return GestureDetector(
      onTap: () {
        HapticService.selection();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoryReaderScreen(
              story: story,
              openedFromLibrary: true,
            ),
          ),
        ).then((_) => _refreshStatus());
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDone ? c.success.withOpacity(0.5) : c.border,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(c.isDark ? 0.2 : 0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Illustrated motif tile
            Container(
              width: 68,
              height: 82,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: visual.gradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(visual.icon, color: Colors.white, size: 28),
                  const SizedBox(height: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      story.cefr,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: cefrStyle.bg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          story.cefr,
                          style: TextStyle(
                            color: cefrStyle.text,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${story.category} • ~${story.readingMinutes} phút',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: c.textMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isDone)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Icon(Icons.check_circle_rounded,
                              color: c.success, size: 17),
                        ),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () async {
                            final added = await _repo.toggleBookmark(story.id);
                            if (!mounted) return;
                            setState(() {
                              final next = Set<String>.from(_bookmarks);
                              if (added) {
                                next.add(story.id);
                              } else {
                                next.remove(story.id);
                              }
                              _bookmarks = next;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Icon(
                              isBookmarked
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              color:
                                  isBookmarked ? c.primaryAction : c.textSoft,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    story.titleEn,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (story.titleVi.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      story.titleVi,
                      style: TextStyle(
                        fontSize: 13,
                        fontStyle: FontStyle.italic,
                        color: c.accentStrong,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    story.summaryVi.isNotEmpty
                        ? story.summaryVi
                        : story.summaryEn,
                    style: TextStyle(
                      fontSize: 12,
                      color: c.textMuted,
                      height: 1.35,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
