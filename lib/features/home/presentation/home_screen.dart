import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/app_navigation.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_picker_sheet.dart';
import '../../../core/theme/theme_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/progress_sync_service.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../analytics/presentation/analytics_screen.dart';
import '../../bilingual_stories/presentation/story_library_screen.dart';
import '../../dictionary/presentation/dictionary_screen.dart';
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
  Future<void>? _dashboardLoad;
  bool _isRefreshing = false;
  String? _loadError;
  int _weakWordsCount = 0;
  Future<List<DailyRoutineStep>>? _routineFuture;

  @override
  void initState() {
    super.initState();
    AppNavigation.homeTabRequest.addListener(_handleTabRequest);
    DailyRoutineService.instance.revisionNotifier
        .addListener(_refreshRoutineFuture);
    LearnerProfileService.instance.profileNotifier
        .addListener(_refreshRoutineFuture);
    _initAppAndLoadData();
  }

  @override
  void dispose() {
    ChallengeInviteWatcher.instance.stop();
    ProgressSyncService.instance.stop();
    AppNavigation.homeTabRequest.removeListener(_handleTabRequest);
    DailyRoutineService.instance.revisionNotifier
        .removeListener(_refreshRoutineFuture);
    LearnerProfileService.instance.profileNotifier
        .removeListener(_refreshRoutineFuture);
    super.dispose();
  }

  void _refreshRoutineFuture() {
    if (!mounted) return;
    setState(() {
      _routineFuture = DailyRoutineService.instance.getTodayRoutine(
        LearnerProfileService.instance.current,
        weakWordsCount: _weakWordsCount,
      );
    });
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
    try {
      await LearnerProfileService.instance.loadProfile(syncRemote: false);
      if (!mounted) return;
      await _fetchDashboard(localOnly: true);
      if (!mounted) return;
      if (AuthService.isAuthenticated) ChallengeInviteWatcher.instance.start();
      if (AuthService.isAuthenticated) ProgressSyncService.instance.start();
      unawaited(_loadDashboardData());
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = 'Chưa đọc được dữ liệu học tập. Chạm để thử lại.';
        });
      }
    }
  }

  Future<void> _loadDashboardData() => _dashboardLoad ??=
      _fetchDashboard().whenComplete(() => _dashboardLoad = null);

  Future<void> _fetchDashboard({bool localOnly = false}) async {
    if (!mounted) return;
    setState(() {
      _isRefreshing = !localOnly;
      _loadError = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        EconomyService.instance.loadWallet(syncRemote: !localOnly),
        ApiClient.getDashboard(localOnly: localOnly),
        LearningMemoryService.instance.getActiveWeakWords(limit: 50),
        localOnly
            ? Future.value(
                NotificationCenterService.instance.unreadCountNotifier.value)
            : NotificationCenterService.instance.refreshUnreadCount(),
      ]);
      final wallet = EconomyService.instance.current;
      final data = results[1] as Map<String, dynamic>;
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
      final weakWords = results[2] as List<WeakWordEntry>;
      final unreadCount = results[3] as int;

      if (mounted) {
        setState(() {
          _streak = streak;
          _enrolledCourseCode =
              data['enrolledCourseCode']; // null nếu học viên chưa vào lớp
          _weakWordsCount = weakWords.length;
          _unreadNotifications = unreadCount;
          _routineFuture = DailyRoutineService.instance.getTodayRoutine(
            LearnerProfileService.instance.current,
            weakWordsCount: weakWords.length,
          );
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() =>
            _loadError = 'Chưa cập nhật được dữ liệu. Bạn có thể thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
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
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: _isLoading
          ? const HomeDashboardSkeleton()
          : IndexedStack(
              index: _currentTabIndex,
              children: [
                _buildHomeFeedTab(),
                _visitedTabs.contains(1)
                    ? const StoryLibraryScreen()
                    : const SizedBox.shrink(),
                _visitedTabs.contains(2)
                    ? const AiMentorScreen()
                    : const SizedBox.shrink(),
                _visitedTabs.contains(3)
                    ? const AnalyticsScreen()
                    : const SizedBox.shrink(),
                _visitedTabs.contains(4)
                    ? const ProfileScreen()
                    : const SizedBox.shrink(),
              ],
            ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildHomeFeedTab() {
    final c = AppColors.of(context);
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: c.primaryAction,
        onRefresh: _loadDashboardData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          children: [
            // 1. Mobile Utility App Bar (with quick Light/Dark toggle)
            _buildTopAppBar(),
            if (_isRefreshing) const LinearProgressIndicator(minHeight: 2),
            if (_loadError != null)
              TextButton.icon(
                  onPressed: _loadDashboardData,
                  icon: const Icon(Icons.refresh),
                  label: Text(_loadError!)),
            const SizedBox(height: 12),

            // 1b. Spotlight Dictionary Search Pill
            const TopDictionarySearchBar(),
            const SizedBox(height: 16),

            // 2. Signature Single-Surface Focus Hero (zero nested cards)
            _buildDailyRoutineCard(),
            const SizedBox(height: 18),

            // 2b. Borderless Quick Utility Dock
            _buildQuickUtilityRow(),
            const SizedBox(height: 22),

            // 3. Quick Play Mini-Games Section
            _buildQuickPlayGamesSection(),
            const SizedBox(height: 24),

            // 4. Section Heading
            const AppSectionHeader(
              title: 'Không gian học tập & Ôn luyện',
              subtitle: 'Chọn một kỹ năng để bắt đầu phiên học 5–10 phút',
              padding: EdgeInsets.only(bottom: 10),
            ),

            // 5. Learning Pillars (Grouped Editorial List on Mobile, 3 Columns on Wide Tablet/Desktop)
            LayoutBuilder(
              builder: (context, constraints) {
                void openSrs() {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SrsDeckScreen()),
                  ).then((_) => _loadDashboardData());
                }

                void openStories() {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const StoryLibraryScreen()),
                  ).then((_) => _loadDashboardData());
                }

                void openSpeaking() {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const QuickSpeakingScreen()),
                  ).then((_) => _loadDashboardData());
                }

                if (constraints.maxWidth >= 720) {
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildActionFeatureCard(
                            iconWidget: Icon(Icons.menu_book_rounded,
                                color: c.readingAccent, size: 22),
                            iconBgColor: c.readingSoft,
                            pillText: 'A1 – C2 • Song ngữ',
                            pillBgColor: c.readingSoft,
                            pillTextColor: c.readingAccent,
                            title: 'Đọc truyện Song ngữ (Anh - Việt)',
                            subtitle:
                                'Chạm từng từ để tra nghĩa và lưu vào Sổ từ vựng.',
                            onTap: openStories,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildActionFeatureCard(
                            iconWidget: Icon(Icons.style_rounded,
                                color: c.listeningAccent, size: 22),
                            iconBgColor: c.listeningSoft,
                            pillText: '5 – 10 Phút',
                            pillBgColor: c.listeningSoft,
                            pillTextColor: c.listeningAccent,
                            title: 'Sổ từ vựng cá nhân',
                            subtitle:
                                'Ôn theo chu kỳ lặp lại ngắt quãng SRS ghi nhớ sâu.',
                            onTap: openSrs,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _buildActionFeatureCard(
                            iconWidget: Icon(Icons.mic_rounded,
                                color: c.speakingAccent, size: 22),
                            iconBgColor: c.speakingSoft,
                            pillText: 'Phản xạ nói',
                            pillBgColor: c.speakingSoft,
                            pillTextColor: c.speakingAccent,
                            title: 'Luyện Nói Phản Xạ',
                            subtitle:
                                'Thực hành nói theo chủ đề và nhận góp ý phát âm.',
                            onTap: openSpeaking,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return AppGroupedSection(
                  borderRadius: 20,
                  dividerIndent: 70,
                  children: [
                    _buildStudyModuleRow(
                      c: c,
                      icon: Icons.menu_book_rounded,
                      accentColor: c.readingAccent,
                      softColor: c.readingSoft,
                      title: 'Đọc truyện Song ngữ (Anh - Việt)',
                      subtitle:
                          'Chạm từng từ tra nghĩa, nghe đọc chuẩn và lưu ôn tập',
                      onTap: openStories,
                    ),
                    _buildStudyModuleRow(
                      c: c,
                      icon: Icons.style_rounded,
                      accentColor: c.listeningAccent,
                      softColor: c.listeningSoft,
                      title: 'Sổ từ vựng cá nhân',
                      subtitle:
                          'Ôn theo chu kỳ lặp lại ngắt quãng SRS ghi nhớ sâu',
                      onTap: openSrs,
                    ),
                    _buildStudyModuleRow(
                      c: c,
                      icon: Icons.mic_rounded,
                      accentColor: c.speakingAccent,
                      softColor: c.speakingSoft,
                      title: 'Luyện Nói Phản Xạ',
                      subtitle: 'Ghi âm theo chủ đề và nhận góp ý phát âm AI',
                      onTap: openSpeaking,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // 7. Feature Card 3: Bảng xếp hạng Lớp IELTS (Chỉ hiển thị khi học viên THẬT SỰ CÓ LỚP HỌC)
            if (_enrolledCourseCode != null &&
                _enrolledCourseCode!.isNotEmpty) ...[
              _buildLeaderboardGoldCard(),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 6),

            // 8. Bottom Mountain Decoration Artwork
            Center(
              child: Opacity(
                opacity: c.isDark ? 0.22 : 0.35,
                child: Image.asset(
                  'assets/images/achievement-mountain-design.png',
                  height: 60,
                  cacheHeight: 120,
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

  // --- Top App Bar aligned with Web Header Concept ---
  Widget _buildTopAppBar() {
    final c = AppColors.of(context);
    final wallet = EconomyService.instance.current;
    final backendStreak = _streak?.currentStreak ?? 0;
    final streakDays =
        wallet.streakDays > backendStreak ? wallet.streakDays : backendStreak;

    return Row(
      children: [
        // Official Web Logo Circular Avatar
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.surface,
            border: Border.all(
              color: c.isDark ? c.borderSubtle : c.border,
              width: 1,
            ),
          ),
          child: ClipOval(
            child: Image.asset(
              'assets/images/logo.jpg',
              width: 38,
              height: 38,
              cacheWidth: 96,
              cacheHeight: 96,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Center(
                child: Text(
                  'S',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, color: c.primaryAction),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),

        // Title and compact CEFR / Test 90s trigger
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'The IELTS Spells',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                  letterSpacing: -0.25,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              GestureDetector(
                onTap: () {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          const MascotOnboardingScreen(isMandatory: false),
                    ),
                  ).then((_) => _loadDashboardData());
                },
                child: ValueListenableBuilder<LearnerProfile>(
                  valueListenable:
                      LearnerProfileService.instance.profileNotifier,
                  builder: (_, profile, __) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          profile.onboardingCompleted
                              ? '${profile.cefrLevel.code} · Đổi lộ trình'
                              : 'Chưa test · 90s',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: c.accentStrong,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded,
                          size: 14, color: c.accentStrong),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Gems Wallet Pill (compact, borderless tint)
        ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (_, wallet, __) => Tooltip(
            message: 'Xem cách kiếm Kim cương',
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticService.selection();
                _showHowToEarnGemsSheet(wallet.gems);
              },
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 9),
                decoration: BoxDecoration(
                  color: c.infoSoft,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.diamond_rounded, size: 14, color: c.info),
                    const SizedBox(width: 4),
                    Text(
                      '${wallet.gems}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        fontFeatures: AppTypography.tabular,
                        color: c.isDark
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFF1D4ED8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),

        // Streak Flame Pill (compact, borderless tint)
        InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _openStreakDetail,
          child: Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: c.warningSoft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_fire_department_rounded,
                    size: 15, color: c.warning),
                const SizedBox(width: 2),
                Text(
                  '$streakDays',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTypography.tabular,
                    color: c.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 5),

        // Quick Light / Dark Theme Toggle (long-press opens full picker)
        Tooltip(
          message: c.isDark ? 'Chuyển giao diện Sáng' : 'Chuyển giao diện Tối',
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticService.selection();
              ThemeService.instance.setThemeMode(
                c.isDark ? ThemeMode.light : ThemeMode.dark,
              );
            },
            onLongPress: () {
              HapticService.medium();
              ThemePickerSheet.show(context);
            },
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.isDark ? c.surfaceRaised : c.surfaceSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                c.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                size: 18,
                color: c.isDark ? AppColors.gold : c.accentStrong,
              ),
            ),
          ),
        ),
        const SizedBox(width: 5),

        // Notification Bell Icon
        ValueListenableBuilder<int>(
          valueListenable:
              NotificationCenterService.instance.unreadCountNotifier,
          builder: (_, unread, __) {
            final badgeCount =
                unread > _unreadNotifications ? unread : _unreadNotifications;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticService.selection();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const NotificationsScreen()),
                ).then((_) => _loadDashboardData());
              },
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: c.isDark ? c.surfaceRaised : c.surfaceSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.notifications_none_rounded,
                      color: c.textPrimary,
                      size: 19,
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: c.primaryAction,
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
      ],
    );
  }

  // --- Quick Play Mini-Games Section ---
  Widget _buildQuickPlayGamesSection() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Đấu trường Mini-Games',
          actionLabel: 'Xem tất cả',
          onAction: () {
            HapticService.selection();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const GameHubScreen()),
            ).then((_) => _loadDashboardData());
          },
          padding: const EdgeInsets.only(bottom: 10),
        ),

        // Quick Game Cards (Horizontal Carousel)
        SizedBox(
          height: 148,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              // 1. 1v1 PvP Arena (Featured Signature Card)
              _buildQuickGameCard(
                title: 'Đấu Trường 1v1',
                badgeText: 'THỜI GIAN THỰC',
                subtitle: 'So tài 45s cùng bạn học',
                actionText: 'Vào đấu',
                accentColor: c.primaryAction,
                isFeatured: true,
                icon: Icons.flash_on_rounded,
                onTap: () {
                  HapticService.heavy();
                  final cefr = LearnerProfileService.instance.current.cefrLevel;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          PvpArenaScreen(difficulty: cefr.toGameDifficulty()),
                    ),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 1b. Smart Review (Weak Words Vault)
              _buildQuickGameCard(
                title: 'Ôn Từ Yếu',
                badgeText: _weakWordsCount > 0
                    ? '$_weakWordsCount TỪ CẦN NHỚ'
                    : 'CÁ NHÂN HÓA',
                subtitle: 'Luyện đúng từ bạn hay sai',
                actionText: 'Ôn ngay',
                accentColor: const Color(0xFFD97706),
                icon: Icons.psychology_alt_rounded,
                onTap: () {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const SmartReviewScreen()),
                  ).then((_) => _loadDashboardData());
                },
              ),
              const SizedBox(width: 12),

              // 2. Speed Vocab
              _buildQuickGameCard(
                title: 'Speed Vocab',
                badgeText:
                    '15S/TỪ • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Chọn nhanh nghĩa từ vựng',
                actionText: 'Chơi ngay',
                accentColor: c.primaryAction,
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
                badgeText:
                    '30S • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Ghép cụm từ học thuật',
                actionText: 'Chơi ngay',
                accentColor: c.success,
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
                badgeText:
                    'SĂN LỖI • ${LearnerProfileService.instance.current.cefrLevel.code}',
                subtitle: 'Vạch trần bẫy ngữ pháp',
                actionText: 'Chơi ngay',
                accentColor: c.info,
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
    required Color accentColor,
    required IconData icon,
    required VoidCallback onTap,
    bool isFeatured = false,
  }) {
    final c = AppColors.of(context);
    final badgeBg = isFeatured
        ? Colors.white.withOpacity(0.18)
        : accentColor.withOpacity(c.isDark ? 0.20 : 0.10);
    final badgeFg = isFeatured ? Colors.white : accentColor;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: isFeatured ? 214 : 188,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isFeatured ? null : c.surface,
          gradient: isFeatured
              ? LinearGradient(
                  colors: [c.brandStart, c.brandEnd],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          borderRadius: BorderRadius.circular(20),
          border: isFeatured
              ? null
              : Border.all(color: c.isDark ? c.borderSubtle : c.border),
          boxShadow: isFeatured
              ? [
                  BoxShadow(
                    color: c.brandEnd.withOpacity(c.isDark ? 0.28 : 0.20),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ]
              : (c.isDark
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]),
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
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: badgeFg,
                        letterSpacing: 0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: badgeFg, size: 16),
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: isFeatured ? Colors.white : c.textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isFeatured
                        ? Colors.white.withOpacity(0.84)
                        : c.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isFeatured
                    ? Colors.white
                    : accentColor.withOpacity(c.isDark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionText,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: isFeatured ? c.brandEnd : accentColor,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 13,
                    color: isFeatured ? c.brandEnd : accentColor,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDailyRoutineCard() {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            return FutureBuilder<List<DailyRoutineStep>>(
              future: _routineFuture ??
                  DailyRoutineService.instance.getTodayRoutine(
                    profile,
                    weakWordsCount: _weakWordsCount,
                  ),
              builder: (context, snapshot) {
                final steps = snapshot.data ?? const <DailyRoutineStep>[];
                final doneCount = steps.where((s) => s.completed).length;
                final totalSteps = steps.isEmpty ? 3 : steps.length;
                final allDone = steps.isNotEmpty && doneCount == steps.length;
                final chestClaimed =
                    wallet.claimedRoutineKeysToday.contains('CHEST');
                final progress = (doneCount / totalSteps).clamp(0.0, 1.0);
                final nextStep = steps.isEmpty
                    ? null
                    : steps.firstWhere((s) => !s.completed,
                        orElse: () => steps.first);

                String shortStepLabel(DailyRoutineStep s) {
                  switch (s.stepKey) {
                    case 'GAME':
                      return _weakWordsCount >= 4 ? 'Ôn từ yếu' : 'Mini-game';
                    case 'STORY':
                      return 'Đọc 1 truyện';
                    case 'SPEAK':
                    default:
                      return 'Luyện nói';
                  }
                }

                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: c.isDark
                          ? const [Color(0xFF3A1624), Color(0xFF6B2842)]
                          : const [Color(0xFF541C31), Color(0xFF913654)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: c.isDark
                        ? null
                        : [
                            BoxShadow(
                              color: const Color(0xFF541C31).withOpacity(0.20),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Single-plane top header (Mascot + Active Step Headline + 0/3 Pill)
                      Row(
                        children: [
                          Container(
                            width: 74,
                            height: 74,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: SpellieMascotWidget(
                                kind: profile.mascotKind,
                                pose: allDone
                                    ? MascotPose.celebration
                                    : MascotPose.encouraging,
                                size: 68,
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
                                        'Lộ trình hôm nay · ${mentor.name}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white.withOpacity(0.82),
                                          letterSpacing: 0.2,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.18),
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '$doneCount/$totalSteps',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          fontFeatures: AppTypography.tabular,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  allDone
                                      ? 'Hoàn thành xuất sắc mục tiêu ngày!'
                                      : (nextStep?.title ??
                                          '${profile.goal.shortLabel} · ${profile.cefrLevel.code}'),
                                  style: const TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.2,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 4,
                                    backgroundColor:
                                        Colors.white.withOpacity(0.20),
                                    valueColor: const AlwaysStoppedAnimation(
                                        Colors.white),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      if (steps.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        // Compact Interactive 3-Step Segmented Strip (NO nested bordered boxes)
                        Row(
                          children: [
                            for (int i = 0; i < steps.length; i++) ...[
                              if (i > 0) const SizedBox(width: 6),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () =>
                                      _openRoutineStep(steps[i], profile),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: steps[i].completed
                                          ? const Color(0xFF318867)
                                              .withOpacity(0.45)
                                          : (nextStep == steps[i]
                                              ? Colors.white.withOpacity(0.22)
                                              : Colors.white.withOpacity(0.10)),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          steps[i].completed
                                              ? Icons.check_circle_rounded
                                              : Icons.play_circle_fill_rounded,
                                          size: 14,
                                          color: steps[i].completed
                                              ? const Color(0xFF6EE7B7)
                                              : Colors.white,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            shortStepLabel(steps[i]),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (!allDone)
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: const Color(0xFF541C31),
                                minimumSize: const Size(0, 44),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                if (nextStep != null) {
                                  _openRoutineStep(nextStep, profile);
                                }
                              },
                              icon: const Icon(Icons.play_arrow_rounded,
                                  size: 19),
                              label: Text(
                                'Tiếp tục: ${nextStep?.title ?? 'Bắt đầu ngay'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800),
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: chestClaimed
                                    ? Colors.white.withOpacity(0.18)
                                    : AppColors.gold,
                                foregroundColor: chestClaimed
                                    ? Colors.white
                                    : const Color(0xFF1E1B18),
                                minimumSize: const Size(0, 44),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: chestClaimed
                                  ? null
                                  : () async {
                                      final gems = await EconomyService.instance
                                          .claimRoutineReward('CHEST');
                                      if (mounted && gems > 0) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                'Đã mở rương thưởng ngày: +$gems Kim cương!'),
                                            backgroundColor:
                                                const Color(0xFF318867),
                                          ),
                                        );
                                      }
                                    },
                              icon: Icon(
                                chestClaimed
                                    ? Icons.verified_rounded
                                    : Icons.card_giftcard_rounded,
                                size: 18,
                              ),
                              label: Text(
                                chestClaimed
                                    ? 'Đã nhận Rương thưởng ngày (+25 Kim cương)'
                                    : 'Mở Rương thưởng ngày (+25 Kim cương)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800),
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
  }

  Widget _buildQuickUtilityRow() {
    final c = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.storefront_rounded,
            color: c.info,
            bgColor: c.infoSoft,
            label: 'Cửa hàng',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.group_rounded,
            color: c.success,
            bgColor: c.successSoft,
            label: 'Bạn bè',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FriendsScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.leaderboard_rounded,
            color: c.warning,
            bgColor: c.warningSoft,
            label: 'Xếp hạng',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LeaderboardScreen()),
            ).then((_) => _loadDashboardData()),
          ),
        ),
        Expanded(
          child: _buildUtilityShortcut(
            icon: Icons.translate_rounded,
            color: c.accentStrong,
            bgColor: c.accentSoft,
            label: 'Từ điển',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DictionaryScreen()),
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
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticService.selection();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: c.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudyModuleRow({
    required AppSemanticColors c,
    required IconData icon,
    required Color accentColor,
    required Color softColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 72),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: softColor,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: accentColor, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: c.textMuted,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 20, color: c.textSoft),
              ],
            ),
          ),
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

  // --- Feature Card Item matching Web concept ---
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
    final c = AppColors.of(context);
    return Material(
      color: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: c.border, width: 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(child: iconWidget),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: pillBgColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pillText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: pillTextColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: c.textMuted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 14.0),
                child: Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: c.textSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Leaderboard Class Card ---
  Widget _buildLeaderboardGoldCard() {
    final c = AppColors.of(context);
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
          color: c.goldSoft,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: c.isDark
                ? const Color(0xFFF4C430).withOpacity(0.35)
                : const Color(0xFFF3E8C4),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(13),
              ),
              child: const Icon(Icons.emoji_events_rounded,
                  color: Color(0xFFD97706), size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bảng xếp hạng Lớp $_enrolledCourseCode',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Rèn luyện cùng bạn bè, chinh phục đỉnh cao!',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                Image.asset(
                  'assets/images/achievement-mountain-design.png',
                  height: 36,
                  cacheHeight: 80,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
                const SizedBox(width: 6),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: c.accentSoft,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: c.primaryAction,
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

  // --- Bottom Navigation Bar (Thumb-friendly 64dp baseline aligned) ---
  Widget _buildBottomNav() {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          top:
              BorderSide(color: c.isDark ? c.borderSubtle : c.border, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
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
      ),
    );
  }

  Widget _buildCenterMentorNavItem(int index) {
    final c = AppColors.of(context);
    final isSelected = _currentTabIndex == index;
    return Expanded(
      child: ValueListenableBuilder<LearnerProfile>(
        valueListenable: LearnerProfileService.instance.profileNotifier,
        builder: (_, profile, __) {
          final mentor = profile.mentor;
          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                HapticService.medium();
                setState(() {
                  _currentTabIndex = index;
                  _visitedTabs.add(index);
                });
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected ? c.primaryAction : c.accentSoft,
                          border: Border.all(
                            color: isSelected ? c.primaryAction : c.border,
                            width: 1.4,
                          ),
                        ),
                        child: Center(
                          child: SpellieMascotWidget(
                            kind: mentor.mascotKind,
                            pose: isSelected
                                ? MascotPose.greeting
                                : MascotPose.idle,
                            size: 28,
                            animateFloat: false,
                          ),
                        ),
                      ),
                      Positioned(
                        right: -1,
                        bottom: -1,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: BoxDecoration(
                            color: c.success,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.surface, width: 1.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    mentor.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? c.primaryAction : c.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    final c = AppColors.of(context);
    final isSelected = _currentTabIndex == index;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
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
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? c.accentSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  icon,
                  size: 21,
                  color: isSelected ? c.primaryAction : c.textSoft,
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
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? c.primaryAction : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showHowToEarnGemsSheet(int currentGems) {
    final c = AppColors.of(context);
    showModalBottomSheet(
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.infoSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.diamond_rounded,
                        color: Color(0xFF3B82F6), size: 26),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cách kiếm Kim cương',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        Text(
                          'Hiện có: $currentGems Kim cương',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF3B82F6),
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
                const Color(0xFF318867),
                'Hoàn thành từng chặng Lộ trình hôm nay',
                '+10 đến +25 Kim cương mỗi ngày',
              ),
              _gemEarnRow(
                Icons.menu_book_rounded,
                const Color(0xFF3B82F6),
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
                  backgroundColor: c.primaryAction,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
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

  Widget _gemEarnRow(
      IconData icon, Color color, String title, String subtitle) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
