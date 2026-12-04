import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/session_scope.dart';
import '../../gamification/services/economy_service.dart';
import '../../gamification/services/quest_service.dart';
import '../../profile/services/user_profile_service.dart';

enum PvpRankTier {
  bronze('Đồng', '🥉', 0, 299, Color(0xFFCD7F32)),
  silver('Bạc', '🥈', 300, 599, Color(0xFF94A3B8)),
  gold('Vàng', '🥇', 600, 899, Color(0xFFF59E0B)),
  platinum('Bạch Kim', '💎', 900, 1199, Color(0xFF06B6D4)),
  diamond('Kim Cương', '👑', 1200, 1499, Color(0xFF8B5CF6)),
  master('Cao Thủ', '🔮', 1500, 999999, Color(0xFFEC4899));

  final String label;
  final String badge;
  final int minPoints;
  final int maxPoints;
  final Color color;

  const PvpRankTier(this.label, this.badge, this.minPoints, this.maxPoints, this.color);

  static PvpRankTier fromPoints(int points) {
    if (points >= master.minPoints) return master;
    if (points >= diamond.minPoints) return diamond;
    if (points >= platinum.minPoints) return platinum;
    if (points >= gold.minPoints) return gold;
    if (points >= silver.minPoints) return silver;
    return bronze;
  }
}

class PvpRankResult {
  final int oldPoints;
  final int newPoints;
  final int deltaPoints;
  final PvpRankTier oldTier;
  final PvpRankTier newTier;
  final int xpEarned;
  final bool isRankEligible;
  final String note;

  bool get didRankUp => newTier.index > oldTier.index;
  bool get didRankDown => newTier.index < oldTier.index;

  const PvpRankResult({
    required this.oldPoints,
    required this.newPoints,
    required this.deltaPoints,
    required this.oldTier,
    required this.newTier,
    required this.xpEarned,
    required this.isRankEligible,
    required this.note,
  });
}

class PvpRankService {
  static String get _keyRankPoints => SessionScope.scopedKey('pvp_rank_points');
  static const int _initialPoints = 120; // Default: Bronze

  static Future<int> getRankPoints() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyRankPoints) ?? prefs.getInt('pvp_rank_points') ?? _initialPoints;
  }

  /// Resets local rank cache on sign-out so another user does not inherit points.
  static Future<void> clearLocalRank() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyRankPoints);
    await prefs.remove('pvp_rank_points');
  }

  static double getTierProgress(int points) {
    final tier = PvpRankTier.fromPoints(points);
    if (tier == PvpRankTier.master) return 1.0;
    final range = tier.maxPoints - tier.minPoints + 1;
    final current = points - tier.minPoints;
    return (current / range).clamp(0.0, 1.0);
  }

  static Future<PvpRankResult> processMatchResult({
    required bool isVictory,
    required bool isRealPlayer,
    required bool isSurrender,
    required bool isPracticeBot,
    bool isFriendlyMatch = false,
    required int myScore,
    required int maxCombo,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final oldPoints = prefs.getInt(_keyRankPoints) ?? prefs.getInt('pvp_rank_points') ?? _initialPoints;
    final oldTier = PvpRankTier.fromPoints(oldPoints);

    int deltaPoints = 0;
    int xpEarned = 0;
    bool isRankEligible = false;
    String note = '';

    if (isPracticeBot || isFriendlyMatch || !isRealPlayer) {
      // Friendly match (practice vs Ignis/Spellie or 1v1 friend invite): never changes Arena Rank!
      isRankEligible = false;
      deltaPoints = 0;
      xpEarned = isSurrender ? 0 : (isVictory ? 5 : 2);
      note = isSurrender
          ? 'Đã rời trận giao hữu. Điểm Xếp hạng không thay đổi.'
          : 'Đấu giao hữu • Điểm Xếp hạng Đấu trường giữ nguyên.';
    } else {
      // Public Ranked 1v1 match with real online opponent
      isRankEligible = true;
      if (isSurrender) {
        deltaPoints = -10;
        xpEarned = 0;
        note = 'Đã rời trận Xếp hạng (-10 Điểm Rank).';
      } else if (isVictory) {
        deltaPoints = 25;
        xpEarned = 15;
        note = 'Chiến thắng trận Xếp hạng (+25 Điểm Rank)!';
      } else if (EconomyService.instance.current.rankShields > 0) {
        deltaPoints = 0;
        xpEarned = 5;
        note = '🛡️ Khiên Bảo Vệ Rank đã giữ nguyên điểm RP cho bạn!';
      } else {
        deltaPoints = -10;
        xpEarned = 5;
        note = 'Thua trận Xếp hạng (-10 Điểm Rank).';
      }
    }

    final newPoints = (oldPoints + deltaPoints).clamp(0, 99999);
    final newTier = PvpRankTier.fromPoints(newPoints);

    // Save rank only for ranked matches
    if (isRankEligible) {
      await prefs.setInt(_keyRankPoints, newPoints);
      await UserProfileService.updateHighestRankOnPointsChanged(newPoints);
      await UserProfileService.recordMatchResult(isVictory: isVictory);
    }
    if (xpEarned > 0) {
      final currentXp = prefs.getInt('today_xp') ?? 0;
      final totalXp = prefs.getInt('total_xp') ?? 0;
      await prefs.setInt('today_xp', currentXp + xpEarned);
      await prefs.setInt('total_xp', totalXp + xpEarned);
      await QuestService.incrementQuest('quest_daily_xp', xpEarned);
    }

    if (maxCombo >= 5) {
      await QuestService.incrementQuest('quest_mini_game', 1);
    }

    // Submit backend analytics
    try {
      await ApiClient.submitGameResult(
        gameType: isPracticeBot ? 'PVP_PRACTICE_BOT' : (isRealPlayer ? 'PVP_REALTIME' : 'PVP_BOT_FALLBACK'),
        score: myScore,
        maxCombo: maxCombo,
        timeSpentSeconds: 45,
      );
    } catch (_) {}

    return PvpRankResult(
      oldPoints: oldPoints,
      newPoints: newPoints,
      deltaPoints: deltaPoints,
      oldTier: oldTier,
      newTier: newTier,
      xpEarned: xpEarned,
      isRankEligible: isRankEligible,
      note: note,
    );
  }
}
