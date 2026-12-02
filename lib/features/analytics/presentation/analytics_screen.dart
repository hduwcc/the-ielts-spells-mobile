import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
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
      final overview = await ApiClient.getStudentPortalOverview();
      final notebook = await ApiClient.getStudentVocabularyNotebook();

      if (overview != null) {
        final metrics = overview['metrics'] as Map<String, dynamic>?;
        final profile = overview['profile'] as Map<String, dynamic>?;
        final activityCalendar = overview['activityCalendar'] as List<dynamic>? ?? [];

        _streakDays = metrics?['currentStreakDays'] ?? AuthService.currentUser?.streakDays ?? 0;
        _targetBand = (profile?['targetBand'] as num?)?.toDouble() ?? AuthService.currentUser?.targetBand ?? 7.0;
        _currentBand = (profile?['currentBand'] as num?)?.toDouble() ?? AuthService.currentUser?.currentBand;

        // Calculate real daily minutes from activityCalendar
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
      _skillStats = await LearningMemoryService.instance.getSkillStats();
      _weakWords = await LearningMemoryService.instance.getActiveWeakWords(limit: 5);
      final doneStories = await BilingualStoryRepository.instance.getCompletedIds();
      final allStories = await BilingualStoryRepository.instance.loadStories();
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
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    final int totalWords = _masteredWords + _reviewingWords + _learningWords + _newWords;
    final bool hasActivity = _weeklyMinutes > 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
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
          color: AppColors.primary,
          onRefresh: _loadAnalytics,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Weekly Summary Card (Real Data 100%)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFF0F3), Color(0xFFFFE3E8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Tổng quan tuần này',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Icon(Icons.insights_rounded, color: AppColors.primary),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _buildMetricItem('$_weeklyMinutes phút', 'Thời gian học', Icons.timer_outlined),
                        _buildMetricItem('$_masteredWords từ', 'Từ vựng thuộc', Icons.auto_stories_outlined),
                        _buildMetricItem('$_streakDays ngày', 'Chuỗi Streak', Icons.local_fire_department_outlined),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Weekly Study Activity Bar Chart
              const Text(
                '✦ Hoạt động 7 ngày gần nhất',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Column(
                  children: [
                    if (!hasActivity) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24.0),
                        child: Column(
                          children: [
                            Icon(Icons.query_builder_rounded, size: 40, color: AppColors.textTertiary.withOpacity(0.6)),
                            const SizedBox(height: 8),
                            const Text(
                              'Chưa có hoạt động học tập nào trong tuần này',
                              style: TextStyle(fontSize: 13, color: AppColors.textSecondary, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Hãy làm bài tập hoặc chơi mini-game để ghi nhận thời gian học!',
                              style: TextStyle(fontSize: 11.5, color: AppColors.textTertiary),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _buildBarCol('T2', _dailyMinutes['T2'] ?? 0, false),
                          _buildBarCol('T3', _dailyMinutes['T3'] ?? 0, false),
                          _buildBarCol('T4', _dailyMinutes['T4'] ?? 0, false),
                          _buildBarCol('T5', _dailyMinutes['T5'] ?? 0, false),
                          _buildBarCol('T6', _dailyMinutes['T6'] ?? 0, false),
                          _buildBarCol('T7', _dailyMinutes['T7'] ?? 0, false),
                          _buildBarCol('CN', _dailyMinutes['CN'] ?? 0, true),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(color: AppColors.borderLight),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Mục tiêu mỗi ngày: 30 phút', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          Text('Đạt $_weeklyMinutes phút tuần này', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // SRS Retention Distribution
              const Text(
                '✦ Phân bố Sổ từ SRS',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: totalWords == 0
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20.0),
                        child: Center(
                          child: Text(
                            'Chưa có từ vựng nào trong sổ từ cá nhân.\nHãy bắt đầu thêm từ mới từ bài đọc hoặc bộ từ tuyển chọn!',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          _buildProgressRow(
                            'Đã thuộc (Mastered)',
                            totalWords > 0 ? (_masteredWords / totalWords) : 0.0,
                            '$_masteredWords từ',
                            AppColors.freezeBlue,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            'Đang ôn lại (Reviewing)',
                            totalWords > 0 ? (_reviewingWords / totalWords) : 0.0,
                            '$_reviewingWords từ',
                            AppColors.success,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            'Đang học (Learning)',
                            totalWords > 0 ? (_learningWords / totalWords) : 0.0,
                            '$_learningWords từ',
                            AppColors.warning,
                          ),
                          const SizedBox(height: 14),
                          _buildProgressRow(
                            'Từ mới (New)',
                            totalWords > 0 ? (_newWords / totalWords) : 0.0,
                            '$_newWords từ',
                            AppColors.error,
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 24),

              // Target Band Progress
              Text(
                '✦ Tiến độ mục tiêu IELTS Band ${_targetBand.toStringAsFixed(1)}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Column(
                  children: [
                    _buildSkillRow('Reading', _currentBand != null ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand.toStringAsFixed(1)}' : 'Chưa có kết quả test', _currentBand != null ? (_currentBand! / _targetBand).clamp(0.0, 1.0) : 0.0),
                    const SizedBox(height: 12),
                    _buildSkillRow('Listening', _currentBand != null ? 'Band ${_currentBand!.toStringAsFixed(1)} / ${_targetBand.toStringAsFixed(1)}' : 'Chưa có kết quả test', _currentBand != null ? (_currentBand! / _targetBand).clamp(0.0, 1.0) : 0.0),
                    const SizedBox(height: 12),
                    _buildSkillRow('Writing', 'Chưa có kết quả test', 0.0),
                    const SizedBox(height: 12),
                    _buildSkillRow('Speaking', 'Chưa có kết quả test', 0.0),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Personalized 4-Pillar Competence & Weak Words Vault
              Text(
                '✦ Bản đồ Năng lực Cá nhân (${LearnerProfileService.instance.current.cefrLevel.name.toUpperCase()})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildProgressRow(
                      'Từ vựng phản xạ (Speed Vocab)',
                      _skillStats.vocabAccuracy,
                      _skillStats.vocabTotal > 0 ? '${(_skillStats.vocabAccuracy * 100).round()}%' : 'Chưa chơi',
                      AppColors.primary,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      'Cụm từ học thuật (Collocation)',
                      _skillStats.collocationAccuracy,
                      _skillStats.collocationTotal > 0 ? '${(_skillStats.collocationAccuracy * 100).round()}%' : 'Chưa chơi',
                      AppColors.success,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      'Ngữ pháp (Grammar Detective)',
                      _skillStats.grammarAccuracy,
                      _skillStats.grammarTotal > 0 ? '${(_skillStats.grammarAccuracy * 100).round()}%' : 'Chưa chơi',
                      AppColors.gold,
                    ),
                    const SizedBox(height: 12),
                    _buildProgressRow(
                      'Truyện Song Ngữ đã hoàn thành',
                      _totalStoriesCount > 0 ? (_completedStoriesCount / _totalStoriesCount).clamp(0.0, 1.0) : 0.0,
                      '$_completedStoriesCount/$_totalStoriesCount truyện',
                      AppColors.freezeBlue,
                    ),
                    if (_weakWords.isNotEmpty) ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Divider(color: AppColors.borderLight),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Từ hay nhầm cần ôn lại:',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
                              ).then((_) => _loadAnalytics());
                            },
                            child: const Text('Ôn ngay →'),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _weakWords.map((w) {
                          return Chip(
                            backgroundColor: AppColors.orangePillBg,
                            side: BorderSide(color: AppColors.orangePillText.withOpacity(0.3)),
                            label: Text(
                              '${w.word} (${w.mistakeCount}x)',
                              style: const TextStyle(fontSize: 11.5, color: AppColors.orangePillText, fontWeight: FontWeight.w600),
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

  Widget _buildMetricItem(String val, String label, IconData icon) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.primary, size: 20),
          const SizedBox(height: 8),
          Text(
            val,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildBarCol(String day, int minutes, bool isToday) {
    final double height = minutes > 0 ? (minutes / 50.0 * 100.0).clamp(16.0, 100.0) : 6.0;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(
          '$minutes\'',
          style: TextStyle(
            fontSize: 10,
            color: isToday ? AppColors.primary : AppColors.textTertiary,
            fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 22,
          height: height,
          decoration: BoxDecoration(
            color: minutes > 0 ? (isToday ? AppColors.primary : const Color(0xFFF2D5DD)) : const Color(0xFFE5E7EB),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          day,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isToday ? FontWeight.bold : FontWeight.w500,
            color: isToday ? AppColors.primary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRow(String label, double percent, String count, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
            Text(count, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percent,
            minHeight: 7,
            backgroundColor: const Color(0xFFF3E8EC),
            valueColor: AlwaysStoppedAnimation(color),
          ),
        ),
      ],
    );
  }

  Widget _buildSkillRow(String skill, String band, double progress) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(skill, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
            Text(band, style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w600)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor: const Color(0xFFF3E8EC),
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
          ),
        ),
      ],
    );
  }
}
