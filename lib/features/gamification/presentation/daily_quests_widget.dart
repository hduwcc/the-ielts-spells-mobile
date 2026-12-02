import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../models/daily_quest_model.dart';
import '../services/quest_service.dart';

class DailyQuestsWidget extends StatefulWidget {
  final int todayXp;
  final VoidCallback onQuestsUpdated;

  const DailyQuestsWidget({
    super.key,
    required this.todayXp,
    required this.onQuestsUpdated,
  });

  static Future<void> showModal(
    BuildContext context, {
    required int todayXp,
    required VoidCallback onQuestsUpdated,
  }) {
    HapticService.selection();
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        builder: (sheetCtx, scrollController) {
          final c = AppColors.of(sheetCtx);
          return Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: c.borderSoft,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
                    children: [
                      DailyQuestsWidget(
                        todayXp: todayXp,
                        onQuestsUpdated: onQuestsUpdated,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  State<DailyQuestsWidget> createState() => _DailyQuestsWidgetState();
}

class _DailyQuestsWidgetState extends State<DailyQuestsWidget> {
  List<DailyQuest> _quests = [];
  bool _isGrandClaimed = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadQuests();
  }

  @override
  void didUpdateWidget(covariant DailyQuestsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.todayXp != widget.todayXp) {
      _loadQuests();
    }
  }

  Future<void> _loadQuests() async {
    final quests = await QuestService.getDailyQuests(widget.todayXp);
    final grandClaimed = await QuestService.isGrandChestClaimed();
    if (mounted) {
      setState(() {
        _quests = quests;
        _isGrandClaimed = grandClaimed;
        _isLoading = false;
      });
    }
  }

  Future<void> _claimReward(DailyQuest quest) async {
    HapticService.selection();
    final ok = await QuestService.claimReward(quest.id, quest.xpReward);
    if (ok) {
      AudioService.playSuccess();
      await _loadQuests();
      widget.onQuestsUpdated();
    }
  }

  Future<void> _claimGrandChest() async {
    HapticService.heavy();
    final ok = await QuestService.claimGrandChest();
    if (ok) {
      AudioService.playLevelUp();
      await _loadQuests();
      widget.onQuestsUpdated();

      if (mounted) {
        final c = AppColors.of(context);
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Mở Rương Đại Pháp Sư!'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.inventory_2_rounded, size: 54, color: c.gold),
                const SizedBox(height: 12),
                const Text(
                  'Bạn đã xuất sắc hoàn thành trọn vẹn cả 3 nhiệm vụ ngày hôm nay!\n\nNhận ngay: +25 💎 thưởng & +1 Khiên Bảo Vệ Chuỗi học.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.4),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Tuyệt vời!'),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox.shrink();
    }

    final c = AppColors.of(context);
    final allCompleted = _quests.every((q) => q.isCompleted);
    final completedCount = _quests.where((q) => q.isCompleted).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.military_tech_rounded, color: c.gold, size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Nhiệm vụ hôm nay',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (allCompleted ? c.success : c.warning).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$completedCount/${_quests.length} hoàn thành',
                  style: AppTypography.tabularStyle(
                    TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: allCompleted ? c.success : c.warning,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ..._quests.map((q) => _buildQuestTile(c, q)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: allCompleted && !_isGrandClaimed
                  ? c.gold.withValues(alpha: 0.12)
                  : c.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: allCompleted && !_isGrandClaimed
                    ? c.gold.withValues(alpha: 0.45)
                    : c.borderCard,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.card_giftcard_rounded,
                  size: 26,
                  color: allCompleted && !_isGrandClaimed ? c.gold : c.textSoft,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isGrandClaimed
                            ? 'Đã mở Rương Đại Pháp Sư hôm nay'
                            : 'Rương Thưởng Đại Pháp Sư',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: _isGrandClaimed ? c.textMuted : c.textPrimary,
                        ),
                      ),
                      Text(
                        _isGrandClaimed
                            ? 'Hẹn gặp lại bạn ở nhiệm vụ ngày mai!'
                            : '+25 💎 & +1 Khiên Bảo Vệ Chuỗi',
                        style: TextStyle(fontSize: 11.5, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                if (allCompleted && !_isGrandClaimed)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.gold,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(84, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 0,
                    ),
                    onPressed: _claimGrandChest,
                    child: const Text(
                      'Mở Rương',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestTile(AppSemanticColors c, DailyQuest quest) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: (quest.isCompleted ? c.success : c.accentStrong)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  quest.icon,
                  size: 18,
                  color: quest.isCompleted ? c.success : c.accentStrong,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quest.title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    Text(
                      quest.description,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: c.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (quest.isClaimed)
                Row(
                  children: [
                    Icon(Icons.check_circle_rounded, size: 16, color: c.success),
                    const SizedBox(width: 4),
                    Text(
                      'Đã nhận',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.success,
                      ),
                    ),
                  ],
                )
              else if (quest.isCompleted)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primaryAction,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(64, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () => _claimReward(quest),
                  child: Text(
                    '+${quest.xpReward} 💎',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                Text(
                  '${quest.current}/${quest.target}',
                  style: AppTypography.tabularStyle(
                    TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: c.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: quest.progress,
              backgroundColor: c.borderSoft,
              valueColor: AlwaysStoppedAnimation<Color>(
                quest.isCompleted ? c.success : c.primaryAction,
              ),
              minHeight: 4,
            ),
          ),
        ],
      ),
    );
  }
}
