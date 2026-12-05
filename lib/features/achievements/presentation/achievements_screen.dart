import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../analytics/presentation/analytics_screen.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../gamification/presentation/daily_quests_widget.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';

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
  final String title;
  final String unitLabel;
  final String descriptionPrefix;
  final IconData icon;
  final Color iconColor;
  final int currentValue;
  final List<_AchievementTier> tiers;

  const _AchievementTrack({
    required this.id,
    required this.title,
    required this.unitLabel,
    required this.descriptionPrefix,
    required this.icon,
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
  String _filter = 'ALL'; // ALL | CLAIMABLE | COMPLETED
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
    if (_totalXp >= 3000) return 'Cấp 7 • Huyền thoại IELTS';
    if (_totalXp >= 1800) return 'Cấp 6 • Đại pháp sư Ngôn từ';
    if (_totalXp >= 1000) return 'Cấp 5 • Phù thủy Bậc thầy';
    if (_totalXp >= 600) return 'Cấp 4 • Chuyên cần';
    if (_totalXp >= 300) return 'Cấp 3 • Phù thủy Tập sự';
    if (_totalXp >= 100) return 'Cấp 2 • Người đồng hành';
    return 'Cấp 1 • Khởi đầu mới';
  }

  List<_AchievementTrack> _buildTracks(AppSemanticColors c) {
    final totalGameCorrect = _skillStats.vocabCorrect +
        _skillStats.collocationCorrect +
        _skillStats.grammarCorrect;

    return [
      _AchievementTrack(
        id: 'STREAK',
        title: 'Ngọn lửa Kiên trì',
        unitLabel: 'ngày',
        descriptionPrefix: 'Duy trì kỷ lục chuỗi ngày học liên tục',
        icon: Icons.local_fire_department_rounded,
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
        title: 'Kho tàng Từ vựng',
        unitLabel: 'từ',
        descriptionPrefix: 'Tích lũy & chinh phục từ vựng SRS',
        icon: Icons.auto_stories_rounded,
        iconColor: c.info,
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
        title: 'Bậc thầy Phản xạ',
        unitLabel: 'câu đúng',
        descriptionPrefix: 'Trả lời chuẩn xác trong Mini-Games & Ôn tập',
        icon: Icons.bolt_rounded,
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
        id: 'PVP_WIN',
        title: 'Chiến binh Đấu trường',
        unitLabel: 'trận thắng',
        descriptionPrefix: 'Giành chiến thắng trong Đấu trường Xếp hạng 1v1',
        icon: Icons.sports_mma_rounded,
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
        id: 'SPEAK',
        title: 'Nhà Hùng biện Tự tin',
        unitLabel: 'bài nói',
        descriptionPrefix: 'Hoàn thành các phiên Luyện nói & Shadowing AI',
        icon: Icons.mic_rounded,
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
        title: 'Độc giả Song ngữ',
        unitLabel: 'truyện',
        descriptionPrefix: 'Đọc trọn vẹn truyện song ngữ theo cấp độ CEFR',
        icon: Icons.menu_book_rounded,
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
        id: 'RANK',
        title: 'Vinh Quang Bảng Vàng',
        unitLabel: 'RP',
        descriptionPrefix: 'Chinh phục các bậc Rank Đấu Trường 1v1',
        icon: Icons.emoji_events_rounded,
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

        for (final t in tracks) {
          for (final tier in t.tiers) {
            totalMilestones++;
            if (t.currentValue >= tier.target ||
                claimedSet.contains(tier.milestoneId)) {
              achievedCount++;
              if (!claimedSet.contains(tier.milestoneId)) {
                claimableCount++;
              }
            }
          }
        }

        final visibleTracks = tracks.where((t) {
          if (_filter == 'CLAIMABLE') {
            return t.tiers.any(
              (tier) =>
                  t.currentValue >= tier.target &&
                  !claimedSet.contains(tier.milestoneId),
            );
          }
          if (_filter == 'COMPLETED') {
            return t.tiers
                .every((tier) => claimedSet.contains(tier.milestoneId));
          }
          return true;
        }).toList();

        return Scaffold(
          backgroundColor: c.canvas,
          appBar: AppBar(
            title: const Text('Thành tựu & Huy hiệu'),
            centerTitle: false,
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
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                // Hero Progress Stage with Equipped Mascot
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: c.goldSoft,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: c.gold.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    children: [
                      ValueListenableBuilder<LearnerProfile>(
                        valueListenable:
                            LearnerProfileService.instance.profileNotifier,
                        builder: (_, profile, __) => SpellieMascotWidget(
                          kind: profile.mascotKind,
                          pose: MascotPose.celebration,
                          size: 76,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.emoji_events_rounded,
                                      size: 14, color: c.gold),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      _levelTitle,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: c.gold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Đã đạt $achievedCount / $totalMilestones cột mốc',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              claimableCount > 0
                                  ? 'Có $claimableCount mốc sẵn sàng nhận Kim cương!'
                                  : 'Chuỗi: $_streakDays ngày • Hạng: ${_rankTier.label} ($_rankPoints RP)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: claimableCount > 0
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: claimableCount > 0
                                    ? c.success
                                    : c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Daily Quests entry card
                GestureDetector(
                  onTap: () {
                    DailyQuestsWidget.showModal(
                      context,
                      todayXp: _todayXp,
                      onQuestsUpdated: () => _loadMetrics(),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.borderCard),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.goldSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.military_tech_rounded,
                            color: c.gold,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Nhiệm vụ hàng ngày & Rương thưởng',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Kiếm thêm Kim cương & Khiên Đóng Băng mỗi ngày',
                                style:
                                    TextStyle(fontSize: 12, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 15,
                          color: c.textSoft,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const AppSectionHeader(title: 'Huy hiệu đa tầng (7 nhánh)'),
                    Text(
                      'Mốc IV mở Danh hiệu',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: c.gold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Filter Tabs
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip(c, 'ALL', 'Tất cả (${tracks.length})'),
                      const SizedBox(width: 8),
                      _filterChip(
                          c, 'CLAIMABLE', 'Có thể nhận ($claimableCount)'),
                      const SizedBox(width: 8),
                      _filterChip(c, 'COMPLETED', 'Đã tối đa'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (visibleTracks.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.borderCard),
                    ),
                    child: Center(
                      child: Text(
                        _filter == 'CLAIMABLE'
                            ? 'Hiện chưa có mốc thưởng mới để nhận — tiếp tục luyện tập nhé!'
                            : 'Bạn chưa hoàn tất hết 4 bậc của nhánh nào — hãy chinh phục dần từng bậc!',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: c.textMuted),
                      ),
                    ),
                  )
                else
                  ...visibleTracks.map(
                    (track) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildTrackCard(c, track, claimedSet),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _filterChip(AppSemanticColors c, String key, String label) {
    final selected = _filter == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : c.textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: c.primaryAction,
      backgroundColor: c.surface,
      side: BorderSide(color: selected ? c.primaryAction : c.border),
      showCheckmark: false,
      onSelected: (_) {
        HapticService.selection();
        setState(() => _filter = key);
      },
    );
  }

  Widget _buildTrackCard(
    AppSemanticColors c,
    _AchievementTrack track,
    Set<String> claimedSet,
  ) {
    // Active focus tier = first unclaimed tier, or last tier if all claimed
    final activeTier = track.tiers.firstWhere(
      (t) => !claimedSet.contains(t.milestoneId),
      orElse: () => track.tiers.last,
    );
    final allClaimed =
        track.tiers.every((t) => claimedSet.contains(t.milestoneId));
    final canClaimActive =
        !allClaimed && track.currentValue >= activeTier.target;
    final progress = (track.currentValue / activeTier.target).clamp(0.0, 1.0);
    final claimedInTrack =
        track.tiers.where((t) => claimedSet.contains(t.milestoneId)).length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: canClaimActive
              ? c.success
              : (allClaimed
                  ? track.iconColor.withValues(alpha: 0.45)
                  : c.borderCard),
          width: canClaimActive ? 1.8 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: claimedInTrack > 0 || canClaimActive
                      ? track.iconColor.withValues(alpha: 0.14)
                      : c.surfaceMuted,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  track.icon,
                  color: claimedInTrack > 0 || canClaimActive
                      ? track.iconColor
                      : c.textSoft,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            track.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: allClaimed ? c.goldSoft : c.accentSoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            allClaimed ? 'Hoàn hảo 4/4' : activeTier.tierLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: allClaimed ? c.gold : c.accentStrong,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${track.descriptionPrefix}: Mục tiêu ${activeTier.target} ${track.unitLabel}',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    if (activeTier.exclusiveTitleName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '🎁 Mốc này mở khóa Danh hiệu: "${activeTier.exclusiveTitleName}"',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: c.gold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4-step tier progress pills
          Row(
            children: List.generate(track.tiers.length, (i) {
              final t = track.tiers[i];
              final claimed = claimedSet.contains(t.milestoneId);
              final ready = !claimed && track.currentValue >= t.target;
              return Expanded(
                child: Container(
                  margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: claimed
                        ? c.successSoft
                        : (ready ? c.goldSoft : c.surfaceMuted),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: claimed
                          ? c.success.withValues(alpha: 0.45)
                          : (ready ? c.gold : c.borderSubtle),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '${t.target}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: claimed
                              ? c.success
                              : (ready ? c.gold : c.textMuted),
                        ),
                      ),
                      Text(
                        claimed ? '✓ +${t.rewardGems}' : '+${t.rewardGems}💎',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: claimed ? c.success : c.textSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),

          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: allClaimed ? 1.0 : progress,
                        minHeight: 6,
                        backgroundColor: c.borderSoft,
                        valueColor: AlwaysStoppedAnimation(
                          allClaimed || canClaimActive
                              ? c.success
                              : track.iconColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      allClaimed
                          ? 'Đã mở khóa & nhận đủ 4 bậc (${track.currentValue} ${track.unitLabel})'
                          : '${track.currentValue} / ${activeTier.target} ${track.unitLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: canClaimActive ? c.success : c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (canClaimActive) ...[
                const SizedBox(width: 12),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.success,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _claimingId == activeTier.milestoneId
                      ? null
                      : () => _claimTier(activeTier),
                  child: Text(
                    _claimingId == activeTier.milestoneId
                        ? '...'
                        : 'Nhận +${activeTier.rewardGems} 💎',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
