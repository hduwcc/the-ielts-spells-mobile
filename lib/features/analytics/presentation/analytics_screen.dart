import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../../quick_speaking/presentation/quick_speaking_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  /// Parses SRS counts from Backend `VocabularyNotebookResponse` (`summary`) with flat-key fallback.
  static ({int mastered, int reviewing, int learning, int newWords}) parseNotebookSrsCounts(
      Map<String, dynamic> notebook) {
    final rawSummary = notebook['summary'];
    if (rawSummary is Map) {
      final summary = Map<String, dynamic>.from(rawSummary);
      final mastered = (summary['mastered'] as num?)?.toInt() ?? 0;
      final familiar = (summary['familiar'] as num?)?.toInt() ?? 0;
      final notLearned = (summary['notLearned'] as num?)?.toInt() ?? 0;
      final total = (summary['total'] as num?)?.toInt() ?? (mastered + familiar + notLearned);
      final remaining = (total - mastered - familiar - notLearned).clamp(0, 99999);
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
    final newWords = total != null ? (total - mastered - reviewing - learning).clamp(0, 99999) : 0;
    return (mastered: mastered, reviewing: reviewing, learning: learning, newWords: newWords);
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
  static ({int totalMinutes, Map<String, int> dailyMinutes}) mergeWeeklyStudyMinutes({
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
      final rawDate = (act['activityDate'] ?? act['date'] ?? '').toString().trim();
      if (rawDate.isEmpty || seconds <= 0) continue;
      final dateKey = rawDate.split('T').first;
      mergedSecondsByDate[dateKey] = (mergedSecondsByDate[dateKey] ?? 0) + seconds;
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
  int _weeklyMinutes = 0;
  int _masteredWords = 0;
  int _reviewingWords = 0;
  int _learningWords = 0;
  int _newWords = 0;
  int _streakDays = 0;
  double? _targetBand;
  double? _currentBand;
  SkillStats _skillStats = const SkillStats();
  List<WeakWordEntry> _weakWords = const [];
  int _resolvedWeakCount = 0;
  int _completedStoriesCount = 0;
  int _totalStoriesCount = 91;

  final Map<String, int> _dailyMinutes = {
    'T2': 0,
    'T3': 0,
    'T4': 0,
    'T5': 0,
    'T6': 0,
    'T7': 0,
    'CN': 0,
  };

  @override
  void initState() {
    super.initState();
    LearningMemoryService.instance.revisionNotifier.addListener(_onMemoryChanged);
    EconomyService.instance.walletNotifier.addListener(_onMemoryChanged);
    _loadAnalytics();
  }

  @override
  void dispose() {
    LearningMemoryService.instance.revisionNotifier.removeListener(_onMemoryChanged);
    EconomyService.instance.walletNotifier.removeListener(_onMemoryChanged);
    super.dispose();
  }

  void _onMemoryChanged() {
    if (mounted) {
      _loadAnalytics(silent: true);
    }
  }

  Future<void> _loadAnalytics({bool silent = false}) async {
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
      ]);

      final overview = results[0] as Map<String, dynamic>?;
      final notebook = results[1] as Map<String, dynamic>;
      final mobileLocalSeconds = results[6] as Map<String, int>;
      final wallet = EconomyService.instance.current;

      if (overview != null) {
        final metrics = overview['metrics'] as Map<String, dynamic>?;
        final profile = overview['profile'] as Map<String, dynamic>?;
        final activityCalendar = overview['activityCalendar'] as List<dynamic>? ?? [];

        final backendStreak = (metrics?['currentStreakDays'] as num?)?.toInt() ?? 0;
        _streakDays = max(
          max(backendStreak, wallet.streakDays),
          AuthService.currentUser?.streakDays ?? 0,
        );
        _targetBand = (profile?['targetBand'] as num?)?.toDouble() ?? AuthService.currentUser?.targetBand;
        _currentBand = (profile?['currentBand'] as num?)?.toDouble() ?? AuthService.currentUser?.currentBand;

        final merged = AnalyticsScreen.mergeWeeklyStudyMinutes(
          activityCalendar: activityCalendar,
          mobileLocalSeconds: mobileLocalSeconds,
        );
        _weeklyMinutes = merged.totalMinutes;
        _dailyMinutes
          ..clear()
          ..addAll(merged.dailyMinutes);
      } else {
        _streakDays = max(wallet.streakDays, AuthService.currentUser?.streakDays ?? 0);
        _targetBand = AuthService.currentUser?.targetBand;
        _currentBand = AuthService.currentUser?.currentBand;
        final merged = AnalyticsScreen.mergeWeeklyStudyMinutes(
          activityCalendar: const [],
          mobileLocalSeconds: mobileLocalSeconds,
        );
        _weeklyMinutes = merged.totalMinutes;
        _dailyMinutes
          ..clear()
          ..addAll(merged.dailyMinutes);
      }

      // Read real words count from VocabularyNotebookResponse (`summary`) or fallback
      final srsCounts = AnalyticsScreen.parseNotebookSrsCounts(notebook);
      _masteredWords = srsCounts.mastered;
      _reviewingWords = srsCounts.reviewing;
      _learningWords = srsCounts.learning;
      _newWords = srsCounts.newWords;

      // Personalization & 4-pillar memory stats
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
      _targetBand = AuthService.currentUser?.targetBand;
      _currentBand = AuthService.currentUser?.currentBand;
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (_isLoading) {
      return Scaffold(
        backgroundColor: c.canvas,
        appBar: AppBar(
          backgroundColor: c.surface,
          foregroundColor: c.textPrimary,
          title: const Text('Thống kê học tập'),
          centerTitle: false,
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            AppSkeletonBox(height: 136, borderRadius: BorderRadius.all(Radius.circular(20))),
            SizedBox(height: 20),
            AppSkeletonBox(height: 185, borderRadius: BorderRadius.all(Radius.circular(18))),
            SizedBox(height: 20),
            AppSkeletonBox(height: 210, borderRadius: BorderRadius.all(Radius.circular(18))),
          ],
        ),
      );
    }

    final int totalWords = _masteredWords + _reviewingWords + _learningWords + _newWords;
    final bool hasActivity = _weeklyMinutes > 0;
    final profile = LearnerProfileService.instance.current;
    final int dailyGoalMinutes = (profile.dailyTargetXp / 10).round().clamp(5, 60);
    const weekdayLabels = <int, String>{
      DateTime.monday: 'T2',
      DateTime.tuesday: 'T3',
      DateTime.wednesday: 'T4',
      DateTime.thursday: 'T5',
      DateTime.friday: 'T6',
      DateTime.saturday: 'T7',
      DateTime.sunday: 'CN',
    };
    final String todayLabel = weekdayLabels[DateTime.now().weekday] ?? 'CN';
    final int maxChartMinutes = _dailyMinutes.values.fold<int>(
      dailyGoalMinutes,
      (prev, v) => v > prev ? v : prev,
    );
    final int totalQuizAttempts =
        _skillStats.vocabTotal + _skillStats.collocationTotal + _skillStats.grammarTotal;
    final int totalQuizCorrect =
        _skillStats.vocabCorrect + _skillStats.collocationCorrect + _skillStats.grammarCorrect;
    final int overallAccuracy =
        totalQuizAttempts > 0 ? ((totalQuizCorrect / totalQuizAttempts) * 100).round() : 0;
    final int totalStrongWords = _masteredWords + _resolvedWeakCount;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        title: const Text('Thống kê học tập'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới thống kê',
            onPressed: _loadAnalytics,
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: c.primaryAction,
          onRefresh: _loadAnalytics,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              // 1. Unified Top Stat Strip
              AppStatStrip(
                items: [
                  AppStatItem(
                    label: 'Thời gian tuần',
                    value: '${_weeklyMinutes}p',
                    accent: c.accentStrong,
                  ),
                  AppStatItem(
                    label: totalQuizAttempts > 0 ? 'Độ chính xác' : 'Từ đã vững',
                    value: totalQuizAttempts > 0 ? '$overallAccuracy%' : '$totalStrongWords từ',
                    accent: c.success,
                  ),
                  AppStatItem(
                    label: 'Chuỗi Streak',
                    value: '$_streakDays ngày',
                    accent: c.warning,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 2. Actionable Coach Insight Card (tells learner what data means & next step)
              _buildCoachInsightCard(
                c: c,
                profile: profile,
                dailyGoalMinutes: dailyGoalMinutes,
                totalQuizAttempts: totalQuizAttempts,
                overallAccuracy: overallAccuracy,
              ),
              const SizedBox(height: 22),

              // 3. Weekly Study Activity Chart (synced to actual weekday + user's chosen goal)
              AppSectionHeader(
                title: 'Nhịp học 7 ngày gần nhất',
                subtitle: 'Mục tiêu cá nhân: $dailyGoalMinutes phút/ngày',
              ),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                ),
                child: Column(
                  children: [
                    if (!hasActivity) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16.0),
                        child: Column(
                          children: [
                            Icon(Icons.query_builder_rounded, size: 36, color: c.textSoft),
                            const SizedBox(height: 8),
                            Text(
                              'Chưa ghi nhận phút học nào trong tuần này',
                              style: TextStyle(fontSize: 13, color: c.textMuted, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Hoàn thành 1 lượt Ôn từ yếu, Đọc truyện hoặc Luyện nói để lên biểu đồ ngay.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11.5, color: c.textSoft),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final day in const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
                            _buildBarCol(
                              c,
                              day,
                              _dailyMinutes[day] ?? 0,
                              day == todayLabel,
                              maxChartMinutes,
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Divider(color: c.borderSoft),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Hôm nay ($todayLabel): ${_dailyMinutes[todayLabel] ?? 0}/$dailyGoalMinutes phút',
                            style: AppTypography.tabularStyle(
                              TextStyle(fontSize: 12, color: c.textMuted, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            'Tuần này: $_weeklyMinutes/${dailyGoalMinutes * 7}p',
                            style: AppTypography.tabularStyle(
                              TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentStrong),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 4. Mobile Practice Map & Weak Words Vault (brought front & center!)
              AppSectionHeader(
                title: 'Năng lực Thực hành (${profile.cefrLevel.name.toUpperCase()})',
                subtitle: totalQuizAttempts > 0
                    ? '$totalQuizCorrect/$totalQuizAttempts câu trả lời đúng trên Mobile'
                    : 'Tổng hợp theo kết quả Mini-Game, Ôn từ & Đọc truyện',
              ),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildProgressRow(
                      c,
                      'Từ vựng & Ôn từ yếu',
                      _skillStats.vocabAccuracy,
                      _skillStats.vocabTotal > 0
                          ? '${(_skillStats.vocabAccuracy * 100).round()}% (${_skillStats.vocabCorrect}/${_skillStats.vocabTotal})'
                          : 'Chưa luyện',
                      c.primaryAction,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      c,
                      'Cụm từ học thuật (Collocation)',
                      _skillStats.collocationAccuracy,
                      _skillStats.collocationTotal > 0
                          ? '${(_skillStats.collocationAccuracy * 100).round()}% (${_skillStats.collocationCorrect}/${_skillStats.collocationTotal})'
                          : 'Chưa luyện',
                      c.success,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      c,
                      'Ngữ pháp (Grammar Detective)',
                      _skillStats.grammarAccuracy,
                      _skillStats.grammarTotal > 0
                          ? '${(_skillStats.grammarAccuracy * 100).round()}% (${_skillStats.grammarCorrect}/${_skillStats.grammarTotal})'
                          : 'Chưa luyện',
                      c.gold,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      c,
                      'Truyện Song Ngữ đã hoàn thành',
                      _totalStoriesCount > 0 ? (_completedStoriesCount / _totalStoriesCount).clamp(0.0, 1.0) : 0.0,
                      '$_completedStoriesCount/$_totalStoriesCount truyện',
                      c.readingAccent,
                    ),
                    if (_weakWords.isNotEmpty || _resolvedWeakCount > 0) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Divider(color: c.borderSoft),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              _weakWords.isNotEmpty
                                  ? 'Từ đang củng cố (${_weakWords.length}) · Đã tốt nghiệp ($_resolvedWeakCount)'
                                  : 'Kho từ yếu đã tốt nghiệp $_resolvedWeakCount/3/3!',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: c.textPrimary),
                            ),
                          ),
                          if (_weakWords.isNotEmpty)
                            TextButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
                                ).then((_) => _loadAnalytics());
                              },
                              child: const Text('Ôn ngay'),
                            ),
                        ],
                      ),
                      if (_weakWords.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _weakWords.map((w) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: c.warningSoft,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: c.warning.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                '${w.word} · ${w.streakCorrect}/3',
                                style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w700),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 5. Compact Stacked SRS Retention Distribution
              AppSectionHeader(
                title: 'Sổ từ vựng SRS',
                subtitle: totalWords > 0
                    ? 'Tổng $totalWords từ trong sổ cá nhân'
                    : 'Chạm vào từ trong Truyện để lưu vào Sổ từ',
              ),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                ),
                child: totalWords == 0
                    ? Text(
                        'Chưa có từ vựng nào trong sổ từ cá nhân. Hãy chạm vào từ mới khi đọc Truyện Song Ngữ hoặc bộ từ gợi ý để theo dõi chu kỳ nhớ SRS.',
                        style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.4),
                      )
                    : _buildSrsStackedBreakdown(c, totalWords),
              ),
              const SizedBox(height: 22),

              // 6. IELTS 4-Skill Mock Test Sync (Full breakdown when available, concise note when untested)
              AppSectionHeader(
                title: _targetBand != null
                    ? 'Tiến độ IELTS Band ${_targetBand!.toStringAsFixed(1)}'
                    : 'Tiến độ thi thử IELTS 4 kỹ năng',
              ),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                ),
                child: _currentBand != null
                    ? Column(
                        children: [
                          _buildSkillRow(
                            c,
                            'Reading',
                            _targetBand != null
                                ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand!.toStringAsFixed(1)}'
                                : 'Band ${_currentBand!.toStringAsFixed(1)}',
                            (_currentBand! / (_targetBand ?? 9.0)).clamp(0.0, 1.0),
                            c.readingAccent,
                          ),
                          const SizedBox(height: 12),
                          _buildSkillRow(
                            c,
                            'Listening',
                            _targetBand != null
                                ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand!.toStringAsFixed(1)}'
                                : 'Band ${_currentBand!.toStringAsFixed(1)}',
                            (_currentBand! / (_targetBand ?? 9.0)).clamp(0.0, 1.0),
                            c.listeningAccent,
                          ),
                          const SizedBox(height: 12),
                          _buildSkillRow(c, 'Writing', 'Chưa có bài chấm Writing', 0.0, c.writingAccent),
                          const SizedBox(height: 12),
                          _buildSkillRow(c, 'Speaking', 'Chưa có bài chấm Speaking', 0.0, c.speakingAccent),
                        ],
                      )
                    : Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: c.accentSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(Icons.assignment_outlined, color: c.accentStrong, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Chưa có điểm thi thử 4 kỹ năng IELTS',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: c.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _targetBand != null
                                      ? 'Làm bài thi thử Reading / Listening / Writing trên Web Portal để đồng bộ Band mục tiêu ${_targetBand!.toStringAsFixed(1)} về đây.'
                                      : 'Làm bài thi thử Reading / Listening / Writing trên Web Portal để đồng bộ kết quả Band 4 kỹ năng về đây.',
                                  style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.35),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCoachInsightCard({
    required AppSemanticColors c,
    required LearnerProfile profile,
    required int dailyGoalMinutes,
    required int totalQuizAttempts,
    required int overallAccuracy,
  }) {
    final mentor = profile.mentor;
    final String headline;
    final String body;
    final String ctaLabel;
    final VoidCallback onCta;

    if (_weakWords.isNotEmpty) {
      final preview = _weakWords.take(2).map((e) => e.word).join(', ');
      headline = 'Ưu tiên: Xử lý ${_weakWords.length} từ hay nhầm';
      body =
          'Bạn đang có các từ như $preview cần đạt 3/3 đúng liên tiếp. Ôn ngay để giữ chắc kiến thức!';
      ctaLabel = 'Ôn ngay';
      onCta = () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
          ).then((_) => _loadAnalytics());
    } else if (totalQuizAttempts > 0) {
      headline = 'Độ chính xác Mobile: $overallAccuracy%';
      body =
          'Kỹ năng cần trau dồi thêm là ${_skillStats.weakestSkillLabelVi}. Thử 1 phiên Nói phản xạ để rèn toàn diện nhé!';
      ctaLabel = 'Luyện nói';
      onCta = () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const QuickSpeakingScreen()),
          ).then((_) => _loadAnalytics());
    } else {
      headline = 'Khởi động mục tiêu $dailyGoalMinutes phút/ngày';
      body =
          'Làm 1 bài Mini-Game hoặc Luyện nói cùng ${mentor.name} để hệ thống bắt đầu vẽ biểu đồ điểm mạnh – yếu cho bạn.';
      ctaLabel = 'Luyện nói';
      onCta = () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const QuickSpeakingScreen()),
          ).then((_) => _loadAnalytics());
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.primaryAction.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          SpellieMascotWidget(
            kind: profile.mascotKind,
            pose: MascotPose.encouraging,
            size: 46,
            animateFloat: false,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: onCta,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            child: Text(ctaLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildSrsStackedBreakdown(AppSemanticColors c, int totalWords) {
    final segments = <(String label, int count, Color color)>[
      ('Đã thuộc', _masteredWords, c.info),
      ('Đang ôn', _reviewingWords, c.success),
      ('Đang học', _learningWords, c.warning),
      ('Từ mới', _newWords, c.error),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                for (final seg in segments)
                  if (seg.$2 > 0)
                    Expanded(
                      flex: seg.$2,
                      child: Container(color: seg.$3),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 16,
          runSpacing: 10,
          children: segments.map((seg) {
            final pct = totalWords > 0 ? ((seg.$2 / totalWords) * 100).round() : 0;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: seg.$3, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  '${seg.$1}: ',
                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                ),
                Text(
                  '${seg.$2} ($pct%)',
                  style: AppTypography.tabularStyle(
                    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildBarCol(
    AppSemanticColors c,
    String day,
    int minutes,
    bool isToday,
    int scaleMax,
  ) {
    final double maxRef = scaleMax > 0 ? scaleMax.toDouble() : 10.0;
    final double height = minutes > 0
        ? ((minutes / maxRef) * 96.0).clamp(18.0, 96.0)
        : 6.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$minutes\'',
          style: AppTypography.tabularStyle(
            TextStyle(
              fontSize: 10.5,
              color: isToday ? c.accentStrong : (minutes > 0 ? c.textPrimary : c.textSoft),
              fontWeight: (isToday || minutes > 0) ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 24,
          height: height,
          decoration: BoxDecoration(
            color: minutes > 0
                ? (isToday ? c.primaryAction : c.primaryAction.withValues(alpha: 0.48))
                : c.borderSoft,
            borderRadius: BorderRadius.circular(7),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          day,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
            color: isToday ? c.accentStrong : c.textMuted,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRow(
    AppSemanticColors c,
    String label,
    double percent,
    String count,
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
                label,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              count,
              style: AppTypography.tabularStyle(
                TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percent,
            minHeight: 7,
            backgroundColor: c.surfaceMuted,
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }

  Widget _buildSkillRow(
    AppSemanticColors c,
    String skill,
    String band,
    double progress,
    Color accent,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(skill, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
            Text(
              band,
              style: AppTypography.tabularStyle(
                TextStyle(fontSize: 12, color: accent, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: c.surfaceMuted,
            valueColor: AlwaysStoppedAnimation(accent),
          ),
        ),
      ],
    );
  }
}
