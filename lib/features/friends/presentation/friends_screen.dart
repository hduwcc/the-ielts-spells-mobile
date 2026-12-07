import '../../../core/widgets/illustrated_surface.dart';
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_skeleton.dart';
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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;
  List<FriendModel> _friends = [];
  List<FriendModel> _requests = [];
  List<FriendModel> _searchResults = [];
  List<PvpChallengeInvite> _challenges = [];
  final TextEditingController _searchController = TextEditingController();
  Timer? _statusRefreshTimer;
  bool _isLoading = true;
  bool _isLoadingData = false;
  bool _active = true;
  Timer? _searchDebounce;
  CancelToken? _searchCancel;
  int _searchRevision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 2, vsync: this);
    ChallengeInviteWatcher.instance.challengesNotifier
        .addListener(_onWatcherChallengesUpdated);
    ChallengeInviteWatcher.instance.start();
    _loadData();
    _statusRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_active && ModalRoute.of(context)?.isCurrent == true) {
        _loadData(silent: true);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebounce?.cancel();
    _searchCancel?.cancel();
    _statusRefreshTimer?.cancel();
    ChallengeInviteWatcher.instance.challengesNotifier
        .removeListener(_onWatcherChallengesUpdated);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) {
      _searchDebounce?.cancel();
      _searchCancel?.cancel();
      _searchRevision++;
    }
    if (_active) unawaited(_loadData(silent: true));
  }

  void _onWatcherChallengesUpdated() {
    if (!mounted) return;
    setState(() {
      _challenges = ChallengeInviteWatcher.instance.challengesNotifier.value;
    });
  }

  Future<void> _loadData({bool silent = false}) async {
    if (_isLoadingData || !mounted) return;
    _isLoadingData = true;
    try {
      if (!silent) {
        setState(() => _isLoading = true);
      }
      final friendsFuture = FriendService.getFriendLists();
      final challengesFuture = silent
          ? Future.value(
              ChallengeInviteWatcher.instance.challengesNotifier.value)
          : FriendService.getMyChallenges();

      final results = await Future.wait<dynamic>([
        friendsFuture,
        challengesFuture,
      ]);

      if (mounted) {
        setState(() {
          final lists = results[0] as ({
            List<FriendModel> friends,
            List<FriendModel> requests
          });
          _friends = lists.friends;
          _requests = lists.requests;
          _challenges = results[1] as List<PvpChallengeInvite>;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && !silent) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Chưa tải được danh sách bạn bè. Vui lòng thử lại.')));
      }
    } finally {
      _isLoadingData = false;
      if (mounted && _isLoading) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    _searchCancel?.cancel();
    final revision = ++_searchRevision;
    if (query.trim().isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 300), () async {
      final token = CancelToken();
      _searchCancel = token;
      final results =
          await FriendService.searchUsers(query, cancelToken: token);
      if (mounted && _active && revision == _searchRevision) {
        setState(() => _searchResults = results);
      }
    });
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
        : (c.difficulty == 'EASY'
            ? GameDifficulty.easy
            : GameDifficulty.medium);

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
    final c = AppColors.of(context);
    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: c.textPrimary,
          elevation: 0,
          title: const Text(
            'Bạn bè',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Tìm & thêm bạn bè',
              icon: const Icon(Icons.person_add_alt_1_outlined),
              onPressed: () => _tabController.animateTo(1),
            ),
            IconButton(
              tooltip: 'Làm mới',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loadData,
            ),
          ],
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (_, __) {
                  final idx = _tabController.index;
                  Widget pill(int tabIndex, String text) {
                    final selected = idx == tabIndex;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => _tabController.animateTo(tabIndex),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                              vertical: 9, horizontal: 10),
                          decoration: BoxDecoration(
                            color: selected ? c.primaryAction : c.surface,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(
                              color: selected ? c.primaryAction : c.borderSoft,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: c.primaryAction
                                          .withValues(alpha: 0.24),
                                      blurRadius: 8,
                                      offset: const Offset(0, 3),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                text,
                                maxLines: 1,
                                style: TextStyle(
                                  color: selected
                                      ? Colors.white
                                      : c.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  return Row(
                    children: [
                      pill(0, 'Bạn bè (${_friends.length})'),
                      const SizedBox(width: 10),
                      pill(1, 'Kết nối (${_requests.length + _challenges.length})'),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Column(
                        children: [
                          AppSkeletonBox(
                              height: 68,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(16))),
                          SizedBox(height: 12),
                          AppSkeletonBox(
                              height: 68,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(16))),
                          SizedBox(height: 12),
                          AppSkeletonBox(
                              height: 68,
                              borderRadius:
                                  BorderRadius.all(Radius.circular(16))),
                        ],
                      ),
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildFriendsTab(),
                        _buildSearchAndRequestsTab(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFriendsTab() {
    final c = AppColors.of(context);
    final companionKind = LearnerProfileService.instance.current.mascotKind;
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          // Search trigger pill matching design (taps switch directly to Kết nối tab search)
          GestureDetector(
            onTap: () => _tabController.animateTo(1),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.borderSoft),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: c.textMuted, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tìm bạn theo tên, ID...',
                      style: TextStyle(color: c.textMuted, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_challenges.isNotEmpty) ...[
            Text(
              'Lời mời thách đấu giao hữu',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary),
            ),
            const SizedBox(height: 8),
            ..._challenges.map(_buildChallengeCard),
            const SizedBox(height: 14),
          ],
          ..._friends.map((f) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildUserTile(
                friend: f,
                companionKind: companionKind,
                trailing: f.isAiCompanion
                    ? PopupMenuButton<String>(
                        tooltip: 'Thao tác với bạn đồng hành',
                        icon:
                            Icon(Icons.more_horiz_rounded, color: c.textMuted),
                        onSelected: (action) => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => action == 'mentor'
                                    ? const AiMentorScreen()
                                    : const PvpArenaScreen(
                                        isPracticeBot: true))),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'mentor',
                              child: Text(
                                  'Học cùng ${LearnerProfileService.instance.current.mentor.name}')),
                          const PopupMenuItem(
                              value: 'practice', child: Text('Đấu luyện 1v1')),
                        ],
                      )
                    : PopupMenuButton<String>(
                        tooltip: 'Thao tác với bạn bè',
                        icon:
                            Icon(Icons.more_horiz_rounded, color: c.textMuted),
                        onSelected: (action) async {
                          if (action == 'challenge') {
                            UserProfileModal.show(context,
                                friend: f, onStatusChanged: _loadData);
                          } else {
                            final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                        title: const Text('Hủy kết bạn?'),
                                        content: Text(
                                            'Hủy kết bạn với ${f.fullName}?'),
                                        actions: [
                                          TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, false),
                                              child: const Text('Giữ lại')),
                                          FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, true),
                                              child: const Text('Hủy kết bạn'))
                                        ]));
                            if (confirmed != true || !mounted) return;
                            final ok = await FriendService.removeFriend(
                                f.friendshipId ?? f.id);
                            if (!mounted) return;
                            if (ok) {
                              await _loadData();
                            } else {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text(
                                          'Chưa hủy được kết bạn. Vui lòng thử lại.')));
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'challenge', child: Text('Thách đấu 1v1')),
                          PopupMenuItem(
                              value: 'remove', child: Text('Hủy kết bạn')),
                        ],
                      ),
              ),
            );
          }),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Gợi ý kết bạn',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _tabController.animateTo(1),
                child: Text(
                  'Xem thêm >',
                  style: TextStyle(
                    color: c.primaryAction,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (_requests.isNotEmpty)
            Row(
              children: [
                for (final req in _requests.take(3)) ...[
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.borderSoft),
                      ),
                      child: Column(
                        children: [
                          RankAvatarFrame(
                            tier: req.currentRank,
                            size: 42,
                            avatarId: req.avatarId,
                            avatarUrl: req.avatarUrl,
                            initialLetter: req.fullName,
                            showBadge: false,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            req.fullName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 28,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: c.accentSoft,
                                foregroundColor: c.primaryAction,
                                elevation: 0,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: () => _acceptRequest(req),
                              child: const Text('Kết bạn',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            )
          else
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.borderSoft),
              ),
              child: Row(
                children: [
                  Image.asset(
                    StudyArt.utilFriends,
                    width: 38,
                    height: 38,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Tìm thêm bạn học để so tài 1v1 và giữ chuỗi mỗi ngày.',
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primaryAction,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => _tabController.animateTo(1),
                    child: const Text('Tìm bạn',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _declineWithReasonSheet(PvpChallengeInvite invite) async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Từ chối lời mời của ${invite.challengerName}',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Chọn lời nhắn phản hồi lịch sự để gửi cho đối thủ:',
                  style: TextStyle(fontSize: 12.5, color: c.textMuted),
                ),
                const SizedBox(height: 12),
                ...ChallengeInviteWatcher.politeDeclineReasons.map(
                  (reason) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.chat_bubble_outline_rounded,
                        color: c.accentStrong),
                    title: Text(reason,
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary)),
                    onTap: () => Navigator.pop(ctx, reason),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen == null || !mounted) return;
    await FriendService.respondChallenge(
        challengeId: invite.id, accept: false, reason: chosen);
    _loadData();
  }

  Widget _buildChallengeCard(PvpChallengeInvite invite) {
    final c = AppColors.of(context);
    final meId = AuthService.currentUser?.id;
    final isIncoming = invite.opponentId == meId && invite.status == 'PENDING';
    final isAccepted = invite.status == 'ACCEPTED';
    final isWager = invite.wagerGems > 0;
    final accent = isWager ? c.info : c.warning;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: c.isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent.withValues(alpha: isWager ? 0.65 : 0.45),
          width: isWager ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: accent,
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
                      ? '${invite.challengerName} ${isWager ? "thách đấu Cược ${invite.wagerGems} 💎" : "thách đấu bạn!"}'
                      : (isAccepted
                          ? 'Trận đấu ${invite.roomCode} đã sẵn sàng'
                          : 'Đang chờ ${invite.opponentName} nhận lời'),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: c.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '${invite.gameMode} • ${invite.difficulty}${isWager ? " • 💎 CƯỢC ${invite.wagerGems} KIM CƯƠNG" : " • Giao hữu"}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isWager ? FontWeight.w700 : FontWeight.normal,
                    color: isWager ? c.info : c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (isIncoming) ...[
            IconButton(
              tooltip: 'Chấp nhận đấu',
              icon:
                  Icon(Icons.check_circle_rounded, color: c.success, size: 28),
              onPressed: () async {
                final res = await FriendService.respondChallengeDetailed(
                  challengeId: invite.id,
                  accept: true,
                );
                if (!mounted) return;
                if (res.invite != null) {
                  _enterChallengeRoom(res.invite!);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          res.error ?? 'Không thể tham gia trận đấu lúc này.'),
                      backgroundColor: c.error,
                    ),
                  );
                  _loadData();
                }
              },
            ),
            IconButton(
              tooltip: 'Từ chối lịch sự',
              icon: Icon(Icons.cancel_rounded, color: c.textMuted, size: 26),
              onPressed: () => _declineWithReasonSheet(invite),
            ),
          ] else if (isAccepted)
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: Colors.white,
              ),
              onPressed: () => _enterChallengeRoom(invite),
              child: const Text('Vào đấu'),
            )
          else
            TextButton(
              onPressed: () async {
                await FriendService.cancelChallenge(invite.id);
                if (mounted) _loadData();
              },
              child: Text('Hủy', style: TextStyle(color: c.textMuted)),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchAndRequestsTab() {
    final c = AppColors.of(context);
    final companionKind = LearnerProfileService.instance.current.mascotKind;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          style: TextStyle(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: 'Tìm theo tên, email hoặc mã học viên...',
            prefixIcon: Icon(Icons.search_rounded, color: c.textMuted),
            filled: true,
            fillColor: c.surface,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: c.borderCard),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: c.borderCard),
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_requests.isNotEmpty) ...[
          Text(
            'Lời mời kết bạn (${_requests.length})',
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: c.textPrimary),
          ),
          const SizedBox(height: 10),
          ..._requests.map((req) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: c.borderCard),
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
                          Text(req.fullName,
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: c.textPrimary)),
                          Text(
                              '${req.currentRank.badge} Bậc ${req.currentRank.label} • ${req.rankPoints} RP',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: req.currentRank.color,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.check_circle_rounded,
                          color: c.success, size: 28),
                      onPressed: () => _acceptRequest(req),
                    ),
                    IconButton(
                      icon: Icon(Icons.cancel_rounded,
                          color: c.textMuted, size: 26),
                      onPressed: () => _declineRequest(req),
                    ),
                  ],
                ),
              )),
          Divider(height: 24, color: c.borderSoft),
        ],
        Text(
          _searchController.text.isNotEmpty
              ? 'Kết quả tìm kiếm'
              : 'Gợi ý bạn học',
          style: TextStyle(
              fontSize: 15, fontWeight: FontWeight.w700, color: c.textPrimary),
        ),
        const SizedBox(height: 10),
        if (_searchResults.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: Text(
                'Chưa tìm thấy học viên nào khác đang hoạt động.',
                style: TextStyle(color: c.textMuted, fontSize: 13),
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
    final c = AppColors.of(context);
    return Material(
      color: friend.isAiCompanion
          ? (c.isDark
              ? companionKind.accentColor.withValues(alpha: 0.14)
              : companionKind.subtleBg)
          : c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: friend.isAiCompanion
              ? companionKind.accentColor.withValues(alpha: 0.45)
              : c.borderCard,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => UserProfileModal.show(context,
            friend: friend, onStatusChanged: _loadData),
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
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: c.textPrimary),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!friend.isAiCompanion &&
                        friend.equippedTitle != null &&
                        friend.equippedTitle!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.goldSoft,
                          borderRadius: BorderRadius.circular(8),
                          border:
                              Border.all(color: c.gold.withValues(alpha: 0.4)),
                        ),
                        child: Text(
                          '🏅 ${friend.equippedTitle}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.gold,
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
                        color: friend.isAiCompanion
                            ? companionKind.accentColor
                            : friend.currentRank.color,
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
                                : (friend.isPresenceOnline
                                    ? '● Trực tuyến'
                                    : '○ Ngoại tuyến')),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: friend.isBusyInMatch
                              ? c.error
                              : (friend.isBusyPracticing
                                  ? c.warning
                                  : (friend.isPresenceOnline
                                      ? c.success
                                      : c.textMuted)),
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
    final c = AppColors.of(context);
    if (user.status == FriendStatus.accepted) {
      return Chip(
        label: Text('Bạn bè',
            style: TextStyle(
                fontSize: 11, color: c.success, fontWeight: FontWeight.w700)),
        backgroundColor: c.success.withValues(alpha: 0.14),
        padding: EdgeInsets.zero,
      );
    }
    if (user.status == FriendStatus.pending) {
      return Chip(
        label: Text('Đã gửi', style: TextStyle(fontSize: 11, color: c.warning)),
        backgroundColor: c.warning.withValues(alpha: 0.14),
        padding: EdgeInsets.zero,
      );
    }
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: c.accentSoft,
        foregroundColor: c.accentStrong,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(76, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: () async {
        HapticService.selection();
        await FriendService.sendFriendRequest(user.id);
        _loadData();
      },
      child: const Text('Kết bạn',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}
