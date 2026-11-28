import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../friends/presentation/friends_screen.dart';
import '../../personalization/models/mascot_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../vocab_srs/presentation/srs_deck_screen.dart';
import '../services/notification_center_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _isLoading = true;
  List<AppNotificationItem> _items = [];
  StudyNotificationSchedule _schedule = const StudyNotificationSchedule();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final items = await NotificationCenterService.instance.fetchFeed();
    final schedule = await NotificationCenterService.instance.getSchedule();
    if (mounted) {
      setState(() {
        _items = items;
        _schedule = schedule;
        _isLoading = false;
      });
    }
  }

  Future<void> _openScheduleSettings() async {
    HapticService.selection();
    var draft = _schedule;
    const presetTimes = ['07:30', '12:30', '19:30', '20:00', '20:30', '21:00'];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '⏰ Lịch nhắc học cá nhân hóa',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Tối đa 2 thông báo/ngày • Tự động nghỉ trong Giờ yên tĩnh (22:30–07:30) hoặc khi bạn đã xong Lộ trình hôm nay.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Nhắc học theo khung giờ vàng', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  value: draft.dailyReminderEnabled,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => draft = draft.copyWith(dailyReminderEnabled: v)),
                ),
                if (draft.dailyReminderEnabled) ...[
                  const Text('Chọn giờ nhắc hằng ngày:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ...presetTimes.map((t) => ChoiceChip(
                            label: Text(t),
                            selected: draft.preferredStudyTime == t,
                            onSelected: (_) => setModalState(() => draft = draft.copyWith(preferredStudyTime: t)),
                          )),
                      ActionChip(
                        avatar: const Icon(Icons.access_time_rounded, size: 16),
                        label: const Text('Tùy chỉnh'),
                        onPressed: () async {
                          final parts = draft.preferredStudyTime.split(':');
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(parts.first) ?? 20,
                              minute: int.tryParse(parts.last) ?? 0,
                            ),
                          );
                          if (picked != null) {
                            final hh = picked.hour.toString().padLeft(2, '0');
                            final mm = picked.minute.toString().padLeft(2, '0');
                            setModalState(() => draft = draft.copyWith(preferredStudyTime: '$hh:$mm'));
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cứu chuỗi Streak (21:30)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: const Text('Nhắc nhẹ khi bạn có chuỗi >= 2 ngày nhưng chưa học hôm nay', style: TextStyle(fontSize: 11.5)),
                  value: draft.streakSaverEnabled,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => draft = draft.copyWith(streakSaverEnabled: v)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lời mời Thách đấu 1v1 & Bạn bè', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  value: draft.pvpChallengeAlert,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setModalState(() => draft = draft.copyWith(pvpChallengeAlert: v)),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () async {
                      final saved = await NotificationCenterService.instance.saveSchedule(draft);
                      if (mounted) setState(() => _schedule = saved);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Đã lưu lịch nhắc học (${saved.preferredStudyTime})!'),
                            backgroundColor: const Color(0xFF059669),
                          ),
                        );
                      }
                    },
                    child: const Text('Lưu Lịch Nhắc Học', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onTapNotice(AppNotificationItem item) async {
    if (!item.isRead) {
      await NotificationCenterService.instance.markRead(item.id);
    }
    if (!mounted) return;
    if (item.targetAction == 'PVP_CHALLENGE' || item.targetAction == 'FRIENDS') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const FriendsScreen()))
          .then((_) => _load());
    } else if (item.targetAction == 'SRS_REVIEW') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SrsDeckScreen()))
          .then((_) => _load());
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Thông Báo'),
        actions: [
          IconButton(
            tooltip: 'Cài đặt lịch nhắc cá nhân',
            icon: const Icon(Icons.alarm_rounded),
            onPressed: _openScheduleSettings,
          ),
          TextButton(
            onPressed: _items.any((e) => !e.isRead)
                ? () async {
                    await NotificationCenterService.instance.markAllRead();
                    _load();
                  }
                : null,
            child: const Text('Đọc hết'),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF93C5FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.notifications_active_rounded, color: Color(0xFF2563EB)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _schedule.dailyReminderEnabled
                                ? 'Lịch nhắc hằng ngày đang bật lúc ${_schedule.preferredStudyTime} • Streak Saver ${_schedule.streakSaverEnabled ? "BẬT" : "TẮT"}'
                                : 'Thông báo nhắc học hằng ngày đang tắt',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF1E3A8A)),
                          ),
                        ),
                        TextButton(
                          onPressed: _openScheduleSettings,
                          child: const Text('Chỉnh giờ'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderCard),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 54, color: AppColors.textTertiary),
                          SizedBox(height: 12),
                          Text(
                            'Chưa có thông báo nào',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Khi đến giờ học, có lời mời thách đấu 1v1 hoặc giáo viên chấm xong bài, thông báo sẽ hiện ở đây.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._items.map((item) {
                      final isDragon = item.mascotType.toUpperCase() == 'DRAGON';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: item.isRead ? Colors.white : const Color(0xFFFFF5F7),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: item.isRead ? AppColors.borderCard : AppColors.primary.withOpacity(0.4),
                          ),
                        ),
                        child: ListTile(
                          onTap: () => _onTapNotice(item),
                          leading: _leadingFor(item, isDragon),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: TextStyle(
                                    fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (!item.isRead)
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: AppColors.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              item.body,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.35),
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _leadingFor(AppNotificationItem item, bool isDragon) {
    if (item.type.contains('PVP')) {
      return const CircleAvatar(
        backgroundColor: Color(0xFFFFEDD5),
        child: Icon(Icons.flash_on_rounded, color: Color(0xFFEA580C)),
      );
    }
    if (item.type.contains('FRIEND')) {
      return const CircleAvatar(
        backgroundColor: Color(0xFFECFDF5),
        child: Icon(Icons.people_alt_rounded, color: Color(0xFF059669)),
      );
    }
    return SpellieMascotWidget(
      kind: isDragon ? MascotKind.dragon : MascotKind.owl,
      pose: MascotPose.greeting,
      size: 42,
      animateFloat: false,
    );
  }
}
