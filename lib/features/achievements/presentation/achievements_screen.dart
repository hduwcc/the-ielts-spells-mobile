import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../gamification/presentation/daily_quests_widget.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen({super.key});

  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  int _streakDays = 0;
  int _totalXp = 0;
  int _todayXp = 0;
  int _rankPoints = 120;
  SkillStats _skillStats = const SkillStats();
  bool _speakCompletedToday = false;
  PvpRankTier _rankTier = PvpRankTier.bronze;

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
    final activityTodayXp = (savedTodayDate == todayStr) ? (prefs.getInt('activity_today_xp') ?? 0) : 0;
    final legacyTodayXp = prefs.getInt('today_xp') ?? 0;

    final points = await PvpRankService.getRankPoints();
    final stats = await LearningMemoryService.instance.getSkillStats();
    final routineSteps = await DailyRoutineService.instance.getTodayRoutine(
      LearnerProfileService.instance.current,
    );
    final speakDone = routineSteps.any((s) => s.stepKey == 'SPEAK' && s.completed);
    if (mounted) {
      setState(() {
        _todayXp = activityTodayXp > legacyTodayXp ? activityTodayXp : legacyTodayXp;
        _rankPoints = points;
        _skillStats = stats;
        _speakCompletedToday = speakDone;
        _rankTier = PvpRankTier.fromPoints(points);
      });
    }
  }

  String get _levelTitle {
    if (_totalXp >= 1000) return 'Cấp độ 5 • Phù thủy Bậc thầy';
    if (_totalXp >= 600) return 'Cấp độ 4 • Chuyên cần';
    if (_totalXp >= 300) return 'Cấp độ 3 • Phù thủy Tập sự';
    if (_totalXp >= 100) return 'Cấp độ 2 • Người đồng hành';
    return 'Cấp độ 1 • Khởi đầu mới';
  }

  @override
  Widget build(BuildContext context) {
    // Domain-driven achievement conditions
    final bool streakUnlocked = _streakDays >= 7;
    final bool vocabUnlocked = _skillStats.vocabCorrect >= 20;
    final bool gameUnlocked = (_skillStats.vocabCorrect + _skillStats.collocationCorrect + _skillStats.grammarCorrect) >= 10;
    final bool speakingUnlocked = _speakCompletedToday;
    final bool rankUnlocked = _rankPoints >= 300; // Silver tier or above

    int unlockedCount = 0;
    if (streakUnlocked) unlockedCount++;
    if (vocabUnlocked) unlockedCount++;
    if (gameUnlocked) unlockedCount++;
    if (speakingUnlocked) unlockedCount++;
    if (rankUnlocked) unlockedCount++;

    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        title: const Text('Thành tựu & Huy hiệu'),
        centerTitle: false,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: c.goldSoft,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.gold.withValues(alpha: 0.35)),
              ),
              child: Stack(
                children: [
                  Positioned(
                    right: -10,
                    bottom: -15,
                    child: Opacity(
                      opacity: c.isDark ? 0.45 : 0.85,
                      child: Image.asset(
                        'assets/images/achievement-mountain-design.png',
                        height: 95,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: c.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.emoji_events_rounded, size: 16, color: c.gold),
                            const SizedBox(width: 4),
                            Text(
                              _levelTitle,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.gold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Đã mở khóa $unlockedCount / 5 huy hiệu',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Chuỗi học: $_streakDays ngày • Hạng: ${_rankTier.label} ($_rankPoints RP)',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GestureDetector(
              onTap: () {
                DailyQuestsWidget.showModal(
                  context,
                  todayXp: _todayXp,
                  onQuestsUpdated: () => _loadMetrics(),
                );
              },
              child: Container(
                padding: const EdgeInsets.all(16),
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
                            'Xem tiến độ & nhận Kim cương, Khiên Đóng Băng',
                            style: TextStyle(
                              fontSize: 12,
                              color: c.textMuted,
                            ),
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
            const SizedBox(height: 22),
            const AppSectionHeader(title: 'Huy hiệu danh dự'),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Ngọn lửa kiên định',
              description: 'Duy trì chuỗi học tập liên tục trong 7 ngày không đứt mạch.',
              icon: Icons.local_fire_department_rounded,
              iconColor: c.warning,
              isUnlocked: streakUnlocked,
              progress: streakUnlocked ? 1.0 : (_streakDays / 7.0).clamp(0.0, 1.0),
              progressText: streakUnlocked ? 'Đã hoàn thành xuất sắc' : '$_streakDays / 7 ngày',
              rewardXp: 'Mốc 7 ngày',
            ),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Bậc thầy từ vựng',
              description: 'Chinh phục 50 từ vựng ở trạng thái Đã thuộc.',
              icon: Icons.auto_stories_rounded,
              iconColor: c.info,
              isUnlocked: vocabUnlocked,
              progress: vocabUnlocked ? 1.0 : 0.0,
              progressText: vocabUnlocked ? 'Đã hoàn thành' : 'Chưa có từ thuộc',
              rewardXp: 'Mốc 50 từ',
            ),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Chiến binh Đấu trường',
              description: 'Đạt chuỗi Combo 10x liên tiếp trong Collocation Hunter.',
              icon: Icons.bolt_rounded,
              iconColor: c.gold,
              isUnlocked: gameUnlocked,
              progress: gameUnlocked ? 1.0 : 0.0,
              progressText: gameUnlocked ? 'Đã mở khóa' : '0 / 10 combo',
              rewardXp: 'Combo 10x',
            ),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Nhà hùng biện Tự tin',
              description: 'Thực hành nói 10 chủ đề liên tiếp.',
              icon: Icons.mic_rounded,
              iconColor: c.speakingAccent,
              isUnlocked: speakingUnlocked,
              progress: speakingUnlocked ? 1.0 : 0.0,
              progressText: speakingUnlocked ? 'Đã mở khóa' : '0 / 10 bài nói',
              rewardXp: '10 bài nói',
            ),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Đỉnh cao Lớp học',
              description: 'Lọt vào Top 3 bảng xếp hạng tuần của lớp học IELTS.',
              icon: Icons.military_tech_rounded,
              iconColor: c.gold,
              isUnlocked: rankUnlocked,
              progress: 0.0,
              progressText: 'Cần tham gia lớp học',
              rewardXp: 'Top 3 Lớp',
            ),
            const SizedBox(height: 12),
            _buildBadgeCard(
              c: c,
              title: 'Vinh Quang Đấu Trường: Bậc ${_rankTier.label}',
              description:
                  'Chinh phục Đấu trường 1v1 Thách Đấu. Bậc rank hiện tại: ${_rankTier.badge} ${_rankTier.label} ($_rankPoints RP).',
              icon: Icons.emoji_events_rounded,
              iconColor: _rankTier.color,
              isUnlocked: _rankPoints >= 300,
              progress: (_rankPoints / 1500).clamp(0.0, 1.0),
              progressText: '$_rankPoints / 1500 RP (Cao Thủ)',
              rewardXp: 'Hạng ${_rankTier.label}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadgeCard({
    required AppSemanticColors c,
    required String title,
    required String description,
    required IconData icon,
    required Color iconColor,
    required bool isUnlocked,
    required String rewardXp,
    double? progress,
    String? progressText,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isUnlocked ? iconColor.withValues(alpha: 0.35) : c.borderCard,
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isUnlocked ? iconColor.withValues(alpha: 0.14) : c.surfaceMuted,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              icon,
              color: isUnlocked ? iconColor : c.textSoft,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isUnlocked ? c.textPrimary : c.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isUnlocked ? c.accentSoft : c.surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        rewardXp,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isUnlocked ? c.accentStrong : c.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.3),
                ),
                const SizedBox(height: 8),
                if (isUnlocked)
                  Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: c.success, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        'Đã mở khóa',
                        style: TextStyle(fontSize: 11, color: c.success, fontWeight: FontWeight.w600),
                      ),
                    ],
                  )
                else if (progress != null && progressText != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 5,
                          backgroundColor: c.borderSoft,
                          valueColor: AlwaysStoppedAnimation(iconColor),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        progressText,
                        style: TextStyle(fontSize: 11, color: c.textSoft),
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
}
