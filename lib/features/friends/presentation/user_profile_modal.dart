import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../ai_mentor/presentation/ai_mentor_screen.dart';
import '../../gamification/services/economy_service.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../mini_games/presentation/widgets/rank_avatar_frame.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/friend_model.dart';
import '../services/challenge_invite_watcher.dart';
import '../services/friend_service.dart';

class UserProfileModal extends StatefulWidget {
  final FriendModel friend;
  final VoidCallback? onStatusChanged;

  const UserProfileModal({
    super.key,
    required this.friend,
    this.onStatusChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required FriendModel friend,
    VoidCallback? onStatusChanged,
  }) {
    HapticService.selection();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => UserProfileModal(
        friend: friend,
        onStatusChanged: onStatusChanged,
      ),
    );
  }

  static Future<void> showForOpponent(
    BuildContext context, {
    required String name,
    required PvpRankTier rank,
    String? avatarId,
  }) async {
    final opponent = FriendModel(
      id: 'opp_${name.hashCode}',
      fullName: name,
      avatarId: avatarId ?? 'owl',
      bio: 'Đối thủ Đấu trường 1v1',
      currentRank: rank,
      highestRank: rank,
      rankPoints: rank.minPoints,
      winCount: 0,
      totalMatches: 0,
      isAiCompanion: name.contains('Ignis') || name.contains('Spellie'),
    );
    if (context.mounted) {
      await show(context, friend: opponent);
    }
  }

  @override
  State<UserProfileModal> createState() => _UserProfileModalState();
}

class _UserProfileModalState extends State<UserProfileModal> {
  late FriendStatus _status;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _status = widget.friend.status;
  }

  bool get _isSelf {
    final currentId = AuthService.currentUser?.id;
    return currentId != null && currentId == widget.friend.id;
  }

  Future<void> _openChallengePicker() async {
    if (widget.friend.isAiCompanion) {
      Navigator.pop(context);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const PvpArenaScreen(
            difficulty: GameDifficulty.medium,
            isPracticeBot: true,
          ),
        ),
      );
      return;
    }

    if (!widget.friend.isAiCompanion) {
      final rem = FriendService.remainingChallengeCooldown(widget.friend.id);
      if (rem > 0) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Bạn vừa gửi lời mời cho ${widget.friend.fullName}. Vui lòng đợi ${rem}s để tránh spam!',
            ),
            backgroundColor: const Color(0xFFD97706),
          ),
        );
        return;
      }
    }

    String difficulty = 'MEDIUM';
    int wager = 0;
    final myGems = EconomyService.instance.current.gems;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('⚔️ Thách đấu ${widget.friend.fullName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Độ khó câu hỏi:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['EASY', 'MEDIUM', 'HARD'].map((d) {
                  return ChoiceChip(
                    label: Text(d == 'EASY' ? 'Cơ bản' : (d == 'HARD' ? 'IELTS 7.5+' : 'Trung cấp')),
                    selected: difficulty == d,
                    onSelected: (_) => setDlgState(() => difficulty = d),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Chế độ & Cược Kim cương:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(
                    'Ví: 💎 $myGems',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0284C7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [0, 10, 20].map((g) {
                  final affordable = g == 0 || myGems >= g;
                  return ChoiceChip(
                    label: Text(g == 0 ? 'Giao hữu' : '💎 Cược $g'),
                    selected: wager == g,
                    selectedColor: g > 0 ? const Color(0xFFCFFAFE) : null,
                    onSelected: affordable ? (_) => setDlgState(() => wager = g) : null,
                  );
                }).toList(),
              ),
              if (wager > 0) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFEFF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF06B6D4)),
                  ),
                  child: Text(
                    '💎 Trận Đấu Cược: Thắng nhận +$wager 💎 • Thua/Thoát sớm mất $wager 💎.',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0E7490),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Text(
                'Sau khi gửi lời mời, bạn sẽ vào ngay phòng chờ; khi bạn bè đồng ý sẽ bắt đầu đấu ngay.',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: wager > 0 ? const Color(0xFF0284C7) : AppColors.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              icon: Icon(wager > 0 ? Icons.diamond_rounded : Icons.flash_on_rounded, size: 17),
              label: Text(wager > 0 ? 'Thách đấu Cược $wager 💎' : 'Gửi lời mời'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    final rootNav = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _isProcessing = true);
    PvpArenaScreen.isMatchActive = true;
    final result = await FriendService.sendChallengeDetailed(
      opponentId: widget.friend.id,
      gameMode: 'SPEED_VOCAB',
      difficulty: difficulty,
      wagerGems: wager,
    );
    if (!mounted) {
      if (result.invite == null) PvpArenaScreen.isMatchActive = false;
      return;
    }
    setState(() => _isProcessing = false);
    final invite = result.invite;
    if (invite == null) {
      PvpArenaScreen.isMatchActive = false;
      Navigator.pop(context);
      messenger?.showSnackBar(
        SnackBar(
          content: Text(result.error ?? 'Không thể gửi lời mời lúc này.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    Navigator.pop(context);
    final diffEnum = difficulty == 'HARD'
        ? GameDifficulty.hard
        : (difficulty == 'EASY' ? GameDifficulty.easy : GameDifficulty.medium);
    rootNav
        .push(
          MaterialPageRoute(
            builder: (_) => PvpArenaScreen(
              difficulty: diffEnum,
              customRoomCode: invite.roomCode,
              customOpponentId: widget.friend.id,
              customOpponentName: widget.friend.fullName,
              challengeId: invite.id,
              wagerGems: invite.wagerGems,
            ),
          ),
        )
        .then((_) {
          ChallengeInviteWatcher.instance.refreshNow();
          widget.onStatusChanged?.call();
        });
  }

  Future<void> _handleFriendAction() async {
    if (_isProcessing || widget.friend.isAiCompanion) return;
    setState(() => _isProcessing = true);
    HapticService.medium();

    if (_status == FriendStatus.none) {
      await FriendService.sendFriendRequest(widget.friend.id);
      AudioService.playComboHit(3);
      if (mounted) {
        setState(() {
          _status = FriendStatus.pending;
          _isProcessing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã gửi lời mời kết bạn tới ${widget.friend.fullName}! ✉️'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
      widget.onStatusChanged?.call();
    } else if (_status == FriendStatus.pending) {
      await FriendService.removeFriend(widget.friend.friendshipId ?? widget.friend.id);
      if (mounted) {
        setState(() {
          _status = FriendStatus.none;
          _isProcessing = false;
        });
      }
      widget.onStatusChanged?.call();
    } else if (_status == FriendStatus.accepted) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('Hủy kết bạn'),
          content: Text('Bạn có chắc muốn xóa ${widget.friend.fullName} khỏi danh sách bạn bè?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xóa bạn bè'),
            ),
          ],
        ),
      );
      if (confirm == true) {
        await FriendService.removeFriend(widget.friend.friendshipId ?? widget.friend.id);
        if (mounted) {
          setState(() {
            _status = FriendStatus.none;
            _isProcessing = false;
          });
        }
        widget.onStatusChanged?.call();
      } else if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.friend;
    final companionKind = LearnerProfileService.instance.current.mascotKind;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF130918),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(top: BorderSide(color: Color(0xFFE11D48), width: 1.5)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 18),
          if (f.isAiCompanion)
            SpellieMascotWidget(kind: companionKind, pose: MascotPose.greeting, size: 88, animateFloat: false)
          else
            RankAvatarFrame(
              tier: f.currentRank,
              size: 82,
              avatarId: f.avatarId,
              avatarUrl: f.avatarUrl,
              initialLetter: f.fullName,
              showBadge: true,
            ),
          const SizedBox(height: 12),
          Text(
            f.fullName,
            style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900),
            textAlign: TextAlign.center,
          ),
          if (!f.isAiCompanion && f.equippedTitle != null && f.equippedTitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withOpacity(0.18),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFBBF24)),
              ),
              child: Text(
                '🏅 ${f.equippedTitle}',
                style: const TextStyle(
                  color: Color(0xFFFDE68A),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            f.isAiCompanion
                ? 'Người bạn đồng hành cùng bạn mỗi ngày'
                : '${f.studentCode ?? 'Học viên'} • ${f.rankPoints} điểm',
            style: const TextStyle(color: Colors.white60, fontSize: 12.5),
          ),
          if (!f.isAiCompanion && f.isBusy) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withOpacity(0.16),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFF87171).withOpacity(0.5)),
              ),
              child: Text(
                f.isBusyInMatch
                    ? '⚔️ Đang bận trong một trận đấu khác'
                    : '🎙️ Đang bận luyện tập',
                style: const TextStyle(
                  color: Color(0xFFFCA5A5),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Text(
              f.bio.isNotEmpty ? f.bio : 'Sẵn sàng học tập & đấu trường 1v1!',
              style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 16),
          if (!f.isAiCompanion)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.04),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStatPill('Thắng', '${f.winCount}'),
                  _buildStatPill('Tổng trận', '${f.totalMatches}'),
                  _buildStatPill('Tỷ lệ thắng', '${f.winRate.toStringAsFixed(0)}%'),
                ],
              ),
            ),
          const SizedBox(height: 18),
          if (_isSelf)
            const Text('Đây là hồ sơ của bạn ✨', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))
          else if (f.isAiCompanion)
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: companionKind.accentColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const AiMentorScreen()));
                    },
                    icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                    label: const Text('Nhắn tin', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEA580C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _openChallengePicker,
                    icon: const Icon(Icons.flash_on_rounded, size: 18),
                    label: const Text('Đấu giao hữu', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                if (_status == FriendStatus.accepted) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFEA580C),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _isProcessing ? null : _openChallengePicker,
                      icon: const Icon(Icons.flash_on_rounded, size: 20),
                      label: const Text('Thách đấu giao hữu', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: _buildFriendActionButton(),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildStatPill(String label, String value) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
      ],
    );
  }

  Widget _buildFriendActionButton() {
    switch (_status) {
      case FriendStatus.none:
        return ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFE11D48),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _handleFriendAction,
          icon: const Icon(Icons.person_add_rounded, size: 19),
          label: const Text('Kết Bạn ➕', style: TextStyle(fontWeight: FontWeight.bold)),
        );
      case FriendStatus.pending:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFFBBF24),
            side: const BorderSide(color: Color(0xFFFBBF24)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _handleFriendAction,
          icon: const Icon(Icons.hourglass_top_rounded, size: 18),
          label: const Text('Đã Gửi Lời Mời (Nhấn để hủy)', style: TextStyle(fontWeight: FontWeight.bold)),
        );
      case FriendStatus.accepted:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white70,
            side: const BorderSide(color: Colors.white24),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _handleFriendAction,
          icon: const Icon(Icons.person_remove_outlined, size: 18),
          label: const Text('Hủy kết bạn'),
        );
    }
  }
}
