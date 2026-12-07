import 'package:flutter/material.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_picker_sheet.dart';
import '../../../core/theme/theme_service.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../auth/presentation/login_screen.dart';
import '../../achievements/presentation/achievements_screen.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../gamification/presentation/spells_shop_screen.dart';
import '../../gamification/services/economy_service.dart';
import '../../leaderboard/presentation/leaderboard_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/mascot_onboarding_screen.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../services/user_profile_service.dart';
import '../../analytics/presentation/analytics_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  UserModel? _user;
  bool _isSyncing = false;

  // Custom User Profile & Rank Data
  String? _myAvatarId;
  String _myBio = UserProfileService.defaultBio;
  int _myRankPoints = 120;
  PvpRankTier _myRankTier = PvpRankTier.bronze;
  PvpRankTier _myHighestRank = PvpRankTier.bronze;
  Map<String, dynamic> _myPvpStats = {};

  @override
  void initState() {
    super.initState();
    _user = AuthService.currentUser;
    _loadCustomProfile();
  }

  Future<void> _loadCustomProfile() async {
    final avatarId = await UserProfileService.getAvatar();
    final bio = await UserProfileService.getBio();
    final points = await PvpRankService.getRankPoints();
    final currentTier = PvpRankTier.fromPoints(points);
    final highestTier = await UserProfileService.getHighestRank();
    final stats = await UserProfileService.getPvpStats();
    await EconomyService.instance.loadWallet(syncRemote: true);

    if (mounted) {
      setState(() {
        _myAvatarId = avatarId;
        _myBio = bio;
        _myRankPoints = points;
        _myRankTier = currentTier;
        _myHighestRank = highestTier;
        _myPvpStats = stats;
      });
    }
  }

  Future<void> _refreshProfile() async {
    setState(() => _isSyncing = true);
    await AuthService.syncStudentProfileWithBackend();
    await _loadCustomProfile();
    setState(() {
      _user = AuthService.currentUser;
      _isSyncing = false;
    });
  }

  void _showAvatarPickerModal() {
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.borderSoft,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Chọn Linh Vật Đại Diện Avatar',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'Avatar của bạn sẽ được đóng Khung Viền Bậc ${_myRankTier.label.toUpperCase()} lộng lẫy!',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5,
                    color: _myRankTier.color,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: RankAvatarFrame.mascots.entries.map((entry) {
                  final key = entry.key;
                  final info = entry.value;
                  final isSelected = _myAvatarId == key;
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () async {
                      HapticService.medium();
                      await UserProfileService.setAvatar(key);
                      if (ctx.mounted) Navigator.pop(ctx);
                      _loadCustomProfile();
                    },
                    child: Container(
                      width: 74,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? c.accentSoft : c.surfaceMuted,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected ? c.accentStrong : c.borderCard,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(info['emoji'] as String,
                              style: const TextStyle(fontSize: 32)),
                          const SizedBox(height: 4),
                          Text(
                            info['name'] as String,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color:
                                  isSelected ? c.accentStrong : c.textPrimary,
                            ),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  void _showEditBioDialog() {
    HapticService.selection();
    final textController = TextEditingController(text: _myBio);
    showDialog(
      context: context,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Icon(Icons.edit_note_rounded, color: c.accentStrong),
              const SizedBox(width: 8),
              const Text('Ghi Chú Cá Nhân',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Thêm vài dòng chia sẻ cá tính hoặc mục tiêu học tập (tối đa 80 ký tự):',
                style: TextStyle(fontSize: 13, color: c.textMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                maxLength: 80,
                maxLines: 2,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Ví dụ: Mục tiêu IELTS 7.5 cuối năm nay!',
                  filled: true,
                  fillColor: c.canvas,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.primaryAction),
              onPressed: () async {
                HapticService.medium();
                if (textController.text.trim().isNotEmpty) {
                  await UserProfileService.setBio(textController.text);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                _loadCustomProfile();
              },
              child: const Text('Lưu ghi chú'),
            ),
          ],
        );
      },
    );
  }

  void _handleLogout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Đăng xuất'),
        content: const Text(
            'Bạn có chắc chắn muốn đăng xuất tài khoản khỏi thiết bị?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AuthService.signOut();
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final user = _user;
    final bool hasEnrolledCourse = user?.enrolledCourseCode != null &&
        user!.enrolledCourseCode!.isNotEmpty;

    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        title: const Text('Cá nhân'),
        actions: [
          IconButton(
            icon: _isSyncing
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: c.primaryAction,
                    ),
                  )
                : const Icon(Icons.sync_rounded),
            tooltip: 'Đồng bộ dữ liệu web',
            onPressed: _refreshProfile,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // 1. STUDENT PROFILE HERO CARD
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [c.surfaceRaised, c.heroEnd]),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: c.borderCard),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          RankAvatarFrame(
                            tier: _myRankTier,
                            size: 68,
                            avatarId: _myAvatarId,
                            avatarUrl: _myAvatarId == null
                                ? 'assets/images/logo.jpg'
                                : null,
                            initialLetter: user?.fullName,
                            showBadge: true,
                            onTap: _showAvatarPickerModal,
                          ),
                          Positioned(
                            bottom: -2,
                            right: -2,
                            child: GestureDetector(
                              onTap: _showAvatarPickerModal,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: c.primaryAction,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: c.surface, width: 1.5),
                                ),
                                child: const Icon(Icons.edit_rounded,
                                    color: Colors.white, size: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    user?.fullName ??
                                        'Học viên The IELTS Spells',
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Icon(Icons.verified_rounded,
                                    color: c.primaryAction, size: 18),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              user?.email ?? '',
                              style:
                                  TextStyle(fontSize: 12.5, color: c.textMuted),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.accentSoft,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    user?.studentCode != null
                                        ? 'Mã HV: ${user!.studentCode}'
                                        : 'Mã HV: Đang cấp',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: c.accentStrong,
                                    ),
                                  ),
                                ),
                                ValueListenableBuilder<EconomyWallet>(
                                  valueListenable:
                                      EconomyService.instance.walletNotifier,
                                  builder: (_, wallet, __) {
                                    final hasTitle = wallet.equippedTitle !=
                                            null &&
                                        wallet.equippedTitle!.trim().isNotEmpty;
                                    return GestureDetector(
                                      onTap: _showEquipTitleAndSkinSheet,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: hasTitle
                                              ? c.goldSoft
                                              : c.surfaceMuted,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          border: Border.all(
                                            color: hasTitle
                                                ? c.gold.withValues(alpha: 0.5)
                                                : c.borderCard,
                                          ),
                                        ),
                                        child: Text(
                                          hasTitle
                                              ? '${wallet.equippedTitle}'
                                              : 'Chọn danh hiệu',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color:
                                                hasTitle ? c.gold : c.textMuted,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: _showEditBioDialog,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderSoft),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.format_quote_rounded,
                              color: c.accentStrong, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _myBio,
                              style: TextStyle(
                                color: c.textMuted,
                                fontSize: 12.5,
                                fontStyle: FontStyle.italic,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(Icons.edit_rounded,
                              color: c.accentStrong, size: 15),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            ValueListenableBuilder<EconomyWallet>(
                valueListenable: EconomyService.instance.walletNotifier,
                builder: (_, wallet, child) => AppStatStrip(items: [
                      AppStatItem(
                          label: 'Chuỗi học',
                          illustration: Icon(
                              Icons.local_fire_department_rounded,
                              color: c.warning,
                              size: 28),
                          value: '${wallet.streakDays} ngày',
                          accent: c.warning),
                      AppStatItem(
                          label: 'Kim cương',
                          illustration: Icon(Icons.diamond_rounded,
                              color: c.info, size: 28),
                          value: '${wallet.gems}',
                          accent: c.info),
                      AppStatItem(
                          label: 'Thắng 1v1',
                          illustration:
                              const StudyArtIcon(StudyArt.pvp, size: 28),
                          value: '${wallet.pvpWins}',
                          accent: c.primaryAction),
                    ])),
            const SizedBox(height: 22),

            // 3. PVP RANK SUMMARY + COMPANION CONTEXT
            const AppSectionHeader(title: 'Hành trình của bạn'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: _myRankTier.color.withValues(alpha: 0.45),
                    width: 1.2),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      RankAvatarFrame(
                        tier: _myRankTier,
                        size: 50,
                        avatarId: _myAvatarId,
                        showBadge: false,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_myRankTier.badge} BẬC ${_myRankTier.label.toUpperCase()}',
                              style: TextStyle(
                                color: _myRankTier.color,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$_myRankPoints Điểm Xếp Hạng (RP) • Thắng ${_myPvpStats['wins'] ?? 0}/${_myPvpStats['total'] ?? 0} (${_myPvpStats['winRate'] ?? 0}%)',
                              style: AppTypography.tabularStyle(
                                TextStyle(fontSize: 12, color: c.textMuted),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _myHighestRank.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _myHighestRank.color),
                        ),
                        child: Column(
                          children: [
                            Text(_myHighestRank.badge,
                                style: const TextStyle(fontSize: 15)),
                            Text(
                              'Kỷ Lục',
                              style: TextStyle(
                                  fontSize: 9.5,
                                  color: _myHighestRank.color,
                                  fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 4. GROUPED NAVIGATION (Mobile-First Hairline Rows)
            ValueListenableBuilder<LearnerProfile>(
              valueListenable: LearnerProfileService.instance.profileNotifier,
              builder: (_, profile, __) {
                final mentor = profile.mentor;
                return AppGroupedSection(
                  children: [
                    AppGroupedRow(
                        icon: Icons.insights_rounded,
                        title: 'Hồ sơ học tập',
                        subtitle: 'Thống kê và năng lực thực hành của bạn',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AnalyticsScreen()))),
                    AppGroupedRow(
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.leaderboard_rounded,
                            color: c.accentStrong, size: 18),
                      ),
                      title: 'Bảng Xếp Hạng Đấu Trường 1v1',
                      subtitle: 'Xem thứ hạng RP toàn hệ thống & bạn bè',
                      onTap: () {
                        HapticService.selection();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const LeaderboardScreen()),
                        ).then((_) => _loadCustomProfile());
                      },
                    ),
                    AppGroupedRow(
                      leading: SpellieMascotWidget(
                        kind: mentor.mascotKind,
                        pose: MascotPose.idle,
                        size: 46,
                        animateFloat: false,
                      ),
                      title: 'Mục tiêu của bạn',
                      subtitle:
                          '${profile.goal.shortLabel} · ${profile.cefrLevel.name.toUpperCase()} · ${profile.dailyTargetXp} XP/ngày',
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MascotOnboardingScreen(
                                isMandatory: false),
                          ),
                        ).then((_) => _loadCustomProfile());
                      },
                    ),
                    AppGroupedRow(
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: c.warning.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.workspace_premium_rounded,
                            color: c.warning, size: 18),
                      ),
                      title: 'Trang bị Danh hiệu & Phụ kiện',
                      subtitle:
                          'Tùy biến khung danh hiệu và trang phục linh vật',
                      onTap: _showEquipTitleAndSkinSheet,
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),

            const AppSectionHeader(title: 'Cộng đồng & Thành tựu'),
            const SizedBox(height: 10),
            AppGroupedSection(
              children: [
                AppGroupedRow(
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.emoji_events_rounded,
                        color: c.gold, size: 18),
                  ),
                  title: 'Thành tựu & Huy hiệu',
                  subtitle: 'Theo dõi các cột mốc học tập đã mở khóa',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const AchievementsScreen()),
                  ),
                ),
                AppGroupedRow(
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.info.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.diamond_rounded, color: c.info, size: 18),
                  ),
                  title: 'Cửa hàng vật phẩm',
                  subtitle: 'Đổi Kim cương lấy Khiên bảo vệ & Gợi ý',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
                  ).then((_) => _loadCustomProfile()),
                ),
                AppGroupedRow(
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.people_alt_rounded,
                        color: c.accentStrong, size: 18),
                  ),
                  title: 'Danh sách bạn bè & Thách đấu',
                  subtitle: 'Tìm bạn học, gửi lời mời và so tài 1v1',
                  onTap: () {
                    HapticService.selection();
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const FriendsScreen()),
                    ).then((_) => _loadCustomProfile());
                  },
                ),
                AppGroupedRow(
                  leading: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c.speakingAccent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.notifications_active_rounded,
                        color: c.speakingAccent, size: 18),
                  ),
                  title: 'Nhắc học & Thông báo',
                  subtitle: 'Quản lý lịch nhắc luyện tập mỗi ngày',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => const NotificationsScreen()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 5. ENROLLED COURSE DETAILS
            const AppSectionHeader(title: 'Khóa học đang tham gia'),
            const SizedBox(height: 10),
            if (hasEnrolledCourse) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.goldSoft,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.gold.withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.class_rounded, color: c.gold, size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.enrolledCourseName ?? 'Khóa học IELTS',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mã lớp: ${user.enrolledCourseCode}',
                            style: TextStyle(fontSize: 12, color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: c.borderCard),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded,
                        color: c.textMuted, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bạn chưa đăng ký lớp học nào. Hãy ghi danh trên website hoặc liên hệ trung tâm để được xếp lớp!',
                        style: TextStyle(
                            fontSize: 13, color: c.textMuted, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),

            // 6. SETTINGS & THEME GROUP
            const AppSectionHeader(title: 'Cài đặt & Giao diện'),
            const SizedBox(height: 10),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: ThemeService.instance.themeModeNotifier,
              builder: (_, mode, __) => AppGroupedSection(
                children: [
                  AppGroupedRow(
                    leading: Icon(Icons.palette_outlined,
                        color: c.accentStrong, size: 20),
                    title: 'Chủ đề giao diện',
                    subtitle:
                        'Đang chọn: ${ThemeService.labelOf(mode)} (Sáng / Tối / Hệ thống)',
                    onTap: () {
                      HapticService.selection();
                      ThemePickerSheet.show(context);
                    },
                  ),
                  AppGroupedRow(
                    leading: Icon(Icons.lock_outline_rounded,
                        color: c.accentStrong, size: 20),
                    title: 'Bảo mật & Phiên làm việc',
                    subtitle: 'Xác thực qua Supabase Auth JWT',
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Phiên đăng nhập được mã hóa và bảo mật an toàn.')),
                      );
                    },
                  ),
                  AppGroupedRow(
                    leading: Icon(Icons.headset_mic_rounded,
                        color: c.accentStrong, size: 20),
                    title: 'Hỗ trợ học viên',
                    subtitle: 'support@theieltsspells.vn',
                    onTap: () {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Logout Button
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: c.error,
                side: BorderSide(color: c.error, width: 1.2),
                minimumSize: const Size(double.infinity, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Đăng xuất tài khoản',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'The IELTS Spells Mobile Companion • v1.0.0',
                style: TextStyle(fontSize: 11, color: c.textSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showEquipTitleAndSkinSheet() {
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (_, wallet, __) {
          final c = AppColors.of(ctx);
          final ownedTitles = wallet.catalog
              .where((item) =>
                  item.category == 'TITLE' &&
                  wallet.ownedItems.contains(item.id))
              .toList();
          final ownedExclusiveTitles = EconomyWallet
              .achievementExclusiveTitles.entries
              .where((entry) => wallet.ownedItems.contains(entry.key))
              .toList();
          final ownedSkins = wallet.catalog
              .where((item) =>
                  item.category == 'SKIN' &&
                  wallet.ownedItems.contains(item.id))
              .toList();

          return SafeArea(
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
                        color: c.borderSoft,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      ValueListenableBuilder<LearnerProfile>(
                        valueListenable:
                            LearnerProfileService.instance.profileNotifier,
                        builder: (_, prof, __) => SpellieMascotWidget(
                          kind: prof.mascotKind,
                          pose: MascotPose.celebration,
                          size: 74,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trang bị Danh hiệu & Phụ kiện',
                              style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: c.textPrimary),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Danh hiệu và trang phục sẽ hiển thị cùng bạn suốt lộ trình, Bạn bè & Bảng xếp hạng.',
                              style:
                                  TextStyle(fontSize: 12, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Danh hiệu đã sở hữu',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  if (ownedTitles.isEmpty && ownedExclusiveTitles.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderCard),
                      ),
                      child: Text(
                        'Bạn chưa có danh hiệu nào. Hãy dùng Kim cương ở Cửa hàng hoặc mở khóa qua Thành tựu!',
                        style: TextStyle(fontSize: 12.5, color: c.textMuted),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Không gắn'),
                          selected: wallet.equippedTitle == null ||
                              wallet.equippedTitle!.trim().isEmpty,
                          onSelected: (_) async {
                            HapticService.selection();
                            await EconomyService.instance
                                .equipItem('NONE_TITLE');
                          },
                        ),
                        ...ownedTitles.map((item) {
                          final displayName =
                              item.name.replaceFirst('Danh hiệu: ', '');
                          final active = wallet.equippedTitle == displayName;
                          return ChoiceChip(
                            label: Text('${item.badgeEmoji} $displayName'),
                            selected: active,
                            selectedColor: c.goldSoft,
                            onSelected: (_) async {
                              HapticService.medium();
                              await EconomyService.instance.equipItem(item.id);
                            },
                          );
                        }),
                        ...ownedExclusiveTitles.map((entry) {
                          final active = wallet.equippedTitle == entry.value;
                          return ChoiceChip(
                            label: Text('🏅 ${entry.value}'),
                            selected: active,
                            selectedColor: c.goldSoft,
                            onSelected: (_) async {
                              HapticService.medium();
                              await EconomyService.instance
                                  .equipItem(entry.key);
                            },
                          );
                        }),
                      ],
                    ),
                  const SizedBox(height: 16),
                  Text(
                    'Phụ kiện linh vật đã sở hữu',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  if (ownedSkins.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: c.canvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.borderCard),
                      ),
                      child: Text(
                        'Bạn chưa sở hữu phụ kiện nào cho Ignis / Spellie.',
                        style: TextStyle(fontSize: 12.5, color: c.textMuted),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Mặc định'),
                          selected: wallet.equippedSkin == null ||
                              wallet.equippedSkin!.isEmpty,
                          onSelected: (_) async {
                            HapticService.selection();
                            await EconomyService.instance.equipItem('NONE');
                          },
                        ),
                        ...ownedSkins.map((item) {
                          final active = wallet.equippedSkin == item.id;
                          final asset = item.resolvedImageAsset;
                          return ChoiceChip(
                            avatar: asset != null
                                ? Image.asset(asset,
                                    width: 20,
                                    height: 20,
                                    errorBuilder: (_, __, ___) =>
                                        Text(item.badgeEmoji))
                                : null,
                            label: Text(asset != null
                                ? item.name
                                : '${item.badgeEmoji} ${item.name}'),
                            selected: active,
                            selectedColor: c.accentSoft,
                            onSelected: (_) async {
                              HapticService.medium();
                              await EconomyService.instance
                                  .equipItem(active ? 'NONE' : item.id);
                            },
                          );
                        }),
                      ],
                    ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const SpellsShopScreen()),
                      ).then((_) => _loadCustomProfile());
                    },
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: const Text('Mở Cửa hàng vật phẩm',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
