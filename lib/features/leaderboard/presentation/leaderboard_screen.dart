import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../friends/models/friend_model.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../friends/presentation/user_profile_modal.dart';
import '../../friends/services/friend_service.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../mini_games/services/pvp_rank_service.dart';

class _LeaderboardEntry {
  final String id;
  final String name;
  final int score;
  final int rank;
  final String? avatarUrl;
  final String? avatarId;
  final String? equippedTitle;
  final PvpRankTier tier;
  final bool isMe;
  final FriendModel? peerModel;

  const _LeaderboardEntry({
    required this.id,
    required this.name,
    required this.score,
    required this.rank,
    this.avatarUrl,
    this.avatarId,
    this.equippedTitle,
    this.tier = PvpRankTier.bronze,
    this.isMe = false,
    this.peerModel,
  });
}

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

enum _LeaderboardScopeTab {
  centerGlobal,
  enrolledClass,
  pvpArena,
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  _LeaderboardScopeTab _tab = _LeaderboardScopeTab.centerGlobal;

  List<_LeaderboardEntry> _globalEntries = [];
  List<_LeaderboardEntry> _courseEntries = [];
  List<_LeaderboardEntry> _pvpEntries = [];

  String _weekStartDate = '';
  String _courseLabel = '';
  bool _hasEnrolledClass = false;
  bool _weeklyRewardClaimed = false;
  bool _claimingReward = false;
  bool _loading = true;
  String? _error;
  Future<void>? _pending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _currentWeekKey() {
    if (_weekStartDate.isNotEmpty) return _weekStartDate;
    final now = DateUtils.dateOnly(DateTime.now());
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return '${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
  }

  static int rewardGemsForRank(int rank) {
    if (rank == 1) return 100;
    if (rank <= 3) return 60;
    if (rank <= 10) return 35;
    return 0;
  }

  static String rewardBonusTextForRank(int rank) {
    if (rank == 1) return '+100 💎 & +1 🛡️ Khiên chuỗi';
    if (rank <= 3) return '+60 💎 & +1 🔍 Gợi ý 1v1';
    if (rank <= 10) return '+35 💎 Quà Top 10 tuần';
    return 'Vào Top 10 để mở khóa thưởng Gems tuần';
  }

  List<_LeaderboardEntry> _parseXpLeaderboard(Map<String, dynamic> data) {
    final rawList = data['leaderboard'];
    if (rawList is! List) return const [];
    final items = <_LeaderboardEntry>[];
    for (var i = 0; i < rawList.length; i++) {
      final m = Map<String, dynamic>.from(rawList[i] as Map);
      final name = (m['name'] ?? m['fullName'] ?? 'Học viên').toString();
      final xp = (m['xp'] as num?)?.toInt() ?? 0;
      final rank = (m['rank'] as num?)?.toInt() ?? (i + 1);
      final isMe = m['isMe'] == true ||
          (AuthService.currentUser?.id != null &&
              m['id']?.toString() == AuthService.currentUser!.id);
      items.add(_LeaderboardEntry(
        id: (m['id'] ?? 'xp_$i').toString(),
        name: name.replaceAll(' (Tôi)', ''),
        score: xp,
        rank: rank,
        avatarUrl: m['avatarUrl']?.toString(),
        avatarId: m['avatarId']?.toString(),
        equippedTitle: m['equippedTitle']?.toString(),
        isMe: isMe,
      ));
    }
    items.sort((a, b) => a.rank.compareTo(b.rank));
    return items;
  }

  Future<void> _load() =>
      _pending ??= _fetch().whenComplete(() => _pending = null);

  Future<void> _fetch() async {
    final generation = SessionScope.generation;
    try {
      final prefs = await SharedPreferences.getInstance();
      final user = AuthService.currentUser;

      Map<String, dynamic> globalRaw;
      Map<String, dynamic> courseRaw;
      List<FriendModel> pvpPlayers = [];

      if (AuthService.isAuthenticated) {
        final results = await Future.wait<dynamic>([
          ApiClient.getLeaderboard(scope: 'GLOBAL'),
          ApiClient.getLeaderboard(scope: 'COURSE'),
          FriendService.getRealLeaderboard(),
          EconomyService.instance.loadWallet(),
        ]);
        globalRaw = Map<String, dynamic>.from(results[0] as Map);
        courseRaw = Map<String, dynamic>.from(results[1] as Map);
        pvpPlayers = List<FriendModel>.from(results[2] as List);
        pvpPlayers.sort((a, b) => b.rankPoints.compareTo(a.rankPoints));
      } else {
        await EconomyService.instance.loadWallet(syncRemote: false);
        final fallbackXp =
            prefs.getInt('student_total_xp') ?? user?.totalXp ?? 0;
        final fallbackName = user?.fullName ?? 'Bạn (Học viên)';
        final fallbackEntry = {
          'rank': 1,
          'name': fallbackName,
          'xp': fallbackXp,
          'isMe': true,
        };
        globalRaw = {
          'weekStartDate': _currentWeekKey(),
          'leaderboard': [fallbackEntry],
        };
        courseRaw = {
          'courseName': user?.enrolledCourseName ?? 'Chưa tham gia lớp học',
          'hasEnrolledClass': user?.enrolledCourseCode != null,
          'weekStartDate': _currentWeekKey(),
          'leaderboard': [fallbackEntry],
        };
      }

      if (!mounted || generation != SessionScope.generation) return;

      final weekKey = (globalRaw['weekStartDate']?.toString() ?? '').trim();
      final effectiveWeek = weekKey.isNotEmpty ? weekKey : _currentWeekKey();
      final claimedKey =
          SessionScope.scopedKey('weekly_lb_reward_claimed_$effectiveWeek');
      final claimed = prefs.getBool(claimedKey) ?? false;

      final pvpMapped = <_LeaderboardEntry>[
        for (var i = 0; i < pvpPlayers.length; i++)
          _LeaderboardEntry(
            id: pvpPlayers[i].id,
            name: pvpPlayers[i].fullName,
            score: pvpPlayers[i].rankPoints,
            rank: i + 1,
            avatarUrl: pvpPlayers[i].avatarUrl,
            avatarId: pvpPlayers[i].avatarId,
            equippedTitle: pvpPlayers[i].equippedTitle,
            tier: pvpPlayers[i].currentRank,
            isMe: pvpPlayers[i].id == user?.id,
            peerModel: pvpPlayers[i],
          ),
      ];

      setState(() {
        _weekStartDate = effectiveWeek;
        _weeklyRewardClaimed = claimed;
        _hasEnrolledClass = courseRaw['hasEnrolledClass'] == true;
        _courseLabel = (courseRaw['courseName']?.toString() ?? '').trim();
        _globalEntries = _parseXpLeaderboard(globalRaw);
        _courseEntries = _parseXpLeaderboard(courseRaw);
        _pvpEntries = pvpMapped;
        _error = null;
      });
    } catch (_) {
      if (mounted && generation == SessionScope.generation) {
        setState(
            () => _error = 'Chưa tải được bảng xếp hạng. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<_LeaderboardEntry> get _activeEntries {
    switch (_tab) {
      case _LeaderboardScopeTab.centerGlobal:
        return _globalEntries;
      case _LeaderboardScopeTab.enrolledClass:
        return _courseEntries;
      case _LeaderboardScopeTab.pvpArena:
        return _pvpEntries;
    }
  }

  int? get _myGlobalRank {
    final mine = _globalEntries.where((e) => e.isMe).firstOrNull;
    return mine?.rank;
  }

  Future<void> _claimWeeklyTop10Reward() async {
    final rank = _myGlobalRank;
    if (rank == null || rank > 10 || _weeklyRewardClaimed || _claimingReward) {
      return;
    }
    setState(() => _claimingReward = true);
    try {
      final gems = rewardGemsForRank(rank);
      final week = _currentWeekKey();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(
          SessionScope.scopedKey('weekly_lb_reward_claimed_$week'), true);

      await EconomyService.instance.applyLevelUpGift(
        gems: gems,
        freezeShields: rank == 1 ? 1 : 0,
        arenaHints: (rank >= 2 && rank <= 3) ? 1 : 0,
      );

      HapticService.medium();
      AudioService.playLevelUp();

      if (!mounted) return;
      setState(() {
        _weeklyRewardClaimed = true;
        _claimingReward = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '🎉 Đã nhận thưởng Top $rank BXH Toàn trung tâm: ${rewardBonusTextForRank(rank)}'),
          backgroundColor: AppColors.primary,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted && _claimingReward) {
        setState(() => _claimingReward = false);
      }
    }
  }

  void _openTop10RewardInfoSheet(AppSemanticColors c) {
    final myRank = _myGlobalRank;
    final eligible = myRank != null && myRank <= 10;
    showModalBottomSheet(
      context: context,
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
                    color: c.borderSoft,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Image.asset(
                    StudyArt.lbGift,
                    width: 42,
                    height: 42,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Phần thưởng Top 10 Hàng tuần',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Phạm vi áp dụng: BXH XP Toàn trung tâm',
                          style: TextStyle(
                            color: c.primaryAction,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final tier in const [
                (badge: '🥇 Top 1', reward: '+100 💎 & +1 🛡️ Khiên chuỗi'),
                (badge: '🥈 Top 2 – 3', reward: '+60 💎 & +1 🔍 Gợi ý 1v1'),
                (badge: '🏅 Top 4 – 10', reward: '+35 💎'),
              ])
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.borderSoft),
                  ),
                  child: Row(
                    children: [
                      Text(
                        tier.badge,
                        style: TextStyle(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        tier.reward,
                        style: TextStyle(
                          color: c.accentStrong,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                'Thứ hạng được tính dựa trên tổng XP toàn trung tâm The IELTS Spells (bảng "Toàn trung tâm"). Bảng "Lớp học" giúp bạn theo dõi thi đua riêng cùng bạn bè trong lớp.',
                style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: (eligible && !_weeklyRewardClaimed)
                      ? c.primaryAction
                      : c.surfaceMuted,
                  foregroundColor: (eligible && !_weeklyRewardClaimed)
                      ? Colors.white
                      : c.textMuted,
                  minimumSize: const Size(double.infinity, 46),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: (eligible && !_weeklyRewardClaimed)
                    ? () {
                        Navigator.pop(ctx);
                        _claimWeeklyTop10Reward();
                      }
                    : () => Navigator.pop(ctx),
                child: Text(
                  _weeklyRewardClaimed
                      ? 'Đã nhận thưởng tuần này'
                      : (eligible
                          ? 'Nhận quà Top $myRank (+${rewardGemsForRank(myRank)} 💎)'
                          : 'Đóng'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatScore(int v) {
    final s = v.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final left = s.length - i;
      if (i > 0 && left % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final entries = _activeEntries;
    final isPvp = _tab == _LeaderboardScopeTab.pvpArena;
    final unit = isPvp ? 'RP' : 'XP';

    final String scopeSubtitle;
    if (_tab == _LeaderboardScopeTab.centerGlobal) {
      scopeSubtitle =
          'Phạm vi: Toàn trung tâm The IELTS Spells • Xếp hạng XP tuần';
    } else if (_tab == _LeaderboardScopeTab.enrolledClass) {
      scopeSubtitle = _hasEnrolledClass
          ? 'Phạm vi: $_courseLabel • Thi đua trong lớp'
          : 'Phạm vi: Lớp học của bạn (chưa ghi danh lớp)';
    } else {
      scopeSubtitle = 'Phạm vi: Toàn trung tâm • Điểm xếp hạng Đấu trường 1v1';
    }

    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: c.textPrimary,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'Bảng xếp hạng',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: 'Bạn bè',
              icon: const Icon(Icons.people_outline_rounded),
              onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const FriendsScreen()))
                  .then((_) => _load()),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              // 1. 3-tab Scope Pill Selector (Toàn trung tâm | Lớp học | Đấu trường 1v1)
              Row(
                children: [
                  _scopePill(
                    c,
                    tab: _LeaderboardScopeTab.centerGlobal,
                    label: 'Toàn trung tâm',
                  ),
                  const SizedBox(width: 7),
                  _scopePill(
                    c,
                    tab: _LeaderboardScopeTab.enrolledClass,
                    label: 'Lớp học',
                  ),
                  const SizedBox(width: 7),
                  _scopePill(
                    c,
                    tab: _LeaderboardScopeTab.pvpArena,
                    label: 'Đấu trường 1v1',
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  scopeSubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: c.textMuted,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (_loading) const LinearProgressIndicator(),
              if (_error != null)
                TextButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh),
                  label: Text(_error!),
                ),

              // 2. Pastel Podium Stage for Top 3 (matching Image 4 screen 3)
              if (entries.isNotEmpty) ...[
                _podiumStage(c, entries, unit),
                const SizedBox(height: 14),
              ],

              // 3. PvP Arena CTA Card when viewing Đấu trường 1v1 tab
              if (isPvp) ...[
                ValueListenableBuilder<EconomyWallet>(
                  valueListenable: EconomyService.instance.walletNotifier,
                  builder: (context, wallet, _) {
                    final tier = PvpRankTier.fromPoints(wallet.pvpRankPoints);
                    final idx = _pvpEntries.indexWhere((p) => p.isMe);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.accentSoft,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: c.primaryAction.withValues(alpha: 0.25)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${tier.label} · ${wallet.pvpRankPoints} RP',
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${idx < 0 ? 'Chưa vào top' : 'Vị trí #${idx + 1}'} · ${wallet.pvpWins} thắng / ${wallet.pvpWins + wallet.pvpLosses} trận',
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: c.primaryAction,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const PvpArenaScreen()),
                            ).then((_) => _load()),
                            icon: const Icon(Icons.sports_martial_arts_rounded,
                                size: 17),
                            label: const Text('Đấu 1v1',
                                style: TextStyle(fontSize: 12.5)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],

              // 4. Remaining Ranked Rows (from #4 onward, or all if <4)
              if (entries.isEmpty && !_loading)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Chưa có dữ liệu xếp hạng. Kéo xuống để tải lại.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted),
                  ),
                )
              else
                for (final entry in (entries.length > 3 ? entries.skip(3) : const <_LeaderboardEntry>[]))
                  _rankRow(c, entry, unit),

              const SizedBox(height: 12),

              // 5. Top 10 Weekly Reward Banner Card (explicitly scoped to Toàn trung tâm)
              _buildTop10RewardBanner(c),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scopePill(
    AppSemanticColors c, {
    required _LeaderboardScopeTab tab,
    required String label,
  }) {
    final selected = _tab == tab;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticService.selection();
          setState(() => _tab = tab);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? c.primaryAction : c.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? c.primaryAction : c.borderSoft,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: c.primaryAction.withValues(alpha: 0.22),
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
                label,
                maxLines: 1,
                style: TextStyle(
                  color: selected ? Colors.white : c.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _podiumStage(
    AppSemanticColors c,
    List<_LeaderboardEntry> entries,
    String unit,
  ) {
    final top = entries.take(3).toList();
    final order =
        top.length == 3 ? [1, 0, 2] : List.generate(top.length, (i) => i);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: c.isDark
              ? c.border
              : const Color(0xFFF7CEE0).withValues(alpha: 0.85),
        ),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black26
                : c.primaryAction.withValues(alpha: 0.10),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          children: [
            Positioned.fill(
              child: Image.asset(
                StudyArt.achievementHeroBg,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
              ),
            ),
            if (c.isDark)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1F1133).withValues(alpha: 0.56),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final i in order) ...[
                    Expanded(
                      child: GestureDetector(
                        onTap: top[i].peerModel != null
                            ? () => UserProfileModal.show(context,
                                friend: top[i].peerModel!,
                                onStatusChanged: _load)
                            : null,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (i == 0)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 3),
                                child: Icon(
                                  Icons.workspace_premium_rounded,
                                  color: Color(0xFFF5B727),
                                  size: 24,
                                ),
                              ),
                            RankAvatarFrame(
                              tier: top[i].tier,
                              avatarId: top[i].avatarId,
                              avatarUrl: top[i].avatarUrl,
                              initialLetter: top[i].name,
                              size: i == 0 ? 54 : 44,
                              showBadge: false,
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: Text(
                                top[i].isMe
                                    ? '${top[i].name} (Bạn)'
                                    : top[i].name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: c.isDark
                                      ? c.textPrimary
                                      : const Color(0xFF2B1222),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              unit == 'RP'
                                  ? '#${i + 1} · ${_formatScore(top[i].score)} RP'
                                  : '${_formatScore(top[i].score)} $unit',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.tabularStyle(
                                TextStyle(
                                  color: c.isDark
                                      ? c.textMuted
                                      : const Color(0xFF6B3E5A),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: i == 0 ? 64 : (i == 1 ? 46 : 38),
                              width: double.infinity,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: i == 0
                                      ? const [
                                          Color(0xFFFFD86A),
                                          Color(0xFFF3AA28),
                                        ]
                                      : (i == 1
                                          ? const [
                                              Color(0xFFD5B7EE),
                                              Color(0xFFB38AD8),
                                            ]
                                          : const [
                                              Color(0xFFF8BA8F),
                                              Color(0xFFE38E60),
                                            ]),
                                ),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(14),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (i != order.last) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _rankRow(
    AppSemanticColors c,
    _LeaderboardEntry entry,
    String unit,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: entry.isMe ? c.accentSoft : c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: entry.isMe
              ? c.primaryAction.withValues(alpha: 0.45)
              : c.borderSoft,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: entry.peerModel != null
            ? () => UserProfileModal.show(context,
                friend: entry.peerModel!, onStatusChanged: _load)
            : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                child: Text(
                  '${entry.rank}',
                  style: AppTypography.tabularStyle(
                    TextStyle(
                      color: entry.isMe ? c.primaryAction : c.textMuted,
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
              RankAvatarFrame(
                tier: entry.tier,
                avatarId: entry.avatarId,
                avatarUrl: entry.avatarUrl,
                initialLetter: entry.name,
                size: 38,
                showBadge: false,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${entry.name}${entry.isMe ? ' (Bạn)' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    if (entry.equippedTitle != null &&
                        entry.equippedTitle!.trim().isNotEmpty)
                      Text(
                        entry.equippedTitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.accentStrong,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${_formatScore(entry.score)} $unit',
                style: AppTypography.tabularStyle(
                  TextStyle(
                    color: entry.isMe ? c.primaryAction : c.textMuted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTop10RewardBanner(AppSemanticColors c) {
    final myRank = _myGlobalRank;
    final canClaim = myRank != null && myRank <= 10 && !_weeklyRewardClaimed;
    final subtitle = _weeklyRewardClaimed
        ? 'Đã nhận thưởng Top $myRank tuần này (Phạm vi: Toàn trung tâm)'
        : (myRank != null && myRank <= 10
            ? 'Đang ở Top $myRank Toàn trung tâm · ${rewardBonusTextForRank(myRank)}'
            : 'Duy trì thứ hạng Top 10 Toàn trung tâm để nhận Gems mỗi tuần!');

    return GestureDetector(
      onTap: () => _openTop10RewardInfoSheet(c),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: c.isDark
                ? [const Color(0xFF3E2924), const Color(0xFF4B283C)]
                : const [Color(0xFFFFF8E2), Color(0xFFFFEEF4)],
          ),
          border: Border.all(
            color: c.gold.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: c.isDark
                    ? c.surface.withValues(alpha: 0.5)
                    : Colors.white.withValues(alpha: 0.9),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.emoji_events_rounded,
                  color: Color(0xFFF5B727), size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.32,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Chạm để xem bảng quà Top 1 / Top 2-3 / Top 4-10',
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (canClaim)
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: c.primaryAction,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _claimingReward ? null : _claimWeeklyTop10Reward,
                child: Text(
                  _claimingReward ? '...' : '+${rewardGemsForRank(myRank)} 💎',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800),
                ),
              )
            else
              Image.asset(
                StudyArt.lbGift,
                width: 38,
                height: 38,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              ),
          ],
        ),
      ),
    );
  }
}
