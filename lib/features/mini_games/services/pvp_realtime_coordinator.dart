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
  static PvpQuestionSet resolveQuestionSet(GameDifficulty difficulty, {String? setId}) {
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
  ) {
    final fromId = payload['fromId']?.toString();
    if (fromId == null || fromId == myId) return null;
    final score = (payload['score'] as num?)?.toInt();
    final combo = (payload['combo'] as num?)?.toInt() ?? 0;
    if (score == null) return null;
    return (score: score, combo: combo);
  }

  /// Returns true when the opponent broadcast a surrender message.
  static bool isOpponentSurrender(Map<String, dynamic> payload, String myId) {
    final fromId = payload['fromId']?.toString();
    return fromId != null && fromId != myId;
  }
}
