import '../../../core/network/api_client.dart';
import 'package:dio/dio.dart';
import '../../../core/services/auth_service.dart';
import '../../mini_games/services/pvp_rank_service.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../models/friend_model.dart';

class FriendService {
  static Future<({List<FriendModel> friends, List<FriendModel> requests})>
      getFriendLists() async {
    final raw = AuthService.isAuthenticated
        ? await ApiClient.getRealFriends()
        : <Map<String, dynamic>>[];
    final peers = raw.map(FriendModel.fromBackendJson).toList();
    return (
      friends: [
        buildPinnedCompanionFriend(),
        ...peers.where((p) => p.status == FriendStatus.accepted)
      ],
      requests: peers
          .where((p) => p.status == FriendStatus.pending && p.isIncomingRequest)
          .toList()
    );
  }

  static const int challengeCooldownSeconds = 15;
  static final Map<String, DateTime> _lastInviteSentByOpponent =
      <String, DateTime>{};

  static int remainingChallengeCooldown(String opponentId, {DateTime? now}) {
    final sentAt = _lastInviteSentByOpponent[opponentId];
    if (sentAt == null) return 0;
    final elapsed = (now ?? DateTime.now()).difference(sentAt).inSeconds;
    if (elapsed < 0 || elapsed >= challengeCooldownSeconds) return 0;
    return challengeCooldownSeconds - elapsed;
  }

  static void recordChallengeSent(String opponentId, {DateTime? now}) {
    _lastInviteSentByOpponent[opponentId] = now ?? DateTime.now();
  }

  static void clearCooldowns() => _lastInviteSentByOpponent.clear();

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

  static Future<List<FriendModel>> searchUsers(String query,
      {CancelToken? cancelToken}) async {
    if (!AuthService.isAuthenticated) return const [];
    final raw =
        await ApiClient.searchRealLearners(query, cancelToken: cancelToken);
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
    final res = await sendChallengeDetailed(
      opponentId: opponentId,
      gameMode: gameMode,
      difficulty: difficulty,
      wagerGems: wagerGems,
    );
    return res.invite;
  }

  static Future<({PvpChallengeInvite? invite, String? error})>
      sendChallengeDetailed({
    required String opponentId,
    required String gameMode,
    required String difficulty,
    int wagerGems = 0,
  }) async {
    if (!AuthService.isAuthenticated) {
      return (
        invite: null,
        error: 'Vui lòng đăng nhập để gửi lời mời thách đấu.'
      );
    }
    final remaining = remainingChallengeCooldown(opponentId);
    if (remaining > 0) {
      return (
        invite: null,
        error:
            'Bạn vừa gửi lời mời cho người bạn này. Vui lòng đợi ${remaining}s nữa để gửi lại!',
      );
    }
    final res = await ApiClient.createPvpChallengeDetailed(
      opponentId: opponentId,
      gameMode: gameMode,
      difficulty: difficulty,
      wagerGems: wagerGems,
    );
    if (res.data != null) {
      recordChallengeSent(opponentId);
      return (invite: PvpChallengeInvite.fromJson(res.data!), error: null);
    }
    return (
      invite: null,
      error: res.error ?? 'Không thể gửi lời mời thách đấu lúc này.'
    );
  }

  static Future<PvpChallengeInvite?> respondChallenge({
    required String challengeId,
    required bool accept,
    String? reason,
  }) async {
    final res = await respondChallengeDetailed(
      challengeId: challengeId,
      accept: accept,
      reason: reason,
    );
    return res.invite;
  }

  static Future<({PvpChallengeInvite? invite, String? error})>
      respondChallengeDetailed({
    required String challengeId,
    required bool accept,
    String? reason,
  }) async {
    if (!AuthService.isAuthenticated) {
      return (invite: null, error: 'Vui lòng đăng nhập để phản hồi.');
    }
    final res = await ApiClient.respondPvpChallengeDetailed(
      challengeId: challengeId,
      accept: accept,
      reason: reason,
    );
    if (res.data != null) {
      return (invite: PvpChallengeInvite.fromJson(res.data!), error: null);
    }
    return (invite: null, error: res.error ?? 'Không thể phản hồi lời mời.');
  }

  static Future<PvpChallengeInvite?> getChallengeStatus(
      String challengeId) async {
    if (!AuthService.isAuthenticated || challengeId.isEmpty) return null;
    final raw = await ApiClient.getPvpChallengeStatus(challengeId);
    return raw != null ? PvpChallengeInvite.fromJson(raw) : null;
  }

  static Future<void> cancelChallenge(String challengeId) async {
    if (!AuthService.isAuthenticated || challengeId.isEmpty) return;
    await ApiClient.cancelPvpChallenge(challengeId);
  }

  static Future<void> updatePresence(String activity) async {
    if (!AuthService.isAuthenticated || AuthService.isTestEnvironment) return;
    await ApiClient.updatePresence(activity);
  }
}
