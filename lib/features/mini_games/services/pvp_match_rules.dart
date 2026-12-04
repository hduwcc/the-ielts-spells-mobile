import 'dart:math';

/// Fair 1v1 PvP match rules designed to reward accuracy and penalize blind answer spamming.
class PvpMatchRules {
  static const int matchDurationSeconds = 45;
  static const int baseCorrectPoints = 15;
  static const int comboStepPoints = 3;
  static const int maxComboBonus = 15; // Max single answer = 30 pts (at combo 5+)
  static const int wrongAnswerPenalty = 10; // Deducted per wrong guess (floor = 0)
  static const int correctTransitionMs = 280;
  static const int wrongLockMs = 1200; // 1.2s cooldown on single wrong guess
  static const int consecutiveWrongLockMs = 1800; // 1.8s cooldown on 2+ wrong streak
  static const int accuracyBonusMinCorrect = 5;
  static const double accuracyBonusThreshold = 0.80;
  static const int accuracyBonusPoints = 20;

  static ({
    int newScore,
    int deltaScore,
    int newCombo,
    int newWrongStreak,
    int lockDurationMs,
  }) evaluateAnswer({
    required int currentScore,
    required int currentCombo,
    required int currentWrongStreak,
    required bool isCorrect,
  }) {
    if (isCorrect) {
      final newCombo = currentCombo + 1;
      final comboBonus = min(maxComboBonus, newCombo * comboStepPoints);
      final added = baseCorrectPoints + comboBonus;
      return (
        newScore: currentScore + added,
        deltaScore: added,
        newCombo: newCombo,
        newWrongStreak: 0,
        lockDurationMs: correctTransitionMs,
      );
    }

    final nextScore = max(0, currentScore - wrongAnswerPenalty);
    final nextWrongStreak = currentWrongStreak + 1;
    return (
      newScore: nextScore,
      deltaScore: nextScore - currentScore,
      newCombo: 0,
      newWrongStreak: nextWrongStreak,
      lockDurationMs: nextWrongStreak >= 2 ? consecutiveWrongLockMs : wrongLockMs,
    );
  }

  static int accuracyPercent({required int correctCount, required int wrongCount}) {
    final total = correctCount + wrongCount;
    if (total <= 0) return 0;
    return ((correctCount / total) * 100).round();
  }

  static int computeAccuracyBonus({required int correctCount, required int wrongCount}) {
    final total = correctCount + wrongCount;
    if (correctCount < accuracyBonusMinCorrect || total <= 0) return 0;
    return (correctCount / total) >= accuracyBonusThreshold ? accuracyBonusPoints : 0;
  }
}
