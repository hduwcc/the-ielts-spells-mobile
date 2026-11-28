import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/friend_model.dart';

class FriendService {
  /// Default non-removable AI Companion friend paired to the learner's active mascot (Ignis / Spellie).
  static FriendModel buildPinnedCompanionFriend() {
    final profile = LearnerProfileService.instance.current;
    final companion = profile.mentor;
    final isDragon = profile.mascotKind == MascotKind.dragon;
    return FriendModel(
      id: 'ai_companion_${profile.mascotKind.wireValue.toLowerCase()}',
      fullName: companion.name,
      studentCode: '${companion.genderLabel} • ${companion.accentLabel}',
      avatarId: isDragon ? 'dragon' : 'owl',
      bio: companion.descriptionVi,
      currentRank: PvpRankTier.master,
      highestRank: PvpRankTier.master,
      rankPoints: 1850,
      winCount: 0,
      totalMatches: 0,
      isOnline: true,
      isAiCompanion: true,
      equippedTitle: 'Bạn đồng hành',
      status: FriendStatus.accepted,
    );
  }

  static Future<List<FriendModel>> getFriends() async {
    final companion = buildPinnedCompanionFriend();
    if (!AuthService.isAuthenticated) {
      return [companion];
    }
    final raw = await ApiClient.getRealFriends();
    final accepted = raw
        .map(FriendModel.fromBackendJson)
        .where((u) => u.status == FriendStatus.accepted)
        .toList();
    return [companion, ...accepted];
  }

  static Future<List<FriendModel>> getFriendRequests() async {
    if (!AuthService.isAuthenticated) return const [];
    final raw = await ApiClient.getRealFriends();
    return raw
        .map(FriendModel.fromBackendJson)
        .where((u) => u.status == FriendStatus.pending && u.isIncomingRequest)
        .toList();
  }

  static Future<List<FriendModel>> searchUsers(String query) async {
    if (!AuthService.isAuthenticated) return const [];
    final raw = await ApiClient.searchRealLearners(query);
    return raw.map(FriendModel.fromBackendJson).toList();
  }

  static Future<List<FriendModel>> getRealLeaderboard() async {
    if (!AuthService.isAuthenticated) return const [];
    final raw = await ApiClient.getRealPvpLeaderboard();
    return raw.map(FriendModel.fromBackendJson).toList();
  }

  static Future<bool> sendFriendRequest(String userId) async {
    if (!AuthService.isAuthenticated) return false;
    return ApiClient.sendRealFriendRequest(userId);
  }

  static Future<bool> acceptFriendRequest(String peerOrFriendshipId) async {
    if (!AuthService.isAuthenticated) return false;
    return ApiClient.acceptRealFriendRequest(peerOrFriendshipId);
  }

  static Future<bool> removeFriend(String peerOrFriendshipId) async {
    if (peerOrFriendshipId.startsWith('ai_companion_')) {
      return false; // AI companion cannot be removed
    }
    if (!AuthService.isAuthenticated) return false;
    return ApiClient.removeRealFriend(peerOrFriendshipId);
  }

  static Future<List<PvpChallengeInvite>> getMyChallenges() async {
    if (!AuthService.isAuthenticated) return const [];
    final raw = await ApiClient.getMyPvpChallenges();
    return raw.map(PvpChallengeInvite.fromJson).toList();
  }

  static Future<PvpChallengeInvite?> sendChallenge({
    required String opponentId,
    required String gameMode,
    required String difficulty,
    int wagerGems = 0,
  }) async {
    if (!AuthService.isAuthenticated) return null;
    final res = await ApiClient.createPvpChallenge(
      opponentId: opponentId,
      gameMode: gameMode,
      difficulty: difficulty,
      wagerGems: wagerGems,
    );
    return res != null ? PvpChallengeInvite.fromJson(res) : null;
  }

  static Future<PvpChallengeInvite?> respondChallenge({
    required String challengeId,
    required bool accept,
  }) async {
    if (!AuthService.isAuthenticated) return null;
    final res = await ApiClient.respondPvpChallenge(challengeId: challengeId, accept: accept);
    return res != null ? PvpChallengeInvite.fromJson(res) : null;
  }
}
