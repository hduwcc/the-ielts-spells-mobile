import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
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
        builder: (_, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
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
        ),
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
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('🎉 Mở Rương Đại Pháp Sư!'),
            content: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.inventory_2, size: 54, color: Color(0xFFD97706)),
                SizedBox(height: 12),
                Text(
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

    final allCompleted = _quests.every((q) => q.isCompleted);
    final completedCount = _quests.where((q) => q.isCompleted).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF3E8EC)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.military_tech, color: Color(0xFFD97706), size: 20),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Nhiệm vụ hôm nay',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF292528),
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
                  color: allCompleted
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$completedCount/${_quests.length} hoàn thành',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: allCompleted
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB45309),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // List of 3 Quests
          ..._quests.map((q) => _buildQuestTile(q)),

          // Grand Chest Banner
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: allCompleted && !_isGrandClaimed
                    ? [const Color(0xFFFFFBEB), const Color(0xFFFEF3C7)]
                    : [const Color(0xFFF9FAFB), const Color(0xFFF3F4F6)],
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: allCompleted && !_isGrandClaimed
                    ? const Color(0xFFFCD34D)
                    : const Color(0xFFE5E7EB),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.card_giftcard,
                  size: 26,
                  color: allCompleted && !_isGrandClaimed
                      ? const Color(0xFFD97706)
                      : const Color(0xFF9CA3AF),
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
                          color: _isGrandClaimed
                              ? const Color(0xFF6B7280)
                              : const Color(0xFF92400E),
                        ),
                      ),
                      Text(
                        _isGrandClaimed
                            ? 'Hẹn gặp lại bạn ở nhiệm vụ ngày mai!'
                            : '+25 💎 & +1 Khiên Bảo Vệ Chuỗi',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
                if (allCompleted && !_isGrandClaimed)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD97706),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      elevation: 0,
                    ),
                    onPressed: _claimGrandChest,
                    child: const Text(
                      'Mở Rương',
                      style:
                          TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestTile(DailyQuest quest) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBF8F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF3E8EC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: quest.isCompleted
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFDF2F4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  quest.icon,
                  size: 18,
                  color: quest.isCompleted
                      ? const Color(0xFF15803D)
                      : const Color(0xFFC85F78),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quest.title,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF292528),
                      ),
                    ),
                    Text(
                      quest.description,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (quest.isClaimed)
                const Row(
                  children: [
                    Icon(Icons.check_circle, size: 16, color: Color(0xFF15803D)),
                    SizedBox(width: 4),
                    Text(
                      'Đã nhận',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF15803D),
                      ),
                    ),
                  ],
                )
              else if (quest.isCompleted)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFC85F78),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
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
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8C8288),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: quest.progress,
              backgroundColor: const Color(0xFFE5E7EB),
              valueColor: AlwaysStoppedAnimation<Color>(
                quest.isCompleted
                    ? const Color(0xFF10B981)
                    : const Color(0xFFC85F78),
              ),
              minHeight: 4,
            ),
          ),
        ],
      ),
    );
  }
}
