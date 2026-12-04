import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/auth_service.dart';
import '../../gamification/services/economy_service.dart';
import '../models/personalization_models.dart';

class DailyRoutineStep {
  final String stepKey; // GAME | STORY | SPEAK
  final String title;
  final String subtitle;
  final bool completed;

  const DailyRoutineStep({
    required this.stepKey,
    required this.title,
    required this.subtitle,
    required this.completed,
  });
}

class DailyRoutineService {
  DailyRoutineService._();
  static final DailyRoutineService instance = DailyRoutineService._();

  final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);

  String _storageKey(String stepKey) {
    final uid = AuthService.currentUser?.id.trim();
    final scope = (uid != null && uid.isNotEmpty) ? uid : 'guest';
    final today = DateTime.now().toIso8601String().split('T')[0];
    return 'daily_routine_${scope}_${today}_$stepKey';
  }

  Future<void> markStepCompleted(String stepKey) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _storageKey(stepKey);
    final wasDone = prefs.getBool(key) ?? false;
    await prefs.setBool(key, true);
    if (stepKey.toUpperCase() == 'SPEAK') {
      final uid = AuthService.currentUser?.id.trim();
      final scope = (uid != null && uid.isNotEmpty) ? uid : 'guest';
      final countKey = 'speaking_sessions_total_$scope';
      final prev = prefs.getInt(countKey) ?? 0;
      await prefs.setInt(countKey, prev + 1);
    }
    if (!wasDone) {
      await EconomyService.instance.claimRoutineReward(stepKey);
    }
    revisionNotifier.value++;
  }

  Future<int> getTotalSpeakingCompletions() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = AuthService.currentUser?.id.trim();
    final scope = (uid != null && uid.isNotEmpty) ? uid : 'guest';
    final count = prefs.getInt('speaking_sessions_total_$scope') ?? 0;
    final doneToday = prefs.getBool(_storageKey('SPEAK')) ?? false;
    return (doneToday && count == 0) ? 1 : count;
  }

  Future<List<DailyRoutineStep>> getTodayRoutine(
    LearnerProfile profile, {
    int weakWordsCount = 0,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cefr = profile.cefrLevel.name.toUpperCase();
    final gameTitle = _gameTitle(profile.preferredGame, weakWordsCount);
    final catHint = profile.favoriteCategories.isNotEmpty
        ? profile.favoriteCategories.first
        : 'Đời sống hàng ngày';

    return [
      DailyRoutineStep(
        stepKey: 'GAME',
        title: gameTitle,
        subtitle: 'Cấp độ $cefr • 2–3 phút phản xạ',
        completed: prefs.getBool(_storageKey('GAME')) ?? false,
      ),
      DailyRoutineStep(
        stepKey: 'STORY',
        title: 'Đọc 1 truyện song ngữ ($cefr)',
        subtitle: 'Chủ đề $catHint • Chạm lưu từ mới',
        completed: prefs.getBool(_storageKey('STORY')) ?? false,
      ),
      DailyRoutineStep(
        stepKey: 'SPEAK',
        title: 'Nói & Shadowing cùng ${profile.mentor.name}',
        subtitle: 'Giọng ${profile.accent.shortLabel} • 1–2 phút thực hành',
        completed: prefs.getBool(_storageKey('SPEAK')) ?? false,
      ),
    ];
  }

  static String _gameTitle(String code, int weakCount) {
    if (weakCount >= 4) {
      return 'Ôn $weakCount từ yếu (Smart Review)';
    }
    switch (code.toUpperCase()) {
      case 'COLLOCATION':
        return '1 ván Collocation Hunter';
      case 'GRAMMAR':
        return '1 ván Grammar Detective';
      case 'PVP':
        return '1 trận Đấu trường 1v1';
      case 'SPEED_VOCAB':
      default:
        return '1 ván Speed Vocab';
    }
  }
}
