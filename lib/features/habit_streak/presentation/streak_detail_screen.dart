import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../gamification/services/economy_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../../personalization/services/learning_memory_service.dart';
import '../models/streak_model.dart';
import 'freeze_shield_dialog.dart';
import 'streak_calendar_modal.dart';

class StreakDetailScreen extends StatefulWidget {
  const StreakDetailScreen({
    super.key,
    this.initialStreak,
    this.onStreakUpdated,
  });

  final StreakModel? initialStreak;
  final VoidCallback? onStreakUpdated;

  @override
  State<StreakDetailScreen> createState() => _StreakDetailScreenState();
}

class _StreakDetailScreenState extends State<StreakDetailScreen> {
  StreakModel? _streak;
  Map<String, int> _localStudySeconds = const {};
  bool _weeklyRewardClaimed = false;
  bool _claimingWeekly = false;

  @override
  void initState() {
    super.initState();
    _streak = widget.initialStreak;
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final results = await Future.wait<dynamic>([
        if (widget.initialStreak == null)
          ApiClient.getDashboard()
        else
          Future<Map<String, dynamic>?>.value(null),
        EconomyService.instance.loadWallet(),
        LearningMemoryService.instance.getDailyStudySecondsLastDays(7),
        EconomyService.instance.isWeeklyChallengeClaimed(),
      ]);
      final dash = results[0] as Map<String, dynamic>?;
      final wallet = results[1] as EconomyWallet;
      final local7 = results[2] as Map<String, int>;
      final claimed = results[3] as bool;

      if (!mounted) return;
      setState(() {
        if (dash != null && dash['streak'] is Map) {
          _streak = StreakModel.fromJson(
              Map<String, dynamic>.from(dash['streak'] as Map));
        } else {
          _streak ??= StreakModel(
            currentStreak: math.max(
                wallet.streakDays, AuthService.currentUser?.streakDays ?? 0),
            longestStreak: wallet.longestStreak,
            freezeShields: wallet.freezeShields,
            maxFreezeShields: wallet.maxFreezeShields,
            totalXp: AuthService.currentUser?.totalXp ?? 0,
            dailyGoalXp: LearnerProfileService.instance.current.dailyTargetXp,
            todayXp: 0,
            isCompletedToday: false,
          );
        }
        _localStudySeconds = local7;
        _weeklyRewardClaimed = claimed;
      });
    } catch (_) {}
  }

  DateTime? _parseDateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim().split('T').first);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  bool _isDayStudied(DateTime day, StreakModel streak, int effectiveStreak) {
    final today = DateUtils.dateOnly(DateTime.now());
    if (day.isAfter(today)) return false;

    if ((_localStudySeconds[_dateKey(day)] ?? 0) > 0) return true;
    if (streak.hasStudiedOn(day, today: today)) return true;

    if (effectiveStreak <= 0) return false;
    final anchor = _parseDateOnly(streak.lastCompletedDate) ??
        (streak.isCompletedToday
            ? today
            : today.subtract(const Duration(days: 1)));
    final start = anchor.subtract(Duration(days: effectiveStreak - 1));
    return !day.isBefore(start) && !day.isAfter(anchor);
  }

  void _openMonthlyCalendar(StreakModel liveStreak) {
    HapticService.selection();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StreakCalendarModal(
        streak: liveStreak,
        onStreakUpdated: () {
          _loadData();
          widget.onStreakUpdated?.call();
        },
      ),
    );
  }

  void _showStreakRules(AppSemanticColors c) {
    HapticService.selection();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: const Text('Cách tính Chuỗi & Quà tuần'),
        content: const Text(
          '• Hoàn thành ít nhất 1 hoạt động học mỗi ngày để giữ chuỗi liên tiếp.\n\n'
          '• Thử thách tuần: Hoàn thành 5 ngày học trong cùng tuần (T2–CN) để mở hộp quà +30 Kim cương & +1 Khiên Đóng Băng (hoặc +45 Kim cương nếu khiên đã đầy).\n\n'
          '• Khiên Đóng Băng tự động bảo vệ chuỗi khi bạn lỡ bận 1 ngày.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đã hiểu'),
          ),
        ],
      ),
    );
  }

  Future<void> _claimWeeklyGift(AppSemanticColors c) async {
    if (_claimingWeekly) return;
    setState(() => _claimingWeekly = true);
    HapticService.medium();
    final res = await EconomyService.instance.claimWeeklyChallengeReward();
    if (!mounted) return;
    setState(() {
      _claimingWeekly = false;
      _weeklyRewardClaimed = true;
    });
    final gems = (res['awardedGems'] as num?)?.toInt() ?? 0;
    final gotShield = res['awardedShield'] == true;
    if (gems > 0) {
      AudioService.playLevelUp();
      widget.onStreakUpdated?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: c.success,
          content: Text(
            gotShield
                ? 'Đã mở quà tuần: +$gems 💎 và +1 Khiên Đóng Băng!'
                : 'Đã mở quà tuần: +$gems 💎!',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) => ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (context, wallet, _) {
          final baseStreak = _streak ??
              StreakModel(
                currentStreak: wallet.streakDays,
                longestStreak: wallet.longestStreak,
                freezeShields: wallet.freezeShields,
                maxFreezeShields: wallet.maxFreezeShields,
                totalXp: AuthService.currentUser?.totalXp ?? 0,
                dailyGoalXp: profile.dailyTargetXp,
                todayXp: 0,
                isCompletedToday: false,
              );
          final int effectiveStreak = math.max(
            math.max(baseStreak.currentStreak, wallet.streakDays),
            AuthService.currentUser?.streakDays ?? 0,
          );
          final int longest =
              math.max(baseStreak.longestStreak, wallet.longestStreak);
          final int shields = wallet.freezeShields > 0
              ? wallet.freezeShields
              : baseStreak.freezeShields;
          final int maxShields = wallet.maxFreezeShields > 0
              ? wallet.maxFreezeShields
              : baseStreak.maxFreezeShields;
          final liveStreak = baseStreak.copyWith(
            currentStreak: effectiveStreak,
            longestStreak: longest,
            freezeShields: shields,
            maxFreezeShields: maxShields,
          );

          final today = DateUtils.dateOnly(DateTime.now());
          final monday = today.subtract(Duration(days: today.weekday - 1));
          final weekDays = List.generate(7, (i) => monday.add(Duration(days: i)));
          final studiedFlags = weekDays
              .map((d) => _isDayStudied(d, liveStreak, effectiveStreak))
              .toList();
          final int weeklySessions = studiedFlags.where((e) => e).length;
          final int cappedSessions = weeklySessions.clamp(0, 5);
          final int daysLeftInWeek = (7 - today.weekday).clamp(0, 6);
          final bool canClaimWeekly =
              weeklySessions >= 5 && !_weeklyRewardClaimed;

          final int weeksMaintained = effectiveStreak ~/ 7;
          final String praiseText = effectiveStreak <= 0
              ? '✨ Hoàn thành 1 bài học hôm nay để thắp lửa chuỗi đầu tiên!'
              : weeksMaintained >= 1
                  ? '🎉 Tuyệt vời! Bạn đã duy trì thói quen học tập $weeksMaintained tuần liên tiếp ($effectiveStreak ngày)!'
                  : '🔥 Tuyệt vời! Bạn đang giữ chuỗi $effectiveStreak ngày liên tiếp · Kỷ lục $longest ngày!';

          return MagicalBackdrop(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                foregroundColor: c.textPrimary,
                elevation: 0,
                centerTitle: true,
                title: Text(
                  'Chuỗi học tập',
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Thông tin chuỗi',
                    onPressed: () => _showStreakRules(c),
                    icon: Icon(Icons.info_outline_rounded, color: c.textPrimary),
                  ),
                ],
              ),
              body: SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    // 1. Centerpiece Hero Card: Flame + Streak count + Spellie wand + Praise Pill
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: c.isDark
                              ? c.border
                              : const Color(0xFFF7CEE0).withValues(alpha: 0.9),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: c.isDark
                                ? Colors.black38
                                : c.primaryAction.withValues(alpha: 0.14),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(23),
                        child: AspectRatio(
                          aspectRatio: 330 / 229,
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final w = box.maxWidth;
                              final h = box.maxHeight;
                              return Stack(
                                children: [
                                  Positioned.fill(
                                    child: Image.asset(
                                      StudyArt.streakHeroCard,
                                      fit: BoxFit.cover,
                                      excludeFromSemantics: true,
                                    ),
                                  ),
                                  if (c.isDark)
                                    Positioned.fill(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1F1133)
                                              .withValues(alpha: 0.14),
                                        ),
                                      ),
                                    ),
                                  // Streak number + caption centered right beneath the flame
                                  Positioned(
                                    left: w * 0.04,
                                    right: w * 0.45,
                                    top: h * 0.37,
                                    bottom: h * 0.33,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '$effectiveStreak',
                                            style: const TextStyle(
                                              color: Color(0xFF2D1628),
                                              fontSize: 40,
                                              height: 1.0,
                                              fontWeight: FontWeight.w900,
                                              fontFeatures: AppTypography.tabular,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          const Text(
                                            'ngày liên tiếp',
                                            style: TextStyle(
                                              color: Color(0xFF3E1F36),
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Praise text centered inside the white bottom pill
                                  Positioned(
                                    left: w * 0.075,
                                    right: w * 0.075,
                                    top: h * 0.695,
                                    bottom: h * 0.055,
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                              maxWidth: w * 0.80),
                                          child: Text(
                                            praiseText,
                                            textAlign: TextAlign.center,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF2D1628),
                                              fontSize: 12.2,
                                              fontWeight: FontWeight.w700,
                                              height: 1.32,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 2. Weekly Calendar Strip Card
                    MagicalCard(
                      radius: 22,
                      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Lịch học tuần này',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _openMonthlyCalendar(liveStreak),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 2),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Xem chi tiết',
                                        style: TextStyle(
                                          color: c.primaryAction,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Icon(Icons.chevron_right_rounded,
                                          size: 17, color: c.primaryAction),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              for (var i = 0; i < 7; i++)
                                Expanded(
                                  child: _weekDayBubble(
                                    c: c,
                                    label: const [
                                      'T2',
                                      'T3',
                                      'T4',
                                      'T5',
                                      'T6',
                                      'T7',
                                      'CN'
                                    ][i],
                                    studied: studiedFlags[i],
                                    isToday: weekDays[i] == today,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 3. Weekly 5-Session Challenge & Gift Chest
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(22),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: c.isDark
                              ? [c.surfaceRaised, c.heroEnd]
                              : const [
                                  Color(0xFFFFF4F8),
                                  Color(0xFFFDE0EC),
                                ],
                        ),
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
                            blurRadius: 14,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.emoji_events_rounded,
                                  size: 20, color: c.gold),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Thử thách tuần ✨',
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: c.isDark
                                      ? c.surface.withValues(alpha: 0.85)
                                      : Colors.white.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  daysLeftInWeek == 0
                                      ? 'Cuối tuần'
                                      : 'Còn $daysLeftInWeek ngày',
                                  style: TextStyle(
                                    color: c.accentStrong,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Hoàn thành 5 buổi luyện tập',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$cappedSessions / 5 · Thưởng +30 💎 & +1 🛡️',
                                      style: TextStyle(
                                        color: c.accentStrong,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: (cappedSessions / 5).clamp(0.0, 1.0),
                                        minHeight: 8,
                                        backgroundColor: c.isDark
                                            ? c.surface
                                            : Colors.white.withValues(alpha: 0.85),
                                        color: c.primaryAction,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: canClaimWeekly
                                    ? () => _claimWeeklyGift(c)
                                    : () => _showStreakRules(c),
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: c.isDark
                                        ? c.surface
                                        : Colors.white.withValues(alpha: 0.94),
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: canClaimWeekly
                                          ? c.gold
                                          : c.primaryAction
                                              .withValues(alpha: 0.25),
                                      width: canClaimWeekly ? 2 : 1,
                                    ),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Image.asset(
                                        'assets/shop/double_gem.png',
                                        width: 44,
                                        height: 44,
                                        fit: BoxFit.contain,
                                        errorBuilder: (_, __, ___) => Icon(
                                          Icons.card_giftcard_rounded,
                                          size: 32,
                                          color: c.primaryAction,
                                        ),
                                      ),
                                      if (_weeklyRewardClaimed)
                                        Positioned(
                                          right: 4,
                                          top: 4,
                                          child: CircleAvatar(
                                            radius: 9,
                                            backgroundColor: c.success,
                                            child: const Icon(Icons.check,
                                                size: 12, color: Colors.white),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (canClaimWeekly) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: c.primaryAction,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed:
                                  _claimingWeekly ? null : () => _claimWeeklyGift(c),
                              icon: const Icon(Icons.card_giftcard_rounded,
                                  size: 18),
                              label: Text(_claimingWeekly
                                  ? 'Đang nhận quà...'
                                  : 'Nhận quà tuần (+30 💎 & +1 🛡️)'),
                            ),
                          ] else if (_weeklyRewardClaimed) ...[
                            const SizedBox(height: 8),
                            Text(
                              '✓ Bạn đã nhận phần thưởng Thử thách tuần này rồi!',
                              style: TextStyle(
                                color: c.success,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 4. Freeze Shield Management Bar (existing system capability)
                    MagicalCard(
                      radius: 20,
                      onTap: () {
                        HapticService.light();
                        showDialog<void>(
                          context: context,
                          builder: (_) => FreezeShieldDialog(streak: liveStreak),
                        ).then((_) {
                          _loadData();
                          widget.onStreakUpdated?.call();
                        });
                      },
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      child: Row(
                        children: [
                          Image.asset(
                            'assets/shop/freeze_shield.png',
                            width: 38,
                            height: 38,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(
                                Icons.shield_rounded,
                                color: c.info,
                                size: 30),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Khiên Đóng Băng ($shields / $maxShields)',
                                  style: TextStyle(
                                    color: c.textPrimary,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tự động giữ chuỗi khi lỡ nghỉ 1 ngày · Chạm để quản lý',
                                  style: TextStyle(
                                    color: c.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right_rounded,
                              color: c.textSoft, size: 20),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _weekDayBubble({
    required AppSemanticColors c,
    required String label,
    required bool studied,
    required bool isToday,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
            color: isToday ? c.primaryAction : c.textMuted,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: studied
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.primaryAction, c.accentStrong],
                  )
                : null,
            color: studied
                ? null
                : (isToday
                    ? c.accentSoft
                    : (c.isDark
                        ? c.surfaceSoft
                        : const Color(0xFFF6ECF1))),
            border: !studied && isToday
                ? Border.all(color: c.primaryAction, width: 1.5)
                : null,
          ),
          child: studied
              ? const Icon(Icons.check_rounded, size: 17, color: Colors.white)
              : isToday
                  ? Center(
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: c.primaryAction,
                          shape: BoxShape.circle,
                        ),
                      ),
                    )
                  : null,
        ),
      ],
    );
  }
}
