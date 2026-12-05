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

  const PvpRankTier(
      this.label, this.badge, this.minPoints, this.maxPoints, this.color);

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
  static Future<PvpRankResult> applyVerifiedResult(
      Map<String, dynamic> result) async {
    if (result['status'] != 'FINISHED' || result['wallet'] is! Map) {
      throw StateError('Kết quả chưa được máy chủ xác nhận.');
    }
    final generation = SessionScope.generation;
    final rankKey = _keyRankPoints;
    final old = await getRankPoints();
    if (generation != SessionScope.generation) {
      throw StateError('Phiên đã thay đổi.');
    }
    final wallet = Map<String, dynamic>.from(result['wallet'] as Map);
    final points = (wallet['pvpRankPoints'] as num).toInt();
    await EconomyService.instance.applyVerifiedWallet(wallet);
    final prefs = await SharedPreferences.getInstance();
    if (generation != SessionScope.generation) {
      throw StateError('Phiên đã thay đổi.');
    }
    await prefs.setInt(rankKey, points);
    if (generation != SessionScope.generation) {
      throw StateError('Phiên đã thay đổi.');
    }
    await UserProfileService.updateHighestRankOnPointsChanged(points);
    return PvpRankResult(
        oldPoints: old,
        newPoints: points,
        deltaPoints: points - old,
        oldTier: PvpRankTier.fromPoints(old),
        newTier: PvpRankTier.fromPoints(points),
        xpEarned: 0,
        isRankEligible: result['ranked'] == true,
        note: result['draw'] == true
            ? 'Hòa trận • Điểm Rank giữ nguyên.'
            : 'Kết quả và phần thưởng đã được máy chủ xác nhận.');
  }

  static String get _keyRankPoints => SessionScope.scopedKey('pvp_rank_points');
  static const int _initialPoints = 120; // Default: Bronze

  static Future<int> getRankPoints() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_keyRankPoints) ??
        prefs.getInt('pvp_rank_points') ??
        _initialPoints;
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
    final oldPoints = prefs.getInt(_keyRankPoints) ??
        prefs.getInt('pvp_rank_points') ??
        _initialPoints;
    final oldTier = PvpRankTier.fromPoints(oldPoints);

    int deltaPoints = 0;
    int xpEarned = 0;
    bool isRankEligible = false;
    String note = '';

    if (isPracticeBot || isFriendlyMatch || !isRealPlayer) {
      // Friendly match (practice vs Ignis/Spellie or 1v1 friend invite): never changes Arena Rank!
      isRankEligible = false;
      deltaPoints = 0;
      note = isSurrender
          ? 'Đã rời trận giao hữu. Điểm Xếp hạng không thay đổi.'
          : 'Đấu giao hữu • Điểm Xếp hạng Đấu trường giữ nguyên.';
    } else {
      // Local booleans are never evidence for a ranked result.
      return PvpRankResult(
          oldPoints: oldPoints,
          newPoints: oldPoints,
          deltaPoints: 0,
          oldTier: oldTier,
          newTier: oldTier,
          xpEarned: 0,
          isRankEligible: false,
          note: 'Điểm Rank chờ kết quả đã được máy chủ xác nhận.');
    }

    final newPoints = (oldPoints + deltaPoints).clamp(0, 99999);
    final newTier = PvpRankTier.fromPoints(newPoints);

    if (maxCombo >= 5) {
      await QuestService.incrementQuest('quest_mini_game', 1);
    }

    // Submit backend analytics
    if (!isSurrender) {
      final receipt = await ApiClient.submitGameResult(
        gameType: isPracticeBot ? 'PVP_PRACTICE_BOT' : 'PVP_BOT_FALLBACK',
        score: myScore,
        maxCombo: maxCombo,
        timeSpentSeconds: 45,
      );
      xpEarned = (receipt['xpEarned'] as num? ?? 0).toInt();
      if (receipt['success'] == true) {
        await QuestService.incrementQuest('quest_daily_xp', xpEarned);
      } else {
        note = '$note Hoạt động đang chờ đồng bộ XP.';
      }
    }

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
