import '../data/mini_games_dataset.dart';
import '../data/pvp_questions_dataset.dart';
import '../models/game_models.dart';

/// Pure coordination helpers for real-time 1v1 PvP matches over Supabase Realtime.
class PvpRealtimeCoordinator {
  /// Deterministic host selector so both players agree on who chooses the question set.
  static bool isMatchHost(String myId, String opponentId) {
    return myId.compareTo(opponentId) <= 0;
  }

  /// Resolves the shared question set by [setId], falling back cleanly to difficulty set.
  static PvpQuestionSet resolveQuestionSet(GameDifficulty difficulty,
      {String? setId}) {
    final sets = PvpQuestionsDataset.getSets(difficulty);
    if (setId != null && setId.isNotEmpty) {
      for (final s in sets) {
        if (s.setId == setId) return s;
      }
    }
    return sets.first;
  }

  /// Extracts opponent score/combo update if event originated from the other player.
  static ({int score, int combo})? parseScoreUpdate(
    Map<String, dynamic> payload,
    String myId,
    String opponentId,
  ) {
    final fromId = payload['fromId']?.toString();
    if (fromId == null || fromId == myId || fromId != opponentId) return null;
    final score = payload['score'];
    final combo = payload['combo'] ?? 0;
    if (score is! num ||
        !score.isFinite ||
        score < 0 ||
        score > 10000 ||
        combo is! num ||
        !combo.isFinite ||
        combo < 0 ||
        combo > 200) {
      return null;
    }
    return (score: score.toInt(), combo: combo.toInt());
  }

  /// Returns true when the opponent broadcast a surrender message.
  static bool isOpponentSurrender(
      Map<String, dynamic> payload, String myId, String opponentId) {
    final fromId = payload['fromId']?.toString();
    return fromId != null && fromId != myId && fromId == opponentId;
  }
}
