import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/friend_model.dart';
import '../services/challenge_invite_watcher.dart';
import '../services/friend_service.dart';
import 'user_profile_modal.dart';

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<FriendModel> _friends = [];
  List<FriendModel> _requests = [];
  List<FriendModel> _searchResults = [];
  List<PvpChallengeInvite> _challenges = [];
  final TextEditingController _searchController = TextEditingController();
  Timer? _statusRefreshTimer;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    ChallengeInviteWatcher.instance.challengesNotifier.addListener(_onWatcherChallengesUpdated);
    ChallengeInviteWatcher.instance.start();
    _loadData();
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _loadData(silent: true);
    });
  }

  @override
  void dispose() {
    _statusRefreshTimer?.cancel();
    ChallengeInviteWatcher.instance.challengesNotifier.removeListener(_onWatcherChallengesUpdated);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onWatcherChallengesUpdated() {
    if (!mounted) return;
    setState(() {
      _challenges = ChallengeInviteWatcher.instance.challengesNotifier.value;
    });
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    final friends = await FriendService.getFriends();
    final requests = await FriendService.getFriendRequests();
    final search = await FriendService.searchUsers(_searchController.text);
    final challenges = await FriendService.getMyChallenges();
    if (mounted) {
      setState(() {
        _friends = friends;
        _requests = requests;
        _searchResults = search;
        _challenges = challenges;
        _isLoading = false;
      });
    }
  }

  Future<void> _onSearchChanged(String query) async {
    final results = await FriendService.searchUsers(query);
    if (mounted) {
      setState(() => _searchResults = results);
    }
  }

  Future<void> _acceptRequest(FriendModel user) async {
    HapticService.medium();
    AudioService.playComboHit(2);
    await FriendService.acceptFriendRequest(user.friendshipId ?? user.id);
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã đồng ý kết bạn với ${user.fullName}! 🤝'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _declineRequest(FriendModel user) async {
    HapticService.selection();
    await FriendService.removeFriend(user.friendshipId ?? user.id);
    _loadData();
  }

  void _enterChallengeRoom(PvpChallengeInvite c) {
    final meId = AuthService.currentUser?.id;
    final isChallenger = c.challengerId == meId;
    final opponentId = isChallenger ? c.opponentId : c.challengerId;
    final opponentName = isChallenger ? c.opponentName : c.challengerName;
    final diff = c.difficulty == 'HARD'
        ? GameDifficulty.hard
        : (c.difficulty == 'EASY' ? GameDifficulty.easy : GameDifficulty.medium);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PvpArenaScreen(
          difficulty: diff,
          customRoomCode: c.roomCode,
          customOpponentId: opponentId,
          customOpponentName: opponentName,
          challengeId: c.id,
          wagerGems: c.wagerGems,
        ),
      ),
    ).then((_) => _loadData());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Bạn Bè'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.primary,
          indicatorWeight: 3,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
          tabs: [
            Tab(text: 'Bạn bè (${_friends.length})'),
            Tab(text: 'Kết nối (${_requests.length + _challenges.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : TabBarView(
              controller: _tabController,
              children: [
                _buildFriendsTab(),
                _buildSearchAndRequestsTab(),
              ],
            ),
    );
  }

  Widget _buildFriendsTab() {
    final companionKind = LearnerProfileService.instance.current.mascotKind;
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_challenges.isNotEmpty) ...[
            const Text(
              'Lời mời thách đấu giao hữu',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            ..._challenges.map(_buildChallengeCard),
            const SizedBox(height: 16),
          ],
          ..._friends.map((f) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildUserTile(
                friend: f,
                companionKind: companionKind,
                trailing: f.isAiCompanion
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Nhắn tin cùng ${LearnerProfileService.instance.current.mentor.name}',
                            icon: Icon(Icons.chat_bubble_rounded, color: companionKind.accentColor),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AiMentorScreen()),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Đấu luyện cùng bạn đồng hành',
                            icon: const Icon(Icons.flash_on_rounded, color: Color(0xFFEA580C)),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const PvpArenaScreen(isPracticeBot: true)),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Thách đấu 1v1',
                            icon: const Icon(Icons.flash_on_rounded, color: Color(0xFFEA580C)),
                            onPressed: () => UserProfileModal.show(
                              context,
                              friend: f,
                              onStatusChanged: _loadData,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.more_vert_rounded, color: AppColors.textSecondary),
                            onPressed: () => UserProfileModal.show(
                              context,
                              friend: f,
                              onStatusChanged: _loadData,
                            ),
                          ),
                        ],
                      ),
              ),
            );
          }),
          if (_friends.length <= 1) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.borderCard),
              ),
              child: Column(
                children: [
                  const Text(
                    'Kết nối thêm bạn bè',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Tìm bạn học để cùng giữ chuỗi và đấu giao hữu mỗi ngày.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                    onPressed: () => _tabController.animateTo(1),
                    icon: const Icon(Icons.person_search_rounded, size: 18),
                    label: const Text('Tìm bạn bè'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _declineWithReasonSheet(PvpChallengeInvite c) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Từ chối lời mời của ${c.challengerName}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Chọn lời nhắn phản hồi lịch sự để gửi cho đối thủ:',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              ...ChallengeInviteWatcher.politeDeclineReasons.map(
                (reason) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary),
                  title: Text(reason, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                  onTap: () => Navigator.pop(ctx, reason),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    await FriendService.respondChallenge(challengeId: c.id, accept: false, reason: chosen);
    _loadData();
  }

  Widget _buildChallengeCard(PvpChallengeInvite c) {
    final meId = AuthService.currentUser?.id;
    final isIncoming = c.opponentId == meId && c.status == 'PENDING';
    final isAccepted = c.status == 'ACCEPTED';
    final isWager = c.wagerGems > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isWager ? const Color(0xFFECFEFF) : const Color(0xFFFFF7ED),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isWager ? const Color(0xFF06B6D4) : const Color(0xFFFDBA74),
          width: isWager ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: isWager ? const Color(0xFF0284C7) : const Color(0xFFEA580C),
            child: Icon(
              isWager ? Icons.diamond_rounded : Icons.flash_on_rounded,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isIncoming
                      ? '${c.challengerName} ${isWager ? "thách đấu Cược ${c.wagerGems} 💎" : "thách đấu bạn!"}'
                      : (isAccepted
                          ? 'Trận đấu ${c.roomCode} đã sẵn sàng'
                          : 'Đang chờ ${c.opponentName} nhận lời'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
                const SizedBox(height: 2),
                Text(
                  '${c.gameMode} • ${c.difficulty}${isWager ? " • 💎 CƯỢC ${c.wagerGems} KIM CƯƠNG" : " • Giao hữu"}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isWager ? FontWeight.w700 : FontWeight.normal,
                    color: isWager ? const Color(0xFF0E7490) : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (isIncoming) ...[
            IconButton(
              tooltip: 'Chấp nhận đấu',
              icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF059669), size: 28),
              onPressed: () async {
                final res = await FriendService.respondChallengeDetailed(
                  challengeId: c.id,
                  accept: true,
                );
                if (!mounted) return;
                if (res.invite != null) {
                  _enterChallengeRoom(res.invite!);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(res.error ?? 'Không thể tham gia trận đấu lúc này.'),
                      backgroundColor: AppColors.error,
                    ),
                  );
                  _loadData();
                }
              },
            ),
            IconButton(
              tooltip: 'Từ chối lịch sự',
              icon: const Icon(Icons.cancel_rounded, color: AppColors.textSecondary, size: 26),
              onPressed: () => _declineWithReasonSheet(c),
            ),
          ] else if (isAccepted)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isWager ? const Color(0xFF0284C7) : const Color(0xFFEA580C),
                foregroundColor: Colors.white,
              ),
              onPressed: () => _enterChallengeRoom(c),
              child: const Text('Vào đấu'),
            )
          else
            TextButton(
              onPressed: () async {
                await FriendService.cancelChallenge(c.id);
                if (mounted) _loadData();
              },
              child: const Text('Hủy', style: TextStyle(color: AppColors.textSecondary)),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchAndRequestsTab() {
    final companionKind = LearnerProfileService.instance.current.mascotKind;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Tìm theo tên, email hoặc mã học viên...',
            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: const BorderSide(color: AppColors.borderCard),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_requests.isNotEmpty) ...[
          Text(
            'Lời mời kết bạn (${_requests.length})',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          ..._requests.map((req) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderCard),
                ),
                child: Row(
                  children: [
                    RankAvatarFrame(
                      tier: req.currentRank,
                      size: 46,
                      avatarId: req.avatarId,
                      showBadge: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(req.fullName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          Text('${req.currentRank.badge} Bậc ${req.currentRank.label} • ${req.rankPoints} RP',
                              style: TextStyle(fontSize: 12, color: req.currentRank.color, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF10B981), size: 28),
                      onPressed: () => _acceptRequest(req),
                    ),
                    IconButton(
                      icon: const Icon(Icons.cancel_rounded, color: AppColors.textSecondary, size: 26),
                      onPressed: () => _declineRequest(req),
                    ),
                  ],
                ),
              )),
          const Divider(height: 24),
        ],
        Text(
          _searchController.text.isNotEmpty ? 'Kết quả tìm kiếm' : 'Gợi ý bạn học',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 10),
        if (_searchResults.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'Chưa tìm thấy học viên nào khác đang hoạt động.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
          )
        else
          ..._searchResults.map((user) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildUserTile(
                  friend: user,
                  companionKind: companionKind,
                  trailing: _buildAddFriendButton(user),
                ),
              )),
      ],
    );
  }

  Widget _buildUserTile({
    required FriendModel friend,
    required MascotKind companionKind,
    Widget? trailing,
  }) {
    return Material(
      color: friend.isAiCompanion ? companionKind.subtleBg : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: friend.isAiCompanion ? companionKind.accentColor.withOpacity(0.45) : AppColors.borderCard,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => UserProfileModal.show(context, friend: friend, onStatusChanged: _loadData),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (friend.isAiCompanion)
                SpellieMascotWidget(
                  kind: companionKind,
                  pose: MascotPose.greeting,
                  size: 48,
                  animateFloat: false,
                )
              else
                RankAvatarFrame(
                  tier: friend.currentRank,
                  size: 48,
                  avatarId: friend.avatarId,
                  avatarUrl: friend.avatarUrl,
                  initialLetter: friend.fullName,
                  showBadge: true,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      friend.fullName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!friend.isAiCompanion &&
                        friend.equippedTitle != null &&
                        friend.equippedTitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFCD34D)),
                        ),
                        child: Text(
                          '🏅 ${friend.equippedTitle}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF92400E),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      friend.isAiCompanion
                          ? 'Người bạn đồng hành • Sẵn sàng luyện tập'
                          : 'Bậc ${friend.currentRank.label} • ${friend.rankPoints} điểm',
                      style: TextStyle(
                        fontSize: 12,
                        color: friend.isAiCompanion ? companionKind.accentColor : friend.currentRank.color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!friend.isAiCompanion) ...[
                      const SizedBox(height: 3),
                      Text(
                        friend.isBusyInMatch
                            ? '⚔️ Đang đấu trận khác (Bận)'
                            : (friend.isBusyPracticing
                                ? '🎙️ Đang luyện tập (Bận)'
                                : (friend.isPresenceOnline ? '● Trực tuyến' : '○ Ngoại tuyến')),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: friend.isBusyInMatch
                              ? const Color(0xFFDC2626)
                              : (friend.isBusyPracticing
                                  ? const Color(0xFFD97706)
                                  : (friend.isPresenceOnline
                                      ? const Color(0xFF059669)
                                      : AppColors.textSecondary)),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddFriendButton(FriendModel user) {
    if (user.status == FriendStatus.accepted) {
      return const Chip(
        label: Text('Bạn bè', style: TextStyle(fontSize: 11, color: Color(0xFF10B981), fontWeight: FontWeight.bold)),
        backgroundColor: Color(0xFFECFDF5),
        padding: EdgeInsets.zero,
      );
    }
    if (user.status == FriendStatus.pending) {
      return const Chip(
        label: Text('Đã gửi', style: TextStyle(fontSize: 11, color: Color(0xFFD97706))),
        backgroundColor: Color(0xFFFFFBEB),
        padding: EdgeInsets.zero,
      );
    }
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primarySubtle,
        foregroundColor: AppColors.primary,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () async {
        HapticService.selection();
        await FriendService.sendFriendRequest(user.id);
        _loadData();
      },
      child: const Text('Kết bạn', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    );
  }
}
