import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/services/session_scope.dart';
import '../models/daily_quest_model.dart';
import 'economy_service.dart';

class QuestService {
  static String get _keyLastDate => SessionScope.scopedKey('daily_quests_date');
  static String get _keyGrandClaimed => SessionScope.scopedKey('daily_quests_grand_claimed');

  static Future<List<DailyQuest>> getDailyQuests(int currentTodayXp) async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = prefs.getString(_keyLastDate);

    // If new day, reset daily progress
    if (lastDate != todayStr) {
      await prefs.setString(_keyLastDate, todayStr);
      await prefs.setInt(SessionScope.scopedKey('quest_curated_session_progress'), 0);
      await prefs.setBool(SessionScope.scopedKey('quest_curated_session_claimed'), false);
      await prefs.setInt(SessionScope.scopedKey('quest_mini_game_progress'), 0);
      await prefs.setBool(SessionScope.scopedKey('quest_mini_game_claimed'), false);
      await prefs.setBool(SessionScope.scopedKey('quest_daily_xp_claimed'), false);
      await prefs.setBool(_keyGrandClaimed, false);
    }

    final sProgress = prefs.getInt(SessionScope.scopedKey('quest_curated_session_progress')) ?? 0;
    final sClaimed = prefs.getBool(SessionScope.scopedKey('quest_curated_session_claimed')) ?? false;

    final gProgress = prefs.getInt(SessionScope.scopedKey('quest_mini_game_progress')) ?? 0;
    final gClaimed = prefs.getBool(SessionScope.scopedKey('quest_mini_game_claimed')) ?? false;

    final xpClaimed = prefs.getBool(SessionScope.scopedKey('quest_daily_xp_claimed')) ?? false;

    return [
      DailyQuest(
        id: 'quest_curated_session',
        title: 'Luyện 1 bài từ vựng',
        description: 'Hoàn thành 10 từ trong Kho từ vựng tuyển chọn',
        target: 1,
        current: sProgress,
        xpReward: 10,
        icon: Icons.auto_stories,
        isClaimed: sClaimed,
      ),
      DailyQuest(
        id: 'quest_mini_game',
        title: 'Thợ săn combo phản xạ',
        description: 'Đạt combo 5+ trong Đấu trường mini-games',
        target: 5,
        current: gProgress,
        xpReward: 10,
        icon: Icons.bolt,
        isClaimed: gClaimed,
      ),
      DailyQuest(
        id: 'quest_daily_xp',
        title: 'Kiên trì học mỗi ngày',
        description: 'Hoàn thành ít nhất 1 hoạt động học hôm nay',
        target: 1,
        current: currentTodayXp > 0 ? 1 : 0,
        xpReward: 10,
        icon: Icons.local_fire_department,
        isClaimed: xpClaimed,
      ),
    ];
  }

  static Future<void> incrementQuest(String questId, int amount) async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final lastDate = prefs.getString(_keyLastDate);
    if (lastDate != todayStr) {
      await prefs.setString(_keyLastDate, todayStr);
    }

    final key = SessionScope.scopedKey('${questId}_progress');
    final current = prefs.getInt(key) ?? 0;
    await prefs.setInt(key, current + amount);
  }

  static Future<bool> claimReward(String questId, int gemReward) async {
    final prefs = await SharedPreferences.getInstance();
    final key = SessionScope.scopedKey('${questId}_claimed');
    final alreadyClaimed = prefs.getBool(key) ?? false;
    if (alreadyClaimed) return false;

    await prefs.setBool(key, true);
    final stepKey = questId == 'quest_curated_session'
        ? 'QUEST_1'
        : (questId == 'quest_mini_game' ? 'QUEST_2' : 'QUEST_3');
    await EconomyService.instance.claimRoutineReward(stepKey);

    AudioService.playLevelUp();
    HapticService.medium();
    return true;
  }

  static Future<bool> isGrandChestClaimed() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyGrandClaimed) ?? false;
  }

  static Future<bool> claimGrandChest() async {
    final prefs = await SharedPreferences.getInstance();
    final alreadyClaimed = prefs.getBool(_keyGrandClaimed) ?? false;
    if (alreadyClaimed) return false;

    await prefs.setBool(_keyGrandClaimed, true);

    final shields = prefs.getInt('freeze_shields') ?? 0;
    await prefs.setInt('freeze_shields', (shields + 1).clamp(0, 3));
    await EconomyService.instance.claimRoutineReward('CHEST');

    AudioService.playLevelUp();
    HapticService.heavy();
    return true;
  }

  static Future<DailyQuestsSummary> getSummary(int todayXp) async {
    final quests = await getDailyQuests(todayXp);
    final completedCount = quests.where((q) => q.isCompleted).length;
    final hasUnclaimedQuest = quests.any((q) => q.isCompleted && !q.isClaimed);
    final allCompleted = quests.every((q) => q.isCompleted);
    final grandClaimed = await isGrandChestClaimed();
    final hasUnclaimedGrand = allCompleted && !grandClaimed;

    return DailyQuestsSummary(
      completedCount: completedCount,
      totalCount: quests.length,
      hasUnclaimedReward: hasUnclaimedQuest || hasUnclaimedGrand,
    );
  }

  /// Clears locally cached daily quest progress and claim flags on sign-out.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = [
      _keyLastDate,
      _keyGrandClaimed,
      SessionScope.scopedKey('quest_curated_session_progress'),
      SessionScope.scopedKey('quest_curated_session_claimed'),
      SessionScope.scopedKey('quest_mini_game_progress'),
      SessionScope.scopedKey('quest_mini_game_claimed'),
      SessionScope.scopedKey('quest_daily_xp_progress'),
      SessionScope.scopedKey('quest_daily_xp_claimed'),
      'daily_quests_date',
      'daily_quests_grand_claimed',
      'quest_curated_session_progress',
      'quest_curated_session_claimed',
      'quest_mini_game_progress',
      'quest_mini_game_claimed',
      'quest_daily_xp_progress',
      'quest_daily_xp_claimed',
    ];
    for (final key in keys) {
      await prefs.remove(key);
    }
  }
}

class DailyQuestsSummary {
  final int completedCount;
  final int totalCount;
  final bool hasUnclaimedReward;

  const DailyQuestsSummary({
    required this.completedCount,
    required this.totalCount,
    required this.hasUnclaimedReward,
  });
}
