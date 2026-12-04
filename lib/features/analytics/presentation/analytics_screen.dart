import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../bilingual_stories/data/bilingual_story_repository.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';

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
  double _targetBand = 7.0;
  double? _currentBand;
  SkillStats _skillStats = const SkillStats();
  List<WeakWordEntry> _weakWords = const [];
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
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);

    try {
      final results = await Future.wait<dynamic>([
        ApiClient.getStudentPortalOverview(),
        ApiClient.getStudentVocabularyNotebook(),
        LearningMemoryService.instance.getSkillStats(),
        LearningMemoryService.instance.getActiveWeakWords(limit: 5),
        BilingualStoryRepository.instance.getCompletedIds(),
        BilingualStoryRepository.instance.loadStories(),
      ]);

      final overview = results[0] as Map<String, dynamic>?;
      final notebook = results[1] as Map<String, dynamic>;

      if (overview != null) {
        final metrics = overview['metrics'] as Map<String, dynamic>?;
        final profile = overview['profile'] as Map<String, dynamic>?;
        final activityCalendar = overview['activityCalendar'] as List<dynamic>? ?? [];

        _streakDays = metrics?['currentStreakDays'] ?? AuthService.currentUser?.streakDays ?? 0;
        _targetBand = (profile?['targetBand'] as num?)?.toDouble() ?? AuthService.currentUser?.targetBand ?? 7.0;
        _currentBand = (profile?['currentBand'] as num?)?.toDouble() ?? AuthService.currentUser?.currentBand;

        int totalSeconds = 0;
        for (final act in activityCalendar) {
          if (act is Map) {
            final seconds = (act['durationSeconds'] as num?)?.toInt() ?? 0;
            totalSeconds += seconds;
          }
        }
        _weeklyMinutes = (totalSeconds / 60).round();
        _dailyMinutes
          ..clear()
          ..addAll(AnalyticsScreen.buildDailyMinutesMap(activityCalendar));
      } else {
        _streakDays = AuthService.currentUser?.streakDays ?? 0;
        _targetBand = AuthService.currentUser?.targetBand ?? 7.0;
        _currentBand = AuthService.currentUser?.currentBand;
        _weeklyMinutes = 0;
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
      final doneStories = results[4] as Set<String>;
      final allStories = results[5] as List<dynamic>;
      _completedStoriesCount = doneStories.length;
      if (allStories.isNotEmpty) {
        _totalStoriesCount = allStories.length;
      }
    } catch (_) {
      _streakDays = AuthService.currentUser?.streakDays ?? 0;
      _targetBand = AuthService.currentUser?.targetBand ?? 7.0;
      _currentBand = AuthService.currentUser?.currentBand;
      _weeklyMinutes = 0;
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
            padding: const EdgeInsets.all(20),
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
                    label: 'Từ đã thuộc',
                    value: '$_masteredWords',
                    accent: c.success,
                  ),
                  AppStatItem(
                    label: 'Chuỗi Streak',
                    value: '$_streakDays ngày',
                    accent: c.warning,
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // 2. Weekly Study Activity & Band Progress
              const AppSectionHeader(
                title: 'Hoạt động 7 ngày gần nhất',
                subtitle: 'Mục tiêu: 30 phút/ngày',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderCard),
                ),
                child: Column(
                  children: [
                    if (!hasActivity) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20.0),
                        child: Column(
                          children: [
                            Icon(Icons.query_builder_rounded, size: 38, color: c.textSoft),
                            const SizedBox(height: 8),
                            Text(
                              'Chưa có hoạt động học tập nào trong tuần này',
                              style: TextStyle(fontSize: 13, color: c.textMuted, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Hãy làm bài tập hoặc chơi mini-game để ghi nhận thời gian học!',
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
                          _buildBarCol(c, 'T2', _dailyMinutes['T2'] ?? 0, false),
                          _buildBarCol(c, 'T3', _dailyMinutes['T3'] ?? 0, false),
                          _buildBarCol(c, 'T4', _dailyMinutes['T4'] ?? 0, false),
                          _buildBarCol(c, 'T5', _dailyMinutes['T5'] ?? 0, false),
                          _buildBarCol(c, 'T6', _dailyMinutes['T6'] ?? 0, false),
                          _buildBarCol(c, 'T7', _dailyMinutes['T7'] ?? 0, false),
                          _buildBarCol(c, 'CN', _dailyMinutes['CN'] ?? 0, true),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Divider(color: c.borderSoft),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Mục tiêu mỗi ngày: 30 phút', style: TextStyle(fontSize: 12, color: c.textMuted)),
                          Text(
                            'Đạt $_weeklyMinutes phút tuần này',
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
              const SizedBox(height: 24),

              // 3. Target Band Progress (Official 4-Skill Brand Palette)
              AppSectionHeader(
                title: 'Tiến độ mục tiêu IELTS Band ${_targetBand.toStringAsFixed(1)}',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderCard),
                ),
                child: Column(
                  children: [
                    _buildSkillRow(
                      c,
                      'Reading',
                      _currentBand != null ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand.toStringAsFixed(1)}' : 'Chưa có kết quả test',
                      _currentBand != null ? (_currentBand! / _targetBand).clamp(0.0, 1.0) : 0.0,
                      c.readingAccent,
                    ),
                    const SizedBox(height: 12),
                    _buildSkillRow(
                      c,
                      'Listening',
                      _currentBand != null ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand.toStringAsFixed(1)}' : 'Chưa có kết quả test',
                      _currentBand != null ? (_currentBand! / _targetBand).clamp(0.0, 1.0) : 0.0,
                      c.listeningAccent,
                    ),
                    const SizedBox(height: 12),
                    _buildSkillRow(c, 'Writing', 'Chưa có kết quả test', 0.0, c.writingAccent),
                    const SizedBox(height: 12),
                    _buildSkillRow(c, 'Speaking', 'Chưa có kết quả test', 0.0, c.speakingAccent),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // 4. SRS Retention Distribution
              const AppSectionHeader(title: 'Phân bố Sổ từ SRS'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderCard),
                ),
                child: totalWords == 0
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16.0),
                        child: Center(
                          child: Text(
                            'Chưa có từ vựng nào trong sổ từ cá nhân.\nHãy bắt đầu thêm từ mới từ bài đọc hoặc bộ từ tuyển chọn!',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: c.textMuted, height: 1.4),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          _buildProgressRow(
                            c,
                            'Đã thuộc (Mastered)',
                            totalWords > 0 ? (_masteredWords / totalWords) : 0.0,
                            '$_masteredWords từ',
                            c.info,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            c,
                            'Đang ôn lại (Reviewing)',
                            totalWords > 0 ? (_reviewingWords / totalWords) : 0.0,
                            '$_reviewingWords từ',
                            c.success,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            c,
                            'Đang học (Learning)',
                            totalWords > 0 ? (_learningWords / totalWords) : 0.0,
                            '$_learningWords từ',
                            c.warning,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            c,
                            'Từ mới (New)',
                            totalWords > 0 ? (_newWords / totalWords) : 0.0,
                            '$_newWords từ',
                            c.error,
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 24),

              // 5. Personalized 4-Pillar Competence & Weak Words Vault
              AppSectionHeader(
                title: 'Bản đồ Năng lực Cá nhân (${LearnerProfileService.instance.current.cefrLevel.name.toUpperCase()})',
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildProgressRow(
                      c,
                      'Từ vựng phản xạ (Speed Vocab)',
                      _skillStats.vocabAccuracy,
                      _skillStats.vocabTotal > 0 ? '${(_skillStats.vocabAccuracy * 100).round()}%' : 'Chưa chơi',
                      c.primaryAction,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      c,
                      'Cụm từ học thuật (Collocation)',
                      _skillStats.collocationAccuracy,
                      _skillStats.collocationTotal > 0 ? '${(_skillStats.collocationAccuracy * 100).round()}%' : 'Chưa chơi',
                      c.success,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      c,
                      'Ngữ pháp (Grammar Detective)',
                      _skillStats.grammarAccuracy,
                      _skillStats.grammarTotal > 0 ? '${(_skillStats.grammarAccuracy * 100).round()}%' : 'Chưa chơi',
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
                    if (_weakWords.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Divider(color: c.borderSoft),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Từ hay nhầm cần ôn lại:',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.textPrimary),
                          ),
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _weakWords.map((w) {
                          return Chip(
                            backgroundColor: c.warning.withValues(alpha: 0.14),
                            side: BorderSide(color: c.warning.withValues(alpha: 0.35)),
                            label: Text(
                              '${w.word} (${w.mistakeCount}x)',
                              style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w700),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBarCol(AppSemanticColors c, String day, int minutes, bool isToday) {
    final double height = minutes > 0 ? (minutes / 50.0 * 100.0).clamp(16.0, 100.0) : 6.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$minutes\'',
          style: AppTypography.tabularStyle(
            TextStyle(
              fontSize: 10,
              color: isToday ? c.accentStrong : c.textSoft,
              fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 22,
          height: height,
          decoration: BoxDecoration(
            color: minutes > 0 ? (isToday ? c.primaryAction : c.accentSoft) : c.borderSoft,
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          day,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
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
