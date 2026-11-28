import 'package:flutter/material.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Container(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Chọn Linh Vật Đại Diện Avatar',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Avatar của bạn sẽ được đóng Khung Viền Bậc ${_myRankTier.label.toUpperCase()} lộng lẫy!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: _myRankTier.color, fontWeight: FontWeight.bold),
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
                      Navigator.pop(ctx);
                      _loadCustomProfile();
                    },
                    child: Container(
                      width: 74,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? AppColors.primarySubtle : Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected ? AppColors.primary : Colors.black12,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(info['emoji'] as String, style: const TextStyle(fontSize: 32)),
                          const SizedBox(height: 4),
                          Text(
                            info['name'] as String,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                              color: isSelected ? AppColors.primary : AppColors.textPrimary,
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
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.edit_note_rounded, color: AppColors.primary),
              SizedBox(width: 8),
              Text('Ghi Chú Cá Nhân', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Thêm vài dòng chia sẻ cá tính hoặc mục tiêu học tập (tối đa 80 ký tự):',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: textController,
                maxLength: 80,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Ví dụ: Mục tiêu IELTS 7.5 cuối năm nay! 🎯',
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: () async {
                HapticService.medium();
                if (textController.text.trim().isNotEmpty) {
                  await UserProfileService.setBio(textController.text);
                }
                Navigator.pop(ctx);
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
        content: const Text('Bạn có chắc chắn muốn đăng xuất tài khoản khỏi thiết bị?'),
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
    final user = _user;
    final bool hasEnrolledCourse =
        user?.enrolledCourseCode != null && user!.enrolledCourseCode!.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Tài khoản học viên'),
        actions: [
          IconButton(
            icon: _isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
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
          padding: const EdgeInsets.all(20),
          children: [
            // 1. STUDENT PROFILE HEADER CARD (With Rank Frame & Customizable Avatar)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.borderCard),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      // Avatar with Tier Frame and Edit overlay
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          RankAvatarFrame(
                            tier: _myRankTier,
                            size: 68,
                            avatarId: _myAvatarId,
                            avatarUrl: _myAvatarId == null ? 'assets/images/logo.jpg' : null,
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
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                ),
                                child: const Icon(Icons.edit_rounded, color: Colors.white, size: 12),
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
                                    user?.fullName ?? 'Học viên The IELTS Spells',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(Icons.verified_rounded, color: AppColors.primary, size: 18),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              user?.email ?? '',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySubtle,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    user?.studentCode != null
                                        ? 'Mã HV: ${user!.studentCode}'
                                        : 'Mã HV: Đang cấp',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                ValueListenableBuilder<EconomyWallet>(
                                  valueListenable: EconomyService.instance.walletNotifier,
                                  builder: (_, wallet, __) {
                                    final hasTitle =
                                        wallet.equippedTitle != null && wallet.equippedTitle!.trim().isNotEmpty;
                                    return GestureDetector(
                                      onTap: _showEquipTitleAndSkinSheet,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: hasTitle ? const Color(0xFFFEF3C7) : const Color(0xFFF3F4F6),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(
                                            color: hasTitle ? const Color(0xFFFCD34D) : AppColors.borderCard,
                                          ),
                                        ),
                                        child: Text(
                                          hasTitle ? '🏅 ${wallet.equippedTitle}' : 'Chọn danh hiệu',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: hasTitle ? const Color(0xFF92400E) : AppColors.textSecondary,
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

                  // Personal Bio Note Row with Edit Pencil
                  GestureDetector(
                    onTap: _showEditBioDialog,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderCard),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.format_quote_rounded, color: AppColors.primary, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _myBio,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                                fontStyle: FontStyle.italic,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.edit_rounded, color: AppColors.primary, size: 15),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),
                  const Divider(color: AppColors.borderLight),
                  const SizedBox(height: 10),

                  // Real Bands & Class Row
                  Row(
                    children: [
                      _buildInfoCol(
                        'Mục tiêu',
                        'Band ${user?.targetBand.toStringAsFixed(1) ?? '7.0'}',
                        Icons.track_changes_rounded,
                      ),
                      _buildInfoCol(
                        'Hiện tại',
                        user?.currentBand != null
                            ? 'Band ${user!.currentBand!.toStringAsFixed(1)}'
                            : 'Chưa test',
                        Icons.trending_up_rounded,
                      ),
                      _buildInfoCol(
                        'Lớp học',
                        user?.enrolledCourseCode ?? 'Chưa vào lớp',
                        Icons.school_rounded,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),

            // 2. PVP RANK & ACHIEVEMENT SHOWCASE CARD
            const Text(
              '✦ Danh hiệu & Xếp Hạng Đấu Trường 1v1',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),

            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    _myRankTier.color.withOpacity(0.12),
                    Colors.white,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _myRankTier.color.withOpacity(0.4), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: _myRankTier.color.withOpacity(0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      RankAvatarFrame(
                        tier: _myRankTier,
                        size: 54,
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
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$_myRankPoints Điểm Xếp Hạng (Rank Points)',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      // Highest Rank Achievement Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _myHighestRank.color.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _myHighestRank.color),
                        ),
                        child: Column(
                          children: [
                            Text(_myHighestRank.badge, style: const TextStyle(fontSize: 16)),
                            Text(
                              'Kỷ Lục',
                              style: TextStyle(fontSize: 9.5, color: _myHighestRank.color, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(color: AppColors.borderLight),
                  const SizedBox(height: 10),

                  // PvP Statistics (Real DB / local matches, no fake baseline)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildPvpRecordCol('Thắng trận', '${_myPvpStats['wins'] ?? 0} trận'),
                      _buildPvpRecordCol('Tổng trận', '${_myPvpStats['total'] ?? 0} trận'),
                      _buildPvpRecordCol('Tỷ lệ thắng', '${_myPvpStats['winRate'] ?? 0}%'),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Button to Leaderboard
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(color: AppColors.primary),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        HapticService.selection();
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LeaderboardScreen()),
                        ).then((_) => _loadCustomProfile());
                      },
                      icon: const Icon(Icons.leaderboard_rounded, size: 18),
                      label: const Text('Xem Bảng Xếp Hạng Đấu Trường 1v1', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // PERSONALIZATION & AI MENTOR CARD
            ValueListenableBuilder<LearnerProfile>(
              valueListenable: LearnerProfileService.instance.profileNotifier,
              builder: (_, profile, __) {
                final mentor = profile.mentor;
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.borderCard),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          SpellieMascotWidget(
                            kind: mentor.mascotKind,
                            pose: MascotPose.idle,
                            size: 52,
                            animateFloat: false,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lộ trình ${profile.cefrLevel.name.toUpperCase()} • ${profile.goal.shortLabel}',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                ),
                                Text(
                                  'Linh vật: ${mentor.name} (${mentor.genderLabel} • ${mentor.accentLabel})',
                                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primarySubtle,
                            foregroundColor: AppColors.primaryDark,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const MascotOnboardingScreen(isMandatory: false),
                              ),
                            ).then((_) => _loadCustomProfile());
                          },
                          icon: const Icon(Icons.tune_rounded, size: 18),
                          label: const Text('Điều chỉnh Linh vật & Lộ trình', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF92400E),
                            side: const BorderSide(color: Color(0xFFFCD34D)),
                            backgroundColor: const Color(0xFFFFFBEB),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _showEquipTitleAndSkinSheet,
                          icon: const Icon(Icons.workspace_premium_rounded, size: 18, color: Color(0xFFD97706)),
                          label: const Text('Trang bị Danh hiệu & Phụ kiện', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.goldCardText,
                            side: const BorderSide(color: AppColors.goldCardBorder),
                            backgroundColor: AppColors.goldCardBgStart,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AchievementsScreen()),
                            );
                          },
                          icon: const Icon(Icons.emoji_events_rounded, size: 18, color: AppColors.gold),
                          label: const Text('Xem Thành tựu & Huy hiệu', style: TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
                              ),
                              icon: const Text('💎', style: TextStyle(fontSize: 15)),
                              label: const Text('Cửa hàng', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                              ),
                              icon: const Icon(Icons.notifications_active_rounded, size: 17),
                              label: const Text('Nhắc học', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 22),

            // 3. FRIENDS & SOCIAL CARD
            const Text(
              '✦ Bạn Bè & Giao Lưu',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),

            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppColors.borderCard),
              ),
              child: ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.people_alt_rounded, color: AppColors.primary),
                ),
                title: const Text('Danh sách bạn bè & Thách đấu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                subtitle: const Text('Tìm kiếm bạn học, gửi lời mời và so tài 1v1', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () {
                  HapticService.selection();
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const FriendsScreen()),
                  ).then((_) => _loadCustomProfile());
                },
              ),
            ),
            const SizedBox(height: 22),

            // 4. ENROLLED COURSE DETAILS
            const Text(
              '✦ Khóa học đang tham gia',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),

            if (hasEnrolledCourse) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFFF8E7), Color(0xFFFFEBD0)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFFDE4C3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF0D4),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.class_rounded, color: Color(0xFFD97706), size: 24),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.enrolledCourseName ?? 'Khóa học IELTS',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF422006),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mã lớp: ${user.enrolledCourseCode}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF78350F)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: AppColors.textSecondary, size: 24),
                    SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Bạn chưa đăng ký lớp học nào.\nHãy ghi danh trên website hoặc liên hệ trung tâm để được xếp lớp!',
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // 5. ACCOUNT & SECURITY
            const Text(
              '✦ Cài đặt & Bảo mật',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
            const SizedBox(height: 10),
            Material(
              color: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: AppColors.borderCard),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.lock_outline_rounded, color: AppColors.primary),
                    title: const Text('Bảo mật & Phiên làm việc', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Xác thực qua Supabase Auth JWT', style: TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Phiên đăng nhập được mã hóa và bảo mật an toàn.')),
                      );
                    },
                  ),
                  const Divider(height: 1, indent: 56, color: AppColors.borderLight),
                  ListTile(
                    leading: const Icon(Icons.headset_mic_rounded, color: AppColors.primary),
                    title: const Text('Hỗ trợ học viên', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text('support@theieltsspells.vn', style: TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    onTap: () {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Logout Button
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.error,
                side: const BorderSide(color: AppColors.error, width: 1.2),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _handleLogout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Đăng xuất tài khoản', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                'The IELTS Spells Mobile Companion • v1.0.0',
                style: TextStyle(fontSize: 11, color: AppColors.textTertiary),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCol(String label, String value, IconData icon) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: AppColors.primary, size: 18),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildPvpRecordCol(String label, String value) {
    return Column(
      children: [
        Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }

  void _showEquipTitleAndSkinSheet() {
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (_, wallet, __) {
          final ownedTitles = wallet.catalog
              .where((item) => item.category == 'TITLE' && wallet.ownedItems.contains(item.id))
              .toList();
          final ownedSkins = wallet.catalog
              .where((item) => item.category == 'SKIN' && wallet.ownedItems.contains(item.id))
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
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Trang bị Danh hiệu & Phụ kiện',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Danh hiệu được trang bị sẽ hiển thị ngay dưới tên bạn với Bạn bè và trên Bảng xếp hạng.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Danh hiệu đã sở hữu',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (ownedTitles.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderCard),
                      ),
                      child: const Text(
                        'Bạn chưa có danh hiệu nào. Hãy dùng Kim cương để mở khóa tại Cửa hàng vật phẩm!',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Không gắn'),
                          selected: wallet.equippedTitle == null || wallet.equippedTitle!.trim().isEmpty,
                          onSelected: (_) async {
                            HapticService.selection();
                            await EconomyService.instance.equipItem('NONE_TITLE');
                          },
                        ),
                        ...ownedTitles.map((item) {
                          final displayName = item.name.replaceFirst('Danh hiệu: ', '');
                          final active = wallet.equippedTitle == displayName;
                          return ChoiceChip(
                            label: Text('${item.badgeEmoji} $displayName'),
                            selected: active,
                            selectedColor: const Color(0xFFFEF3C7),
                            onSelected: (_) async {
                              HapticService.medium();
                              await EconomyService.instance.equipItem(item.id);
                            },
                          );
                        }),
                      ],
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'Phụ kiện linh vật đã sở hữu',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  if (ownedSkins.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderCard),
                      ),
                      child: const Text(
                        'Bạn chưa sở hữu phụ kiện nào cho Ignis / Spellie.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Mặc định'),
                          selected: wallet.equippedSkin == null || wallet.equippedSkin!.trim().isEmpty,
                          onSelected: (_) async {
                            HapticService.selection();
                            await EconomyService.instance.equipItem('NONE');
                          },
                        ),
                        ...ownedSkins.map((item) {
                          final active = wallet.equippedSkin == item.id;
                          return ChoiceChip(
                            label: Text('${item.badgeEmoji} ${item.name}'),
                            selected: active,
                            selectedColor: AppColors.primarySubtle,
                            onSelected: (_) async {
                              HapticService.medium();
                              await EconomyService.instance.equipItem(item.id);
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
                        MaterialPageRoute(builder: (_) => const SpellsShopScreen()),
                      ).then((_) => _loadCustomProfile());
                    },
                    icon: const Icon(Icons.storefront_rounded, size: 18),
                    label: const Text('Mở Cửa hàng vật phẩm', style: TextStyle(fontWeight: FontWeight.bold)),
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
