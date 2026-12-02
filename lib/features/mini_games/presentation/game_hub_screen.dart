import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../gamification/presentation/daily_quests_widget.dart';
import '../../ai_mentor/models/ai_mentor_models.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../ai_mentor/presentation/widgets/ai_mentor_floating_button.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../data/mini_games_dataset.dart';
import '../services/pvp_rank_service.dart';
import 'collocation_hunter_screen.dart';
import 'grammar_detective_screen.dart';
import 'pvp_arena_screen.dart';
import 'smart_review_screen.dart';
import 'speed_vocab_screen.dart';

class GameHubScreen extends StatefulWidget {
  const GameHubScreen({super.key});

  @override
  State<GameHubScreen> createState() => _GameHubScreenState();
}

class _GameHubScreenState extends State<GameHubScreen> {
  late CefrLevel _selectedCefr;
  int _todayXp = 0;
  int _rankPoints = 120;
  int _weakWordsCount = 0;
  PvpRankTier _rankTier = PvpRankTier.bronze;

  GameDifficulty get _selectedDifficulty => _selectedCefr.toGameDifficulty();

  @override
  void initState() {
    super.initState();
    _selectedCefr = LearnerProfileService.instance.current.cefrLevel;
    _loadXp();
  }

  Future<void> _loadXp() async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().split('T')[0];
    final savedTodayDate = prefs.getString('activity_today_date') ?? '';
    final activityTodayXp = (savedTodayDate == todayStr) ? (prefs.getInt('activity_today_xp') ?? 0) : 0;
    final legacyTodayXp = prefs.getInt('today_xp') ?? 0;

    final points = await PvpRankService.getRankPoints();
    final weakWords = await LearningMemoryService.instance.getActiveWeakWords(limit: 50);
    if (mounted) {
      setState(() {
        _todayXp = activityTodayXp > legacyTodayXp ? activityTodayXp : legacyTodayXp;
        _rankPoints = points;
        _weakWordsCount = weakWords.length;
        _rankTier = PvpRankTier.fromPoints(points);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      floatingActionButton: const AiMentorFloatingButton(initialMode: MentorMode.pvpWarmup),
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        title: const Text('Đấu trường Mini-Games'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Rèn phản xạ từ vựng & ngữ pháp 3-5 phút mỗi ngày:',
              style: TextStyle(fontSize: 14, color: c.textMuted),
            ),
            const SizedBox(height: 16),

            // CEFR Level Selector Pills (A1 -> C2)
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: CefrLevel.values.map((lvl) {
                  final isSelected = _selectedCefr == lvl;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () {
                        HapticService.selection();
                        setState(() => _selectedCefr = lvl);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? c.primaryAction : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            lvl.shortLabel,
                            style: TextStyle(
                              color: isSelected ? Colors.white : c.textMuted,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Trình độ: ${_selectedCefr.label}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.accentStrong,
                ),
              ),
            ),

            const SizedBox(height: 18),

            // PvP 1v1 Arena Card
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.brandStart, c.brandEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: c.brandEnd.withOpacity(0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.bolt,
                                color: Color(0xFFFBBF24), size: 14),
                            SizedBox(width: 4),
                            Text(
                              'ĐỐI KHÁNG THỜI GIAN THỰC',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Rank Badge Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.25),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Row(
                          children: [
                            Text(_rankTier.badge, style: const TextStyle(fontSize: 12)),
                            const SizedBox(width: 4),
                            Text(
                              '${_rankTier.label} • $_rankPoints RP',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Đấu Trường 1v1 Thách Đấu',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Ghép cặp so tài phản xạ từ vựng 45 giây với bạn cùng lớp. Nhận cúp và bứt phá bảng xếp hạng!',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Button 1: Tìm Đối Thủ (Đấu Rank PvP)
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF9D174D),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    onPressed: () {
                      HapticService.heavy();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PvpArenaScreen(
                            difficulty: _selectedDifficulty,
                            isPracticeBot: false,
                          ),
                        ),
                      ).then((_) => _loadXp());
                    },
                    icon: const Icon(Icons.flash_on_rounded, size: 18),
                    label: const Text(
                      'Tìm Đối Thủ (Đấu Rank PvP)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Button 2: Luyện Tập Với AI Bot (Chỉ +EXP)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(color: Colors.white.withOpacity(0.6), width: 1.2),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      minimumSize: const Size.fromHeight(42),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () {
                      HapticService.medium();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PvpArenaScreen(
                            difficulty: _selectedDifficulty,
                            isPracticeBot: true,
                          ),
                        ),
                      ).then((_) => _loadXp());
                    },
                    icon: const Icon(Icons.sports_martial_arts_rounded, size: 18, color: Colors.white),
                    label: const Text(
                      'Luyện Tập Giao Hữu (Không đổi Rank)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Button 3: Khởi động 60s với Bạn đồng hành trước khi đấu PvP
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(36),
                    ),
                    onPressed: () {
                      HapticService.selection();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AiMentorScreen(initialMode: MentorMode.pvpWarmup),
                        ),
                      ).then((_) => _loadXp());
                    },
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16, color: Color(0xFFFDE68A)),
                    label: const Text(
                      'Khởi động 60s trước khi vào đấu trường',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),

            // Daily Quests Card in Game Hub
            DailyQuestsWidget(
              todayXp: _todayXp,
              onQuestsUpdated: () {
                _loadXp();
              },
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final c = AppColors.of(context);
                final isCompactGrid = constraints.maxWidth < 600;
                final cards = [
                  _GameModeMeta(
                    title: 'Phòng Ôn Từ Hay Nhầm',
                    badge: _weakWordsCount > 0 ? '$_weakWordsCount TỪ CẦN NHỚ' : 'SAI ĐÂU ÔN ĐÓ',
                    badgeColor: c.warning,
                    description:
                        'Tổng hợp các từ làm sai và từ đã lưu khi đọc Truyện Song ngữ.',
                    icon: Icons.psychology_alt_rounded,
                    accentColor: c.warning,
                    onTap: () {
                      HapticService.medium();
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
                      ).then((_) => _loadXp());
                    },
                  ),
                  _GameModeMeta(
                    title: 'Collocation Hunter',
                    badge: '30S • NỐI CỤM TỪ',
                    badgeColor: c.accentStrong,
                    description:
                        'Nối nhanh 2 nửa collocation học thuật. Kích hoạt Fever Mode x3!',
                    icon: Icons.link_rounded,
                    accentColor: c.accentStrong,
                    onTap: () {
                      HapticService.medium();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CollocationHunterScreen(
                            difficulty: _selectedDifficulty,
                            cefrLevel: _selectedCefr,
                          ),
                        ),
                      );
                    },
                  ),
                  _GameModeMeta(
                    title: 'Grammar Detective',
                    badge: '10S/CÂU • SĂN LỖI',
                    badgeColor: c.gold,
                    description:
                        'Chạm thẳng vào lỗi ngữ pháp thường gặp để nhận giải thích chi tiết.',
                    icon: Icons.search_rounded,
                    accentColor: c.gold,
                    onTap: () {
                      HapticService.medium();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => GrammarDetectiveScreen(
                            difficulty: _selectedDifficulty,
                            cefrLevel: _selectedCefr,
                          ),
                        ),
                      );
                    },
                  ),
                  _GameModeMeta(
                    title: 'Speed Vocab',
                    badge: '15S/TỪ • PHẢN XẠ',
                    badgeColor: c.writingAccent,
                    description:
                        'Phản xạ nghĩa tiếng Việt dưới 4.5s để nhận Speed Bonus.',
                    icon: Icons.bolt_rounded,
                    accentColor: c.writingAccent,
                    onTap: () {
                      HapticService.medium();
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => SpeedVocabScreen(
                            difficulty: _selectedDifficulty,
                            cefrLevel: _selectedCefr,
                          ),
                        ),
                      );
                    },
                  ),
                ];

                if (isCompactGrid) {
                  return Column(
                    children: [
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _buildCompactGameTile(context, cards[0])),
                            const SizedBox(width: 12),
                            Expanded(child: _buildCompactGameTile(context, cards[1])),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: _buildCompactGameTile(context, cards[2])),
                            const SizedBox(width: 12),
                            Expanded(child: _buildCompactGameTile(context, cards[3])),
                          ],
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  children: [
                    for (int i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 14),
                      _buildGameCard(
                        context: context,
                        title: cards[i].title,
                        badge: cards[i].badge,
                        badgeColor: cards[i].badgeColor,
                        description: cards[i].description,
                        icon: cards[i].icon,
                        accentColor: cards[i].accentColor,
                        onTap: cards[i].onTap,
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactGameTile(BuildContext context, _GameModeMeta meta) {
    final c = AppColors.of(context);
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: meta.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.borderCard),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: meta.accentColor.withValues(alpha: c.isDark ? 0.20 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(meta.icon, color: meta.accentColor, size: 22),
                  ),
                  Icon(Icons.arrow_outward_rounded, size: 16, color: c.textSoft),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: meta.badgeColor.withValues(alpha: c.isDark ? 0.20 : 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  meta.badge,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: meta.badgeColor,
                    letterSpacing: 0.3,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                meta.title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                meta.description,
                style: TextStyle(
                  fontSize: 12,
                  color: c.textMuted,
                  height: 1.35,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGameCard({
    required BuildContext context,
    required String title,
    required String badge,
    required Color badgeColor,
    required String description,
    required IconData icon,
    required Color accentColor,
    required VoidCallback onTap,
  }) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.borderCard, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isDark ? 0.2 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: c.isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: accentColor, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: c.isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: badgeColor,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios_rounded, size: 16, color: c.textSoft),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description,
              style: TextStyle(
                fontSize: 13,
                color: c.textMuted,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GameModeMeta {
  final String title;
  final String badge;
  final Color badgeColor;
  final String description;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  const _GameModeMeta({
    required this.title,
    required this.badge,
    required this.badgeColor,
    required this.description,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });
}
