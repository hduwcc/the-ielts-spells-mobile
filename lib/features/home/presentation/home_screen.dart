import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/app_navigation.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/network/api_client.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../analytics/presentation/analytics_screen.dart';
import '../../bilingual_stories/presentation/story_library_screen.dart';
import '../../dictionary/presentation/widgets/top_dictionary_search_bar.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../friends/services/challenge_invite_watcher.dart';
import '../../habit_streak/models/streak_model.dart';
import '../../habit_streak/presentation/streak_calendar_modal.dart';
import '../../leaderboard/presentation/leaderboard_screen.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/collocation_hunter_screen.dart';
import '../../mini_games/presentation/game_hub_screen.dart';
import '../../mini_games/presentation/grammar_detective_screen.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/smart_review_screen.dart';
import '../../mini_games/presentation/speed_vocab_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/mascot_onboarding_screen.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../../profile/presentation/profile_screen.dart';
import '../../quick_speaking/presentation/quick_speaking_screen.dart';
import '../../vocab_srs/presentation/srs_deck_screen.dart';
import '../../gamification/presentation/spells_shop_screen.dart';
import '../../gamification/services/economy_service.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../notifications/services/notification_center_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTabIndex = 0;
  final Set<int> _visitedTabs = {0};

  StreakModel? _streak;
  String? _enrolledCourseCode;
  int _unreadNotifications = 0;
  bool _isLoading = true;
  int _weakWordsCount = 0;

  @override
  void initState() {
    super.initState();
    AppNavigation.homeTabRequest.addListener(_handleTabRequest);
    _initAppAndLoadData();
  }

  @override
  void dispose() {
    ChallengeInviteWatcher.instance.stop();
    AppNavigation.homeTabRequest.removeListener(_handleTabRequest);
    super.dispose();
  }

  void _handleTabRequest() {
    final requested = AppNavigation.homeTabRequest.value;
    if (requested == null || !mounted) return;
    AppNavigation.homeTabRequest.value = null;
    setState(() {
      _visitedTabs.add(requested);
      _currentTabIndex = requested;
    });
    if (requested == 0) {
      unawaited(_loadDashboardData());
    }
  }

  Future<void> _initAppAndLoadData() async {
    setState(() => _isLoading = true);
    await AuthService.init();
    if (AuthService.isAuthenticated) {
      ChallengeInviteWatcher.instance.start();
    }
    await LearnerProfileService.instance.loadProfile();
    await EconomyService.instance.loadWallet();
    await _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    await EconomyService.instance.loadWallet();
    final wallet = EconomyService.instance.current;
    final data = await ApiClient.getDashboard();
    final parsedStreak = data['streak'] != null
        ? StreakModel.fromJson(data['streak'] as Map<String, dynamic>)
        : null;
    final streak = parsedStreak?.copyWith(
      currentStreak: wallet.streakDays > parsedStreak.currentStreak
          ? wallet.streakDays
          : parsedStreak.currentStreak,
      longestStreak: wallet.longestStreak > parsedStreak.longestStreak
          ? wallet.longestStreak
          : parsedStreak.longestStreak,
      freezeShields: wallet.freezeShields,
      maxFreezeShields: wallet.maxFreezeShields,
    );
    final weakWords = await LearningMemoryService.instance.getActiveWeakWords(limit: 50);
    final unreadCount = await NotificationCenterService.instance.refreshUnreadCount();

    if (mounted) {
      setState(() {
        _streak = streak;
        _enrolledCourseCode = data['enrolledCourseCode']; // null nếu học viên chưa vào lớp
        _weakWordsCount = weakWords.length;
        _unreadNotifications = unreadCount;
        _isLoading = false;
      });
    }
  }

  void _openStreakDetail() {
    if (_streak == null) return;
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StreakCalendarModal(
        streak: _streak!,
        onStreakUpdated: _loadDashboardData,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          _buildHomeFeedTab(),
          _visitedTabs.contains(1) ? const StoryLibraryScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(2) ? const AiMentorScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(3) ? const AnalyticsScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(4) ? const ProfileScreen() : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHomeFeedTab() {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _loadDashboardData,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          children: [
            // 1. App Header: Logo + Title + Quests Pill + Notifications + Streak Pill
            _buildTopAppBar(),
            const SizedBox(height: 12),

            // 1b. Thanh tìm kiếm tra từ & dịch nhanh ngay đầu trang
            const TopDictionarySearchBar(),
            const SizedBox(height: 16),

            // 2. Unified Card: Kế hoạch hôm nay cùng Linh vật
            _buildDailyRoutineCard(),
            const SizedBox(height: 12),

            // 2b. Thanh truy cập nhanh: Cửa hàng, Bạn bè, Xếp hạng
            _buildQuickUtilityRow(),
            const SizedBox(height: 18),

            // 3. Quick Play Mini-Games Section: Cho phép học viên chơi game ngay khi vào app!
            _buildQuickPlayGamesSection(),
            const SizedBox(height: 20),

            // 4. Section Heading: "✦ Không gian học tập & Ôn luyện"
            const Row(
              children: [
                Text(
                  '✦',
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Không gian học tập & Ôn luyện',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 5. Feature Cards (3-column row on wide screens, vertical stack on mobile)
            LayoutBuilder(
              builder: (context, constraints) {
                final srsCard = _buildActionFeatureCard(
                  iconWidget: const Icon(Icons.style_rounded, color: AppColors.primary, size: 26),
                  iconBgColor: const Color(0xFFFFE8EE),
                  pillText: '5 – 10 Phút',
                  pillBgColor: const Color(0xFFEFF6FF),
                  pillTextColor: const Color(0xFF2563EB),
                  title: 'Sổ từ vựng cá nhân',
                  subtitle: 'Ôn luyện từ vựng theo chu kỳ lặp lại ngắt quãng giúp ghi nhớ sâu và bền vững.',
                  onTap: () {
                    HapticService.selection();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SrsDeckScreen()),
                    ).then((_) => _loadDashboardData());
                  },
                );

                final storyCard = _buildActionFeatureCard(
                  iconWidget: const Icon(Icons.menu_book_rounded, color: Color(0xFF047857), size: 26),
                  iconBgColor: const Color(0xFFD1FAE5),
                  pillText: 'A1 – C2 • Song ngữ',
                  pillBgColor: const Color(0xFFECFDF5),
                  pillTextColor: const Color(0xFF047857),
                  title: 'Đọc truyện Song ngữ (Anh - Việt)',
                  subtitle: 'Luyện đọc truyện ngắn theo trình độ CEFR, chạm từng từ để tra nghĩa và lưu ôn tập.',
                  onTap: () {
                    HapticService.selection();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StoryLibraryScreen()),
                    ).then((_) => _loadDashboardData());
                  },
                );

                final speakingCard = _buildActionFeatureCard(
                  iconWidget: const Icon(Icons.mic_rounded, color: AppColors.primary, size: 26),
                  iconBgColor: const Color(0xFFFFE8EE),
                  pillText: 'Phản xạ nói',
                  pillBgColor: const Color(0xFFFDF2F8),
                  pillTextColor: const Color(0xFFDB2777),
                  title: 'Luyện Nói Phản Xạ',
                  subtitle: 'Thực hành nói tiếng Anh theo chủ đề, nhận góp ý phát âm và cách diễn đạt tự nhiên.',
                  onTap: () {
                    HapticService.selection();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const QuickSpeakingScreen()),
                    ).then((_) => _loadDashboardData());
                  },
                );

                if (constraints.maxWidth >= 720) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: storyCard),
                        const SizedBox(width: 12),
                        Expanded(child: srsCard),
                        const SizedBox(width: 12),
                        Expanded(child: speakingCard),
                      ],
                    ),
                  );
                }

                return Column(
                  children: [
                    storyCard,
                    const SizedBox(height: 14),
                    srsCard,
                    const SizedBox(height: 14),
                    speakingCard,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // 7. Feature Card 3: Bảng xếp hạng Lớp IELTS (Chỉ hiển thị khi học viên THẬT SỰ CÓ LỚP HỌC)
            if (_enrolledCourseCode != null && _enrolledCourseCode!.isNotEmpty) ...[
              _buildLeaderboardGoldCard(),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 6),

            // 8. Bottom Mountain Decoration Artwork
            Center(
              child: Opacity(
                opacity: 0.35,
                child: Image.asset(
                  'assets/images/achievement-mountain-design.png',
                  height: 60,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // --- Top App Bar matching Screenshot ---
  Widget _buildTopAppBar() {
    final wallet = EconomyService.instance.current;
    final backendStreak = _streak?.currentStreak ?? 0;
    final streakDays = wallet.streakDays > backendStreak ? wallet.streakDays : backendStreak;

    return Row(
      children: [
        // Official Web Logo Circular Avatar
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFF7CCD6), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.08),
                blurRadius: 8,
              ),
            ],
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/images/logo.jpg',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Center(
                child: Text(
                  'S',
                  style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Title and Learning workspace subtitle + compact CEFR / Test 90s pill
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'The IELTS Spells',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              GestureDetector(
                onTap: () {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const MascotOnboardingScreen(isMandatory: false),
                    ),
                  ).then((_) => _loadDashboardData());
                },
                child: ValueListenableBuilder<LearnerProfile>(
                  valueListenable: LearnerProfileService.instance.profileNotifier,
                  builder: (_, profile, __) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          profile.onboardingCompleted
                              ? 'Trình độ ${profile.cefrLevel.code} • Đổi lộ trình'
                              : 'Chưa test đầu vào • Test 90s',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(Icons.chevron_right_rounded, size: 15, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Gems Wallet Pill (Tap to see how to earn Diamonds)
        ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (_, wallet, __) => Tooltip(
            message: 'Xem cách kiếm Kim cương',
            child: GestureDetector(
              onTap: () {
                HapticService.selection();
                _showHowToEarnGemsSheet(wallet.gems);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFF93C5FD), width: 1.2),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.diamond_rounded, size: 15, color: Color(0xFF2563EB)),
                    const SizedBox(width: 4),
                    Text(
                      '${wallet.gems}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),

        // Notification Bell Icon (Live unread badge + full Notification Center)
        ValueListenableBuilder<int>(
          valueListenable: NotificationCenterService.instance.unreadCountNotifier,
          builder: (_, unread, __) {
            final badgeCount = unread > _unreadNotifications ? unread : _unreadNotifications;
            return GestureDetector(
              onTap: () {
                HapticService.selection();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                ).then((_) => _loadDashboardData());
              },
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFFDEFF2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      color: Color(0xFF2B1F24),
                      size: 20,
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        top: 5,
                        right: 5,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE03E5D),
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              badgeCount > 9 ? '9+' : '$badgeCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 6),

        // Streak Flame Pill Badge
        GestureDetector(
          onTap: _openStreakDetail,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF45B69), Color(0xFFFCA385)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFF45B69).withOpacity(0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🔥', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 3),
                Text(
                  '$streakDays',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- Quick Play Mini-Games Section (Chơi ngay khi vào app) ---
  Widget _buildQuickPlayGamesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Row(
                children: [
                  Text('🎮', style: TextStyle(fontSize: 18)),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Đấu trường Mini-Games',
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                HapticService.selection();
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const GameHubScreen()),
                ).then((_) => _loadDashboardData());
              },
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Xem tất cả',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 4 Quick Game Cards (Horizontal Carousel)
        SizedBox(
          height: 145,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              // 1. 1v1 PvP Arena
              _buildQuickGameCard(
                title: 'Đấu Trường 1v1',
                badgeText: '⚔️ THỜI GIAN THỰC',
                subtitle: 'So tài 45s cùng bạn học',
                actionText: 'Vào đấu ⚡',
                gradient: const [Color(0xFF2B0E1B), Color(0xFFC84062)],
                icon: Icons.flash_on,
                onTap: () {
                  HapticService.heavy();
                  final cefr = LearnerProfileService.instance.current.cefrLevel;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PvpArenaScreen(difficulty: cefr.toGameDifficulty()),
                    ),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 1b. Smart Review (Weak Words Vault)
              _buildQuickGameCard(
                title: 'Ôn Từ Yếu',
                badgeText: _weakWordsCount > 0 ? '🎯 $_weakWordsCount TỪ CẦN NHỚ' : '🎯 CÁ NHÂN HÓA',
                subtitle: 'Luyện đúng từ bạn hay sai',
                actionText: 'Ôn ngay ▶',
                gradient: const [Color(0xFF7C2D12), Color(0xFFEA580C)],
                icon: Icons.psychology_alt_rounded,
                onTap: () {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SmartReviewScreen()),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 2. Speed Vocab
              _buildQuickGameCard(
                title: 'Speed Vocab',
                badgeText: '⏱ 15S/TỪ • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Chọn nhanh nghĩa từ vựng',
                actionText: 'Chơi ngay ▶',
                gradient: const [Color(0xFF78350F), Color(0xFFD97706)],
                icon: Icons.bolt_rounded,
                onTap: () {
                  HapticService.selection();
                  final cefr = LearnerProfileService.instance.current.cefrLevel;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SpeedVocabScreen(
                        difficulty: cefr.toGameDifficulty(),
                        cefrLevel: cefr,
                      ),
                    ),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 3. Collocation Hunter
              _buildQuickGameCard(
                title: 'Collocation',
                badgeText: '🎯 30S • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Ghép cụm từ học thuật',
                actionText: 'Chơi ngay ▶',
                gradient: const [Color(0xFF064E3B), Color(0xFF0D9488)],
                icon: Icons.link_rounded,
                onTap: () {
                  HapticService.selection();
                  final cefr = LearnerProfileService.instance.current.cefrLevel;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CollocationHunterScreen(
                        difficulty: cefr.toGameDifficulty(),
                        cefrLevel: cefr,
                      ),
                    ),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 4. Grammar Detective
              _buildQuickGameCard(
                title: 'Grammar Detective',
                badgeText: '🔍 SĂN LỖI • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Vạch trần bẫy ngữ pháp',
                actionText: 'Chơi ngay ▶',
                gradient: const [Color(0xFF1E1B4B), Color(0xFF4F46E5)],
                icon: Icons.search_rounded,
                onTap: () {
                  HapticService.selection();
                  final cefr = LearnerProfileService.instance.current.cefrLevel;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GrammarDetectiveScreen(
                        difficulty: cefr.toGameDifficulty(),
                        cefrLevel: cefr,
                      ),
                    ),
                  ).then((_) => _loadDashboardData());
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildQuickGameCard({
    required String title,
    required String badgeText,
    required String subtitle,
    required String actionText,
    required List<Color> gradient,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: gradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: gradient.last.withOpacity(0.32),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(icon, color: Colors.white.withOpacity(0.85), size: 18),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.white.withOpacity(0.85),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                actionText,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: gradient.first,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyRoutineCard() {
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            return ValueListenableBuilder<int>(
              valueListenable: DailyRoutineService.instance.revisionNotifier,
              builder: (context, _, __) {
                return FutureBuilder<List<DailyRoutineStep>>(
                  future: DailyRoutineService.instance.getTodayRoutine(
                    profile,
                    weakWordsCount: _weakWordsCount,
                  ),
                  builder: (context, snapshot) {
                    final steps = snapshot.data ?? const <DailyRoutineStep>[];
                    final doneCount = steps.where((s) => s.completed).length;
                    final totalSteps = steps.isEmpty ? 3 : steps.length;
                    final allDone = steps.isNotEmpty && doneCount == steps.length;
                    final chestClaimed = wallet.claimedRoutineKeysToday.contains('CHEST');
                    final progress = (doneCount / totalSteps).clamp(0.0, 1.0);

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            profile.mascotKind.subtleBg,
                            Colors.white,
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: mentor.accentColor.withOpacity(0.32),
                          width: 1.3,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: mentor.accentColor.withOpacity(0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 62,
                                height: 62,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: mentor.accentColor.withOpacity(0.22)),
                                ),
                                child: Center(
                                  child: SpellieMascotWidget(
                                    kind: profile.mascotKind,
                                    pose: allDone ? MascotPose.celebration : MascotPose.encouraging,
                                    size: 56,
                                    animateFloat: false,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Lộ trình hôm nay • ${mentor.name}',
                                            style: const TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w900,
                                              color: AppColors.textPrimary,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: mentor.accentColor.withOpacity(0.14),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '${mentor.accentLabel} • $doneCount/$totalSteps',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.bold,
                                              color: mentor.accentColor,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      allDone
                                          ? 'Tuyệt vời! Bạn đã xong toàn bộ mục tiêu hôm nay.'
                                          : '${profile.goal.shortLabel} • Trình độ ${profile.cefrLevel.code}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 7,
                                        backgroundColor: mentor.accentColor.withOpacity(0.14),
                                        valueColor: AlwaysStoppedAnimation(mentor.accentColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (steps.isNotEmpty) ...[
                            const SizedBox(height: 14),
                            ...steps.map((step) {
                              return InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _openRoutineStep(step, profile),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  decoration: BoxDecoration(
                                    color: step.completed ? const Color(0xFFECFDF5) : Colors.white,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: step.completed
                                          ? const Color(0xFFA7F3D0)
                                          : AppColors.borderCard,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        step.completed
                                            ? Icons.check_circle_rounded
                                            : Icons.radio_button_unchecked_rounded,
                                        color: step.completed
                                            ? const Color(0xFF059669)
                                            : mentor.accentColor,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              step.title,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: step.completed
                                                    ? const Color(0xFF065F46)
                                                    : AppColors.textPrimary,
                                                decoration: step.completed
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                            ),
                                            Text(
                                              step.subtitle,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: step.completed
                                              ? const Color(0xFFD1FAE5)
                                              : mentor.accentColor.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          step.completed ? 'Đã xong' : '+10 Kim cương',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: step.completed
                                                ? const Color(0xFF047857)
                                                : mentor.accentColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                          if (allDone) ...[
                            const SizedBox(height: 6),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: chestClaimed
                                      ? const Color(0xFFD1FAE5)
                                      : const Color(0xFFF59E0B),
                                  foregroundColor: chestClaimed
                                      ? const Color(0xFF065F46)
                                      : Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                onPressed: chestClaimed
                                    ? null
                                    : () async {
                                        final gems = await EconomyService.instance.claimRoutineReward('CHEST');
                                        if (mounted && gems > 0) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Đã mở rương thưởng ngày: +$gems Kim cương!'),
                                              backgroundColor: const Color(0xFF059669),
                                            ),
                                          );
                                        }
                                      },
                                icon: Icon(chestClaimed ? Icons.verified_rounded : Icons.card_giftcard_rounded, size: 18),
                                label: Text(
                                  chestClaimed
                                      ? 'Đã nhận Rương thưởng ngày (+25 Kim cương)'
                                      : 'Mở Rương thưởng ngày (+25 Kim cương)',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildQuickUtilityRow() {
    return Row(
      children: [
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.storefront_rounded,
            color: const Color(0xFF2563EB),
            bgColor: const Color(0xFFEFF6FF),
            label: 'Cửa hàng',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.group_rounded,
            color: const Color(0xFF059669),
            bgColor: const Color(0xFFECFDF5),
            label: 'Bạn bè',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FriendsScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.leaderboard_rounded,
            color: const Color(0xFFD97706),
            bgColor: const Color(0xFFFFFBEB),
            label: 'Xếp hạng',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LeaderboardScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
      ],
    );
  }

  Widget _buildUtilityShortcut({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        HapticService.selection();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderCard),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openRoutineStep(DailyRoutineStep step, LearnerProfile profile) {
    HapticService.selection();
    switch (step.stepKey) {
      case 'GAME':
        final cefr = profile.cefrLevel;
        final Widget screen;
        if (_weakWordsCount >= 4) {
          screen = const SmartReviewScreen();
        } else {
          switch (profile.preferredGame.toUpperCase()) {
            case 'COLLOCATION':
              screen = CollocationHunterScreen(
                difficulty: cefr.toGameDifficulty(),
                cefrLevel: cefr,
              );
              break;
            case 'GRAMMAR':
              screen = GrammarDetectiveScreen(
                difficulty: cefr.toGameDifficulty(),
                cefrLevel: cefr,
              );
              break;
            case 'PVP':
              screen = PvpArenaScreen(difficulty: cefr.toGameDifficulty());
              break;
            case 'SPEED_VOCAB':
            default:
              screen = SpeedVocabScreen(
                difficulty: cefr.toGameDifficulty(),
                cefrLevel: cefr,
              );
              break;
          }
        }
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen))
            .then((_) => _loadDashboardData());
        break;
      case 'STORY':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const StoryLibraryScreen()),
        ).then((_) => _loadDashboardData());
        break;
      case 'SPEAK':
      default:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const QuickSpeakingScreen()),
        ).then((_) => _loadDashboardData());
        break;
    }
  }

  // --- Feature Card Item matching screenshot ---
  Widget _buildActionFeatureCard({
    required Widget iconWidget,
    required Color iconBgColor,
    required String pillText,
    required Color pillBgColor,
    required Color pillTextColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFF1E6E8), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Left Icon Box
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(child: iconWidget),
            ),
            const SizedBox(width: 14),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Pill Tag
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: pillBgColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      pillText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: pillTextColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Title
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),

                  // Subtitle
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7D6E74),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),

            // Right Chevron
            const Padding(
              padding: EdgeInsets.only(top: 14.0),
              child: Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: Color(0xFF9D8C92),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Leaderboard Gold Card matching screenshot ---
  Widget _buildLeaderboardGoldCard() {
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LeaderboardScreen()),
        ).then((_) => _loadDashboardData());
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFFFF8E7), Color(0xFFFFEBD0)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFDE4C3), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFD97706).withOpacity(0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Left Trophy Icon
            const Text(
              '🏆',
              style: TextStyle(fontSize: 34),
            ),
            const SizedBox(width: 12),

            // Center Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bảng xếp hạng Lớp $_enrolledCourseCode',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF422006),
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Rèn luyện cùng bạn bè, chinh phục đỉnh cao!',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF78350F),
                    ),
                  ),
                ],
              ),
            ),

            // Mountain Flag Artwork + Pink Chevron Circle
            Row(
              children: [
                Image.asset(
                  'assets/images/achievement-mountain-design.png',
                  height: 38,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8B4C0),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: Color(0xFFC84062),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- Bottom Navigation Bar with Raised Center AI Mentor Button ---
  Widget _buildBottomNav() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppColors.borderCard.withOpacity(0.8), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 14,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _buildNavItem(0, Icons.home_rounded, 'Trang chủ'),
              _buildNavItem(1, Icons.menu_book_rounded, 'Đọc truyện'),
              _buildCenterMentorNavItem(2),
              _buildNavItem(3, Icons.bar_chart_rounded, 'Thống kê'),
              _buildNavItem(4, Icons.person_rounded, 'Cá nhân'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterMentorNavItem(int index) {
    final isSelected = _currentTabIndex == index;
    return Expanded(
      child: ValueListenableBuilder<LearnerProfile>(
        valueListenable: LearnerProfileService.instance.profileNotifier,
        builder: (_, profile, __) {
          final mentor = profile.mentor;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticService.medium();
              setState(() {
                _currentTabIndex = index;
                _visitedTabs.add(index);
              });
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: const Offset(0, -10),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: isSelected
                                ? [mentor.accentColor, AppColors.primary]
                                : [mentor.accentColor.withOpacity(0.9), mentor.accentColor.withOpacity(0.75)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          border: Border.all(
                            color: isSelected ? AppColors.primarySubtle : Colors.white,
                            width: 2.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: mentor.accentColor.withOpacity(0.32),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: SpellieMascotWidget(
                          kind: mentor.mascotKind,
                          pose: isSelected ? MascotPose.greeting : MascotPose.idle,
                          size: 38,
                          animateFloat: false,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -6),
                  child: Text(
                    mentor.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w700,
                      color: isSelected ? mentor.accentColor : AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final isSelected = _currentTabIndex == index;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticService.selection();
          if (index == 0 && _currentTabIndex != 0) {
            _loadDashboardData();
          }
          setState(() {
            _currentTabIndex = index;
            _visitedTabs.add(index);
          });
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon Container (Pill background for active tab)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                icon,
                size: 21,
                color: isSelected ? Colors.white : const Color(0xFF9CA3AF),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? AppColors.primary : const Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 2),
            // Rose active underline bar
            Container(
              width: 24,
              height: 2.5,
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showHowToEarnGemsSheet(int currentGems) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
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
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.diamond_rounded, color: Color(0xFF2563EB), size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Cách kiếm Kim cương',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Hiện có: $currentGems Kim cương',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF2563EB),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _gemEarnRow(
                Icons.route_rounded,
                const Color(0xFF047857),
                'Hoàn thành từng chặng Lộ trình hôm nay',
                '+10 đến +25 Kim cương mỗi ngày',
              ),
              _gemEarnRow(
                Icons.menu_book_rounded,
                const Color(0xFF2563EB),
                'Đọc trọn vẹn Truyện Song ngữ',
                '+15 Kim cương cho mỗi truyện mới',
              ),
              _gemEarnRow(
                Icons.sports_esports_rounded,
                const Color(0xFFD97706),
                'Thi đấu 1v1 hoặc Giao hữu mỗi ngày',
                '+10 Kim cương khi hoàn tất trận đấu',
              ),
              _gemEarnRow(
                Icons.local_fire_department_rounded,
                AppColors.flameOrange,
                'Duy trì Chuỗi ngày học & Nhiệm vụ ngày',
                'Thưởng Kim cương và Khiên giữ chuỗi',
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
                  ).then((_) => _loadDashboardData());
                },
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: const Text(
                  'Dùng Kim cương tại Cửa hàng vật phẩm',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gemEarnRow(IconData icon, Color color, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
