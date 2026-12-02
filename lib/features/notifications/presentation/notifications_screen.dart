import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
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
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final c = AppColors.of(ctx);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lịch nhắc học cá nhân hóa',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tối đa 2 thông báo/ngày • Tự động nghỉ trong Giờ yên tĩnh (22:30–07:30) hoặc khi bạn đã xong Lộ trình hôm nay.',
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Nhắc học theo khung giờ vàng',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.textPrimary)),
                    value: draft.dailyReminderEnabled,
                    activeThumbColor: c.primaryAction,
                    onChanged: (v) => setModalState(() => draft = draft.copyWith(dailyReminderEnabled: v)),
                  ),
                  if (draft.dailyReminderEnabled) ...[
                    Text('Chọn giờ nhắc hằng ngày:',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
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
                    title: Text('Cứu chuỗi Streak (21:30)',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.textPrimary)),
                    subtitle: Text('Nhắc nhẹ khi bạn có chuỗi >= 2 ngày nhưng chưa học hôm nay',
                        style: TextStyle(fontSize: 11.5, color: c.textMuted)),
                    value: draft.streakSaverEnabled,
                    activeThumbColor: c.primaryAction,
                    onChanged: (v) => setModalState(() => draft = draft.copyWith(streakSaverEnabled: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Lời mời Thách đấu 1v1 & Bạn bè',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: c.textPrimary)),
                    value: draft.pvpChallengeAlert,
                    activeThumbColor: c.primaryAction,
                    onChanged: (v) => setModalState(() => draft = draft.copyWith(pvpChallengeAlert: v)),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.primaryAction,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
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
                              backgroundColor: c.success,
                            ),
                          );
                        }
                      },
                      child: const Text('Lưu Lịch Nhắc Học', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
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
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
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
          ? Center(child: CircularProgressIndicator(color: c.accentStrong))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.info.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: c.info.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.notifications_active_rounded, color: c.info),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _schedule.dailyReminderEnabled
                                ? 'Lịch nhắc hằng ngày đang bật lúc ${_schedule.preferredStudyTime} • Streak Saver ${_schedule.streakSaverEnabled ? "BẬT" : "TẮT"}'
                                : 'Thông báo nhắc học hằng ngày đang tắt',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textPrimary),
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
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: c.borderCard),
                      ),
                      child: const AppEmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'Chưa có thông báo nào',
                        subtitle:
                            'Khi đến giờ học, có lời mời thách đấu 1v1 hoặc giáo viên chấm xong bài, thông báo sẽ hiện ở đây.',
                      ),
                    )
                  else
                    ..._items.map((item) {
                      final isDragon = item.mascotType.toUpperCase() == 'DRAGON';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: item.isRead ? c.surface : c.accentSoft.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: item.isRead ? c.borderCard : c.borderHighlight,
                          ),
                        ),
                        child: ListTile(
                          onTap: () => _onTapNotice(item),
                          leading: _leadingFor(c, item, isDragon),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: TextStyle(
                                    fontWeight: item.isRead ? FontWeight.w600 : FontWeight.w700,
                                    fontSize: 14,
                                    color: c.textPrimary,
                                  ),
                                ),
                              ),
                              if (!item.isRead)
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: c.primaryAction,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              item.body,
                              style: TextStyle(fontSize: 12.5, color: c.textMuted, height: 1.35),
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

  Widget _leadingFor(AppSemanticColors c, AppNotificationItem item, bool isDragon) {
    if (item.type.contains('PVP')) {
      return CircleAvatar(
        backgroundColor: c.warning.withValues(alpha: 0.16),
        child: Icon(Icons.flash_on_rounded, color: c.warning),
      );
    }
    if (item.type.contains('FRIEND')) {
      return CircleAvatar(
        backgroundColor: c.success.withValues(alpha: 0.16),
        child: Icon(Icons.people_alt_rounded, color: c.success),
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
