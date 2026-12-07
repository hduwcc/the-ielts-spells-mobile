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
import '../../gamification/services/xp_service.dart';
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
    await XpService.instance.loadFromStorage();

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

  String _formatCount(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final left = s.length - i;
      if (i > 0 && left % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  void _showSettingsSheet() {
    HapticService.selection();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => ValueListenableBuilder<ThemeMode>(
        valueListenable: ThemeService.instance.themeModeNotifier,
        builder: (_, mode, __) {
          final c = AppColors.of(ctx);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                  const SizedBox(height: 14),
                  Text(
                    'Cài đặt & Hệ thống',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.palette_outlined, color: c.accentStrong),
                    title: const Text('Chủ đề giao diện'),
                    subtitle: Text(
                      'Đang chọn: ${ThemeService.labelOf(mode)}',
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSoft),
                    onTap: () {
                      Navigator.pop(ctx);
                      ThemePickerSheet.show(context);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.sync_rounded, color: c.primaryAction),
                    title: const Text('Đồng bộ dữ liệu web'),
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSoft),
                    onTap: () {
                      Navigator.pop(ctx);
                      _refreshProfile();
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_note_rounded, color: c.accentStrong),
                    title: const Text('Chỉnh ghi chú cá nhân'),
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSoft),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showEditBioDialog();
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.error,
                      side: BorderSide(color: c.error),
                      minimumSize: const Size(double.infinity, 44),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _handleLogout();
                    },
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Đăng xuất tài khoản'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
    AppSemanticColors c, {
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String value,
    required String label,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: Material(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.borderSoft),
              boxShadow: [
                BoxShadow(
                  color: c.isDark
                      ? Colors.black26
                      : c.primaryAction.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                const SizedBox(height: 7),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    value,
                    style: AppTypography.tabularStyle(
                      TextStyle(
                        color: c.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final user = _user;
    final bool hasEnrolledCourse = user?.enrolledCourseCode != null &&
        user!.enrolledCourseCode!.isNotEmpty;

    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: c.textPrimary,
          elevation: 0,
          title: const Text(
            'Cá nhân',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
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
                  : const Icon(Icons.settings_outlined),
              tooltip: 'Cài đặt',
              onPressed: _showSettingsSheet,
            ),
            IconButton(
              tooltip: 'Thông báo & Nhắc học',
              icon: const Icon(Icons.notifications_none_rounded),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 26),
            children: [
              // 1. HERO PROFILE CARD (Clean pastel castle banner, NO PRO badge, LV 1..50 bar)
              ValueListenableBuilder<XpState>(
                valueListenable: XpService.instance.stateNotifier,
                builder: (_, xpState, __) {
                  final nextCap = xpState.currentLevel.level >= XpService.maxLevel
                      ? xpState.currentLevel.minXp
                      : xpState.nextLevel.minXp;
                  final xpLabel = xpState.currentLevel.level >= XpService.maxLevel
                      ? '${_formatCount(xpState.totalXp)} XP · Tối đa'
                      : '${_formatCount(xpState.totalXp)} / ${_formatCount(nextCap)} XP';
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: c.isDark
                            ? c.border
                            : const Color(0xFFF7CEE0).withValues(alpha: 0.9),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.isDark
                              ? Colors.black26
                              : c.primaryAction.withValues(alpha: 0.12),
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
                                          c.surfaceRaised.withValues(alpha: 0.9),
                                          c.heroEnd.withValues(alpha: 0.78),
                                        ]
                                      : [
                                          const Color(0xFFFFE5F2)
                                              .withValues(alpha: 0.90),
                                          const Color(0xFFFFF2F8)
                                              .withValues(alpha: 0.65),
                                        ],
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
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
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: c.primaryAction,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                    color: c.surface, width: 1.5),
                                              ),
                                              child: const Icon(
                                                  Icons.edit_rounded,
                                                  color: Colors.white,
                                                  size: 11),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  user?.fullName ??
                                                      'Học viên The IELTS Spells',
                                                  style: TextStyle(
                                                    fontSize: 17.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: c.isDark
                                                        ? c.textPrimary
                                                        : const Color(
                                                            0xFF2B1222),
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              const SizedBox(width: 5),
                                              Icon(Icons.verified_rounded,
                                                  color: c.primaryAction,
                                                  size: 17),
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: c.primaryAction
                                                      .withValues(alpha: 0.14),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: Text(
                                                  'Lv. ${xpState.currentLevel.level}',
                                                  style: TextStyle(
                                                    color: c.primaryAction,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Flexible(
                                                child: Text(
                                                  xpState.currentLevel.fullName
                                                      .replaceFirst(
                                                          'Cấp ${xpState.currentLevel.level} · ',
                                                          ''),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: c.isDark
                                                        ? c.textMuted
                                                        : const Color(
                                                            0xFF6B3E5A),
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              xpLabel,
                                              style: AppTypography.tabularStyle(
                                                TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: c.isDark
                                                      ? c.textMuted
                                                      : const Color(0xFF6B3E5A),
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: LinearProgressIndicator(
                                              value: xpState.progressRatio,
                                              minHeight: 7,
                                              backgroundColor: c.isDark
                                                  ? c.surface
                                                  : Colors.white
                                                      .withValues(alpha: 0.85),
                                              color: c.primaryAction,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 11),
                                SizedBox(
                                  width: double.infinity,
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: c.isDark
                                              ? c.surface
                                              : Colors.white
                                                  .withValues(alpha: 0.85),
                                          borderRadius:
                                              BorderRadius.circular(8),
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
                                        valueListenable: EconomyService
                                            .instance.walletNotifier,
                                        builder: (_, wallet, __) {
                                          final hasTitle =
                                              wallet.equippedTitle != null &&
                                                  wallet.equippedTitle!
                                                      .trim()
                                                      .isNotEmpty;
                                          return GestureDetector(
                                            onTap: _showEquipTitleAndSkinSheet,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 3),
                                              decoration: BoxDecoration(
                                                color: hasTitle
                                                    ? c.goldSoft
                                                    : (c.isDark
                                                        ? c.surface
                                                        : Colors.white
                                                            .withValues(
                                                                alpha: 0.85)),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                hasTitle
                                                    ? '🏅 ${wallet.equippedTitle}'
                                                    : '✨ Chọn danh hiệu',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: hasTitle
                                                      ? c.gold
                                                      : c.textMuted,
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                      GestureDetector(
                                        onTap: _showEditBioDialog,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.edit_note_rounded,
                                                size: 15,
                                                color: c.accentStrong),
                                            const SizedBox(width: 2),
                                            Text(
                                              'Ghi chú',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: c.accentStrong,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              // 2. 3-COLUMN STAT CARDS (Ngày học | Gems | Thành tựu)
              ValueListenableBuilder<EconomyWallet>(
                valueListenable: EconomyService.instance.walletNotifier,
                builder: (_, wallet, __) {
                  final xpLevelsClaimed =
                      XpService.instance.current.claimedLevels.length;
                  final achCount =
                      wallet.claimedAchievements.length + xpLevelsClaimed;
                  return Row(
                    children: [
                      _buildStatCard(
                        c,
                        icon: Icons.local_fire_department_rounded,
                        iconColor: const Color(0xFFFF7A1A),
                        iconBg: const Color(0xFFFFF0E0),
                        value: '${wallet.streakDays}',
                        label: 'Ngày học',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  const AnalyticsScreen(showBackButton: true)),
                        ),
                      ),
                      const SizedBox(width: 9),
                      _buildStatCard(
                        c,
                        icon: Icons.diamond_rounded,
                        iconColor: const Color(0xFF2196F3),
                        iconBg: const Color(0xFFE3F2FD),
                        value: _formatCount(wallet.gems),
                        label: 'Gems',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SpellsShopScreen()),
                        ).then((_) => _loadCustomProfile()),
                      ),
                      const SizedBox(width: 9),
                      _buildStatCard(
                        c,
                        icon: Icons.workspace_premium_rounded,
                        iconColor: const Color(0xFFF5A623),
                        iconBg: const Color(0xFFFFF8E1),
                        value: '$achCount',
                        label: 'Thành tựu',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const AchievementsScreen()),
                        ).then((_) => _loadCustomProfile()),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              // 3. PRIMARY NAVIGATION GROUP (exact 4 items from Image 4 screen 1)
              AppGroupedSection(
                children: [
                  AppGroupedRow(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.bar_chart_rounded,
                          color: c.primaryAction, size: 20),
                    ),
                    title: 'Hồ sơ học tập',
                    subtitle: 'Điểm mạnh, điểm cần cải thiện & lộ trình 50 LV',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              const AnalyticsScreen(showBackButton: true)),
                    ).then((_) => _loadCustomProfile()),
                  ),
                  AppGroupedRow(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.goldSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.emoji_events_rounded,
                          color: c.gold, size: 20),
                    ),
                    title: 'Thành tựu',
                    subtitle: 'Bộ sưu tập huy hiệu của bạn',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AchievementsScreen()),
                    ).then((_) => _loadCustomProfile()),
                  ),
                  AppGroupedRow(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.people_alt_rounded,
                          color: c.accentStrong, size: 20),
                    ),
                    title: 'Bạn bè',
                    subtitle: 'Kết nối, học cùng và cổ vũ nhau',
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
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: c.infoSoft,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(Icons.storefront_rounded,
                          color: c.info, size: 20),
                    ),
                    title: 'Cửa hàng',
                    subtitle: 'Mua vật phẩm, trang phục Spellie',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const SpellsShopScreen()),
                    ).then((_) => _loadCustomProfile()),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 4. EXISTING ARENA RANK & CUSTOMIZATION SHORTCUTS (preserved!)
              const AppSectionHeader(title: 'Hành trình & Đấu trường 1v1'),
              const SizedBox(height: 10),
              ValueListenableBuilder<LearnerProfile>(
                valueListenable: LearnerProfileService.instance.profileNotifier,
                builder: (_, profile, __) {
                  final mentor = profile.mentor;
                  return AppGroupedSection(
                    children: [
                      AppGroupedRow(
                        leading: RankAvatarFrame(
                          tier: _myRankTier,
                          size: 38,
                          avatarId: _myAvatarId,
                          showBadge: false,
                        ),
                        title:
                            'Bảng Xếp Hạng · ${_myRankTier.badge} ${_myRankTier.label}',
                        subtitle:
                            '$_myRankPoints RP · Thắng ${_myPvpStats['wins'] ?? 0}/${_myPvpStats['total'] ?? 0} · Kỷ lục ${_myHighestRank.label}',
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
                          size: 40,
                          animateFloat: false,
                        ),
                        title: 'Mục tiêu & Linh vật đồng hành',
                        subtitle:
                            '${profile.goal.shortLabel} · ${profile.cefrLevel.name.toUpperCase()} · ${profile.dailyTargetXp} XP/ngày',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MascotOnboardingScreen(
                                isMandatory: false),
                          ),
                        ).then((_) => _loadCustomProfile()),
                      ),
                      AppGroupedRow(
                        leading: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: c.warningSoft,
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
              const SizedBox(height: 18),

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
