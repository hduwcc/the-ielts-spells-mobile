import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/services/app_navigation.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../notifications/services/notification_center_service.dart';
import '../models/friend_model.dart';
import 'friend_service.dart';

/// Polls for incoming 1v1 challenges & responses across the app so opponents
/// immediately receive a 15-second popup dialog regardless of active screen.
class ChallengeInviteWatcher with WidgetsBindingObserver {
  ChallengeInviteWatcher._();
  static final ChallengeInviteWatcher instance = ChallengeInviteWatcher._();

  static const int popupDurationSeconds = 15;
  static const List<String> politeDeclineReasons = [
    'Xin lỗi tôi bận rồi, để lần sau nhé!',
    'Mình đang ôn bài, hẹn bạn trận khác nhé!',
    'Tạm nghỉ tay chút nha, lần tới mình đấu!',
  ];

  final ValueNotifier<List<PvpChallengeInvite>> challengesNotifier =
      ValueNotifier<List<PvpChallengeInvite>>(const []);

  final Set<String> _promptedIncomingIds = <String>{};
  final Set<String> _shownDeclinedNoticeIds = <String>{};
  final Set<String> _autoDeclinedBusyIds = <String>{};

  Timer? _pollTimer;
  bool _observerRegistered = false;
  bool _isAppActive = true;
  bool _isPolling = false;
  bool _isDialogOpen = false;
  DateTime? _lastNotificationPoll;
  DateTime? _lastPresenceHeartbeat;
  String _currentActivity = 'ONLINE';
  String? _busyAutoDeclineReason;

  bool get isUserBusy =>
      _isDialogOpen ||
      PvpArenaScreen.isMatchActive ||
      _currentActivity != 'ONLINE';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_isAppActive == active) return;
    _isAppActive = active;
    unawaited(
        FriendService.updatePresence(active ? _currentActivity : 'OFFLINE'));
    _lastPresenceHeartbeat = DateTime.now();
    if (active && _pollTimer?.isActive == true) {
      unawaited(refreshNow());
    }
  }

  void setActivityStatus(String activity, {String? autoDeclineReason}) {
    _currentActivity = activity.trim().toUpperCase();
    _busyAutoDeclineReason =
        _currentActivity == 'ONLINE' ? null : autoDeclineReason;
    _lastPresenceHeartbeat = DateTime.now();
    unawaited(FriendService.updatePresence(
        _isAppActive ? _currentActivity : 'OFFLINE'));
  }

  void start() {
    if (AuthService.isTestEnvironment || !AuthService.isAuthenticated) return;
    if (!_observerRegistered) {
      WidgetsBinding.instance.addObserver(this);
      _observerRegistered = true;
    }
    _isAppActive = true;
    if (_pollTimer?.isActive == true) {
      unawaited(refreshNow());
      return;
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_isAppActive) {
        unawaited(refreshNow());
      }
    });
    unawaited(refreshNow());
  }

  void stop() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_observerRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _observerRegistered = false;
    }
    _isAppActive = true;
    _promptedIncomingIds.clear();
    _shownDeclinedNoticeIds.clear();
    _autoDeclinedBusyIds.clear();
    _isDialogOpen = false;
    _currentActivity = 'ONLINE';
    _busyAutoDeclineReason = null;
    _lastNotificationPoll = null;
    _lastPresenceHeartbeat = null;
    challengesNotifier.value = const [];
  }

  String? _resolveCurrentUserId() {
    final direct = AuthService.currentUser?.id.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final token = AuthService.accessToken;
    if (token == null || token.isEmpty) return null;
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map && payload['sub'] != null) {
        return payload['sub'].toString().trim();
      }
    } catch (_) {}
    return null;
  }

  Future<void> refreshNow() async {
    if (_isPolling ||
        AuthService.isTestEnvironment ||
        !AuthService.isAuthenticated) {
      return;
    }
    final meId = _resolveCurrentUserId();
    if (meId == null || meId.isEmpty) return;

    _isPolling = true;
    try {
      if (_isAppActive &&
          (_lastPresenceHeartbeat == null ||
              DateTime.now().difference(_lastPresenceHeartbeat!).inSeconds >=
                  30)) {
        await FriendService.updatePresence(_currentActivity);
        _lastPresenceHeartbeat = DateTime.now();
      }
      final challenges = await FriendService.getMyChallenges();
      challengesNotifier.value = challenges;

      // Check decline notifications sent back to challenger A
      final pollNotices = _lastNotificationPoll == null ||
          DateTime.now().difference(_lastNotificationPoll!).inSeconds >= 30;
      final unread = pollNotices
          ? await NotificationCenterService.instance.fetchFeed(unreadOnly: true)
          : const [];
      if (pollNotices) _lastNotificationPoll = DateTime.now();
      for (final notice in unread) {
        if (notice.type == 'PVP_CHALLENGE_DECLINED' &&
            !_shownDeclinedNoticeIds.contains(notice.id)) {
          _shownDeclinedNoticeIds.add(notice.id);
          unawaited(NotificationCenterService.instance.markRead(notice.id));
          _showDeclinedSnackBar('${notice.title}: ${notice.body}');
        }
      }

      if (isUserBusy) {
        // Layer 2 race guard: if Opponent B is actively in Ranked, Speaking, or another invite,
        // auto-decline incoming PENDING challenges so Challenger A immediately sees B is busy!
        for (final invite in challenges) {
          if (invite.opponentId == meId &&
              invite.status == 'PENDING' &&
              !_autoDeclinedBusyIds.contains(invite.id)) {
            _autoDeclinedBusyIds.add(invite.id);
            final reason = _busyAutoDeclineReason ??
                (PvpArenaScreen.isMatchActive
                    ? 'Mình đang bận trong trận đấu khác, hẹn bạn trận sau nhé!'
                    : 'Mình đang không rảnh lúc này, hẹn bạn trận sau nhé!');
            unawaited(FriendService.respondChallenge(
              challengeId: invite.id,
              accept: false,
              reason: reason,
            ));
          }
        }
        return;
      }

      final nav = AppNavigation.navigatorKey.currentState;
      if (nav == null || !nav.mounted) return;

      // Incoming PENDING invite for User B -> 15s popup dialog.
      // Challengers already wait inside the live room and start immediately upon B's accept.
      for (final invite in challenges) {
        if (invite.opponentId == meId &&
            invite.status == 'PENDING' &&
            !_promptedIncomingIds.contains(invite.id)) {
          _promptedIncomingIds.add(invite.id);
          await showIncomingDialog(nav, invite);
          return;
        }
      }
    } catch (e) {
      debugPrint('ChallengeInviteWatcher poll error: $e');
    } finally {
      _isPolling = false;
    }
  }

  void _showDeclinedSnackBar(String message) {
    final nav = AppNavigation.navigatorKey.currentState;
    final ctx = nav?.overlay?.context ?? nav?.context;
    if (ctx == null || !ctx.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(ctx);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF475569),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> showIncomingDialog(
    NavigatorState nav,
    PvpChallengeInvite invite, {
    int? countdownSeconds,
    Future<void> Function()? onAcceptOverride,
    Future<void> Function(String reason)? onDeclineOverride,
  }) async {
    _isDialogOpen = true;
    HapticService.heavy();
    AudioService.playComboHit(2);
    try {
      await nav.push<void>(
        DialogRoute<void>(
          context: nav.context,
          barrierDismissible: false,
          builder: (dlgCtx) => IncomingChallengeDialog(
            invite: invite,
            countdownSeconds: countdownSeconds ?? popupDurationSeconds,
            onAccept: onAcceptOverride ??
                () async {
                  final res = await FriendService.respondChallengeDetailed(
                    challengeId: invite.id,
                    accept: true,
                  );
                  if (dlgCtx.mounted) {
                    Navigator.of(dlgCtx).pop();
                  }
                  if (res.invite != null) {
                    _openArena(res.invite!);
                  } else {
                    _showDeclinedSnackBar(
                      res.error ?? 'Lời mời thách đấu đã hết hạn hoặc bị hủy.',
                    );
                    unawaited(refreshNow());
                  }
                },
            onDecline: onDeclineOverride ??
                (reason) async {
                  await FriendService.respondChallenge(
                    challengeId: invite.id,
                    accept: false,
                    reason: reason,
                  );
                  if (dlgCtx.mounted) {
                    Navigator.of(dlgCtx).pop();
                  }
                  unawaited(refreshNow());
                },
            onTimeoutDismiss: () {
              if (dlgCtx.mounted) {
                Navigator.of(dlgCtx).pop();
              }
            },
          ),
        ),
      );
    } finally {
      _isDialogOpen = false;
    }
  }

  void _openArena(PvpChallengeInvite invite) {
    final nav = AppNavigation.navigatorKey.currentState;
    if (nav == null) return;
    final meId = _resolveCurrentUserId();
    final isChallenger = invite.challengerId == meId;
    final opponentId = isChallenger ? invite.opponentId : invite.challengerId;
    final opponentName =
        isChallenger ? invite.opponentName : invite.challengerName;
    final diff = invite.difficulty == 'HARD'
        ? GameDifficulty.hard
        : (invite.difficulty == 'EASY'
            ? GameDifficulty.easy
            : GameDifficulty.medium);

    nav
        .push(
          MaterialPageRoute(
            builder: (_) => PvpArenaScreen(
              difficulty: diff,
              customRoomCode: invite.roomCode,
              customOpponentId: opponentId,
              customOpponentName: opponentName,
              challengeId: invite.id,
              wagerGems: invite.wagerGems,
            ),
          ),
        )
        .then((_) => refreshNow());
  }
}

class IncomingChallengeDialog extends StatefulWidget {
  final PvpChallengeInvite invite;
  final int countdownSeconds;
  final Future<void> Function() onAccept;
  final Future<void> Function(String reason) onDecline;
  final VoidCallback onTimeoutDismiss;

  const IncomingChallengeDialog({
    super.key,
    required this.invite,
    this.countdownSeconds = ChallengeInviteWatcher.popupDurationSeconds,
    required this.onAccept,
    required this.onDecline,
    required this.onTimeoutDismiss,
  });

  @override
  State<IncomingChallengeDialog> createState() =>
      _IncomingChallengeDialogState();
}

class _IncomingChallengeDialogState extends State<IncomingChallengeDialog> {
  late int _secondsLeft;
  Timer? _timer;
  bool _submitting = false;
  String _selectedDeclineReason =
      ChallengeInviteWatcher.politeDeclineReasons.first;

  @override
  void initState() {
    super.initState();
    _secondsLeft = widget.countdownSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_secondsLeft > 1) {
        setState(() => _secondsLeft--);
      } else {
        timer.cancel();
        if (!_submitting) {
          widget.onTimeoutDismiss();
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _difficultyLabel(String raw) {
    switch (raw.toUpperCase()) {
      case 'EASY':
        return 'Cơ bản';
      case 'HARD':
        return 'IELTS 7.5+';
      default:
        return 'Trung cấp';
    }
  }

  @override
  Widget build(BuildContext context) {
    final invite = widget.invite;
    final isWager = invite.wagerGems > 0;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: isWager
            ? const BorderSide(color: Color(0xFF06B6D4), width: 2.0)
            : BorderSide.none,
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      title: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor:
                isWager ? const Color(0xFF0284C7) : const Color(0xFFEA580C),
            child: Icon(
              isWager ? Icons.diamond_rounded : Icons.flash_on_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isWager
                  ? 'Thách đấu Cược ${invite.wagerGems} 💎'
                  : 'Lời mời thách đấu 1v1',
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: isWager ? const Color(0xFF0E7490) : null,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: _secondsLeft <= 5
                  ? AppColors.error.withOpacity(0.12)
                  : AppColors.primarySubtle,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${_secondsLeft}s',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _secondsLeft <= 5 ? AppColors.error : AppColors.primary,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: widget.countdownSeconds > 0
                  ? (_secondsLeft / widget.countdownSeconds).clamp(0.0, 1.0)
                  : 0.0,
              minHeight: 4,
              backgroundColor: AppColors.borderCard,
              valueColor: AlwaysStoppedAnimation<Color>(
                _secondsLeft <= 5
                    ? AppColors.error
                    : (isWager
                        ? const Color(0xFF0284C7)
                        : const Color(0xFFEA580C)),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${invite.challengerName} muốn so tài từ vựng 1v1 với bạn!',
            style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary),
          ),
          const SizedBox(height: 6),
          if (isWager)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFECFEFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF06B6D4), width: 1.4),
              ),
              child: Row(
                children: [
                  const Icon(Icons.diamond_rounded,
                      color: Color(0xFF0284C7), size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ĐẤU CƯỢC 💎 ${invite.wagerGems} KIM CƯƠNG\nThắng +${invite.wagerGems} 💎 • Thua -${invite.wagerGems} 💎 • Độ khó: ${_difficultyLabel(invite.difficulty)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0E7490),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Text(
              'Độ khó: ${_difficultyLabel(invite.difficulty)} • Đấu giao hữu',
              style: const TextStyle(
                  fontSize: 12.5, color: AppColors.textSecondary),
            ),
          const SizedBox(height: 12),
          const Text(
            'Nếu đang bận, chọn nhanh lời nhắn từ chối:',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: ChallengeInviteWatcher.politeDeclineReasons.map((reason) {
              final selected = _selectedDeclineReason == reason;
              return ChoiceChip(
                label: Text(reason, style: const TextStyle(fontSize: 11.5)),
                selected: selected,
                onSelected: _submitting
                    ? null
                    : (_) => setState(() => _selectedDeclineReason = reason),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    isWager ? const Color(0xFF0284C7) : const Color(0xFF059669),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _submitting
                  ? null
                  : () async {
                      _timer?.cancel();
                      setState(() => _submitting = true);
                      await widget.onAccept();
                    },
              icon: Icon(
                isWager ? Icons.diamond_rounded : Icons.check_circle_rounded,
                size: 19,
              ),
              label: Text(
                isWager
                    ? 'Chấp nhận Cược ${invite.wagerGems} 💎 ⚔️'
                    : 'Chấp nhận đấu ngay ⚔️',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                side: const BorderSide(color: AppColors.border),
                padding:
                    const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _submitting
                  ? null
                  : () async {
                      _timer?.cancel();
                      setState(() => _submitting = true);
                      await widget.onDecline(_selectedDeclineReason);
                    },
              child: Text(
                _selectedDeclineReason,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
