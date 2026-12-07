import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../analytics/presentation/analytics_screen.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../gamification/presentation/daily_quests_widget.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../../gamification/services/xp_service.dart';

class _AchievementTier {
  final String milestoneId;
  final String tierLabel;
  final int target;
  final int rewardGems;
  final String? exclusiveTitleId;
  final String? exclusiveTitleName;

  const _AchievementTier({
    required this.milestoneId,
    required this.tierLabel,
    required this.target,
    required this.rewardGems,
    this.exclusiveTitleId,
    this.exclusiveTitleName,
  });
}

class _AchievementTrack {
  final String id;
  final String category; // STUDY | HABIT | SPECIAL
  final String title;
  final String unitLabel;
  final String descriptionPrefix;
  final IconData icon;
  final String? imageAsset;
  final Color iconColor;
  final int currentValue;
  final List<_AchievementTier> tiers;

  const _AchievementTrack({
    required this.id,
    required this.category,
    required this.title,
    required this.unitLabel,
    required this.descriptionPrefix,
    required this.icon,
    this.imageAsset,
    required this.iconColor,
    required this.currentValue,
    required this.tiers,
  });
}

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  int _streakDays = 0;
  int _bestStreak = 0;
  int _totalXp = 0;
  int _todayXp = 0;
  int _rankPoints = 120;
  int _pvpWins = 0;
  int _vocabProgress = 0;
  int _speakingCount = 0;
  int _storiesDone = 0;
  SkillStats _skillStats = const SkillStats();
  PvpRankTier _rankTier = PvpRankTier.bronze;
  String _filter = 'ALL'; // ALL | STUDY | HABIT | SPECIAL
  String? _claimingId;

  @override
  void initState() {
    super.initState();
    final user = AuthService.currentUser;
    _streakDays = user?.streakDays ?? 0;
    _totalXp = user?.totalXp ?? 0;
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().split('T')[0];
    final savedTodayDate = prefs.getString('activity_today_date') ?? '';
    final activityTodayXp = (savedTodayDate == todayStr)
        ? (prefs.getInt('activity_today_xp') ?? 0)
        : 0;
    final legacyTodayXp = prefs.getInt('today_xp') ?? 0;

    final results = await Future.wait<dynamic>([
      PvpRankService.getRankPoints(),
      LearningMemoryService.instance.getSkillStats(),
      EconomyService.instance.loadWallet(),
      ApiClient.getStudentVocabularyNotebook(),
      BilingualStoryRepository.instance.getCompletedIds(),
      DailyRoutineService.instance.getTotalSpeakingCompletions(),
    ]);

    final points = results[0] as int;
    final stats = results[1] as SkillStats;
    final wallet = results[2] as EconomyWallet;
    final notebook = results[3] as Map<String, dynamic>;
    final doneStories = results[4] as Set<String>;
    final speakingCount = results[5] as int;

    final srsCounts = AnalyticsScreen.parseNotebookSrsCounts(notebook);
    final notebookLearned =
        srsCounts.mastered + srsCounts.reviewing + srsCounts.learning;
    final mergedVocab = max(notebookLearned, stats.vocabCorrect);
    final effectiveRank = max(points, wallet.pvpRankPoints);
    final effectiveStreak = max(
      AuthService.currentUser?.streakDays ?? 0,
      wallet.streakDays,
    );
    final bestStreak = max(effectiveStreak, wallet.longestStreak);

    if (mounted) {
      setState(() {
        _todayXp = max(activityTodayXp, legacyTodayXp);
        _streakDays = effectiveStreak;
        _bestStreak = bestStreak;
        _rankPoints = effectiveRank;
        _pvpWins = wallet.pvpWins;
        _vocabProgress = mergedVocab;
        _speakingCount = speakingCount;
        _storiesDone = doneStories.length;
        _skillStats = stats;
        _rankTier = PvpRankTier.fromPoints(effectiveRank);
      });
    }
  }

  String get _levelTitle {
    final state = XpService.computeState(
      totalXp: _totalXp,
      todayXp: _todayXp,
      claimed: const {},
    );
    return state.currentLevel.fullName.replaceFirst(' · ', ' • ');
  }

  List<_AchievementTrack> _buildTracks(AppSemanticColors c) {
    final totalGameCorrect = _skillStats.vocabCorrect +
        _skillStats.collocationCorrect +
        _skillStats.grammarCorrect;

    return [
      _AchievementTrack(
        id: 'STREAK',
        category: 'HABIT',
        title: 'Chuỗi bền bỉ',
        unitLabel: 'ngày',
        descriptionPrefix: 'Duy trì kỷ lục chuỗi ngày học liên tục',
        icon: Icons.local_fire_department_rounded,
        imageAsset: 'assets/shop/freeze_shield.png',
        iconColor: c.warning,
        currentValue: _bestStreak,
        tiers: const [
          _AchievementTier(
              milestoneId: 'STREAK_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 3,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'STREAK_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 7,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'STREAK_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 30,
              rewardGems: 45),
          _AchievementTier(
            milestoneId: 'STREAK_T4',
            tierLabel: 'Bậc IV · Master',
            target: 90,
            rewardGems: 80,
            exclusiveTitleId: 'ACH_TITLE_ETERNAL_FLAME',
            exclusiveTitleName: 'Người Giữ Lửa Vĩnh Cửu',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'VOCAB',
        category: 'STUDY',
        title: 'Từ vựng thủ',
        unitLabel: 'từ',
        descriptionPrefix: 'Tích lũy & chinh phục từ vựng SRS',
        icon: Icons.auto_stories_rounded,
        imageAsset: StudyArt.flashcards,
        iconColor: c.primaryAction,
        currentValue: _vocabProgress,
        tiers: const [
          _AchievementTier(
              milestoneId: 'VOCAB_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 20,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'VOCAB_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 100,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'VOCAB_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 300,
              rewardGems: 45),
          _AchievementTier(
            milestoneId: 'VOCAB_T4',
            tierLabel: 'Bậc IV · Master',
            target: 800,
            rewardGems: 80,
            exclusiveTitleId: 'ACH_TITLE_WORD_ORACLE',
            exclusiveTitleName: 'Kho Tàng Ngôn Từ',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'GAME',
        category: 'STUDY',
        title: 'Bậc thầy Phản xạ',
        unitLabel: 'câu đúng',
        descriptionPrefix: 'Trả lời chuẩn xác trong Mini-Games',
        icon: Icons.bolt_rounded,
        imageAsset: StudyArt.games,
        iconColor: c.gold,
        currentValue: totalGameCorrect,
        tiers: const [
          _AchievementTier(
              milestoneId: 'GAME_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 30,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'GAME_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 150,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'GAME_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 400,
              rewardGems: 45),
          _AchievementTier(
            milestoneId: 'GAME_T4',
            tierLabel: 'Bậc IV · Master',
            target: 1000,
            rewardGems: 80,
            exclusiveTitleId: 'ACH_TITLE_LIGHTNING',
            exclusiveTitleName: 'Phản Xạ Siêu Phàm',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'SPEAK',
        category: 'STUDY',
        title: 'Nhà Hùng biện',
        unitLabel: 'bài nói',
        descriptionPrefix: 'Hoàn thành phiên Luyện nói AI',
        icon: Icons.mic_rounded,
        imageAsset: StudyArt.speaking,
        iconColor: c.speakingAccent,
        currentValue: _speakingCount,
        tiers: const [
          _AchievementTier(
              milestoneId: 'SPEAK_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 3,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'SPEAK_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 15,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'SPEAK_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 40,
              rewardGems: 45),
          _AchievementTier(
            milestoneId: 'SPEAK_T4',
            tierLabel: 'Bậc IV · Master',
            target: 100,
            rewardGems: 80,
            exclusiveTitleId: 'ACH_TITLE_ORATOR',
            exclusiveTitleName: 'Hùng Biện Bản Xứ',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'STORY',
        category: 'STUDY',
        title: 'Độc giả Song ngữ',
        unitLabel: 'truyện',
        descriptionPrefix: 'Đọc trọn vẹn truyện song ngữ CEFR',
        icon: Icons.menu_book_rounded,
        imageAsset: 'assets/shop/title_scroll.png',
        iconColor: c.success,
        currentValue: _storiesDone,
        tiers: const [
          _AchievementTier(
              milestoneId: 'STORY_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 2,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'STORY_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 8,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'STORY_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 20,
              rewardGems: 45),
          _AchievementTier(
            milestoneId: 'STORY_T4',
            tierLabel: 'Bậc IV · Master',
            target: 50,
            rewardGems: 80,
            exclusiveTitleId: 'ACH_TITLE_STORYTELLER',
            exclusiveTitleName: 'Học Giả Đa Văn Hóa',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'PVP_WIN',
        category: 'SPECIAL',
        title: 'Chiến binh 1v1',
        unitLabel: 'trận thắng',
        descriptionPrefix: 'Chiến thắng Đấu trường Xếp hạng',
        icon: Icons.sports_mma_rounded,
        imageAsset: StudyArt.pvp,
        iconColor: c.accentStrong,
        currentValue: _pvpWins,
        tiers: const [
          _AchievementTier(
              milestoneId: 'PVP_WIN_T1',
              tierLabel: 'Bậc I · Đồng',
              target: 1,
              rewardGems: 15),
          _AchievementTier(
              milestoneId: 'PVP_WIN_T2',
              tierLabel: 'Bậc II · Bạc',
              target: 10,
              rewardGems: 25),
          _AchievementTier(
              milestoneId: 'PVP_WIN_T3',
              tierLabel: 'Bậc III · Vàng',
              target: 30,
              rewardGems: 50),
          _AchievementTier(
            milestoneId: 'PVP_WIN_T4',
            tierLabel: 'Bậc IV · Master',
            target: 75,
            rewardGems: 90,
            exclusiveTitleId: 'ACH_TITLE_UNDEFEATED',
            exclusiveTitleName: 'Độc Cô Cầu Bại 1v1',
          ),
        ],
      ),
      _AchievementTrack(
        id: 'RANK',
        category: 'SPECIAL',
        title: 'Vinh quang Bảng vàng',
        unitLabel: 'RP',
        descriptionPrefix: 'Chinh phục Rank Đấu Trường 1v1',
        icon: Icons.emoji_events_rounded,
        imageAsset: 'assets/shop/crown_85.png',
        iconColor: _rankTier.color,
        currentValue: _rankPoints,
        tiers: const [
          _AchievementTier(
              milestoneId: 'RANK_T1',
              tierLabel: 'Bậc Bạc',
              target: 300,
              rewardGems: 20),
          _AchievementTier(
              milestoneId: 'RANK_T2',
              tierLabel: 'Bậc Vàng',
              target: 600,
              rewardGems: 35),
          _AchievementTier(
              milestoneId: 'RANK_T3',
              tierLabel: 'Bạch Kim',
              target: 1000,
              rewardGems: 60),
          _AchievementTier(
            milestoneId: 'RANK_T4',
            tierLabel: 'Cao Thủ',
            target: 1500,
            rewardGems: 100,
            exclusiveTitleId: 'ACH_TITLE_GRAND_CHAMPION',
            exclusiveTitleName: 'Huyền Thoại Đấu Trường',
          ),
        ],
      ),
    ];
  }

  Future<void> _claimTier(_AchievementTier tier) async {
    if (_claimingId != null) return;
    setState(() => _claimingId = tier.milestoneId);
    HapticService.medium();

    final res = await EconomyService.instance.claimAchievementReward(
      tier.milestoneId,
      tier.rewardGems,
      exclusiveTitleId: tier.exclusiveTitleId,
    );

    if (mounted) {
      setState(() => _claimingId = null);
      if (res['error'] != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(res['error'].toString())));
        return;
      }
      final awarded = (res['awardedGems'] as num?)?.toInt() ?? 0;
      final unlockedTitle = res['unlockedTitle']?.toString() ?? '';
      if (awarded > 0) {
        AudioService.playLevelUp();
        final c = AppColors.of(context);
        final msg = unlockedTitle.isNotEmpty
            ? 'Nhận +$awarded 💎 & mở khóa Danh hiệu Độc Quyền: "$unlockedTitle"!'
            : 'Đã nhận thưởng +$awarded 💎!';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: c.success),
        );
      }
    }
  }

  Future<void> _equipExclusiveTitle(
      String titleId, String titleName, AppSemanticColors c) async {
    final ok = await EconomyService.instance.equipItem(titleId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: ok ? c.success : c.error,
        content: Text(ok
            ? 'Đã trang bị danh hiệu "$titleName"!'
            : 'Chưa thể trang bị danh hiệu lúc này.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tracks = _buildTracks(c);

    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        final claimedSet = wallet.claimedAchievements.toSet();
        int totalMilestones = 0;
        int achievedCount = 0;
        int claimableCount = 0;
        _AchievementTrack? highlightTrack;
        _AchievementTier? highlightTier;

        for (final t in tracks) {
          for (final tier in t.tiers) {
            totalMilestones++;
            final done = t.currentValue >= tier.target ||
                claimedSet.contains(tier.milestoneId);
            if (done) {
              achievedCount++;
              if (!claimedSet.contains(tier.milestoneId)) {
                claimableCount++;
                highlightTrack ??= t;
                highlightTier ??= tier;
              }
            }
          }
        }

        // Fallback highlight = nearest track to unlocking or rank track
        if (highlightTrack == null) {
          double bestRatio = -1;
          for (final t in tracks) {
            final next = t.tiers.firstWhere(
              (x) => !claimedSet.contains(x.milestoneId),
              orElse: () => t.tiers.last,
            );
            final r = (t.currentValue / next.target).clamp(0.0, 1.0);
            if (r > bestRatio) {
              bestRatio = r;
              highlightTrack = t;
              highlightTier = next;
            }
          }
        }

        final visibleTracks = tracks.where((t) {
          if (_filter == 'ALL') return true;
          return t.category == _filter;
        }).toList();

        return MagicalBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              foregroundColor: c.textPrimary,
              elevation: 0,
              centerTitle: true,
              title: Text(
                'Thành tựu',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              actions: [
                Container(
                  margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.infoSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.diamond_rounded, size: 15, color: c.info),
                      const SizedBox(width: 4),
                      Text(
                        '${wallet.gems}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: c.isDark
                              ? const Color(0xFF93C5FD)
                              : const Color(0xFF1D4ED8),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  // 1. Featured Highlight Card (Trophy + Active/Claimable Milestone)
                  _buildFeaturedCard(
                    c: c,
                    achievedCount: achievedCount,
                    totalMilestones: totalMilestones,
                    claimableCount: claimableCount,
                    track: highlightTrack ?? tracks.first,
                    tier: highlightTier ?? tracks.first.tiers.first,
                    claimedSet: claimedSet,
                  ),
                  const SizedBox(height: 14),

                  // 2. Four Category Filter Tabs
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _filterPill(c, 'ALL', 'Tất cả'),
                        const SizedBox(width: 8),
                        _filterPill(c, 'STUDY', 'Học tập'),
                        const SizedBox(width: 8),
                        _filterPill(c, 'HABIT', 'Thói quen'),
                        const SizedBox(width: 8),
                        _filterPill(c, 'SPECIAL', 'Đặc biệt'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 3. Two-Column Badge Grid
                  LayoutBuilder(
                    builder: (context, box) {
                      final cols = box.maxWidth < 300 ? 1 : 2;
                      const spacing = 10.0;
                      final itemWidth =
                          (box.maxWidth - (cols - 1) * spacing) / cols;
                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final track in visibleTracks)
                            SizedBox(
                              width: itemWidth,
                              child: _buildBadgeGridTile(
                                c: c,
                                track: track,
                                claimedSet: claimedSet,
                                wallet: wallet,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // 4. Daily Quests & Chest Entry (existing core functionality)
                  MagicalCard(
                    radius: 19,
                    onTap: () {
                      DailyQuestsWidget.showModal(
                        context,
                        todayXp: _todayXp,
                        onQuestsUpdated: _loadMetrics,
                      );
                    },
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: c.goldSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(Icons.military_tech_rounded,
                              color: c.gold, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nhiệm vụ hàng ngày & Rương thưởng',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Kiếm thêm Kim cương & Khiên Đóng Băng mỗi ngày',
                                style: TextStyle(
                                    fontSize: 11.5, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            size: 20, color: c.textSoft),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFeaturedCard({
    required AppSemanticColors c,
    required int achievedCount,
    required int totalMilestones,
    required int claimableCount,
    required _AchievementTrack track,
    required _AchievementTier tier,
    required Set<String> claimedSet,
  }) {
    final canClaim = !claimedSet.contains(tier.milestoneId) &&
        track.currentValue >= tier.target;
    final overallRatio = totalMilestones > 0
        ? (achievedCount / totalMilestones).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: c.isDark
              ? c.border
              : const Color(0xFFF7CEE0).withValues(alpha: 0.9),
        ),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black26
                : c.primaryAction.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                StudyArt.achievementHeroBg,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: c.isDark
                        ? [
                            const Color(0xFF1E102F).withValues(alpha: 0.55),
                            const Color(0xFF28163E).withValues(alpha: 0.78),
                          ]
                        : [
                            Colors.transparent,
                            const Color(0xFFFFECF6).withValues(alpha: 0.25),
                          ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Image.asset(
                        StudyArt.achievementTrophy,
                        width: 90,
                        height: 90,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: canClaim
                                    ? c.successSoft
                                    : (c.isDark
                                        ? c.surface
                                        : Colors.white
                                            .withValues(alpha: 0.92)),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                claimableCount > 0
                                    ? 'Sẵn sàng nhận ($claimableCount)'
                                    : 'Thành tựu nổi bật',
                                style: TextStyle(
                                  color:
                                      canClaim ? c.success : c.accentStrong,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _levelTitle,
                              style: TextStyle(
                                color: c.isDark
                                    ? c.textPrimary
                                    : const Color(0xFF2B1222),
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              canClaim
                                  ? '${track.title} (${tier.tierLabel}) đã đạt mốc · +${tier.rewardGems} 💎'
                                  : 'Chuỗi $_streakDays ngày · Đã đạt $achievedCount / $totalMilestones cột mốc',
                              style: TextStyle(
                                color: c.isDark
                                    ? c.textMuted
                                    : const Color(0xFF6B3E5A),
                                fontSize: 12,
                                height: 1.3,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(6),
                                    child: LinearProgressIndicator(
                                      value: overallRatio,
                                      minHeight: 7,
                                      backgroundColor: c.isDark
                                          ? c.surface
                                          : Colors.white
                                              .withValues(alpha: 0.85),
                                      color: c.primaryAction,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '$achievedCount/$totalMilestones',
                                  style: TextStyle(
                                    color: c.isDark
                                        ? c.textPrimary
                                        : const Color(0xFF2B1222),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: achievedCount > 0
                                      ? c.success
                                      : c.border,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (canClaim) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: c.success,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _claimingId == tier.milestoneId
                            ? null
                            : () => _claimTier(tier),
                        icon:
                            const Icon(Icons.card_giftcard_rounded, size: 18),
                        label: Text(_claimingId == tier.milestoneId
                            ? 'Đang nhận...'
                            : 'Nhận ngay ${track.title} (+${tier.rewardGems} 💎)'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPill(AppSemanticColors c, String key, String label) {
    final active = _filter == key;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() => _filter = key);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(colors: [c.primaryAction, c.accentStrong])
              : null,
          color: active
              ? null
              : (c.isDark
                  ? c.surface.withValues(alpha: 0.88)
                  : Colors.white.withValues(alpha: 0.92)),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: active
                ? c.primaryAction
                : (c.isDark
                    ? c.border
                    : const Color(0xFFF3D5E4).withValues(alpha: 0.85)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : c.textPrimary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildBadgeGridTile({
    required AppSemanticColors c,
    required _AchievementTrack track,
    required Set<String> claimedSet,
    required EconomyWallet wallet,
  }) {
    final activeTier = track.tiers.firstWhere(
      (t) => !claimedSet.contains(t.milestoneId),
      orElse: () => track.tiers.last,
    );
    final allClaimed =
        track.tiers.every((t) => claimedSet.contains(t.milestoneId));
    final canClaimActive =
        !allClaimed && track.currentValue >= activeTier.target;
    final claimedInTrack =
        track.tiers.where((t) => claimedSet.contains(t.milestoneId)).length;
    final unlockedAny = claimedInTrack > 0 || canClaimActive;
    final progress = (track.currentValue / activeTier.target).clamp(0.0, 1.0);

    return MagicalCard(
      radius: 20,
      tint: canClaimActive ? c.successSoft : null,
      borderColor: canClaimActive ? c.success : null,
      onTap: () => _openTrackDetailSheet(c, track, claimedSet, wallet),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Stack(
        children: [
          Positioned(
            top: 0,
            right: 0,
            child: canClaimActive
                ? Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.success,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '+${activeTier.rewardGems}💎',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                : CircleAvatar(
                    radius: 10,
                    backgroundColor:
                        unlockedAny ? c.success : c.surfaceMuted,
                    child: Icon(
                      unlockedAny
                          ? Icons.check_rounded
                          : Icons.lock_outline_rounded,
                      size: 12,
                      color: unlockedAny ? Colors.white : c.textSoft,
                    ),
                  ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 6),
              Opacity(
                opacity: unlockedAny ? 1.0 : 0.72,
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: track.iconColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Center(
                    child: track.imageAsset != null
                        ? Image.asset(
                            track.imageAsset!,
                            width: 42,
                            height: 42,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(
                              track.icon,
                              size: 30,
                              color: track.iconColor,
                            ),
                          )
                        : Icon(track.icon, size: 30, color: track.iconColor),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                track.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                allClaimed
                    ? 'Hoàn hảo 4/4 bậc'
                    : '${track.currentValue}/${activeTier.target} ${track.unitLabel}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: canClaimActive ? c.success : c.textMuted,
                  fontSize: 11.5,
                  fontWeight:
                      canClaimActive ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: LinearProgressIndicator(
                  value: allClaimed ? 1.0 : progress,
                  minHeight: 5,
                  backgroundColor: c.surfaceSoft,
                  color: canClaimActive ? c.success : track.iconColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _openTrackDetailSheet(
    AppSemanticColors c,
    _AchievementTrack track,
    Set<String> claimedSet,
    EconomyWallet wallet,
  ) {
    HapticService.selection();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  if (track.imageAsset != null)
                    Image.asset(track.imageAsset!,
                        width: 44, height: 44, fit: BoxFit.contain)
                  else
                    Icon(track.icon, color: track.iconColor, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${track.descriptionPrefix} · Hiện có ${track.currentValue} ${track.unitLabel}',
                          style: TextStyle(color: c.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final tier in track.tiers) ...[
                Builder(builder: (_) {
                  final claimed = claimedSet.contains(tier.milestoneId);
                  final canClaim =
                      !claimed && track.currentValue >= tier.target;
                  final hasTitle = tier.exclusiveTitleId != null &&
                      wallet.ownedItems.contains(tier.exclusiveTitleId);
                  final isEquipped = tier.exclusiveTitleName != null &&
                      wallet.equippedTitle == tier.exclusiveTitleName;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: claimed
                          ? c.successSoft
                          : (canClaim ? c.goldSoft : c.surfaceMuted),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: claimed
                            ? c.success.withValues(alpha: 0.4)
                            : (canClaim ? c.gold : c.borderSubtle),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${tier.tierLabel} · ${tier.target} ${track.unitLabel}',
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                tier.exclusiveTitleName != null
                                    ? '+${tier.rewardGems} 💎 · Danh hiệu: "${tier.exclusiveTitleName}"'
                                    : 'Thưởng +${tier.rewardGems} 💎',
                                style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (canClaim)
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.success,
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: _claimingId == tier.milestoneId
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    _claimTier(tier);
                                  },
                            child: Text('Nhận +${tier.rewardGems}💎',
                                style: const TextStyle(fontSize: 12)),
                          )
                        else if (claimed && hasTitle)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: isEquipped
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    _equipExclusiveTitle(
                                      tier.exclusiveTitleId!,
                                      tier.exclusiveTitleName!,
                                      c,
                                    );
                                  },
                            child: Text(
                              isEquipped ? 'Đang đeo' : 'Trang bị',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          )
                        else if (claimed)
                          Icon(Icons.check_circle_rounded,
                              color: c.success, size: 22)
                        else
                          Icon(Icons.lock_outline_rounded,
                              color: c.textSoft, size: 20),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
