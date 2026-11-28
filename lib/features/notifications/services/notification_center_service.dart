import 'package:flutter/foundation.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';

class AppNotificationItem {
  final String id;
  final String type;
  final String title;
  final String body;
  final String mascotType;
  final String targetAction;
  final String targetId;
  final DateTime createdAt;
  final bool isRead;

  const AppNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.mascotType,
    required this.targetAction,
    required this.targetId,
    required this.createdAt,
    required this.isRead,
  });

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) => AppNotificationItem(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? 'SYSTEM',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        mascotType: json['mascotType']?.toString() ?? 'OWL',
        targetAction: json['targetAction']?.toString() ?? '',
        targetId: json['targetId']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
        isRead: json['readAt'] != null,
      );
}

class StudyNotificationSchedule {
  final bool dailyReminderEnabled;
  final String preferredStudyTime;
  final bool streakSaverEnabled;
  final bool pvpChallengeAlert;
  final bool srsDueAlert;

  const StudyNotificationSchedule({
    this.dailyReminderEnabled = true,
    this.preferredStudyTime = '20:00',
    this.streakSaverEnabled = true,
    this.pvpChallengeAlert = true,
    this.srsDueAlert = true,
  });

  factory StudyNotificationSchedule.fromJson(Map<String, dynamic> json) => StudyNotificationSchedule(
        dailyReminderEnabled: json['dailyReminderEnabled'] != false,
        preferredStudyTime: json['preferredStudyTime']?.toString() ?? '20:00',
        streakSaverEnabled: json['streakSaverEnabled'] != false,
        pvpChallengeAlert: json['pvpChallengeAlert'] != false,
        srsDueAlert: json['srsDueAlert'] != false,
      );

  Map<String, dynamic> toJson() => {
        'dailyReminderEnabled': dailyReminderEnabled,
        'preferredStudyTime': preferredStudyTime,
        'streakSaverEnabled': streakSaverEnabled,
        'pvpChallengeAlert': pvpChallengeAlert,
        'srsDueAlert': srsDueAlert,
      };

  StudyNotificationSchedule copyWith({
    bool? dailyReminderEnabled,
    String? preferredStudyTime,
    bool? streakSaverEnabled,
    bool? pvpChallengeAlert,
    bool? srsDueAlert,
  }) {
    return StudyNotificationSchedule(
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      preferredStudyTime: preferredStudyTime ?? this.preferredStudyTime,
      streakSaverEnabled: streakSaverEnabled ?? this.streakSaverEnabled,
      pvpChallengeAlert: pvpChallengeAlert ?? this.pvpChallengeAlert,
      srsDueAlert: srsDueAlert ?? this.srsDueAlert,
    );
  }
}

class NotificationCenterService {
  NotificationCenterService._();
  static final NotificationCenterService instance = NotificationCenterService._();

  final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  Future<int> refreshUnreadCount() async {
    if (!AuthService.isAuthenticated) {
      unreadCountNotifier.value = 0;
      return 0;
    }
    final count = await ApiClient.getUnreadNotificationCount();
    unreadCountNotifier.value = count;
    return count;
  }

  Future<List<AppNotificationItem>> fetchFeed({bool unreadOnly = false}) async {
    if (!AuthService.isAuthenticated) return const [];
    final rawList = await ApiClient.getMobileNotifications(unreadOnly: unreadOnly);
    final items = rawList.map(AppNotificationItem.fromJson).toList();
    unreadCountNotifier.value = items.where((i) => !i.isRead).length;
    return items;
  }

  Future<void> markRead(String notificationId) async {
    if (!AuthService.isAuthenticated) return;
    await ApiClient.markMobileNotificationRead(notificationId);
    await refreshUnreadCount();
  }

  Future<void> markAllRead() async {
    if (!AuthService.isAuthenticated) return;
    await ApiClient.markAllMobileNotificationsRead();
    unreadCountNotifier.value = 0;
  }

  Future<StudyNotificationSchedule> getSchedule() async {
    if (!AuthService.isAuthenticated) return const StudyNotificationSchedule();
    final map = await ApiClient.getStudyNotificationSchedule();
    return map != null ? StudyNotificationSchedule.fromJson(map) : const StudyNotificationSchedule();
  }

  Future<StudyNotificationSchedule> saveSchedule(StudyNotificationSchedule schedule) async {
    if (!AuthService.isAuthenticated) return schedule;
    final map = await ApiClient.saveStudyNotificationSchedule(schedule.toJson());
    return map != null ? StudyNotificationSchedule.fromJson(map) : schedule;
  }
}
