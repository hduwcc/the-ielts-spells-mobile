import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../gamification/services/economy_service.dart';
import '../../habit_streak/models/streak_model.dart';
import '../../habit_streak/presentation/streak_calendar_modal.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../../vocab_srs/presentation/srs_deck_screen.dart';
import 'analytics_screen.dart';

class StudyStatsScreen extends StatefulWidget {
  const StudyStatsScreen({super.key});

  @override
  State<StudyStatsScreen> createState() => _StudyStatsScreenState();
}

class _StudyStatsScreenState extends State<StudyStatsScreen> {
  String _period = 'WEEK'; // WEEK | MONTH | ALL
  bool _isLoading = true;

  int _weeklyMinutes = 0;
  int _monthlyMinutes = 0;
  int _lifetimeMinutes = 0;
  int _lifetimeSessions = 0;
  int _speakingCount = 0;
  int _storiesDone = 0;
  int _totalStories = 91;
  int _masteredWords = 0;
  int _reviewingWords = 0;
  int _learningWords = 0;
  int _streakDays = 0;
  int _resolvedWeakCount = 0;
  SkillStats _skillStats = const SkillStats();
  List<WeakWordEntry> _weakWords = const [];
  StreakModel? _streak;

  final Map<String, int> _weeklyDailyMinutes = {
    'T2': 0,
    'T3': 0,
    'T4': 0,
    'T5': 0,
    'T6': 0,
    'T7': 0,
    'CN': 0,
  };
  List<({String label, int minutes, bool highlight})> _monthlyBuckets = const [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait<dynamic>([
        ApiClient.getStudentPortalOverview(),
        ApiClient.getStudentVocabularyNotebook(),
        LearningMemoryService.instance.getSkillStats(),
        LearningMemoryService.instance.getActiveWeakWords(limit: 8),
        LearningMemoryService.instance.getAllEntries(),
        LearningMemoryService.instance.getDailyStudySecondsLastDays(7),
        LearningMemoryService.instance.getDailyStudySecondsLastDays(30),
        LearningMemoryService.instance.getLifetimeStudySummary(),
        BilingualStoryRepository.instance.getCompletedIds(),
        BilingualStoryRepository.instance.loadStories(),
        DailyRoutineService.instance.getTotalSpeakingCompletions(),
        ApiClient.getDashboard(),
        EconomyService.instance.loadWallet(),
      ]);

      final overview = results[0] as Map<String, dynamic>?;
      final notebook = results[1] as Map<String, dynamic>;
      _skillStats = results[2] as SkillStats;
      _weakWords = results[3] as List<WeakWordEntry>;
      final allEntries = results[4] as List<WeakWordEntry>;
      _resolvedWeakCount = allEntries.where((e) => e.isResolved).length;
      final local7 = results[5] as Map<String, int>;
      final local30 = results[6] as Map<String, int>;
      final lifetime = results[7] as ({int totalSeconds, int totalSessions});
      final doneStories = results[8] as Set<String>;
      final allStories = results[9] as List<dynamic>;
      _speakingCount = results[10] as int;
      final dash = results[11] as Map<String, dynamic>;
      final wallet = results[12] as EconomyWallet;

      _completedStoriesUpdate(doneStories, allStories);

      final srs = AnalyticsScreen.parseNotebookSrsCounts(notebook);
      _masteredWords = srs.mastered;
      _reviewingWords = srs.reviewing;
      _learningWords = srs.learning;

      final activityCalendar =
          overview?['activityCalendar'] as List<dynamic>? ?? const [];
      final mergedWeek = AnalyticsScreen.mergeWeeklyStudyMinutes(
        activityCalendar: activityCalendar,
        mobileLocalSeconds: local7,
      );
      _weeklyMinutes = mergedWeek.totalMinutes;
      _weeklyDailyMinutes
        ..clear()
        ..addAll(mergedWeek.dailyMinutes);

      // Build 30-day totals & 4 weekly buckets
      final now = DateTime.now();
      final todayOnly = DateTime(now.year, now.month, now.day);
      final monthMerged = AnalyticsScreen.mergeWeeklyStudyMinutes(
        activityCalendar: activityCalendar,
        mobileLocalSeconds: local30,
      );
      _monthlyMinutes = max(_weeklyMinutes, monthMerged.totalMinutes);

      final buckets = List<int>.filled(4, 0);
      local30.forEach((dateKey, secs) {
        final dt = DateTime.tryParse(dateKey);
        if (dt == null || secs <= 0) return;
        final diff = todayOnly.difference(DateTime(dt.year, dt.month, dt.day)).inDays;
        if (diff >= 0 && diff < 28) {
          final bucketIdx = 3 - (diff ~/ 7);
          buckets[bucketIdx] += (secs / 60).ceil();
        }
      });
      if (buckets[3] < _weeklyMinutes) {
        buckets[3] = _weeklyMinutes;
      }
      _monthlyBuckets = [
        (label: 'Tuần -3', minutes: buckets[0], highlight: false),
        (label: 'Tuần -2', minutes: buckets[1], highlight: false),
        (label: 'Tuần trước', minutes: buckets[2], highlight: false),
        (label: 'Tuần này', minutes: buckets[3], highlight: true),
      ];

      final lifetimeFromSecs =
          lifetime.totalSeconds <= 0 ? 0 : (lifetime.totalSeconds / 60).ceil();
      _lifetimeMinutes = max(_monthlyMinutes, lifetimeFromSecs);
      _lifetimeSessions = lifetime.totalSessions;

      _streak = dash['streak'] is Map
          ? StreakModel.fromJson(
              Map<String, dynamic>.from(dash['streak'] as Map))
          : StreakModel(
              currentStreak: wallet.streakDays,
              longestStreak: wallet.longestStreak,
              freezeShields: wallet.freezeShields,
              maxFreezeShields: wallet.maxFreezeShields,
              totalXp: AuthService.currentUser?.totalXp ?? 0,
              dailyGoalXp: LearnerProfileService.instance.current.dailyTargetXp,
              todayXp: 0,
              isCompletedToday: false,
            );
      _streakDays = max(
        max(_streak?.currentStreak ?? 0, wallet.streakDays),
        AuthService.currentUser?.streakDays ?? 0,
      );
    } catch (_) {}

    if (mounted) setState(() => _isLoading = false);
  }

  void _completedStoriesUpdate(Set<String> done, List<dynamic> all) {
    _storiesDone = done.length;
    if (all.isNotEmpty) _totalStories = all.length;
  }

  String _formatDuration(int minutes) {
    if (minutes <= 0) return '0 phút';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h == 0) return '$m phút';
    if (m == 0) return '$h giờ';
    return '$h giờ $m phút';
  }

  void _openCalendarSheet() {
    final s = _streak ??
        StreakModel(
          currentStreak: _streakDays,
          longestStreak: _streakDays,
          freezeShields: EconomyService.instance.current.freezeShields,
          maxFreezeShields: EconomyService.instance.current.maxFreezeShields,
          totalXp: AuthService.currentUser?.totalXp ?? 0,
          dailyGoalXp: LearnerProfileService.instance.current.dailyTargetXp,
          todayXp: 0,
          isCompletedToday: false,
        );
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StreakCalendarModal(
        streak: s,
        onStreakUpdated: _loadData,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: c.textPrimary,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'Thống kê học tập',
            style: TextStyle(
              color: c.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Lịch học tháng',
              onPressed: _openCalendarSheet,
              icon: Icon(Icons.calendar_month_rounded, color: c.textPrimary),
            ),
          ],
        ),
        body: _isLoading
            ? ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  AppSkeletonBox(
                      height: 112,
                      borderRadius: BorderRadius.all(Radius.circular(22))),
                  SizedBox(height: 14),
                  AppSkeletonBox(
                      height: 110,
                      borderRadius: BorderRadius.all(Radius.circular(20))),
                  SizedBox(height: 14),
                  AppSkeletonBox(
                      height: 220,
                      borderRadius: BorderRadius.all(Radius.circular(22))),
                ],
              )
            : RefreshIndicator(
                color: c.primaryAction,
                onRefresh: _loadData,
                child: _buildContent(c),
              ),
      ),
    );
  }

  Widget _buildContent(AppSemanticColors c) {
    final profile = LearnerProfileService.instance.current;
    final int activeMinutes = switch (_period) {
      'MONTH' => _monthlyMinutes,
      'ALL' => _lifetimeMinutes,
      _ => _weeklyMinutes,
    };

    final int totalAttempts = _skillStats.vocabTotal +
        _skillStats.collocationTotal +
        _skillStats.grammarTotal;
    final int totalCorrect = _skillStats.vocabCorrect +
        _skillStats.collocationCorrect +
        _skillStats.grammarCorrect;
    final int accuracy =
        totalAttempts > 0 ? ((totalCorrect / totalAttempts) * 100).round() : 0;

    final int completedActivities =
        max(_lifetimeSessions, _storiesDone + _speakingCount + totalAttempts);
    final int learnedVocabCount =
        max(_masteredWords + _reviewingWords + _learningWords, _resolvedWeakCount);

    const weekdayLabels = <int, String>{
      DateTime.monday: 'T2',
      DateTime.tuesday: 'T3',
      DateTime.wednesday: 'T4',
      DateTime.thursday: 'T5',
      DateTime.friday: 'T6',
      DateTime.saturday: 'T7',
      DateTime.sunday: 'CN',
    };
    final todayLabel = weekdayLabels[DateTime.now().weekday] ?? 'CN';

    final List<({String label, int minutes, bool highlight})> chartData =
        switch (_period) {
      'MONTH' => _monthlyBuckets,
      'ALL' => [
          (
            label: 'Từ vựng',
            minutes: _skillStats.vocabTotal * 2,
            highlight: _skillStats.vocabTotal > 0,
          ),
          (
            label: 'Cụm từ',
            minutes: _skillStats.collocationTotal * 2,
            highlight: false,
          ),
          (
            label: 'Ngữ pháp',
            minutes: _skillStats.grammarTotal * 2,
            highlight: false,
          ),
          (
            label: 'Truyện',
            minutes: _storiesDone * 5,
            highlight: _storiesDone > 0,
          ),
          (
            label: 'Nói AI',
            minutes: _speakingCount * 4,
            highlight: _speakingCount > 0,
          ),
        ],
      _ => [
          for (final d in const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
            (
              label: d,
              minutes: _weeklyDailyMinutes[d] ?? 0,
              highlight: d == todayLabel,
            ),
        ],
    };

    final maxMinutes =
        chartData.fold<int>(15, (prev, e) => e.minutes > prev ? e.minutes : prev);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        // 1. Period Filter Chips
        Row(
          children: [
            Expanded(child: _periodPill(c, 'WEEK', 'Tuần này')),
            const SizedBox(width: 8),
            Expanded(child: _periodPill(c, 'MONTH', 'Tháng này')),
            const SizedBox(width: 8),
            Expanded(child: _periodPill(c, 'ALL', 'Tất cả')),
          ],
        ),
        const SizedBox(height: 14),

        // 2. Hero Highlight Card: Tổng thời gian học + Spellie listening
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: c.isDark
                  ? [c.surfaceRaised, c.heroEnd]
                  : const [
                      Color(0xFFFFD8E8),
                      Color(0xFFFBC8DF),
                      Color(0xFFFFF1F6),
                    ],
            ),
            border: Border.all(
              color: c.isDark
                  ? c.border
                  : const Color(0xFFF7CEE0).withValues(alpha: 0.9),
            ),
            boxShadow: [
              BoxShadow(
                color: c.isDark
                    ? Colors.black26
                    : c.primaryAction.withValues(alpha: 0.11),
                blurRadius: 16,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              SpellieMascotWidget(
                kind: profile.mascotKind,
                pose: MascotPose.ieltsListening,
                size: 76,
                animateFloat: true,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tổng thời gian học',
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatDuration(activeMinutes),
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          totalAttempts > 0
                              ? Icons.trending_up_rounded
                              : Icons.auto_awesome_rounded,
                          size: 14,
                          color: c.success,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            totalAttempts > 0
                                ? 'Độ chính xác $accuracy% · $_streakDays ngày chuỗi'
                                : 'Duy trì nhịp $_streakDays ngày chuỗi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.success,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. Two Metric Cards Side-by-Side
        LayoutBuilder(
          builder: (context, box) {
            final stack = box.maxWidth < 280 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.4;
            final leftCard = _metricTileCard(
              c: c,
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.task_alt_rounded,
                    color: c.primaryAction, size: 20),
              ),
              label: 'Hoạt động hoàn thành',
              value: '$completedActivities',
              trend: '${_speakingCount + _storiesDone} nói & truyện',
            );
            final rightCard = _metricTileCard(
              c: c,
              leading: const StudyArtIcon(StudyArt.flashcards, size: 36),
              label: 'Từ vựng đã học',
              value: '$learnedVocabCount',
              trend: '$_masteredWords từ đã vững',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SrsDeckScreen()),
              ).then((_) => _loadData()),
            );
            if (stack) {
              return Column(
                children: [
                  leftCard,
                  const SizedBox(height: 10),
                  rightCard,
                ],
              );
            }
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: leftCard),
                  const SizedBox(width: 10),
                  Expanded(child: rightCard),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 14),

        // 4. Activity Bar Chart Card
        MagicalCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _period == 'ALL'
                          ? 'Phân bổ thực hành theo kỹ năng'
                          : 'Hoạt động học tập',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '(phút)',
                    style: TextStyle(
                      color: c.textSoft,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildBarChart(c, chartData, maxMinutes),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Skill Mastery & Weak Words Breakdown
        MagicalCard(
          radius: 22,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Độ chính xác theo kỹ năng',
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _skillBarRow(
                c,
                'Từ vựng & Ôn tập',
                _skillStats.vocabAccuracy,
                _skillStats.vocabTotal > 0
                    ? '${(_skillStats.vocabAccuracy * 100).round()}%'
                    : 'Chưa luyện',
                c.primaryAction,
              ),
              const SizedBox(height: 10),
              _skillBarRow(
                c,
                'Cụm từ Collocation',
                _skillStats.collocationAccuracy,
                _skillStats.collocationTotal > 0
                    ? '${(_skillStats.collocationAccuracy * 100).round()}%'
                    : 'Chưa luyện',
                c.success,
              ),
              const SizedBox(height: 10),
              _skillBarRow(
                c,
                'Ngữ pháp (Grammar)',
                _skillStats.grammarAccuracy,
                _skillStats.grammarTotal > 0
                    ? '${(_skillStats.grammarAccuracy * 100).round()}%'
                    : 'Chưa luyện',
                c.gold,
              ),
              const SizedBox(height: 10),
              _skillBarRow(
                c,
                'Truyện song ngữ',
                _totalStories > 0
                    ? (_storiesDone / _totalStories).clamp(0.0, 1.0)
                    : 0.0,
                '$_storiesDone/$_totalStories truyện',
                c.speakingAccent,
              ),
              if (_weakWords.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_weakWords.length} từ cần củng cố thêm',
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SmartReviewScreen()),
                      ).then((_) => _loadData()),
                      child: const Text('Ôn ngay'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _periodPill(AppSemanticColors c, String key, String label) {
    final active = _period == key;
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        setState(() => _period = key);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          gradient: active
              ? LinearGradient(
                  colors: [c.primaryAction, c.accentStrong],
                )
              : null,
          color: active
              ? null
              : (c.isDark
                  ? c.surface.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.92)),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: active
                ? c.primaryAction
                : (c.isDark
                    ? c.border
                    : const Color(0xFFF3D5E4).withValues(alpha: 0.85)),
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: c.primaryAction.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Center(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? Colors.white : c.textPrimary,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  Widget _metricTileCard({
    required AppSemanticColors c,
    required Widget leading,
    required String label,
    required String value,
    required String trend,
    VoidCallback? onTap,
  }) {
    return MagicalCard(
      radius: 19,
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              leading,
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.arrow_drop_up_rounded, size: 17, color: c.success),
              Expanded(
                child: Text(
                  trend,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBarChart(
    AppSemanticColors c,
    List<({String label, int minutes, bool highlight})> items,
    int maxMinutes,
  ) {
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final midLabel = '${(maxMinutes / 2).round()}p';
    final topLabel = '${maxMinutes}p';
    final chartHeight = 172.0 + (textScale - 1.0).clamp(0.0, 1.5) * 44.0;
    return SizedBox(
      height: chartHeight,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Y-Axis ticks
          Padding(
            padding: const EdgeInsets.only(bottom: 24, right: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(topLabel, style: TextStyle(fontSize: 10, color: c.textSoft)),
                Text(midLabel, style: TextStyle(fontSize: 10, color: c.textSoft)),
                Text('0', style: TextStyle(fontSize: 10, color: c.textSoft)),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                // Horizontal dashed reference lines
                Positioned.fill(
                  bottom: 24,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Divider(
                          height: 1,
                          color: c.borderSubtle.withValues(alpha: 0.65),
                        ),
                    ],
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final item in items)
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.minutes > 0 ? '${item.minutes}p' : '',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: item.highlight
                                      ? c.primaryAction
                                      : c.textMuted,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: textScale > 1.3 ? 16 : 22,
                              height: item.minutes <= 0
                                  ? 6
                                  : ((item.minutes / maxMinutes) * 110)
                                      .clamp(12.0, 110.0),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: item.minutes <= 0
                                      ? [
                                          c.borderSubtle,
                                          c.borderSubtle.withValues(alpha: 0.6),
                                        ]
                                      : item.highlight
                                          ? [
                                              const Color(0xFFE0407B),
                                              const Color(0xFFB52560),
                                            ]
                                          : const [
                                              Color(0xFFF68CB5),
                                              Color(0xFFFFD0E3),
                                            ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                item.label,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: item.highlight
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: item.highlight
                                      ? c.primaryAction
                                      : c.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _skillBarRow(
    AppSemanticColors c,
    String title,
    double ratio,
    String trailing,
    Color color,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  color: c.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              trailing,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio.clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: c.surfaceSoft,
            color: color,
          ),
        ),
      ],
    );
  }
}
