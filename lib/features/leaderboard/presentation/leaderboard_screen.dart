import 'package:flutter/material.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../friends/models/friend_model.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../friends/presentation/user_profile_modal.dart';
import '../../friends/services/friend_service.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../mini_games/services/pvp_rank_service.dart';

class LeaderboardScreen extends StatefulWidget {
  const LeaderboardScreen({super.key});
  @override
  State<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends State<LeaderboardScreen> {
  List<FriendModel> _players = [];
  bool _loading = true;
  String? _error;
  Future<void>? _pending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() =>
      _pending ??= _fetch().whenComplete(() => _pending = null);
  Future<void> _fetch() async {
    final generation = SessionScope.generation;
    try {
      final results = await Future.wait<dynamic>([
        FriendService.getRealLeaderboard(),
        EconomyService.instance.loadWallet(),
      ]);
      if (!mounted || generation != SessionScope.generation) return;
      final players = List<FriendModel>.from(results.first as List);
      players.sort((a, b) => b.rankPoints.compareTo(a.rankPoints));
      setState(() {
        _players = players;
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

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bảng xếp hạng'), actions: [
        IconButton(
            tooltip: 'Bạn bè',
            icon: const Icon(Icons.people_outline_rounded),
            onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const FriendsScreen()))
                .then((_) => _load())),
      ]),
      body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Text('Đấu trường 1v1',
                  style: TextStyle(
                      color: c.primaryAction,
                      fontWeight: FontWeight.w800,
                      fontSize: 22)),
              const SizedBox(height: 6),
              Text(
                  'Xếp hạng theo điểm RP của các trận đấu, độc lập với XP học tập.',
                  style:
                      TextStyle(color: c.textMuted, fontSize: 12, height: 1.5)),
              const SizedBox(height: 18),
              if (_loading) const LinearProgressIndicator(),
              if (_error != null)
                TextButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh),
                    label: Text(_error!)),
              if (_players.isNotEmpty) ...[
                _podium(),
                const SizedBox(height: 18)
              ],
              ValueListenableBuilder<EconomyWallet>(
                  valueListenable: EconomyService.instance.walletNotifier,
                  builder: (context, wallet, _) {
                    final tier = PvpRankTier.fromPoints(wallet.pvpRankPoints);
                    final index = _players
                        .indexWhere((p) => p.id == AuthService.currentUser?.id);
                    return Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                            color: c.accentSoft,
                            borderRadius: BorderRadius.circular(24)),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Hạng của bạn',
                                  style: TextStyle(
                                      color: c.accentStrong,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                              const SizedBox(height: 8),
                              Text('${tier.label} · ${wallet.pvpRankPoints} RP',
                                  style: TextStyle(
                                      color: c.textPrimary,
                                      fontSize: 23,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 6),
                              Text(
                                  '${index < 0 ? 'Chưa có vị trí trên bảng xếp hạng' : 'Vị trí #${index + 1}'} · ${wallet.pvpWins} thắng / ${wallet.pvpWins + wallet.pvpLosses} trận',
                                  style: TextStyle(
                                      color: c.textMuted,
                                      fontSize: 12,
                                      height: 1.5)),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                  onPressed: () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const PvpArenaScreen()))
                                      .then((_) => _load()),
                                  icon: const Icon(
                                      Icons.sports_martial_arts_rounded),
                                  label: const Text('Vào đấu trường 1v1')),
                            ]));
                  }),
              const SizedBox(height: 22),
              if (_players.isEmpty && !_loading)
                Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        'Chưa có dữ liệu xếp hạng. Kéo xuống để tải lại.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted))),
              for (var i = 0; i < _players.length; i++)
                _rankRow(_players[i], i + 1),
            ],
          )),
    );
  }

  Widget _podium() {
    final c = AppColors.of(context);
    final top = _players.take(3).toList();
    final order =
        top.length == 3 ? [1, 0, 2] : List.generate(top.length, (i) => i);
    return LayoutBuilder(builder: (context, box) {
      final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final width = largeText
          ? box.maxWidth
          : (box.maxWidth - (top.length - 1) * 8) / top.length;
      return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            for (final i in order)
              SizedBox(
                  width: width,
                  child: Material(
                    color: i == 0 ? c.goldSoft : c.surfaceRaised,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () => UserProfileModal.show(context,
                          friend: top[i], onStatusChanged: _load),
                      child: Padding(
                          padding:
                              EdgeInsets.fromLTRB(8, i == 0 ? 24 : 16, 8, 16),
                          child: Column(children: [
                            Icon(
                                i == 0
                                    ? Icons.emoji_events_rounded
                                    : Icons.workspace_premium_rounded,
                                color: i == 0 ? c.gold : c.primaryAction,
                                size: 24),
                            const SizedBox(height: 8),
                            RankAvatarFrame(
                                tier: top[i].currentRank,
                                avatarId: top[i].avatarId,
                                avatarUrl: top[i].avatarUrl,
                                initialLetter: top[i].fullName,
                                size: 48,
                                showBadge: false),
                            const SizedBox(height: 10),
                            Text(top[i].fullName,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(height: 5),
                            Text('#${i + 1} · ${top[i].rankPoints} RP',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: c.accentStrong,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800)),
                          ])),
                    ),
                  )),
          ]);
    });
  }

  Widget _rankRow(FriendModel player, int rank) {
    final c = AppColors.of(context);
    final isMe = player.id == AuthService.currentUser?.id;
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: isMe ? c.accentSoft : c.surface,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => UserProfileModal.show(context,
                friend: player, onStatusChanged: _load),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  SizedBox(
                      width: 30,
                      child: Text('$rank',
                          style: TextStyle(
                              color: c.textMuted,
                              fontWeight: FontWeight.w700))),
                  RankAvatarFrame(
                      tier: player.currentRank,
                      avatarId: player.avatarId,
                      avatarUrl: player.avatarUrl,
                      initialLetter: player.fullName,
                      size: 40,
                      showBadge: false),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${player.fullName}${isMe ? ' (Bạn)' : ''}',
                            style: TextStyle(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w700,
                                fontSize: 13)),
                        if (player.equippedTitle?.isNotEmpty ?? false)
                          Text(player.equippedTitle!,
                              style: TextStyle(
                                  color: c.accentStrong, fontSize: 11)),
                        Text(
                            '${player.currentRank.label} · ${player.rankPoints} RP',
                            style: TextStyle(color: c.textMuted, fontSize: 12)),
                      ])),
                  Icon(Icons.chevron_right_rounded, color: c.accent),
                ])),
          ),
        ));
  }
}
