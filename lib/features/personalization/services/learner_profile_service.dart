import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/auth_service.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import '../models/personalization_models.dart';

class LearnerProfileService {
  LearnerProfileService._();
  static final LearnerProfileService instance = LearnerProfileService._();

  final ValueNotifier<LearnerProfile> profileNotifier =
      ValueNotifier<LearnerProfile>(const LearnerProfile());

  LearnerProfile get current => profileNotifier.value;

  String get _scopedKey {
    final uid = AuthService.currentUser?.id.trim();
    if (uid != null && uid.isNotEmpty) {
      return 'learner_companion_profile_v2_$uid';
    }
    return 'learner_companion_profile_v2_guest';
  }

  static const List<PlacementQuestion> placementQuestions = [
    PlacementQuestion(
      cefr: 'A1',
      prompt: 'She ___ to school by bus every morning.',
      options: ['go', 'goes', 'going', 'went'],
      correctIndex: 1,
    ),
    PlacementQuestion(
      cefr: 'A2',
      prompt: 'Choose the closest Vietnamese meaning of "borrow":',
      options: ['cho mượn', 'đi mượn', 'trả lại', 'mua mới'],
      correctIndex: 1,
    ),
    PlacementQuestion(
      cefr: 'B1',
      prompt: 'Despite ___ late, he managed to finish the report on time.',
      options: ['arriving', 'to arrive', 'arrived', 'of arriving'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      cefr: 'B2',
      prompt: 'Governments must ___ immediate measures to curb plastic pollution.',
      options: ['do', 'make', 'take', 'put'],
      correctIndex: 2,
    ),
    PlacementQuestion(
      cefr: 'C1',
      prompt: 'The new policy helped ___ the adverse effects of inflation.',
      options: ['mitigate', 'aggravate', 'proliferate', 'fabricate'],
      correctIndex: 0,
    ),
    PlacementQuestion(
      cefr: 'C2',
      prompt: 'His explanation was so ___ that even experts struggled to follow.',
      options: ['lucid', 'abstruse', 'mundane', 'pragmatic'],
      correctIndex: 1,
    ),
  ];

  static CefrLevel evaluatePlacement(List<int?> selectedIndices) {
    int correct = 0;
    int highestTier = 0;
    for (int i = 0; i < placementQuestions.length && i < selectedIndices.length; i++) {
      if (selectedIndices[i] == placementQuestions[i].correctIndex) {
        correct++;
        highestTier = i + 1;
      }
    }
    if (correct <= 1) return CefrLevel.a1;
    if (correct == 2) return CefrLevel.a2;
    if (correct == 3) return CefrLevel.b1;
    if (correct == 4) return highestTier >= 5 ? CefrLevel.b2 : CefrLevel.b1;
    if (correct == 5) return CefrLevel.c1;
    return CefrLevel.c2;
  }

  /// Loads the companion profile for the currently authenticated user (Remote DB first, then local per-user cache).
  Future<LearnerProfile> loadProfile({bool syncRemote = true}) async {
    final prefs = await SharedPreferences.getInstance();
    LearnerProfile? resolved;

    final rawLocal = prefs.getString(_scopedKey);
    if (rawLocal != null && rawLocal.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLocal);
        if (decoded is Map) {
          resolved = LearnerProfile.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    if (syncRemote && AuthService.isAuthenticated) {
      final remote = await ApiClient.getCompanionProfile();
      if (remote != null) {
        final remoteProfile = LearnerProfile.fromJson(remote);
        // Trust remote PostgreSQL DB as authoritative when reachable so DB resets apply immediately.
        resolved = remoteProfile;
        await prefs.setString(_scopedKey, jsonEncode(remoteProfile.toJson()));
      }
    }

    final result = resolved ?? const LearnerProfile();
    profileNotifier.value = result;
    unawaited(AudioService.setCompanionVoice(
      isMale: result.mascotKind.isMaleVoice,
      locale: result.accent.ttsLocale,
    ));
    return result;
  }

  Future<void> saveProfile(LearnerProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_scopedKey, jsonEncode(profile.toJson()));
    profileNotifier.value = profile;
    unawaited(AudioService.setCompanionVoice(
      isMale: profile.mascotKind.isMaleVoice,
      locale: profile.accent.ttsLocale,
    ));

    if (AuthService.isAuthenticated) {
      await ApiClient.saveCompanionProfile(profile.toJson());
    }
  }

  Future<void> updateMascotAndAccent(MascotKind kind, MascotAccent accent) async {
    await saveProfile(current.copyWith(
      mascotKind: kind,
      accent: accent,
      onboardingCompleted: true,
    ));
  }

  Future<void> updateCefrLevel(CefrLevel level) async {
    await saveProfile(current.copyWith(
      cefrLevel: level,
      onboardingCompleted: true,
    ));
  }

  void resetInMemory() {
    const fallback = LearnerProfile();
    profileNotifier.value = fallback;
    unawaited(AudioService.setCompanionVoice(
      isMale: fallback.mascotKind.isMaleVoice,
      locale: fallback.accent.ttsLocale,
    ));
  }
}
