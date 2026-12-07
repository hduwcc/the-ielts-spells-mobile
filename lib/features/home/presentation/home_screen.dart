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
import '../../habit_streak/presentation/streak_calendar_modal.dart';
import '../../leaderboard/presentation/leaderboard_screen.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/collocation_hunter_screen.dart';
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
                TickerMode(
                    enabled: _currentTabIndex == 0, child: _buildHomeFeedTab()),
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
    );
  }

  Widget _buildHomeFeedTab() {
    final c = AppColors.of(context);
    return SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadDashboardData,
          child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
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
                const SizedBox(height: 12),
                const TopDictionarySearchBar(),
                const SizedBox(height: 16),
                _buildDailyRoutineCard(),
                const SizedBox(height: 18),
                AppSectionHeader(
                    title: 'Trung tâm luyện tập',
                    actionLabel: 'Xem tất cả',
                    onAction: () => _selectTab(1)),
                PracticeTiles(onReturn: () => unawaited(_loadDashboardData())),
                const SizedBox(height: 14),
                _buildQuickUtilityRow(),
                const SizedBox(height: 18),
                ValueListenableBuilder<LearnerProfile>(
                  valueListenable:
                      LearnerProfileService.instance.profileNotifier,
                  builder: (context, profile, _) => IllustratedSurface(
                    padding: EdgeInsets.zero,
                    background: StudyArt.library,
                    reverseShade: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => _selectTab(2),
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(children: [
                            SpellieMascotWidget(
                                kind: profile.mascotKind,
                                pose: MascotPose.ieltsListening,
                                size: 82,
                                animateFloat: true),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('AI Mentor',
                                      style: TextStyle(
                                          color: c.primaryAction,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 4),
                                  Text('Học cùng ${profile.mentor.name}',
                                      style: TextStyle(
                                          color: c.textPrimary,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 17)),
                                  const SizedBox(height: 4),
                                  Text(
                                      'Shadowing, nhập vai, từ vựng và ngữ pháp.',
                                      style: TextStyle(
                                          color: c.textMuted,
                                          fontSize: 12,
                                          height: 1.5)),
                                ])),
                            Icon(Icons.arrow_forward_rounded,
                                size: 20, color: c.primaryAction),
                          ])),
                    ),
                  ),
                ),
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
              final compact = box.maxWidth >= 328 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.15 &&
                  wallet.gems < 10000;
              final streak = wallet.streakDays > (_streak?.currentStreak ?? 0)
                  ? wallet.streakDays
                  : (_streak?.currentStreak ?? 0);
              final logo = Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                      color: c.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.border),
                      boxShadow: [
                        BoxShadow(
                            color: c.primaryAction.withValues(alpha: .10),
                            blurRadius: 8,
                            offset: const Offset(0, 2))
                      ]),
                  child: ClipOval(
                      child: Image.asset('assets/images/logo.jpg',
                          width: 42,
                          height: 42,
                          cacheWidth: 96,
                          fit: BoxFit.cover)));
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
                  onPressed: () => _openPage(const NotificationsScreen()),
                  icon: Badge(
                      isLabelVisible: _unreadNotifications > 0,
                      label: Text('$_unreadNotifications'),
                      child: Icon(Icons.notifications_none_rounded,
                          size: compact ? 23 : 26, color: c.textPrimary)));
              final themeToggle = Tooltip(
                  message: c.isDark
                      ? 'Chuyển sang giao diện sáng'
                      : 'Chuyển sang giao diện tối',
                  child: Switch(
                      value: c.isDark,
                      onChanged: (dark) => ThemeService.instance.setThemeMode(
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
                              size: 18))));
              return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [logo, gems, flame, themeToggle, notifications]);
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
                  border: Border.all(color: ink.withValues(alpha: .09)),
                  boxShadow: [
                    BoxShadow(
                        color: ink.withValues(alpha: .06),
                        blurRadius: 6,
                        offset: const Offset(0, 2))
                  ]),
              child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(18),
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: compact ? 6 : 12,
                              vertical: compact ? 7 : 10),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, color: ink, size: compact ? 16 : 20),
                            SizedBox(width: compact ? 3 : 6),
                            Text(text,
                                style: TextStyle(
                                    color: ink,
                                    fontSize: compact ? 12 : 14,
                                    fontWeight: FontWeight.w800))
                          ]))))));

  Widget _buildDailyRoutineCard() {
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
            final next = steps.where((s) => !s.completed).firstOrNull;
            final streak = wallet.streakDays > (_streak?.currentStreak ?? 0)
                ? wallet.streakDays
                : (_streak?.currentStreak ?? 0);
            Widget action(bool compact) => FilledButton(
                style: FilledButton.styleFrom(
                    minimumSize: Size(0, compact ? 36 : 48),
                    padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
                    textStyle: TextStyle(
                        fontFamily: 'BeVietnamPro',
                        fontSize: compact ? 11 : 14,
                        fontWeight: FontWeight.w700),
                    elevation: 2,
                    shadowColor: c.primaryAction.withValues(alpha: .28)),
                onPressed: allDone
                    ? (claimed
                        ? null
                        : () async {
                            final gems = await EconomyService.instance
                                .claimRoutineReward('CHEST');
                            if (mounted && gems > 0) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                  content: Text(
                                      'Đã nhận $gems kim cương thưởng ngày')));
                            }
                          })
                    : (next == null
                        ? null
                        : () => _openRoutineStep(next, profile)),
                child: Text(
                    allDone
                        ? (claimed ? 'Đã nhận thưởng' : 'Nhận thưởng')
                        : compact
                            ? 'Bắt đầu ngay'
                            : 'Bắt đầu học ngay',
                    textAlign: TextAlign.center));
            Widget task(DailyRoutineStep step, bool compact) => Tooltip(
                message: '${step.title}\n${step.subtitle}',
                child: Semantics(
                    checked: step.completed,
                    child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => _openRoutineStep(step, profile),
                            child: Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: compact ? 7 : 0,
                                    vertical: compact ? 5 : 10),
                                child: Row(children: [
                                  Icon(
                                      switch (step.stepKey) {
                                        'STORY' => Icons.auto_stories_rounded,
                                        'SPEAK' => Icons.mic_rounded,
                                        _ => Icons.sports_esports_rounded
                                      },
                                      color: c.primaryAction,
                                      size: compact ? 18 : 22),
                                  SizedBox(width: compact ? 6 : 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Text(
                                            switch (step.stepKey) {
                                              'STORY' => 'Đọc 1 truyện',
                                              'SPEAK' => 'Luyện nói 1 chủ đề',
                                              _ => _weakWordsCount >= 4
                                                  ? 'Ôn từ yếu'
                                                  : 'Chơi 1 mini-game'
                                            },
                                            style: TextStyle(
                                                color: c.textPrimary,
                                                fontSize: compact ? 10.5 : 13,
                                                fontWeight: FontWeight.w700)),
                                      ])),
                                  const SizedBox(width: 5),
                                  Icon(
                                      step.completed
                                          ? Icons.check_circle_rounded
                                          : Icons
                                              .radio_button_unchecked_rounded,
                                      size: compact ? 14 : 22,
                                      color: step.completed
                                          ? c.primaryAction
                                          : c.accent.withValues(alpha: .6)),
                                ]))))));
            return LayoutBuilder(builder: (context, box) {
              final compact = box.maxWidth >= 328 &&
                  MediaQuery.textScalerOf(context).scale(1) <= 1.15;
              return IllustratedSurface(
                  padding: EdgeInsets.all(compact ? 12 : 16),
                  background: StudyArt.library,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text('Hôm nay cùng ${profile.mentor.name}',
                                    style: TextStyle(
                                        color: c.accentStrong,
                                        fontSize: compact ? 10.5 : 12,
                                        fontWeight: FontWeight.w700)),
                                const SizedBox(height: 8),
                                Text(
                                    allDone
                                        ? 'Hôm nay thật tuyệt!'
                                        : '${steps.length} việc nhỏ mỗi ngày',
                                    style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: compact ? 17 : 21,
                                        fontWeight: FontWeight.w800,
                                        height: 1.25)),
                                const SizedBox(height: 10),
                                if (!compact) ...[
                                  Text('Đã hoàn thành $done/${steps.length}',
                                      style: TextStyle(
                                          color: c.accentStrong,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(
                                      value: steps.isEmpty
                                          ? 0
                                          : done / steps.length,
                                      minHeight: 4,
                                      backgroundColor: c.surface,
                                      color: c.primaryAction),
                                ] else
                                  Row(children: [
                                    Text('Đã hoàn thành $done/${steps.length}',
                                        style: TextStyle(
                                            color: c.accentStrong,
                                            fontSize: compact ? 9 : 12,
                                            fontWeight: FontWeight.w700)),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: LinearProgressIndicator(
                                                value: steps.isEmpty
                                                    ? 0
                                                    : done / steps.length,
                                                minHeight: 4,
                                                backgroundColor: c.surface,
                                                color: c.primaryAction)))
                                  ]),
                              ])),
                          if (MediaQuery.textScalerOf(context).scale(1) <= 1.4)
                            SpellieMascotWidget(
                                kind: profile.mascotKind,
                                pose: allDone
                                    ? MascotPose.celebration
                                    : MascotPose.reading,
                                size: compact ? 112 : 96,
                                animateFloat: true),
                        ]),
                        const SizedBox(height: 8),
                        if (snapshot.hasError)
                          Text('Chưa tải được mục tiêu hôm nay.',
                              style: TextStyle(color: c.error)),
                        if (compact)
                          IntrinsicHeight(
                              child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                Expanded(
                                    flex: 6,
                                    child: Container(
                                        key:
                                            const ValueKey('daily-tasks-panel'),
                                        decoration: BoxDecoration(
                                            color: c.surface.withValues(
                                                alpha: c.isDark ? .5 : .8),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                                color: c.surface
                                                    .withValues(alpha: .8))),
                                        child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceEvenly,
                                            children: [
                                              for (var i = 0;
                                                  i < steps.length;
                                                  i++) ...[
                                                if (i > 0)
                                                  Divider(
                                                      height: 1,
                                                      indent: 8,
                                                      endIndent: 8,
                                                      color: c.primaryAction
                                                          .withValues(
                                                              alpha: .10)),
                                                task(steps[i], true),
                                              ],
                                            ]))),
                                const SizedBox(width: 8),
                                Expanded(
                                    flex: 4,
                                    child: Container(
                                        key: const ValueKey(
                                            'daily-streak-panel'),
                                        padding: const EdgeInsets.all(9),
                                        decoration: BoxDecoration(
                                            color: c.surface
                                                .withValues(alpha: .65),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border:
                                                Border.all(color: c.surface)),
                                        child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(children: [
                                                Icon(
                                                    Icons
                                                        .local_fire_department_rounded,
                                                    size: 25,
                                                    color: c.warning),
                                                const SizedBox(width: 3),
                                                Flexible(
                                                    child: Text('$streak ngày',
                                                        style: TextStyle(
                                                            color:
                                                                c.textPrimary,
                                                            fontSize: 17,
                                                            fontWeight:
                                                                FontWeight
                                                                    .w800))),
                                              ]),
                                              const SizedBox(height: 8),
                                              _buildStudyDays(compact: true),
                                              const SizedBox(height: 8),
                                              action(true),
                                            ]))),
                              ]))
                        else ...[
                          Row(children: [
                            Icon(Icons.local_fire_department_rounded,
                                color: c.warning),
                            const SizedBox(width: 6),
                            Text('$streak ngày',
                                style: TextStyle(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w800)),
                          ]),
                          const SizedBox(height: 8),
                          _buildStudyDays(compact: false),
                          const SizedBox(height: 8),
                          for (final step in steps) task(step, false),
                          const SizedBox(height: 8),
                          action(false)
                        ],
                      ]));
            });
          },
        ),
      ),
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
                        builder: (_, revision, child) =>
                            _buildDailyRoutineCard()),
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
        icon: Icons.storefront_outlined,
        label: 'Cửa hàng',
        action: () => _openPage(const SpellsShopScreen())
      ),
      (
        icon: Icons.people_outline_rounded,
        label: 'Bạn bè',
        action: () => _openPage(const FriendsScreen())
      ),
      (
        icon: Icons.emoji_events_outlined,
        label: 'Xếp hạng',
        action: () => _openPage(const LeaderboardScreen())
      ),
      (icon: Icons.flag_outlined, label: 'Mục tiêu', action: _showTodayGoals),
    ];
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final item in items)
        Expanded(
            child: Semantics(
                button: true,
                child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: item.action,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 2),
                        child: Column(children: [
                          Container(
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                  color: c.surface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: c.border)),
                              child: Icon(item.icon,
                                  color: c.primaryAction, size: 24)),
                          const SizedBox(height: 8),
                          Text(item.label,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600)),
                        ]))))),
    ]);
  }

  Widget _buildBottomNav() => NavigationBar(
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
                  kind: LearnerProfileService.instance.current.mascotKind,
                  size: 32,
                  animateFloat: false),
              label: LearnerProfileService.instance.current.mentor.name),
          const NavigationDestination(
              icon: Icon(Icons.bar_chart_rounded), label: 'Tiến độ'),
          const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Cá nhân'),
        ],
      );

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
