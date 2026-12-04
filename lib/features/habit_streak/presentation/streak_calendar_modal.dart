import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../gamification/services/economy_service.dart';
import '../models/streak_model.dart';
import 'freeze_shield_dialog.dart';

class StreakCalendarModal extends StatefulWidget {
  final StreakModel streak;
  final VoidCallback? onStreakUpdated;

  const StreakCalendarModal({
    super.key,
    required this.streak,
    this.onStreakUpdated,
  });

  @override
  State<StreakCalendarModal> createState() => _StreakCalendarModalState();
}

class _StreakCalendarModalState extends State<StreakCalendarModal> {
  static const List<String> _weekdayHeaders = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  late DateTime _visibleMonth;
  late DateTime _todayDateOnly;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _todayDateOnly = DateTime(now.year, now.month, now.day);
    _visibleMonth = DateTime(now.year, now.month, 1);
    unawaited(EconomyService.instance.loadWallet());
  }

  DateTime? _parseDateOnly(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(raw.trim().split('T').first);
    if (parsed == null) return null;
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  bool _isCompletedDate(DateTime day, int streakCount) {
    if (streakCount <= 0) return false;
    final anchor = _parseDateOnly(widget.streak.lastCompletedDate) ??
        (widget.streak.isCompletedToday
            ? _todayDateOnly
            : _todayDateOnly.subtract(const Duration(days: 1)));
    final start = anchor.subtract(Duration(days: streakCount - 1));
    return !day.isBefore(start) && !day.isAfter(anchor);
  }

  bool get _canGoNextMonth {
    final currentMonth = DateTime(_todayDateOnly.year, _todayDateOnly.month, 1);
    return _visibleMonth.isBefore(currentMonth);
  }

  void _shiftMonth(int delta) {
    HapticService.selection();
    setState(() {
      _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + delta, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final daysInMonth = DateUtils.getDaysInMonth(_visibleMonth.year, _visibleMonth.month);
    final firstWeekdayOffset = DateTime(_visibleMonth.year, _visibleMonth.month, 1).weekday - 1;
    final totalCells = firstWeekdayOffset + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        final int currentStreak = math.max(widget.streak.currentStreak, wallet.streakDays);
        final int longestStreak = math.max(widget.streak.longestStreak, wallet.longestStreak);
        final int shields = wallet.freezeShields > 0
            ? wallet.freezeShields
            : widget.streak.freezeShields;
        final int maxShields = wallet.maxFreezeShields > 0
            ? wallet.maxFreezeShields
            : widget.streak.maxFreezeShields;
        final liveStreak = widget.streak.copyWith(
          currentStreak: currentStreak,
          longestStreak: longestStreak,
          freezeShields: shields,
          maxFreezeShields: maxShields,
        );

        return Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.borderSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: c.warningSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.local_fire_department_rounded,
                          color: c.warning,
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Chuỗi $currentStreak ngày',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                fontFeatures: AppTypography.tabular,
                                color: c.textPrimary,
                              ),
                            ),
                            Text(
                              'Kỷ lục dài nhất: $longestStreak ngày',
                              style: TextStyle(
                                fontSize: 13,
                                color: c.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.close_rounded, color: c.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: c.canvas,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Khiên bảo vệ',
                                style: TextStyle(fontSize: 12, color: c.textMuted),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Icon(Icons.shield_rounded, color: c.info, size: 20),
                                  const SizedBox(width: 6),
                                  Text(
                                    '$shields / $maxShields',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: AppTypography.tabular,
                                      color: c.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            HapticService.light();
                            showDialog(
                              context: context,
                              builder: (_) => FreezeShieldDialog(streak: liveStreak),
                            ).then((_) => widget.onStreakUpdated?.call());
                          },
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: c.infoSoft,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: c.info.withValues(alpha: 0.35)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Kích hoạt khiên',
                                  style: TextStyle(fontSize: 12, color: c.info),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.add_circle_outline_rounded, color: c.info, size: 18),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'Mua khiên bảo vệ',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: c.textPrimary,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Monthly header with < Month, Year > controls
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Tháng ${_visibleMonth.month}, ${_visibleMonth.year}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tháng trước',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _shiftMonth(-1),
                        icon: Icon(Icons.chevron_left_rounded, color: c.textPrimary),
                      ),
                      IconButton(
                        tooltip: 'Tháng sau',
                        visualDensity: VisualDensity.compact,
                        onPressed: _canGoNextMonth ? () => _shiftMonth(1) : null,
                        icon: Icon(
                          Icons.chevron_right_rounded,
                          color: _canGoNextMonth ? c.textPrimary : c.textSoft.withValues(alpha: 0.35),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Fixed 7-column Vietnamese weekday headers (T2 .. CN)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    decoration: BoxDecoration(
                      color: c.canvas,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: c.isDark ? c.borderSubtle : c.borderCard),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: _weekdayHeaders.map((label) {
                            final isWeekend = label == 'CN';
                            return Expanded(
                              child: Center(
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: isWeekend ? c.primaryAction : c.textMuted,
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        for (int week = 0; week < rowCount; week++) ...[
                          if (week > 0) const SizedBox(height: 6),
                          Row(
                            children: List.generate(7, (weekdayIdx) {
                              final cellIndex = week * 7 + weekdayIdx;
                              final dayNumber = cellIndex - firstWeekdayOffset + 1;
                              if (dayNumber < 1 || dayNumber > daysInMonth) {
                                return const Expanded(child: SizedBox(height: 40));
                              }

                              final date = DateTime(_visibleMonth.year, _visibleMonth.month, dayNumber);
                              final isToday = date == _todayDateOnly;
                              final isFuture = date.isAfter(_todayDateOnly);
                              final isCompleted = !isFuture && _isCompletedDate(date, currentStreak);

                          Color bgColor = Colors.transparent;
                          Color textColor = isFuture
                              ? c.textSoft.withValues(alpha: 0.45)
                              : c.textPrimary;
                          Border? border;

                          if (isCompleted) {
                            bgColor = c.warningSoft;
                            textColor = c.isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
                            border = Border.all(
                              color: c.warning.withValues(alpha: isToday ? 1.0 : 0.55),
                              width: isToday ? 1.8 : 1.1,
                            );
                          } else if (isToday) {
                            bgColor = c.accentSoft;
                            textColor = c.accentStrong;
                            border = Border.all(color: c.primaryAction, width: 1.6);
                          }

                          return Expanded(
                            child: Tooltip(
                              message:
                                  '${dayNumber.toString().padLeft(2, '0')}/${_visibleMonth.month.toString().padLeft(2, '0')}/${_visibleMonth.year}: ${isCompleted ? 'Đã hoàn thành mục tiêu ngày' : (isToday ? 'Hôm nay' : (isFuture ? 'Ngày sắp tới' : 'Chưa ghi nhận'))}',
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: bgColor,
                                    shape: BoxShape.circle,
                                    border: border,
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Text(
                                        '$dayNumber',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: (isCompleted || isToday)
                                              ? FontWeight.w800
                                              : FontWeight.w500,
                                          fontFeatures: AppTypography.tabular,
                                          color: textColor,
                                        ),
                                      ),
                                      if (isCompleted)
                                        Positioned(
                                          bottom: 2,
                                          child: Container(
                                            width: 4,
                                            height: 4,
                                            decoration: BoxDecoration(
                                              color: c.warning,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      _buildLegendItem(c, c.warning, 'Đã học'),
                      _buildLegendItem(c, c.primaryAction, 'Hôm nay'),
                      _buildLegendItem(c, c.info, 'Khiên bảo vệ'),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLegendItem(AppSemanticColors c, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: c.textMuted),
        ),
      ],
    );
  }
}
