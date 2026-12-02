import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/session_scope.dart';
import '../../mini_games/services/pvp_rank_service.dart';

class UserProfileService {
  static String get _keyAvatar => SessionScope.scopedKey('user_avatar_id');
  static String get _keyBio => SessionScope.scopedKey('user_bio');
  static String get _keyHighestRank => SessionScope.scopedKey('pvp_highest_rank_index');
  static String get _keyWins => SessionScope.scopedKey('pvp_match_wins');
  static String get _keyLosses => SessionScope.scopedKey('pvp_match_losses');

  static const String defaultBio = 'Quyết tâm bứt phá điểm số IELTS cùng The IELTS Spells! 🎯';

  static Future<String?> getAvatar() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyAvatar);
  }

  static Future<void> setAvatar(String avatarId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAvatar, avatarId);
  }

  static Future<String> getBio() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyBio) ?? defaultBio;
  }

  static Future<void> setBio(String bio) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBio, bio.trim());
  }

  static Future<PvpRankTier> getHighestRank() async {
    final prefs = await SharedPreferences.getInstance();
    final highestIdx = prefs.getInt(_keyHighestRank);
    final currentPoints = await PvpRankService.getRankPoints();
    final currentTier = PvpRankTier.fromPoints(currentPoints);

    if (highestIdx == null || highestIdx < currentTier.index) {
      await prefs.setInt(_keyHighestRank, currentTier.index);
      return currentTier;
    }
    return PvpRankTier.values[highestIdx.clamp(0, PvpRankTier.values.length - 1)];
  }

  static Future<void> updateHighestRankOnPointsChanged(int newPoints) async {
    final prefs = await SharedPreferences.getInstance();
    final currentTier = PvpRankTier.fromPoints(newPoints);
    final highestIdx = prefs.getInt(_keyHighestRank) ?? 0;
    if (currentTier.index > highestIdx) {
      await prefs.setInt(_keyHighestRank, currentTier.index);
    }
  }

  static Future<void> recordMatchResult({required bool isVictory}) async {
    final prefs = await SharedPreferences.getInstance();
    if (isVictory) {
      final currentWins = prefs.getInt(_keyWins) ?? 0;
      await prefs.setInt(_keyWins, currentWins + 1);
    } else {
      final currentLosses = prefs.getInt(_keyLosses) ?? 0;
      await prefs.setInt(_keyLosses, currentLosses + 1);
    }
  }

  static Future<Map<String, dynamic>> getPvpStats() async {
    final prefs = await SharedPreferences.getInstance();
    final wins = prefs.getInt(_keyWins) ?? 0;
    final losses = prefs.getInt(_keyLosses) ?? 0;
    final total = wins + losses;
    final winRate = total > 0 ? ((wins / total) * 100).round() : 0;
    return {
      'wins': wins,
      'losses': losses,
      'total': total,
      'winRate': winRate,
    };
  }

  /// Clears locally stored profile avatar, bio, and PvP counters on sign-out.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyAvatar);
    await prefs.remove(_keyBio);
    await prefs.remove(_keyHighestRank);
    await prefs.remove(_keyWins);
    await prefs.remove(_keyLosses);
  }
}
