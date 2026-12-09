import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/app_navigation.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_service.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/progress_sync_service.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../analytics/presentation/analytics_screen.dart';
import '../../bilingual_stories/presentation/story_library_screen.dart';
import '../../dictionary/presentation/widgets/top_dictionary_search_bar.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../friends/services/challenge_invite_watcher.dart';
import '../../habit_streak/models/streak_model.dart';
import '../../habit_streak/presentation/streak_detail_screen.dart';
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
import 'practice_hub_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentTabIndex = 0;
  final Set<int> _visitedTabs = {0};

  StreakModel? _streak;
  int _unreadNotifications = 0;
  bool _isLoading = true;
  Future<void>? _dashboardLoad;
  bool _isRefreshing = false;
  String? _loadError;
  int _weakWordsCount = 0;
  double? _currentBand;
  double? _targetBand;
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
          _weakWordsCount = weakWords.length;
          _unreadNotifications = unreadCount;
          _currentBand = AuthService.currentUser?.currentBand;
          _targetBand = (data['targetBand'] as num?)?.toDouble() ??
              AuthService.currentUser?.targetBand;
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
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => StreakDetailScreen(
              initialStreak: _streak,
              onStreakUpdated: _loadDashboardData,
            ),
          ),
        )
        .then((_) => _loadDashboardData());
  }

  @override
  Widget build(BuildContext context) {
    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: _isLoading
            ? const HomeDashboardSkeleton()
            : IndexedStack(
                index: _currentTabIndex,
                children: [
                  TickerMode(
                      enabled: _currentTabIndex == 0,
                      child: _buildHomeFeedTab()),
                  _visitedTabs.contains(1)
                      ? const PracticeHubScreen()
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
      ),
    );
  }

  Widget _buildHomeFeedTab() {
    final c = AppColors.of(context);
    return SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadDashboardData,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                _buildTopAppBar(),
                SizedBox(
                    height: 2,
                    child: _isRefreshing
                        ? const LinearProgressIndicator(minHeight: 2)
                        : null),
                if (_loadError != null)
                  TextButton.icon(
                      onPressed: _loadDashboardData,
                      icon: const Icon(Icons.refresh_rounded),
                      label: Text(_loadError!)),
                const SizedBox(height: 8),
                const TopDictionarySearchBar(),
                const SizedBox(height: 11),
                _buildDailyHeroSection(),
                const SizedBox(height: 12),
                _buildTodayMissionsSection(),
                const SizedBox(height: 12),
                _buildQuickPracticeSection(),
                const SizedBox(height: 12),
                ValueListenableBuilder<LearnerProfile>(
                  valueListenable:
                      LearnerProfileService.instance.profileNotifier,
                  builder: (context, profile, _) {
                    final showMascot =
                        MediaQuery.textScalerOf(context).scale(1) <= 1.4;
                    return Padding(
                      padding: EdgeInsets.only(top: showMascot ? 10 : 0),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: c.isDark
                                    ? c.border
                                    : const Color(0xFFF7CBE0)
                                        .withValues(alpha: 0.9),
                                width: 1.0,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: c.isDark
                                      ? Colors.black26
                                      : c.primaryAction
                                          .withValues(alpha: .12),
                                  blurRadius: 16,
                                  offset: const Offset(0, 5),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(19),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: Image.asset(
                                      StudyArt.heroMentorBg,
                                      fit: BoxFit.cover,
                                      alignment: Alignment.centerRight,
                                      excludeFromSemantics: true,
                                    ),
                                  ),
                                  Positioned.fill(
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.centerLeft,
                                          end: Alignment.centerRight,
                                          colors: c.isDark
                                              ? [
                                                  c.surfaceRaised
                                                      .withValues(alpha: 0.84),
                                                  c.heroEnd
                                                      .withValues(alpha: 0.72),
                                                ]
                                              : [
                                                  const Color(0xFFFFD8EC)
                                                      .withValues(alpha: 0.52),
                                                  const Color(0xFFFFEBF5)
                                                      .withValues(alpha: 0.14),
                                                  Colors.transparent,
                                                ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(19),
                                      onTap: () => _selectTab(2),
                                      child: Padding(
                                        padding: EdgeInsets.fromLTRB(
                                            showMascot ? 104 : 14, 12, 12, 12),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Icon(
                                                          Icons
                                                              .auto_awesome_rounded,
                                                          size: 13,
                                                          color: c.primaryAction),
                                                      const SizedBox(width: 4),
                                                      Expanded(
                                                        child: Align(
                                                          alignment: Alignment
                                                              .centerLeft,
                                                          child: FittedBox(
                                                            fit: BoxFit.scaleDown,
                                                            alignment: Alignment
                                                                .centerLeft,
                                                            child: Text(
                                                              'AI Mentor – Học cùng ${profile.mentor.name}',
                                                              maxLines: 1,
                                                              style: TextStyle(
                                                                color:
                                                                    c.accentStrong,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w800,
                                                                fontSize: 13.0,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    'Trò chuyện, luyện kỹ năng và nhận gợi ý học tập cá nhân hóa bởi AI.',
                                                    style: TextStyle(
                                                      color: c.isDark
                                                          ? c.textMuted
                                                          : const Color(
                                                              0xFF4A253D),
                                                      fontSize: 11,
                                                      height: 1.32,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              width: 30,
                                              height: 30,
                                              decoration: BoxDecoration(
                                                color: c.isDark
                                                    ? c.surface
                                                        .withValues(alpha: .9)
                                                    : Colors.white,
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: c.primaryAction
                                                        .withValues(alpha: 0.14),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 18,
                                                  color: c.primaryAction),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (showMascot)
                            Positioned(
                              left: 0,
                              top: -15,
                              bottom: 0,
                              child: IgnorePointer(
                                child: Image.asset(
                                  StudyArt.heroMentorMascot,
                                  fit: BoxFit.fitHeight,
                                  alignment: Alignment.bottomLeft,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                _buildQuickUtilityRow(),
              ]),
        ));
  }

  void _selectTab(int index) {
    HapticService.selection();
    setState(() {
      _visitedTabs.add(index);
      _currentTabIndex = index;
    });
    if (index == 0) unawaited(_loadDashboardData());
  }

  void _openPage(Widget page) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page))
      .then((_) => _loadDashboardData());

  Widget _buildTopAppBar() {
    final c = AppColors.of(context);
    return ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (context, wallet, _) => LayoutBuilder(builder: (context, box) {
              final textScale = MediaQuery.textScalerOf(context).scale(1);
              final compact = box.maxWidth >= 288 &&
                  textScale <= 1.2 &&
                  wallet.gems < 10000;
              final streak = wallet.streakDays > (_streak?.currentStreak ?? 0)
                  ? wallet.streakDays
                  : (_streak?.currentStreak ?? 0);
              final logo = Container(
                  key: const ValueKey('home-header-logo'),
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.border),
                      boxShadow: [
                        BoxShadow(
                            color: c.primaryAction.withValues(alpha: .10),
                            blurRadius: 6,
                            offset: const Offset(0, 2))
                      ]),
                  child: ClipOval(
                      child: Image.asset('assets/images/logo.jpg',
                          width: 32,
                          height: 32,
                          cacheWidth: 96,
                          fit: BoxFit.cover)));
              final brand = Column(
                key: const ValueKey('home-header-brand'),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text('The IELTS Spells',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        )),
                  ),
                  if (box.maxWidth >= 328)
                    Text(
                      'Luyện thi IELTS thông minh',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textSoft,
                        fontSize: 8.8,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              );
              final gems = _headerPill(
                  Icons.diamond_rounded,
                  '${wallet.gems}',
                  c.infoSoft,
                  c.info,
                  () => _showHowToEarnGemsSheet(wallet.gems),
                  'Kim cương',
                  compact: compact);
              final flame = _headerPill(
                  Icons.local_fire_department_rounded,
                  '$streak',
                  c.warningSoft,
                  c.warning,
                  _openStreakDetail,
                  'Chuỗi học tập',
                  compact: compact);
              final notifications = IconButton(
                  tooltip: 'Thông báo',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 30),
                  onPressed: () => _openPage(const NotificationsScreen()),
                  icon: Badge(
                      isLabelVisible: _unreadNotifications > 0,
                      label: Text('$_unreadNotifications'),
                      child: Icon(Icons.notifications_none_rounded,
                          size: 20, color: c.textPrimary)));
              final themeToggle = Tooltip(
                  message: c.isDark
                      ? 'Chuyển sang giao diện sáng'
                      : 'Chuyển sang giao diện tối',
                  child: SizedBox(
                    width: 40,
                    height: 26,
                    child: Transform.scale(
                      scale: 0.72,
                      child: Switch(
                          value: c.isDark,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (dark) => ThemeService.instance
                              .setThemeMode(
                                  dark ? ThemeMode.dark : ThemeMode.light),
                          activeThumbColor: c.speakingAccent,
                          activeTrackColor: c.speakingSoft,
                          inactiveThumbColor: c.warning,
                          inactiveTrackColor: c.warningSoft,
                          trackOutlineColor: WidgetStatePropertyAll(c.border),
                          thumbIcon: WidgetStateProperty.resolveWith((states) =>
                              Icon(
                                  states.contains(WidgetState.selected)
                                      ? Icons.nightlight_round
                                      : Icons.wb_sunny_rounded,
                                  color: Colors.white,
                                  size: 18))),
                    ),
                  ));

              if (box.maxWidth >= 288 && textScale <= 1.2) {
                return Row(
                  key: const ValueKey('home-header-row'),
                  children: [
                    logo,
                    const SizedBox(width: 6),
                    Expanded(child: brand),
                    const SizedBox(width: 4),
                    gems,
                    const SizedBox(width: 4),
                    flame,
                    const SizedBox(width: 2),
                    themeToggle,
                    notifications,
                  ],
                );
              }
              return Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      logo,
                      const SizedBox(width: 6),
                      Flexible(child: brand),
                    ]),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      gems,
                      const SizedBox(width: 5),
                      flame,
                      const SizedBox(width: 3),
                      themeToggle,
                      notifications,
                    ]),
                  ]);
            }));
  }

  Widget _headerPill(IconData icon, String text, Color background, Color ink,
          VoidCallback onTap, String label, {bool compact = false}) =>
      Semantics(
          label: '$label: $text',
          button: true,
          child: Container(
              decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: ink.withValues(alpha: .14)),
                  boxShadow: [
                    BoxShadow(
                        color: ink.withValues(alpha: .06),
                        blurRadius: 5,
                        offset: const Offset(0, 2))
                  ]),
              child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: compact ? 7 : 10,
                              vertical: compact ? 4 : 6),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, color: ink, size: compact ? 14 : 17),
                            const SizedBox(width: 3),
                            Text(text,
                                style: TextStyle(
                                    color: ink,
                                    fontSize: compact ? 11.5 : 13,
                                    fontWeight: FontWeight.w800))
                          ]))))));

  Widget _buildDailyHeroSection() {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) => ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (context, wallet, _) => FutureBuilder<List<DailyRoutineStep>>(
          future: _routineFuture,
          builder: (context, snapshot) {
            final steps = snapshot.data ?? const <DailyRoutineStep>[];
            final totalSteps = steps.isEmpty ? 3 : steps.length;
            final done = steps.where((s) => s.completed).length;
            final allDone = steps.isNotEmpty && done == steps.length;
            final streak = wallet.streakDays > (_streak?.currentStreak ?? 0)
                ? wallet.streakDays
                : (_streak?.currentStreak ?? 0);

            final showHeroMascot =
                MediaQuery.textScalerOf(context).scale(1) <= 1.4;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: c.isDark
                          ? c.border
                          : const Color(0xFFF7CEE0).withValues(alpha: 0.9),
                      width: 1.0,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: c.isDark
                            ? Colors.black26
                            : c.primaryAction.withValues(alpha: .14),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(21),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Image.asset(
                            StudyArt.heroDailyBanner,
                            fit: BoxFit.cover,
                            alignment: Alignment.centerRight,
                            excludeFromSemantics: true,
                          ),
                        ),
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: c.isDark
                                    ? [
                                        c.surfaceRaised.withValues(alpha: 0.88),
                                        c.heroEnd.withValues(alpha: 0.62),
                                      ]
                                    : [
                                        const Color(0xFFFFE9F4)
                                            .withValues(alpha: 0.45),
                                        Colors.transparent,
                                        Colors.transparent,
                                      ],
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                              14, 14, showHeroMascot ? 122 : 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: c.isDark
                                      ? c.surface.withValues(alpha: .9)
                                      : Colors.white.withValues(alpha: .94),
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Hôm nay cùng ${profile.mentor.name}',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: c.accentStrong,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(Icons.auto_awesome_rounded,
                                        size: 11, color: c.gold),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                allDone
                                    ? 'Tuyệt vời! Bạn đã hoàn thành $totalSteps nhiệm vụ!'
                                    : 'Hoàn thành $totalSteps nhiệm vụ duy trì chuỗi học tập!',
                                style: TextStyle(
                                  color: c.isDark
                                      ? c.textPrimary
                                      : const Color(0xFF2B1222),
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1.22,
                                ),
                              ),
                              const SizedBox(height: 9),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: c.isDark
                                      ? c.surface.withValues(alpha: .88)
                                      : Colors.white.withValues(alpha: .94),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Đã hoàn thành: $done/$totalSteps',
                                        style: TextStyle(
                                          color: c.accentStrong,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 7),
                                    for (var i = 0; i < totalSteps; i++) ...[
                                      if (i > 0)
                                        Container(
                                          width: 8,
                                          height: 2,
                                          color: (i <= done)
                                              ? c.primaryAction
                                              : c.border,
                                        ),
                                      Container(
                                        width: 11,
                                        height: 11,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: i < done
                                              ? c.primaryAction
                                              : c.surface,
                                          border: Border.all(
                                            color: i < done
                                                ? c.primaryAction
                                                : c.accent
                                                    .withValues(alpha: .45),
                                            width: 1.4,
                                          ),
                                        ),
                                        child: i < done
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 7,
                                                color: Colors.white,
                                              )
                                            : null,
                                      ),
                                    ],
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
                const SizedBox(height: 9),
                LayoutBuilder(builder: (context, box) {
                  final stack = box.maxWidth < 310 ||
                      MediaQuery.textScalerOf(context).scale(1) > 1.25;
                  final streakCard = _buildStreakSummaryCard(streak);
                  final bandCard = _buildIeltsProgressCard(profile);
                  if (stack) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        streakCard,
                        const SizedBox(height: 10),
                        bandCard,
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: streakCard),
                        const SizedBox(width: 10),
                        Expanded(child: bandCard),
                      ],
                    ),
                  );
                }),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStreakSummaryCard(int streak) {
    final c = AppColors.of(context);
    return MagicalCard(
      key: const ValueKey('daily-streak-panel'),
      radius: 17,
      tint: c.warningSoft,
      onTap: _openStreakDetail,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0xFFFFD8A8).withValues(alpha: c.isDark ? 0.25 : 0.7),
                  c.warningSoft,
                ],
              ),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.local_fire_department_rounded,
                color: c.warning, size: 22),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Chuỗi học tập',
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$streak ngày liên tiếp',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 17, color: c.textSoft),
        ],
      ),
    );
  }

  Widget _buildIeltsProgressCard(LearnerProfile profile) {
    final c = AppColors.of(context);
    final hasBand = _currentBand != null;
    final target = _targetBand;
    final primaryValue = hasBand
        ? _currentBand!.toStringAsFixed(1)
        : profile.cefrLevel.code;
    final subtitleText = target != null
        ? 'Mục tiêu: ${target.toStringAsFixed(1)}'
        : 'Mục tiêu: ${profile.goal.shortLabel}';
    final double ratio = hasBand && target != null && target > 0
        ? (_currentBand! / target).clamp(0.08, 1.0)
        : switch (profile.cefrLevel.code) {
            'A1' => 0.25,
            'A2' => 0.4,
            'B1' => 0.58,
            'B2' => 0.76,
            'C1' => 0.9,
            _ => 0.55,
          };

    return MagicalCard(
      radius: 17,
      tint: c.accentSoft,
      onTap: () => _selectTab(3),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: c.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.track_changes_rounded,
                    color: c.primaryAction, size: 18),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tiến độ IELTS',
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            primaryValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.primaryAction,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Icon(Icons.trending_up_rounded,
                            size: 13, color: c.success),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 17, color: c.textSoft),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Flexible(
                flex: 3,
                child: Text(
                  subtitleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textSoft,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 4,
                    backgroundColor: c.surfaceSoft,
                    color: c.primaryAction,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodayMissionsSection() {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) => ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (context, wallet, _) => FutureBuilder<List<DailyRoutineStep>>(
          future: _routineFuture,
          builder: (context, snapshot) {
            final steps = snapshot.data ?? const <DailyRoutineStep>[];
            final done = steps.where((s) => s.completed).length;
            final allDone = steps.isNotEmpty && done == steps.length;
            final claimed = wallet.claimedRoutineKeysToday.contains('CHEST');

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppSectionHeader(
                  title: 'Nhiệm vụ hôm nay',
                  actionLabel: 'Xem tất cả',
                  onAction: _showTodayGoals,
                  padding: const EdgeInsets.only(bottom: 6),
                ),
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('Chưa tải được mục tiêu hôm nay.',
                        style: TextStyle(color: c.error)),
                  ),
                MagicalCard(
                  key: const ValueKey('daily-tasks-panel'),
                  radius: 18,
                  child: Column(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            indent: 48,
                            endIndent: 14,
                            color: c.borderSubtle,
                          ),
                        _buildMissionTile(steps[i], profile),
                      ],
                      if (allDone && !claimed) ...[
                        Divider(height: 1, color: c.borderSubtle),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                          child: SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: c.primaryAction,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 38),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () async {
                                final gems = await EconomyService.instance
                                    .claimRoutineReward('CHEST');
                                if (mounted && gems > 0) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Đã nhận $gems kim cương thưởng ngày'),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.card_giftcard_rounded,
                                  size: 17),
                              label: const Text('Nhận thưởng nhiệm vụ ngày'),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildMissionTile(DailyRoutineStep step, LearnerProfile profile) {
    final c = AppColors.of(context);
    final missionArt = switch (step.stepKey) {
      'STORY' => StudyArt.missionStory,
      'SPEAK' => StudyArt.missionSpeak,
      _ => _weakWordsCount >= 4 ? StudyArt.missionSrs : StudyArt.missionQuest,
    };
    final label = switch (step.stepKey) {
      'STORY' => 'Đọc 1 truyện song ngữ',
      'SPEAK' => 'Luyện nói 1 chủ đề',
      _ => _weakWordsCount >= 4 ? 'Ôn từ vựng yếu (SRS)' : 'Chơi 1 mini-game',
    };
    final durationHint = switch (step.stepKey) {
      'SPEAK' => '~ 5 phút',
      _ => '~ 3 phút',
    };

    return Tooltip(
      message: '${step.title}\n${step.subtitle}',
      child: Semantics(
        checked: step.completed,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openRoutineStep(step, profile),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.surfaceSoft.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: StudyArtIcon(missionArt, size: 28),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: label,
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              decoration: step.completed
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          TextSpan(
                            text: '   $durationHint',
                            style: TextStyle(
                              color: c.textSoft,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    step.completed
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: step.completed ? c.success : c.border,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickPracticeSection() {
    final c = AppColors.of(context);
    final items = [
      (
        label: 'Từ vựng & SRS',
        art: StudyArt.flashcards,
        icon: Icons.style_rounded,
        bg: c.accentSoft,
        ink: c.primaryAction,
        onTap: () => _openPage(const SrsDeckScreen()),
      ),
      (
        label: 'Truyện song ngữ',
        art: StudyArt.practiceStories as String?,
        icon: Icons.auto_stories_rounded,
        bg: c.accentSoft,
        ink: c.primaryAction,
        onTap: () => _openPage(const StoryLibraryScreen()),
      ),
      (
        label: 'Quick Speaking',
        art: StudyArt.speaking,
        icon: Icons.mic_rounded,
        bg: c.accentSoft,
        ink: c.primaryAction,
        onTap: () => _openPage(const QuickSpeakingScreen()),
      ),
      (
        label: 'Mini-games',
        art: StudyArt.games,
        icon: Icons.sports_esports_rounded,
        bg: c.speakingSoft,
        ink: c.speakingAccent,
        onTap: () => _openPage(const GameHubScreen()),
      ),
      (
        label: 'Xem thêm',
        art: null,
        icon: Icons.apps_rounded,
        bg: c.surfaceSoft,
        ink: c.accentStrong,
        onTap: () => _selectTab(1),
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppSectionHeader(
          title: 'Học nhanh',
          padding: EdgeInsets.only(bottom: 7),
        ),
        LayoutBuilder(
          builder: (context, box) {
            final useWrap = box.maxWidth < 330 ||
                MediaQuery.textScalerOf(context).scale(1) > 1.25;
            Widget buildTile(
                ({
                  String label,
                  String? art,
                  IconData icon,
                  Color bg,
                  Color ink,
                  VoidCallback onTap
                }) item) {
              return MagicalCard(
                radius: 16,
                tint: item.bg,
                onTap: item.onTap,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 36,
                      height: 36,
                      child: Center(
                        child: item.art != null
                            ? StudyArtIcon(item.art!, size: 34)
                            : Icon(item.icon, color: item.ink, size: 22),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.label,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 10,
                        height: 1.18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              );
            }

            if (useWrap) {
              final tileWidth = (box.maxWidth - 16) / 3;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in items)
                    SizedBox(width: tileWidth, child: buildTile(item)),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: buildTile(items[i])),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildStudyDays({required bool compact}) {
    final c = AppColors.of(context);
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    const weekdays = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
    return Row(children: [
      for (var offset = -2; offset <= 2; offset++)
        Expanded(child: Builder(builder: (context) {
          final day = DateTime(today.year, today.month, today.day + offset);
          final studied = _streak?.hasStudiedOn(day, today: today) ?? false;
          final isToday = offset == 0;
          return Semantics(
              label:
                  '${day.day}/${day.month}: ${studied ? "Đã học" : day.isAfter(today) ? "Sắp tới" : "Chưa ghi nhận học"}${isToday ? ", hôm nay" : ""}',
              child: Tooltip(
                  message:
                      '${day.day}/${day.month}${isToday ? " · Hôm nay" : ""}',
                  child: Column(children: [
                    Text(weekdays[day.weekday - 1],
                        style: TextStyle(
                            fontSize: compact ? 8 : 11,
                            color: isToday ? c.accentStrong : c.textMuted,
                            fontWeight:
                                isToday ? FontWeight.w800 : FontWeight.w500)),
                    const SizedBox(height: 4),
                    Container(
                        width: compact ? 16 : 24,
                        height: compact ? 16 : 24,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: studied ? c.primaryAction : c.surface,
                            border: Border.all(
                                color: isToday ? c.accentStrong : c.border)),
                        child: studied
                            ? Icon(Icons.check_rounded,
                                size: compact ? 11 : 17, color: Colors.white)
                            : isToday
                                ? Center(
                                    child: Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: c.accentStrong)))
                                : null),
                  ])));
        })),
    ]);
  }

  void _showTodayGoals() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
          child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .8,
              child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    Text('Mục tiêu hôm nay',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    ValueListenableBuilder<int>(
                        valueListenable:
                            DailyRoutineService.instance.revisionNotifier,
                        builder: (_, revision, child) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildDailyHeroSection(),
                                const SizedBox(height: 12),
                                _buildStudyDays(compact: false),
                                const SizedBox(height: 16),
                                _buildTodayMissionsSection(),
                              ],
                            )),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          _openPage(
                              const MascotOnboardingScreen(isMandatory: false));
                        },
                        icon: const Icon(Icons.tune_rounded),
                        label: const Text('Điều chỉnh mục tiêu học')),
                  ]))));

  Widget _buildQuickUtilityRow() {
    final c = AppColors.of(context);
    final items = [
      (
        art: StudyArt.utilShop,
        label: 'Cửa hàng',
        action: () => _openPage(const SpellsShopScreen())
      ),
      (
        art: StudyArt.utilFriends,
        label: 'Bạn bè',
        action: () => _openPage(const FriendsScreen())
      ),
      (
        art: StudyArt.utilLeaderboard,
        label: 'Xếp hạng',
        action: () => _openPage(const LeaderboardScreen())
      ),
      (
        art: StudyArt.utilTarget,
        label: 'Mục tiêu',
        action: _showTodayGoals
      ),
    ];
    return MagicalCard(
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final item in items)
          Expanded(
              child: Semantics(
                  button: true,
                  child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: item.action,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 6, horizontal: 2),
                          child: Column(children: [
                            Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                    color: c.surfaceSoft,
                                    borderRadius: BorderRadius.circular(14)),
                                alignment: Alignment.center,
                                child: StudyArtIcon(item.art, size: 36)),
                            const SizedBox(height: 5),
                            Text(item.label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600)),
                          ]))))),
      ]),
    );
  }

  Widget _buildBottomNav() {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) => Container(
            decoration: BoxDecoration(
              color: c.surface.withValues(alpha: c.isDark ? 0.96 : 0.95),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: c.border)),
              boxShadow: [
                BoxShadow(
                  color: c.isDark
                      ? Colors.black38
                      : c.primaryAction.withValues(alpha: .10),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              child: NavigationBarTheme(
                data: NavigationBarThemeData(
                  indicatorColor: Colors.transparent,
                  iconTheme: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return IconThemeData(
                      color: selected ? c.primaryAction : c.textMuted,
                      size: 24,
                    );
                  }),
                  labelTextStyle: WidgetStateProperty.resolveWith((states) {
                    final selected = states.contains(WidgetState.selected);
                    return TextStyle(
                      fontFamily: 'BeVietnamPro',
                      fontSize: 10.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected ? c.primaryAction : c.textMuted,
                    );
                  }),
                ),
                child: NavigationBar(
                  height: 64,
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  selectedIndex: _currentTabIndex,
                  onDestinationSelected: _selectTab,
                  labelBehavior: MediaQuery.textScalerOf(context).scale(1) > 1.4
                      ? NavigationDestinationLabelBehavior.onlyShowSelected
                      : NavigationDestinationLabelBehavior.alwaysShow,
                  destinations: [
                    const NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Trang chủ'),
                    const NavigationDestination(
                        icon: Icon(Icons.menu_book_outlined),
                        selectedIcon: Icon(Icons.menu_book_rounded),
                        label: 'Luyện tập'),
                    NavigationDestination(
                        icon: SpellieMascotWidget(
                            kind: profile.mascotKind,
                            size: 32,
                            animateFloat: false),
                        label: profile.mentor.name),
                    const NavigationDestination(
                        icon: Icon(Icons.bar_chart_rounded), label: 'Tiến độ'),
                    const NavigationDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: 'Cá nhân'),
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
