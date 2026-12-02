import '../../mini_games/services/pvp_rank_service.dart';

enum FriendStatus { none, pending, accepted }

class FriendModel {
  final String id;
  final String fullName;
  final String? studentCode;
  final String avatarId;
  final String? avatarUrl;
  final String bio;
  final PvpRankTier currentRank;
  final PvpRankTier highestRank;
  final int rankPoints;
  final int winCount;
  final int totalMatches;
  final bool isOnline;
  final String activityStatus;
  final bool isAiCompanion;
  final bool isIncomingRequest;
  final String? friendshipId;
  final String? equippedTitle;
  FriendStatus status;

  double get winRate => totalMatches > 0 ? (winCount / totalMatches) * 100 : 0.0;
  bool get isBusyInMatch => activityStatus == 'IN_MATCH';
  bool get isBusyPracticing => activityStatus == 'IN_PRACTICE' || activityStatus == 'BUSY';
  bool get isBusy => isBusyInMatch || isBusyPracticing;
  bool get isPresenceOnline => activityStatus != 'OFFLINE';

  FriendModel({
    required this.id,
    required this.fullName,
    this.studentCode,
    required this.avatarId,
    this.avatarUrl,
    required this.bio,
    required this.currentRank,
    required this.highestRank,
    required this.rankPoints,
    required this.winCount,
    required this.totalMatches,
    this.isOnline = false,
    this.activityStatus = 'ONLINE',
    this.isAiCompanion = false,
    this.isIncomingRequest = false,
    this.friendshipId,
    this.equippedTitle,
    this.status = FriendStatus.none,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'studentCode': studentCode,
        'avatarId': avatarId,
        'avatarUrl': avatarUrl,
        'bio': bio,
        'currentRank': currentRank.index,
        'highestRank': highestRank.index,
        'rankPoints': rankPoints,
        'winCount': winCount,
        'totalMatches': totalMatches,
        'isOnline': isOnline,
        'activityStatus': activityStatus,
        'isAiCompanion': isAiCompanion,
        'isIncomingRequest': isIncomingRequest,
        'friendshipId': friendshipId,
        'equippedTitle': equippedTitle,
        'status': status.index,
      };

  factory FriendModel.fromBackendJson(Map<String, dynamic> json) {
    final rp = (json['rankPoints'] as num?)?.toInt() ?? 120;
    final tier = PvpRankTier.fromPoints(rp);
    final mascotType = (json['mascotType'] ?? 'OWL').toString().toUpperCase();
    final rel = (json['status'] ?? 'NONE').toString().toUpperCase();
    final activity = (json['activityStatus'] ?? 'ONLINE').toString().toUpperCase();
    final mappedStatus = rel == 'ACCEPTED'
        ? FriendStatus.accepted
        : (rel == 'PENDING_IN' || rel == 'PENDING_OUT' ? FriendStatus.pending : FriendStatus.none);
    return FriendModel(
      id: json['userId']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? 'Học viên',
      studentCode: json['studentCode']?.toString(),
      avatarId: mascotType == 'DRAGON' ? 'dragon' : 'owl',
      bio: (json['equippedTitle'] != null && json['equippedTitle'].toString().isNotEmpty)
          ? '🏅 ${json['equippedTitle']} • Chuỗi ${json['streakDays'] ?? 0} ngày'
          : 'Đang đồng hành cùng ${mascotType == 'DRAGON' ? 'Ignis' : 'Spellie'}',
      currentRank: tier,
      highestRank: tier,
      rankPoints: rp,
      winCount: (json['winCount'] as num?)?.toInt() ?? 0,
      totalMatches: (json['totalMatches'] as num?)?.toInt() ?? 0,
      isOnline: activity != 'OFFLINE',
      activityStatus: activity,
      isAiCompanion: false,
      isIncomingRequest: rel == 'PENDING_IN',
      friendshipId: json['friendshipId']?.toString(),
      equippedTitle: json['equippedTitle']?.toString(),
      status: mappedStatus,
    );
  }
}

class PvpChallengeInvite {
  final String id;
  final String challengerId;
  final String challengerName;
  final String opponentId;
  final String opponentName;
  final String gameMode;
  final String difficulty;
  final int wagerGems;
  final String status;
  final String roomCode;

  const PvpChallengeInvite({
    required this.id,
    required this.challengerId,
    required this.challengerName,
    required this.opponentId,
    required this.opponentName,
    required this.gameMode,
    required this.difficulty,
    required this.wagerGems,
    required this.status,
    required this.roomCode,
  });

  factory PvpChallengeInvite.fromJson(Map<String, dynamic> json) => PvpChallengeInvite(
        id: json['id']?.toString() ?? '',
        challengerId: json['challengerId']?.toString() ?? '',
        challengerName: json['challengerName']?.toString() ?? 'Bạn học',
        opponentId: json['opponentId']?.toString() ?? '',
        opponentName: json['opponentName']?.toString() ?? 'Bạn học',
        gameMode: json['gameMode']?.toString() ?? 'SPEED_VOCAB',
        difficulty: json['difficulty']?.toString() ?? 'MEDIUM',
        wagerGems: (json['wagerGems'] as num?)?.toInt() ?? 0,
        status: json['status']?.toString() ?? 'PENDING',
        roomCode: json['roomCode']?.toString() ?? '',
      );
}
