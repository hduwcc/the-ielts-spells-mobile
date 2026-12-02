import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../models/streak_model.dart';
import 'freeze_shield_dialog.dart';

class StreakCalendarModal extends StatelessWidget {
  final StreakModel streak;
  final VoidCallback? onStreakUpdated;

  const StreakCalendarModal({
    super.key,
    required this.streak,
    this.onStreakUpdated,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final now = DateTime.now();
    final List<Map<String, dynamic>> history = [];
    final int streakCount = streak.currentStreak;
    for (int i = 27; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      final dateStr = d.toIso8601String().split('T')[0];
      final bool isWithinStreak = i < streakCount;
      history.add({
        'date': dateStr,
        'status': isWithinStreak ? 'COMPLETED' : 'INCOMPLETE',
        'xp': isWithinStreak ? (i == 0 ? streak.todayXp : 30) : 0,
      });
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: c.borderSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(
                  Icons.local_fire_department_rounded,
                  color: c.warning,
                  size: 32,
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Chuỗi ${streak.currentStreak} ngày',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      'Kỷ lục dài nhất: ${streak.longestStreak} ngày',
                      style: TextStyle(
                        fontSize: 13,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close_rounded, color: c.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.canvas,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.borderCard),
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
                              '${streak.freezeShields} / ${streak.maxFreezeShields}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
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
                  child: GestureDetector(
                    onTap: () {
                      HapticService.light();
                      showDialog(
                        context: context,
                        builder: (_) => FreezeShieldDialog(streak: streak),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.info.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: c.info.withValues(alpha: 0.4)),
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
                              const SizedBox(width: 4),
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
            const SizedBox(height: 24),
            Text(
              'Nhật ký hoạt động tháng này',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: history.map((item) {
                final status = item['status'] as String;
                final isCompleted = status == 'COMPLETED';
                final isFrozen = status == 'FROZEN';

                Color dotColor = c.borderCard;
                IconData? icon;
                if (isCompleted) {
                  dotColor = c.warning;
                  icon = Icons.local_fire_department_rounded;
                } else if (isFrozen) {
                  dotColor = c.info;
                  icon = Icons.shield_rounded;
                }

                return Tooltip(
                  message:
                      '${item['date']}: ${isCompleted ? "Hoàn thành" : (isFrozen ? "Dùng khiên" : "Chưa học")}',
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: dotColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(color: dotColor, width: 1.5),
                    ),
                    child: icon != null
                        ? Icon(icon, color: dotColor, size: 20)
                        : const SizedBox(),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                _buildLegendItem(c, c.warning, 'Đã học'),
                _buildLegendItem(c, c.info, 'Khiên bảo vệ'),
                _buildLegendItem(c, c.borderSoft, 'Chưa học'),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(AppSemanticColors c, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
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
