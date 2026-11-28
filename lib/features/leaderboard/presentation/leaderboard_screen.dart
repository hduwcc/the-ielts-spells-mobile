import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../friends/models/friend_model.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../friends/presentation/user_profile_modal.dart';
import '../../friends/services/friend_service.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/presentation/game_hub_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../profile/services/user_profile_service.dart';
import '../models/leaderboard_models.dart';
import 'podium_top3_widget.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<LeaderboardEntry> _courseList = [];
  List<LeaderboardEntry> _globalList = [];
  List<FriendModel> _pvpRankList = [];
  String _courseName = 'Đang tải thông tin lớp học...';
  bool _hasEnrolledClass = true;
  bool _isLoading = true;

  // Personal Rank Stats
  int _myRankPoints = 120;
  PvpRankTier _myRankTier = PvpRankTier.bronze;
  String? _myAvatarId;
  Map<String, dynamic> _myPvpStats = {};
  int _myPvpPosition = 1;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);

    // 1. Load Course & Global XP Leaderboards
    final courseData = await ApiClient.getLeaderboard(scope: 'COURSE');
    final globalData = await ApiClient.getLeaderboard(scope: 'GLOBAL');

    final rawCourse = (courseData['leaderboard'] as List? ?? [])
        .map((j) => LeaderboardEntry.fromJson(j as Map<String, dynamic>))
        .toList();
    final rawGlobal = (globalData['leaderboard'] as List? ?? [])
        .map((j) => LeaderboardEntry.fromJson(j as Map<String, dynamic>))
        .toList();

    // 2. Load Personal PvP Rank & Stats
    final rankPoints = await PvpRankService.getRankPoints();
    final rankTier = PvpRankTier.fromPoints(rankPoints);
    final avatarId = await UserProfileService.getAvatar();
    final pvpStats = await UserProfileService.getPvpStats();

    // 3. Load Real PvP 1v1 Leaderboard List from PostgreSQL DB (No fake seed users)
    final realUsers = await FriendService.getRealLeaderboard();
    final myUser = AuthService.currentUser;
    final myId = myUser?.id ?? 'my_self_user';
    final myName = myUser?.fullName ?? 'Học viên';

    final myAlreadyListed = realUsers.any((u) => u.id == myId);
    final combinedPvpList = List<FriendModel>.from(realUsers);
    if (!myAlreadyListed) {
      combinedPvpList.add(FriendModel(
        id: myId,
        fullName: '$myName (Bạn)',
        studentCode: myUser?.studentCode ?? 'Học viên',
        avatarId: avatarId ?? 'owl',
        bio: await UserProfileService.getBio(),
        currentRank: rankTier,
        highestRank: await UserProfileService.getHighestRank(),
        rankPoints: rankPoints,
        winCount: pvpStats['wins'] ?? 0,
        totalMatches: pvpStats['total'] ?? 0,
        isOnline: true,
        equippedTitle: EconomyService.instance.current.equippedTitle,
        status: FriendStatus.none,
      ));
    }
    combinedPvpList.sort((a, b) => b.rankPoints.compareTo(a.rankPoints));

    final myIdx = combinedPvpList.indexWhere((u) => u.id == myId);

    if (mounted) {
      setState(() {
        _courseList = rawCourse;
        _globalList = rawGlobal;
        _courseName = courseData['courseName'] ?? 'Lớp học của bạn';
        _hasEnrolledClass = courseData['hasEnrolledClass'] ?? true;
        _myRankPoints = rankPoints;
        _myRankTier = rankTier;
        _myAvatarId = avatarId;
        _myPvpStats = pvpStats;
        _myPvpPosition = myIdx != -1 ? myIdx + 1 : 1;
        _pvpRankList = combinedPvpList;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Bảng Xếp Hạng & Đấu Trường'),
        actions: [
          IconButton(
            icon: const Icon(Icons.people_alt_rounded),
            tooltip: 'Bạn bè & Kết bạn',
            onPressed: () {
              HapticService.selection();
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FriendsScreen()),
              ).then((_) => _loadData());
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(text: '⚔️ Đấu Trường 1v1'),
            Tab(text: 'Cùng Lớp Học'),
            Tab(text: 'Toàn Trung Tâm'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildPvpRankTab(),
                _buildLeaderboardTab(
                  entries: _courseList,
                  headerSubtext: _courseName,
                  isCourseTab: true,
                ),
                _buildLeaderboardTab(
                  entries: _globalList,
                  headerSubtext: 'Bảng xếp hạng tổng hợp toàn trung tâm',
                  isCourseTab: false,
                ),
              ],
            ),
    );
  }

  // =========================================================================
  // TAB 1: 1v1 PVP RANK LEADERBOARD & PERSONAL RANK CARD
  // =========================================================================

  Widget _buildPvpRankTab() {
    final nextTierIdx = (_myRankTier.index + 1).clamp(0, PvpRankTier.values.length - 1);
    final nextTier = PvpRankTier.values[nextTierIdx];
    final isMaxTier = _myRankTier == PvpRankTier.master;
    final progress = PvpRankService.getTierProgress(_myRankPoints);
    final pointsNeeded = isMaxTier ? 0 : (nextTier.minPoints - _myRankPoints);

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          // 1. HERO PERSONAL RANK CARD (Dễ nhìn thấy để tạo động lực luyện từ)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E0E25), Color(0xFF2C1335)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: _myRankTier.color.withOpacity(0.5), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: _myRankTier.color.withOpacity(0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    RankAvatarFrame(
                      tier: _myRankTier,
                      size: 60,
                      avatarId: _myAvatarId,
                      initialLetter: AuthService.currentUser?.fullName,
                      showBadge: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  AuthService.currentUser?.fullName ?? 'Học viên',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE11D48).withOpacity(0.25),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: const Color(0xFFE11D48), width: 0.8),
                                ),
                                child: Text(
                                  'Hạng #$_myPvpPosition',
                                  style: const TextStyle(
                                    color: Color(0xFFFDA4AF),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_myRankTier.badge} Bậc ${_myRankTier.label} • $_myRankPoints RP',
                            style: TextStyle(
                              color: _myRankTier.color,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Progress Bar to Next Tier
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isMaxTier
                          ? '🌟 Đã chạm mốc Thần Thoại (Cao Thủ)'
                          : 'Tiến trình lên ${nextTier.badge} Bậc ${nextTier.label}',
                      style: const TextStyle(color: Colors.white70, fontSize: 11.5),
                    ),
                    Text(
                      isMaxTier ? 'Max RP' : 'Còn $pointsNeeded RP',
                      style: TextStyle(
                        color: _myRankTier.color,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor: Colors.white12,
                    valueColor: AlwaysStoppedAnimation<Color>(_myRankTier.color),
                  ),
                ),
                const SizedBox(height: 14),

                // Stats and Action Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        _buildMiniStat('Thắng', '${_myPvpStats['wins'] ?? 12} trận'),
                        const SizedBox(width: 14),
                        _buildMiniStat('Tỷ lệ', '${_myPvpStats['winRate'] ?? 75}%'),
                      ],
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFE11D48),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        HapticService.heavy();
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const GameHubScreen()),
                        ).then((_) => _loadData());
                      },
                      icon: const Icon(Icons.flash_on_rounded, size: 16),
                      label: const Text(
                        'Đấu 1v1 Ngay',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 2. TOP THÁCH ĐẤU ĐẤU TRƯỜNG 1v1
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.military_tech_rounded, color: AppColors.primary, size: 20),
                  SizedBox(width: 6),
                  Text(
                    'Bảng Xếp Hạng Đấu Sĩ 1v1',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              Text(
                '${_pvpRankList.length} Đấu sĩ',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // List of ranked players
          ...List.generate(_pvpRankList.length, (index) {
            final user = _pvpRankList[index];
            final rankNum = index + 1;
            final currentUid = AuthService.currentUser?.id;
            final isMe = user.id == 'my_self_user' || (currentUid != null && user.id == currentUid);

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: isMe ? AppColors.primarySubtle : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isMe ? AppColors.primary : AppColors.borderCard,
                  width: isMe ? 1.5 : 1,
                ),
              ),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                onTap: () {
                  HapticService.selection();
                  UserProfileModal.show(context, friend: user, onStatusChanged: _loadData);
                },
                leading: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 28,
                      child: Center(
                        child: rankNum == 1
                            ? const Text('🥇', style: TextStyle(fontSize: 18))
                            : rankNum == 2
                                ? const Text('🥈', style: TextStyle(fontSize: 18))
                                : rankNum == 3
                                    ? const Text('🥉', style: TextStyle(fontSize: 18))
                                    : Text(
                                        '#$rankNum',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    RankAvatarFrame(
                      tier: user.currentRank,
                      size: 40,
                      avatarId: user.avatarId,
                      initialLetter: user.fullName,
                      showBadge: false,
                    ),
                  ],
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        user.fullName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: isMe ? FontWeight.w900 : FontWeight.bold,
                          color: isMe ? AppColors.primary : AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Tôi',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (user.equippedTitle != null && user.equippedTitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFFCD34D)),
                        ),
                        child: Text(
                          user.equippedTitle!,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      '${user.currentRank.badge} Bậc ${user.currentRank.label} • Thắng ${user.winRate.toStringAsFixed(0)}%',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: user.currentRank.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                trailing: Text(
                  '${user.rankPoints} RP',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMiniStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
      ],
    );
  }

  // =========================================================================
  // TAB 2 & 3: COURSE & GLOBAL XP LEADERBOARD
  // =========================================================================

  Widget _buildLeaderboardTab({
    required List<LeaderboardEntry> entries,
    required String headerSubtext,
    required bool isCourseTab,
  }) {
    if (isCourseTab && !_hasEnrolledClass) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.school_outlined, size: 64, color: AppColors.textTertiary),
              const SizedBox(height: 16),
              const Text(
                'Bạn chưa tham gia lớp học nào',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Hãy đăng ký các khóa học trên The IELTS Spells để cùng thi đua với các bạn học viên trong lớp!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: _loadData,
                child: const Text('Làm mới dữ liệu'),
              ),
            ],
          ),
        ),
      );
    }

    if (entries.isEmpty) {
      return const Center(
        child: Text('Chưa có dữ liệu bảng xếp hạng tuần này.'),
      );
    }

    final top3 = entries.take(3).toList();
    final remaining = entries.skip(3).toList();

    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, color: AppColors.primaryLight, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      headerSubtext,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (top3.length >= 3)
            PodiumTop3Widget(top3: top3)
          else ...[
            ...entries.map((entry) => _buildRankTile(entry)),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primarySubtle,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.workspace_premium_rounded, color: AppColors.primary, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Bạn đang tích cực dẫn đầu! Điểm xếp hạng các học viên khác sẽ tự động cập nhật khi hoàn thành lượt làm bài.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.primary, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (top3.length >= 3)
            ...remaining.map((entry) => _buildRankTile(entry)),
        ],
      ),
    );
  }

  Widget _buildRankTile(LeaderboardEntry entry) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: entry.isMe ? AppColors.primary.withOpacity(0.12) : AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: entry.isMe ? AppColors.primaryLight : AppColors.border,
          width: entry.isMe ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '#${entry.rank}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: entry.isMe ? AppColors.primaryLight : AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          CircleAvatar(
            radius: 18,
            backgroundColor: AppColors.surfaceElevated,
            child: Text(
              entry.name.isNotEmpty ? entry.name[0] : '?',
              style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: entry.isMe ? FontWeight.bold : FontWeight.w600,
                    color: entry.isMe ? AppColors.primaryLight : AppColors.textPrimary,
                  ),
                ),
                if ((entry.isMe
                            ? (entry.equippedTitle ?? EconomyService.instance.current.equippedTitle)
                            : entry.equippedTitle)
                        ?.trim()
                        .isNotEmpty ??
                    false) ...[
                  const SizedBox(height: 2),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      entry.isMe
                          ? (entry.equippedTitle ?? EconomyService.instance.current.equippedTitle ?? '')
                          : (entry.equippedTitle ?? ''),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF92400E),
                      ),
                    ),
                  ),
                ],
                Text(
                  '${entry.streak} ngày liên tiếp',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textTertiary),
                ),
              ],
            ),
          ),
          Text(
            '${entry.xp} điểm',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.gold,
            ),
          ),
        ],
      ),
    );
  }
}
