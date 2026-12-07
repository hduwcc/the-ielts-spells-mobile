import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../achievements/presentation/achievements_screen.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../gamification/services/economy_service.dart';
import '../../gamification/services/xp_service.dart';
import '../../habit_streak/models/streak_model.dart';
import '../../habit_streak/presentation/streak_detail_screen.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/mascot_onboarding_screen.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import 'study_stats_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key, this.showBackButton});

  final bool? showBackButton;

  /// Parses SRS counts from Backend `VocabularyNotebookResponse` (`summary`) with flat-key fallback.
  static ({int mastered, int reviewing, int learning, int newWords})
      parseNotebookSrsCounts(Map<String, dynamic> notebook) {
    final rawSummary = notebook['summary'];
    if (rawSummary is Map) {
      final summary = Map<String, dynamic>.from(rawSummary);
      final mastered = (summary['mastered'] as num?)?.toInt() ?? 0;
      final familiar = (summary['familiar'] as num?)?.toInt() ?? 0;
      final notLearned = (summary['notLearned'] as num?)?.toInt() ?? 0;
      final total = (summary['total'] as num?)?.toInt() ??
          (mastered + familiar + notLearned);
      final remaining =
          (total - mastered - familiar - notLearned).clamp(0, 99999);
      return (
        mastered: mastered,
        reviewing: familiar,
        learning: notLearned,
        newWords: remaining,
      );
    }

    final mastered = (notebook['masteredCount'] as num?)?.toInt() ?? 0;
    final reviewing = (notebook['reviewingCount'] as num?)?.toInt() ?? 0;
    final learning = (notebook['learningCount'] as num?)?.toInt() ?? 0;
    final total = (notebook['totalCards'] as num?)?.toInt();
    final newWords = total != null
        ? (total - mastered - reviewing - learning).clamp(0, 99999)
        : 0;
    return (
      mastered: mastered,
      reviewing: reviewing,
      learning: learning,
      newWords: newWords
    );
  }

  /// Aggregates weekly study minutes by Vietnamese weekday label (`T2`..`CN`) from `activityCalendar`.
  static Map<String, int> buildDailyMinutesMap(List<dynamic> activityCalendar) {
    const weekdayLabels = <int, String>{
      DateTime.monday: 'T2',
      DateTime.tuesday: 'T3',
      DateTime.wednesday: 'T4',
      DateTime.thursday: 'T5',
      DateTime.friday: 'T6',
      DateTime.saturday: 'T7',
      DateTime.sunday: 'CN',
    };
    final daily = <String, int>{
      'T2': 0,
      'T3': 0,
      'T4': 0,
      'T5': 0,
      'T6': 0,
      'T7': 0,
      'CN': 0,
    };
    for (final act in activityCalendar) {
      if (act is! Map) continue;
      final seconds = (act['durationSeconds'] as num?)?.toInt() ?? 0;
      final dateStr = (act['activityDate'] ?? act['date'] ?? '').toString();
      final parsed = DateTime.tryParse(dateStr);
      if (parsed != null) {
        final key = weekdayLabels[parsed.weekday];
        if (key != null) {
          daily[key] = (daily[key] ?? 0) + (seconds / 60).round();
        }
      }
    }
    return daily;
  }

  /// Merges Backend `activityCalendar` seconds with real Mobile session seconds by date
  /// so Mini-Games, Smart Review, Bilingual Stories, and Speaking appear immediately.
  static ({int totalMinutes, Map<String, int> dailyMinutes})
      mergeWeeklyStudyMinutes({
    required List<dynamic> activityCalendar,
    required Map<String, int> mobileLocalSeconds,
  }) {
    const weekdayLabels = <int, String>{
      DateTime.monday: 'T2',
      DateTime.tuesday: 'T3',
      DateTime.wednesday: 'T4',
      DateTime.thursday: 'T5',
      DateTime.friday: 'T6',
      DateTime.saturday: 'T7',
      DateTime.sunday: 'CN',
    };
    final mergedSecondsByDate = <String, int>{};

    for (final act in activityCalendar) {
      if (act is! Map) continue;
      final seconds = (act['durationSeconds'] as num?)?.toInt() ?? 0;
      final rawDate =
          (act['activityDate'] ?? act['date'] ?? '').toString().trim();
      if (rawDate.isEmpty || seconds <= 0) continue;
      final dateKey = rawDate.split('T').first;
      mergedSecondsByDate[dateKey] =
          (mergedSecondsByDate[dateKey] ?? 0) + seconds;
    }

    mobileLocalSeconds.forEach((dateKey, localSecs) {
      if (localSecs <= 0) return;
      final existing = mergedSecondsByDate[dateKey] ?? 0;
      mergedSecondsByDate[dateKey] = max(existing, localSecs);
    });

    final daily = <String, int>{
      'T2': 0,
      'T3': 0,
      'T4': 0,
      'T5': 0,
      'T6': 0,
      'T7': 0,
      'CN': 0,
    };
    int totalSeconds = 0;
    mergedSecondsByDate.forEach((dateKey, secs) {
      totalSeconds += secs;
      final parsed = DateTime.tryParse(dateKey);
      if (parsed != null) {
        final label = weekdayLabels[parsed.weekday];
        if (label != null && secs > 0) {
          daily[label] = (daily[label] ?? 0) + (secs / 60).ceil();
        }
      }
    });

    final totalMinutes = totalSeconds <= 0 ? 0 : (totalSeconds / 60).ceil();
    return (totalMinutes: totalMinutes, dailyMinutes: daily);
  }

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  bool _isLoading = true;
  Future<void>? _analyticsLoad;
  int _weeklyMinutes = 0;
  int _masteredWords = 0;
  int _reviewingWords = 0;
  int _learningWords = 0;
  int _newWords = 0;
  int _streakDays = 0;
  int _completedStoriesCount = 0;
  int _totalStoriesCount = 91;
  int _resolvedWeakCount = 0;
  bool _claimingLevelGift = false;
  SkillStats _skillStats = const SkillStats();
  List<WeakWordEntry> _weakWords = const [];
  StreakModel? _streak;

  @override
  void initState() {
    super.initState();
    LearningMemoryService.instance.revisionNotifier
        .addListener(_onMemoryChanged);
    EconomyService.instance.walletNotifier.addListener(_onWalletChanged);
    _loadAnalytics();
  }

  @override
  void dispose() {
    LearningMemoryService.instance.revisionNotifier
        .removeListener(_onMemoryChanged);
    EconomyService.instance.walletNotifier.removeListener(_onWalletChanged);
    super.dispose();
  }

  void _onMemoryChanged() {
    if (mounted) _loadAnalytics(silent: true);
  }

  void _onWalletChanged() {
    if (mounted) {
      setState(() => _streakDays = max(
          EconomyService.instance.current.streakDays,
          AuthService.currentUser?.streakDays ?? 0));
    }
  }

  Future<void> _loadAnalytics({bool silent = false}) => _analyticsLoad ??=
      _fetchAnalytics(silent: silent).whenComplete(() => _analyticsLoad = null);

  Future<void> _fetchAnalytics({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }

    try {
      final results = await Future.wait<dynamic>([
        ApiClient.getStudentPortalOverview(),
        ApiClient.getStudentVocabularyNotebook(),
        LearningMemoryService.instance.getSkillStats(),
        LearningMemoryService.instance.getActiveWeakWords(limit: 8),
        BilingualStoryRepository.instance.getCompletedIds(),
        BilingualStoryRepository.instance.loadStories(),
        LearningMemoryService.instance.getDailyStudySecondsLast7Days(),
        EconomyService.instance.loadWallet(),
        LearningMemoryService.instance.getAllEntries(),
        ApiClient.getDashboard(),
      ]);

      final overview = results[0] as Map<String, dynamic>?;
      final notebook = results[1] as Map<String, dynamic>;
      final mobileLocalSeconds = results[6] as Map<String, int>;
      final wallet = results[7] as EconomyWallet;
      final dash = results[9] as Map<String, dynamic>;

      _streak = dash['streak'] is Map
          ? StreakModel.fromJson(
              Map<String, dynamic>.from(dash['streak'] as Map))
          : null;

      final fetchedXp = max(
        AuthService.currentUser?.totalXp ?? 0,
        ((overview?['metrics'] as Map<String, dynamic>?)?['totalXp'] as num?)
                ?.toInt() ??
            0,
      );
      final fetchedTodayXp = (dash['todayXp'] as num?)?.toInt() ?? 0;
      await XpService.instance.loadFromStorage(
        overrideTotalXp: fetchedXp,
        overrideTodayXp: fetchedTodayXp,
      );

      final activityCalendar =
          overview?['activityCalendar'] as List<dynamic>? ?? [];
      final backendStreak =
          ((overview?['metrics'] as Map<String, dynamic>?)?['currentStreakDays']
                  as num?)
              ?.toInt() ??
              0;
      _streakDays = max(
        max(backendStreak, wallet.streakDays),
        AuthService.currentUser?.streakDays ?? 0,
      );

      final merged = AnalyticsScreen.mergeWeeklyStudyMinutes(
        activityCalendar: activityCalendar,
        mobileLocalSeconds: mobileLocalSeconds,
      );
      _weeklyMinutes = merged.totalMinutes;

      final srsCounts = AnalyticsScreen.parseNotebookSrsCounts(notebook);
      _masteredWords = srsCounts.mastered;
      _reviewingWords = srsCounts.reviewing;
      _learningWords = srsCounts.learning;
      _newWords = srsCounts.newWords;

      _skillStats = results[2] as SkillStats;
      _weakWords = results[3] as List<WeakWordEntry>;
      final allEntries = results[8] as List<WeakWordEntry>;
      _resolvedWeakCount = allEntries.where((e) => e.isResolved).length;
      final doneStories = results[4] as Set<String>;
      final allStories = results[5] as List<dynamic>;
      _completedStoriesCount = doneStories.length;
      if (allStories.isNotEmpty) {
        _totalStoriesCount = allStories.length;
      }
    } catch (_) {
      final walletStreak = EconomyService.instance.current.streakDays;
      _streakDays = max(walletStreak, AuthService.currentUser?.streakDays ?? 0);
      await XpService.instance.loadFromStorage();
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _claimLevelGift(int level, AppSemanticColors c) async {
    if (_claimingLevelGift) return;
    setState(() => _claimingLevelGift = true);
    HapticService.medium();

    final res = await XpService.instance.claimLevelGift(level);
    if (!mounted) return;
    setState(() => _claimingLevelGift = false);

    if (res['error'] != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res['error'].toString())));
      return;
    }

    final gems = (res['awardedGems'] as num?)?.toInt() ?? 0;
    final bonus = res['bonusText']?.toString() ?? '+$gems 💎';
    final levelName = res['levelName']?.toString() ?? 'Cấp $level';
    if (gems > 0) {
      AudioService.playLevelUp();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: c.success,
          content: Text('Chúc mừng đạt $levelName! Đã nhận $bonus'),
        ),
      );
    }
  }

  void _openLevelRoadmapSheet(AppSemanticColors c, XpState xpState) {
    HapticService.selection();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: ValueListenableBuilder<XpState>(
          valueListenable: XpService.instance.stateNotifier,
          builder: (_, liveXp, __) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: SingleChildScrollView(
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
                      Icon(Icons.auto_awesome_rounded,
                          color: c.primaryAction, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Lộ trình 50 Cấp độ XP & Quà tặng',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Hiện có ${liveXp.totalXp} XP · Kiếm XP từ Mini-Games, Ôn từ SRS, Truyện & Luyện nói.',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 14),
                  for (final tier in XpService.levels) ...[
                    Builder(builder: (_) {
                      final unlocked = liveXp.totalXp >= tier.minXp;
                      final claimed =
                          liveXp.claimedLevels.contains(tier.level);
                      final canClaim =
                          tier.level >= 2 && unlocked && !claimed;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: canClaim
                              ? c.goldSoft
                              : (unlocked ? c.successSoft : c.surfaceMuted),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: canClaim
                                ? c.gold
                                : (unlocked
                                    ? c.success.withValues(alpha: 0.4)
                                    : c.borderSubtle),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor: unlocked
                                  ? c.primaryAction
                                  : c.borderSubtle,
                              child: Text(
                                '${tier.level}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${tier.fullName} (${tier.minXp} XP)',
                                    style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    tier.bonusLabel,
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
                                  backgroundColor: c.primaryAction,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(0, 34),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                ),
                                onPressed: () =>
                                    _claimLevelGift(tier.level, c),
                                child: const Text('Nhận quà',
                                    style: TextStyle(fontSize: 12)),
                              )
                            else if (claimed || tier.level == 1)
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bool showBack =
        widget.showBackButton ?? Navigator.canPop(context);

    if (_isLoading) {
      return MagicalBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: const [
                AppSkeletonBox(
                    height: 36,
                    borderRadius: BorderRadius.all(Radius.circular(14))),
                SizedBox(height: 14),
                AppSkeletonBox(
                    height: 300,
                    borderRadius: BorderRadius.all(Radius.circular(24))),
                SizedBox(height: 14),
                AppSkeletonBox(
                    height: 92,
                    borderRadius: BorderRadius.all(Radius.circular(18))),
              ],
            ),
          ),
        ),
      );
    }

    final totalStrongWords = _masteredWords + _resolvedWeakCount;
    final totalWordsInSrs =
        _masteredWords + _reviewingWords + _learningWords + _newWords;

    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) => ValueListenableBuilder<XpState>(
        valueListenable: XpService.instance.stateNotifier,
        builder: (context, xpState, _) => MagicalBackdrop(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: RefreshIndicator(
                color: c.primaryAction,
                onRefresh: _loadAnalytics,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: [
                    // 1. Top Header: optional < Back + "Tiến độ" + Goal Pill
                    _buildHeader(c, profile, showBack),
                    const SizedBox(height: 12),

                    // 2. Scenic Mountain Castle Stage + XP Milestone Card
                    _buildMountainRoadmapCard(c, profile, xpState),
                    const SizedBox(height: 12),

                    // 3. Level-Up Gift Banner if user reached a new XP level
                    if (xpState.unclaimedLevelGifts.isNotEmpty) ...[
                      _buildLevelUpGiftCard(
                          c, xpState.unclaimedLevelGifts.first),
                      const SizedBox(height: 12),
                    ],

                    // 4. Three Real Summary Tiles matching design
                    _buildThreeMetricTiles(
                      c: c,
                      profile: profile,
                      xpState: xpState,
                      totalStrongWords: totalStrongWords,
                    ),
                    const SizedBox(height: 14),

                    // 5. Quick Navigation Cards to Thống kê / Chuỗi / Thành tựu / XP
                    _buildSubScreenHub(c, xpState, totalWordsInSrs),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
      AppSemanticColors c, LearnerProfile profile, bool showBack) {
    final pill = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => const MascotOnboardingScreen(isMandatory: false),
          ),
        ).then((_) => _loadAnalytics()),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: c.isDark
                ? c.surface.withValues(alpha: 0.9)
                : Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: c.isDark
                  ? c.border
                  : const Color(0xFFF3D5E4).withValues(alpha: 0.85),
            ),
            boxShadow: [
              BoxShadow(
                color: c.primaryAction.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.track_changes_rounded,
                  size: 16, color: c.primaryAction),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Mục tiêu: ${profile.cefrLevel.name.toUpperCase()} · ${profile.dailyTargetXp} XP',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showBack) ...[
              IconButton(
                tooltip: 'Quay lại',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 20, color: c.textPrimary),
              ),
              const SizedBox(width: 4),
            ],
            Text(
              'Tiến độ',
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
          ],
        ),
        pill,
      ],
    );
  }

  Widget _buildMountainRoadmapCard(
    AppSemanticColors c,
    LearnerProfile profile,
    XpState xpState,
  ) {
    final startIdx =
        (xpState.currentLevel.level - 2).clamp(0, XpService.levels.length - 3);
    final step1 = XpService.levels[startIdx];
    final step2 = XpService.levels[startIdx + 1];
    final step3 = XpService.levels[startIdx + 2];
    final summit = XpService.levels.last;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Scenic Pastel Mountain Castle Stage (dedicated landscape painter, not indoor library!)
        Container(
          height: 278,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: c.isDark
                  ? c.border
                  : Colors.white.withValues(alpha: 0.92),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: c.isDark
                    ? Colors.black38
                    : c.primaryAction.withValues(alpha: 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(23),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    StudyArt.mountainCastle,
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    excludeFromSemantics: true,
                  ),
                ),
                if (c.isDark)
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A0F2E).withValues(alpha: 0.34),
                      ),
                    ),
                  ),
                // Summit Castle Badge (top right)
                Positioned(
                  top: 12,
                  right: 14,
                  child: GestureDetector(
                    onTap: () => _openLevelRoadmapSheet(c, xpState),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFD93B7A), Color(0xFFA0205A)],
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFA0205A)
                                .withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        'Cấp ${summit.level} · ${summit.minXp} XP',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
                // 3 Climbing Checkpoint Pills ascending from lower-left trail toward castle
                Positioned(
                  top: 84,
                  left: 0,
                  right: 0,
                  child: Align(
                    alignment: const Alignment(0.10, 0),
                    child: _waypointPill(
                        c, step3, xpState.totalXp >= step3.minXp, xpState),
                  ),
                ),
                Positioned(
                  top: 144,
                  left: 0,
                  right: 0,
                  child: Align(
                    alignment: const Alignment(-0.22, 0),
                    child: _waypointPill(
                        c, step2, xpState.totalXp >= step2.minXp, xpState),
                  ),
                ),
                Positioned(
                  bottom: 24,
                  left: 14,
                  child: _waypointPill(
                      c, step1, xpState.totalXp >= step1.minXp, xpState),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Current Level & XP Progress Card
        MagicalCard(
          radius: 20,
          onTap: () => _openLevelRoadmapSheet(c, xpState),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: LayoutBuilder(
            builder: (context, box) {
              final stack = box.maxWidth < 290 ||
                  MediaQuery.textScalerOf(context).scale(1) > 1.35;
              final leftBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đang ở mức',
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    xpState.currentLevel.shortName,
                    style: TextStyle(
                      color: c.primaryAction,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${xpState.totalXp} XP tích lũy',
                    style: TextStyle(
                      color: c.textSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              );

              final rightBlock = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.track_changes_rounded,
                          size: 16, color: c.primaryAction),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          xpState.xpNeeded == 0
                              ? 'Đã chạm đỉnh Huyền thoại!'
                              : 'Tiến tới ${xpState.nextLevel.fullName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Hoàn thành ${xpState.percent}% chặng · Chạm xem quà 7 cấp',
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: xpState.progressRatio,
                            minHeight: 7,
                            backgroundColor: c.surfaceSoft,
                            color: c.primaryAction,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${xpState.percent}%',
                        style: TextStyle(
                          color: c.primaryAction,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ],
              );

              if (stack) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    leftBlock,
                    Divider(height: 16, color: c.borderSubtle),
                    rightBlock,
                  ],
                );
              }

              return IntrinsicHeight(
                child: Row(
                  children: [
                    SizedBox(width: 114, child: leftBlock),
                    VerticalDivider(
                      width: 20,
                      thickness: 1,
                      color: c.borderSubtle,
                    ),
                    Expanded(child: rightBlock),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLevelUpGiftCard(AppSemanticColors c, XpLevelTier gift) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: c.isDark
              ? [const Color(0xFF3E224F), const Color(0xFF53255B)]
              : const [Color(0xFFFFF4D6), Color(0xFFFDE0EC)],
        ),
        border: Border.all(color: c.gold.withValues(alpha: 0.7), width: 1.4),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Image.asset(
            'assets/shop/title_crest.png',
            width: 40,
            height: 40,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
                Icon(Icons.card_giftcard_rounded, color: c.gold, size: 32),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quà thăng cấp: ${gift.shortName}!',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  gift.bonusLabel,
                  style: TextStyle(
                    color: c.accentStrong,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.primaryAction,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _claimingLevelGift
                ? null
                : () => _claimLevelGift(gift.level, c),
            child: Text(_claimingLevelGift ? '...' : 'Nhận quà'),
          ),
        ],
      ),
    );
  }

  Widget _waypointPill(
    AppSemanticColors c,
    XpLevelTier stage,
    bool unlocked,
    XpState xpState,
  ) {
    return GestureDetector(
      onTap: () => _openLevelRoadmapSheet(c, xpState),
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 11, 4),
        decoration: BoxDecoration(
          color: c.isDark
              ? c.surface.withValues(alpha: 0.94)
              : Colors.white.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: unlocked
                ? c.success.withValues(alpha: 0.55)
                : c.border.withValues(alpha: 0.8),
          ),
          boxShadow: [
            BoxShadow(
              color: (unlocked ? c.success : c.primaryAction)
                  .withValues(alpha: 0.16),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 11,
              backgroundColor: unlocked ? c.success : c.surfaceMuted,
              child: Icon(
                unlocked ? Icons.check_rounded : Icons.lock_outline_rounded,
                size: 13,
                color: unlocked ? Colors.white : c.textSoft,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Cấp ${stage.level} (${stage.minXp} XP)',
              style: TextStyle(
                color: unlocked ? c.textPrimary : c.textMuted,
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThreeMetricTiles({
    required AppSemanticColors c,
    required LearnerProfile profile,
    required XpState xpState,
    required int totalStrongWords,
  }) {
    final tiles = [
      (
        icon: Icons.bolt_rounded,
        color: c.warning,
        value: '${xpState.todayXp}/${profile.dailyTargetXp}',
        label: 'XP hôm nay',
        onTap: () => _openLevelRoadmapSheet(c, xpState),
      ),
      (
        icon: Icons.track_changes_rounded,
        color: c.accentStrong,
        value: xpState.xpNeeded == 0 ? 'Tối đa' : '+${xpState.xpNeeded} XP',
        label: 'Lên ${xpState.nextLevel.shortName}',
        onTap: () => _openLevelRoadmapSheet(c, xpState),
      ),
      (
        icon: Icons.auto_stories_rounded,
        color: c.primaryAction,
        value: '$totalStrongWords từ',
        label: '$_completedStoriesCount/$_totalStoriesCount truyện',
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
        ).then((_) => _loadAnalytics()),
      ),
    ];

    Widget buildTile(
        ({
          IconData icon,
          Color color,
          String value,
          String label,
          VoidCallback onTap
        }) item) {
      return MagicalCard(
        radius: 17,
        onTap: item.onTap,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: item.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, size: 17, color: item.color),
            ),
            const SizedBox(height: 6),
            Text(
              item.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              item.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c.textMuted,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final stack = box.maxWidth < 310 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.35;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                buildTile(tiles[i]),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: buildTile(tiles[i])),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildSubScreenHub(
      AppSemanticColors c, XpState xpState, int totalWordsInSrs) {
    final totalAttempts = _skillStats.vocabTotal +
        _skillStats.collocationTotal +
        _skillStats.grammarTotal;
    final items = [
      (
        title: 'Thống kê học tập',
        subtitle:
            '$_weeklyMinutes phút tuần này · $totalWordsInSrs từ SRS · $totalAttempts lượt luyện',
        icon: Icons.bar_chart_rounded,
        color: c.primaryAction,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const StudyStatsScreen()),
        ).then((_) => _loadAnalytics()),
      ),
      (
        title: 'Chuỗi học tập & Thử thách tuần',
        subtitle:
            '$_streakDays ngày liên tiếp · Hoàn thành 5 buổi nhận +30 💎 & Khiên',
        icon: Icons.local_fire_department_rounded,
        color: c.warning,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StreakDetailScreen(
              initialStreak: _streak,
              onStreakUpdated: _loadAnalytics,
            ),
          ),
        ).then((_) => _loadAnalytics()),
      ),
      (
        title: 'Thành tựu & Quà cấp XP',
        subtitle:
            'Đang ở ${xpState.currentLevel.shortName} · Chạm để xem huy hiệu & danh hiệu',
        icon: Icons.emoji_events_rounded,
        color: c.gold,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AchievementsScreen()),
        ).then((_) => _loadAnalytics()),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items) ...[
          MagicalCard(
            radius: 19,
            onTap: item.onTap,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: item.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(item.icon, color: item.color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textMuted,
                          fontSize: 11.5,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: c.textSoft, size: 20),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
        if (_weakWords.isNotEmpty)
          MagicalCard(
            radius: 19,
            tint: c.warningSoft,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
            ).then((_) => _loadAnalytics()),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(Icons.auto_fix_high_rounded, color: c.warning, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Có ${_weakWords.length} từ hay nhầm cần ôn tập — Chạm để xử lý ngay',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 14, color: c.warning),
              ],
            ),
          ),
      ],
    );
  }
}
