import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/session_scope.dart';

class ShopItem {
  final String id;
  final String name;
  final String description;
  final String category; // UTILITY | SKIN | TITLE
  final int priceGems;
  final bool consumable;
  final String badgeEmoji;
  final String? imageAsset;
  final String rarity; // COMMON | RARE | EPIC | LEGENDARY

  const ShopItem({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.priceGems,
    required this.consumable,
    required this.badgeEmoji,
    this.imageAsset,
    this.rarity = 'COMMON',
  });

  static String? defaultImageAssetFor(String id, [String? category]) {
    switch (id) {
      case 'FREEZE_SHIELD':
        return 'assets/shop/freeze_shield.png';
      case 'DOUBLE_GEM_15M':
        return 'assets/shop/double_gem.png';
      case 'DOUBLE_XP_30M':
        return 'assets/shop/double_xp.png';
      case 'ARENA_HINT_PACK':
        return 'assets/shop/arena_hint.png';
      case 'RANK_SHIELD':
        return 'assets/shop/rank_shield.png';
      case 'SCHOLAR_HAT':
        return 'assets/shop/scholar_hat_v2.png';
      case 'FLAME_CAPE':
        return 'assets/shop/flame_cape.png';
      case 'CYBER_VISOR':
        return 'assets/shop/cyber_visor.png';
      case 'CROWN_85':
        return 'assets/shop/crown_85.png';
      case 'WING_AURA':
        return 'assets/shop/wing_aura.png';
      case 'ARCHMAGE_ROBE':
        return 'assets/shop/archmage_robe.png';
      case 'ACADEMIC_QUILL':
        return 'assets/shop/academic_quill.png';
      case 'STAR_STAFF':
        return 'assets/shop/star_staff.png';
      case 'TITLE_VOCAB_MASTER':
      case 'TITLE_COLLOCATION_KING':
        return 'assets/shop/title_scroll.png';
      case 'TITLE_ARENA_LEGEND':
      case 'TITLE_FLUENCY_ACE':
      case 'TITLE_IELTS_GRANDMASTER':
      case 'TITLE_CELESTIAL_SCHOLAR':
        return 'assets/shop/title_crest.png';
      default:
        if (category == 'TITLE') return 'assets/shop/title_crest.png';
        return null;
    }
  }

  String? get resolvedImageAsset =>
      (imageAsset != null && imageAsset!.trim().isNotEmpty)
          ? imageAsset
          : defaultImageAssetFor(id, category);

  factory ShopItem.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final category = json['category']?.toString() ?? 'UTILITY';
    final rawImg = json['imageAsset']?.toString();
    return ShopItem(
      id: id,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: category,
      priceGems: (json['priceGems'] as num?)?.toInt() ?? 0,
      consumable: json['consumable'] == true,
      badgeEmoji: json['badgeEmoji']?.toString() ?? '💎',
      imageAsset: (rawImg != null && rawImg.isNotEmpty)
          ? rawImg
          : defaultImageAssetFor(id, category),
      rarity: json['rarity']?.toString() ??
          switch (id) {
            'FLAME_CAPE' || 'CYBER_VISOR' || 'ACADEMIC_QUILL' => 'RARE',
            'CROWN_85' || 'WING_AURA' || 'STAR_STAFF' => 'EPIC',
            'ARCHMAGE_ROBE' => 'LEGENDARY',
            _ => 'COMMON',
          },
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'priceGems': priceGems,
        'consumable': consumable,
        'badgeEmoji': badgeEmoji,
        if (imageAsset != null) 'imageAsset': imageAsset,
        'rarity': rarity,
      };
}

class EconomyWallet {
  static const Map<String, String> achievementExclusiveTitles = {
    'ACH_TITLE_ETERNAL_FLAME': 'Người Giữ Lửa Vĩnh Cửu',
    'ACH_TITLE_WORD_ORACLE': 'Kho Tàng Ngôn Từ',
    'ACH_TITLE_LIGHTNING': 'Phản Xạ Siêu Phàm',
    'ACH_TITLE_UNDEFEATED': 'Độc Cô Cầu Bại 1v1',
    'ACH_TITLE_ORATOR': 'Hùng Biện Bản Xứ',
    'ACH_TITLE_STORYTELLER': 'Học Giả Đa Văn Hóa',
    'ACH_TITLE_GRAND_CHAMPION': 'Huyền Thoại Đấu Trường',
    'ACH_TITLE_XP_LEGEND': 'Huyền Thoại XP',
  };

  static const List<ShopItem> defaultCatalog = [
    // Vật phẩm Hỗ trợ
    ShopItem(
      id: 'FREEZE_SHIELD',
      name: 'Khiên Đóng Băng',
      description:
          'Tự động bảo vệ chuỗi ngày học nếu bạn lỡ bận 1 ngày (tối đa 3 khiên).',
      category: 'UTILITY',
      priceGems: 50,
      consumable: true,
      badgeEmoji: '🛡️',
      imageAsset: 'assets/shop/freeze_shield.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'DOUBLE_GEM_15M',
      name: 'Tinh Thể x2 Kim Cương',
      description: 'Nhân đôi toàn bộ Kim cương kiếm được trong 15 phút tới.',
      category: 'UTILITY',
      priceGems: 40,
      consumable: true,
      badgeEmoji: '💎',
      imageAsset: 'assets/shop/double_gem.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'DOUBLE_XP_30M',
      name: 'Tinh Thể x2 XP (30p)',
      description:
          'Nhân đôi toàn bộ XP học tập & mini-game trong 30 phút để bứt phá cấp độ.',
      category: 'UTILITY',
      priceGems: 35,
      consumable: true,
      badgeEmoji: '⚡',
      imageAsset: 'assets/shop/double_xp.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'ARENA_HINT_PACK',
      name: 'Gói 3 Gợi Ý Đấu Trường',
      description: 'Loại bỏ 2 đáp án nhiễu trong Đấu trường PvP & Mini-Game.',
      category: 'UTILITY',
      priceGems: 30,
      consumable: true,
      badgeEmoji: '🔍',
      imageAsset: 'assets/shop/arena_hint.png',
      rarity: 'COMMON',
    ),
    ShopItem(
      id: 'RANK_SHIELD',
      name: 'Khiên Bảo Vệ Rank PvP',
      description:
          'Giữ nguyên điểm RP khi lỡ thua 1 trận Đấu trường Xếp hạng (tối đa 5 khiên).',
      category: 'UTILITY',
      priceGems: 45,
      consumable: true,
      badgeEmoji: '⚜️',
      imageAsset: 'assets/shop/rank_shield.png',
      rarity: 'EPIC',
    ),

    // Eight complete outfits shared by Spellie and Ignis.
    ShopItem(
      id: 'SCHOLAR_HAT',
      name: 'Mũ Học Giả Hoàng Kim',
      description:
          'Mũ nhung tím hồng viền vàng, ngôi sao pha lê và tua rua học giả.',
      category: 'SKIN',
      priceGems: 80,
      consumable: false,
      badgeEmoji: '🎓',
      imageAsset: 'assets/shop/scholar_hat_v2.png',
      rarity: 'COMMON',
    ),
    ShopItem(
      id: 'FLAME_CAPE',
      name: 'Áo Choàng Tinh Tú Hoàng Gia',
      description:
          'Áo choàng tinh tú dệt chỉ vàng tỏa sáng ở Home, Luyện tập & AI Chat.',
      category: 'SKIN',
      priceGems: 120,
      consumable: false,
      badgeEmoji: '🧥',
      imageAsset: 'assets/shop/flame_cape.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'CYBER_VISOR',
      name: 'Kính Tri Thức Pha Lê',
      description:
          'Mắt kính học giả pha lê ánh lam giúp linh vật thêm uyên bác khi giải đề.',
      category: 'SKIN',
      priceGems: 150,
      consumable: false,
      badgeEmoji: '👓',
      imageAsset: 'assets/shop/cyber_visor.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'CROWN_85',
      name: 'Vương Miện Band 8.5+',
      description:
          'Vương miện vàng nạm sapphire hiển thị trên đầu linh vật & Bảng xếp hạng.',
      category: 'SKIN',
      priceGems: 200,
      consumable: false,
      badgeEmoji: '👑',
      imageAsset: 'assets/shop/crown_85.png',
      rarity: 'EPIC',
    ),
    ShopItem(
      id: 'ACADEMIC_QUILL',
      name: 'Bút Lông Học Thuật',
      description:
          'Ngòi bút ánh hồng, cùng linh vật ghi lại từng điều mới học.',
      category: 'SKIN',
      priceGems: 140,
      consumable: false,
      badgeEmoji: '🪶',
      imageAsset: 'assets/shop/academic_quill.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'STAR_STAFF',
      name: 'Trượng Chấm Bài Ánh Sao',
      description: 'Trượng ngôi sao với pha lê tím, vừa vặn trong từng tư thế.',
      category: 'SKIN',
      priceGems: 300,
      consumable: false,
      badgeEmoji: '🪄',
      imageAsset: 'assets/shop/star_staff.png',
      rarity: 'EPIC',
    ),
    ShopItem(
      id: 'WING_AURA',
      name: 'Đôi Cánh Khai Sáng',
      description:
          'Đôi cánh pha lê ánh tím vàng biểu tượng cho hành trình bứt phá IELTS.',
      category: 'SKIN',
      priceGems: 260,
      consumable: false,
      badgeEmoji: '🪽',
      imageAsset: 'assets/shop/wing_aura.png',
      rarity: 'EPIC',
    ),
    ShopItem(
      id: 'ARCHMAGE_ROBE',
      name: 'Lễ Phục Pháp Sư Tối Thượng',
      description:
          'Trang phục sử thi tối thượng kèm huy hiệu pha lê tím dành cho bậc thầy IELTS.',
      category: 'SKIN',
      priceGems: 330,
      consumable: false,
      badgeEmoji: '✨',
      imageAsset: 'assets/shop/archmage_robe.png',
      rarity: 'LEGENDARY',
    ),

    // Danh hiệu
    ShopItem(
      id: 'TITLE_VOCAB_MASTER',
      name: 'Danh hiệu: Thợ Săn Từ Vựng',
      description:
          'Danh hiệu hiển thị dưới tên bạn ở Mục Bạn Bè & Đấu Trường 1v1.',
      category: 'TITLE',
      priceGems: 90,
      consumable: false,
      badgeEmoji: '📜',
      imageAsset: 'assets/shop/title_scroll.png',
      rarity: 'COMMON',
    ),
    ShopItem(
      id: 'TITLE_COLLOCATION_KING',
      name: 'Danh hiệu: Bậc Thầy Collocation',
      description:
          'Khẳng định khả năng ghép cụm tự nhiên chuẩn Academic IELTS.',
      category: 'TITLE',
      priceGems: 110,
      consumable: false,
      badgeEmoji: '🧩',
      imageAsset: 'assets/shop/title_scroll.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'TITLE_ARENA_LEGEND',
      name: 'Danh hiệu: Chiến Thần Phản Xạ',
      description: 'Danh hiệu cao cấp dành cho cao thủ tốc độ Đấu Trường 1v1.',
      category: 'TITLE',
      priceGems: 140,
      consumable: false,
      badgeEmoji: '⚔️',
      imageAsset: 'assets/shop/title_crest.png',
      rarity: 'RARE',
    ),
    ShopItem(
      id: 'TITLE_FLUENCY_ACE',
      name: 'Danh hiệu: Sứ Giả Phát Âm',
      description: 'Danh hiệu tôn vinh sự tự tin & trôi chảy trong Speaking.',
      category: 'TITLE',
      priceGems: 170,
      consumable: false,
      badgeEmoji: '🎙️',
      imageAsset: 'assets/shop/title_crest.png',
      rarity: 'EPIC',
    ),
    ShopItem(
      id: 'TITLE_IELTS_GRANDMASTER',
      name: 'Danh hiệu: Chinh Phục Band 8.0+',
      description:
          'Danh hiệu danh dự gắn viền vàng dành cho sĩ tử mục tiêu cao.',
      category: 'TITLE',
      priceGems: 220,
      consumable: false,
      badgeEmoji: '🏆',
      imageAsset: 'assets/shop/title_crest.png',
      rarity: 'EPIC',
    ),
    ShopItem(
      id: 'TITLE_CELESTIAL_SCHOLAR',
      name: 'Danh hiệu: Hiền Triết Tinh Tú',
      description: 'Danh hiệu sử thi tỏa sáng nổi bật nhất trên Bảng Xếp Hạng.',
      category: 'TITLE',
      priceGems: 260,
      consumable: false,
      badgeEmoji: '🌟',
      imageAsset: 'assets/shop/title_crest.png',
      rarity: 'LEGENDARY',
    ),
  ];

  final int gems;
  final int freezeShields;
  final int maxFreezeShields;
  final bool doubleGemActive;
  final DateTime? doubleGemUntil;
  final bool xpBoostActive;
  final DateTime? xpBoostUntil;
  final int rankShields;
  final int maxRankShields;
  final int arenaHints;
  final String? equippedSkin;
  final String? equippedTitle;
  final List<String> ownedItems;
  final List<String> claimedAchievements;
  final int pvpRankPoints;
  final int pvpWins;
  final int pvpLosses;
  final int streakDays;
  final int longestStreak;
  final List<String> claimedRoutineKeysToday;
  final List<ShopItem> catalog;

  int get doubleGemRemainingMinutes {
    if (!doubleGemActive) return 0;
    if (doubleGemUntil == null) return 15;
    final mins = doubleGemUntil!.difference(DateTime.now()).inMinutes;
    return mins > 0 ? mins : 1;
  }

  int get xpBoostRemainingMinutes {
    if (!xpBoostActive) return 0;
    if (xpBoostUntil == null) return 30;
    final mins = xpBoostUntil!.difference(DateTime.now()).inMinutes;
    return mins > 0 ? mins : 1;
  }

  const EconomyWallet({
    this.gems = 30,
    this.freezeShields = 0,
    this.maxFreezeShields = 3,
    this.doubleGemActive = false,
    this.doubleGemUntil,
    this.xpBoostActive = false,
    this.xpBoostUntil,
    this.rankShields = 0,
    this.maxRankShields = 5,
    this.arenaHints = 0,
    this.equippedSkin,
    this.equippedTitle,
    this.ownedItems = const [],
    this.claimedAchievements = const [],
    this.pvpRankPoints = 120,
    this.pvpWins = 0,
    this.pvpLosses = 0,
    this.streakDays = 0,
    this.longestStreak = 0,
    this.claimedRoutineKeysToday = const [],
    this.catalog = defaultCatalog,
  });

  factory EconomyWallet.fromJson(Map<String, dynamic> json) {
    final rawCatalog = json['catalog'] as List?;
    final parsedCatalog = rawCatalog != null && rawCatalog.isNotEmpty
        ? rawCatalog
            .map((e) => ShopItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList()
        : defaultCatalog;
    final parsedDoubleUntil = json['doubleGemUntil'] != null
        ? DateTime.tryParse(json['doubleGemUntil'].toString())
        : null;
    final isDoubleStillActive = json['doubleGemActive'] == true &&
        (parsedDoubleUntil == null ||
            parsedDoubleUntil.isAfter(DateTime.now()));
    final parsedXpUntil = json['xpBoostUntil'] != null
        ? DateTime.tryParse(json['xpBoostUntil'].toString())
        : null;
    final isXpBoostActive = json['xpBoostActive'] == true &&
        (parsedXpUntil == null || parsedXpUntil.isAfter(DateTime.now()));
    return EconomyWallet(
      gems: (json['gems'] as num?)?.toInt() ?? 30,
      freezeShields: (json['freezeShields'] as num?)?.toInt() ?? 0,
      maxFreezeShields: (json['maxFreezeShields'] as num?)?.toInt() ?? 3,
      doubleGemActive: isDoubleStillActive,
      doubleGemUntil: parsedDoubleUntil,
      xpBoostActive: isXpBoostActive,
      xpBoostUntil: parsedXpUntil,
      rankShields: (json['rankShields'] as num?)?.toInt() ?? 0,
      maxRankShields: (json['maxRankShields'] as num?)?.toInt() ?? 5,
      arenaHints: (json['arenaHints'] as num?)?.toInt() ?? 0,
      equippedSkin: json['equippedSkin']?.toString(),
      equippedTitle: json['equippedTitle']?.toString(),
      ownedItems: (json['ownedItems'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      claimedAchievements: (json['claimedAchievements'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      pvpRankPoints: (json['pvpRankPoints'] as num?)?.toInt() ?? 120,
      pvpWins: (json['pvpWins'] as num?)?.toInt() ?? 0,
      pvpLosses: (json['pvpLosses'] as num?)?.toInt() ?? 0,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longestStreak'] as num?)?.toInt() ?? 0,
      claimedRoutineKeysToday:
          (json['claimedRoutineKeysToday'] as List? ?? const [])
              .map((e) => e.toString())
              .toList(),
      catalog: parsedCatalog,
    );
  }

  Map<String, dynamic> toJson() => {
        'gems': gems,
        'freezeShields': freezeShields,
        'maxFreezeShields': maxFreezeShields,
        'doubleGemActive': doubleGemActive,
        if (doubleGemUntil != null)
          'doubleGemUntil': doubleGemUntil!.toIso8601String(),
        'xpBoostActive': xpBoostActive,
        if (xpBoostUntil != null)
          'xpBoostUntil': xpBoostUntil!.toIso8601String(),
        'rankShields': rankShields,
        'maxRankShields': maxRankShields,
        'arenaHints': arenaHints,
        'equippedSkin': equippedSkin,
        'equippedTitle': equippedTitle,
        'ownedItems': ownedItems,
        'claimedAchievements': claimedAchievements,
        'pvpRankPoints': pvpRankPoints,
        'pvpWins': pvpWins,
        'pvpLosses': pvpLosses,
        'streakDays': streakDays,
        'longestStreak': longestStreak,
        'claimedRoutineKeysToday': claimedRoutineKeysToday,
      };

  EconomyWallet copyWith({
    int? gems,
    int? freezeShields,
    bool? doubleGemActive,
    DateTime? doubleGemUntil,
    bool? xpBoostActive,
    DateTime? xpBoostUntil,
    int? rankShields,
    int? arenaHints,
    String? equippedSkin,
    bool clearSkin = false,
    String? equippedTitle,
    bool clearTitle = false,
    List<String>? ownedItems,
    List<String>? claimedAchievements,
    int? pvpRankPoints,
    int? pvpWins,
    int? pvpLosses,
    int? streakDays,
    int? longestStreak,
    List<String>? claimedRoutineKeysToday,
    List<ShopItem>? catalog,
  }) {
    return EconomyWallet(
      gems: gems ?? this.gems,
      freezeShields: freezeShields ?? this.freezeShields,
      maxFreezeShields: maxFreezeShields,
      doubleGemActive: doubleGemActive ?? this.doubleGemActive,
      doubleGemUntil: doubleGemUntil ?? this.doubleGemUntil,
      xpBoostActive: xpBoostActive ?? this.xpBoostActive,
      xpBoostUntil: xpBoostUntil ?? this.xpBoostUntil,
      rankShields: rankShields ?? this.rankShields,
      maxRankShields: maxRankShields,
      arenaHints: arenaHints ?? this.arenaHints,
      equippedSkin: clearSkin ? null : (equippedSkin ?? this.equippedSkin),
      equippedTitle: clearTitle ? null : (equippedTitle ?? this.equippedTitle),
      ownedItems: ownedItems ?? this.ownedItems,
      claimedAchievements: claimedAchievements ?? this.claimedAchievements,
      pvpRankPoints: pvpRankPoints ?? this.pvpRankPoints,
      pvpWins: pvpWins ?? this.pvpWins,
      pvpLosses: pvpLosses ?? this.pvpLosses,
      streakDays: streakDays ?? this.streakDays,
      longestStreak: longestStreak ?? this.longestStreak,
      claimedRoutineKeysToday:
          claimedRoutineKeysToday ?? this.claimedRoutineKeysToday,
      catalog: catalog ?? this.catalog,
    );
  }
}

class EconomyService {
  EconomyService._();
  static final EconomyService instance = EconomyService._();

  final ValueNotifier<EconomyWallet> walletNotifier =
      ValueNotifier<EconomyWallet>(const EconomyWallet());

  EconomyWallet get current => walletNotifier.value;
  Future<void> applyVerifiedWallet(Map<String, dynamic> wallet) =>
      _saveLocal(EconomyWallet.fromJson(wallet));

  String get _scopedKey {
    final uid = AuthService.currentUser?.id.trim();
    return (uid != null && uid.isNotEmpty)
        ? 'economy_wallet_v1_$uid'
        : 'economy_wallet_v1_guest';
  }

  Future<EconomyWallet> loadWallet({bool syncRemote = true}) async {
    final key = _scopedKey;
    final generation = SessionScope.generation;
    final prefs = await SharedPreferences.getInstance();
    EconomyWallet resolved = const EconomyWallet();
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          resolved = EconomyWallet.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    if (!AuthService.isAuthenticated) {
      // Refresh the guest catalog without changing earned gems or ownership.
      resolved = resolved.copyWith(catalog: EconomyWallet.defaultCatalog);
    }
    if (syncRemote && AuthService.isAuthenticated) {
      final remote = await ApiClient.getEconomyWallet();
      if (remote != null) {
        resolved = EconomyWallet.fromJson(remote);
        await prefs.setString(key, jsonEncode(resolved.toJson()));
      }
    }

    if (generation == SessionScope.generation) walletNotifier.value = resolved;
    return resolved;
  }

  Future<void> _saveLocal(EconomyWallet wallet) async {
    final key = _scopedKey;
    final boostKey = SessionScope.scopedKey('active_xp_boost_until');
    walletNotifier.value = wallet;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, jsonEncode(wallet.toJson()));
    if (wallet.xpBoostActive && wallet.xpBoostUntil != null) {
      await prefs.setString(boostKey, wallet.xpBoostUntil!.toIso8601String());
    } else {
      await prefs.remove(boostKey);
    }
  }

  Future<int> claimRoutineReward(String stepKey) async {
    final key = stepKey.toUpperCase();
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.claimRoutineGemReward(key);
      if (res != null) {
        final awarded = (res['awardedGems'] as num?)?.toInt() ?? 0;
        if (res['wallet'] is Map) {
          final wallet = EconomyWallet.fromJson(
              Map<String, dynamic>.from(res['wallet'] as Map));
          await _saveLocal(wallet);
        }
        return awarded;
      }
      return 0;
    }

    // Local fallback when offline / in unit tests
    if (current.claimedRoutineKeysToday.contains(key)) return 0;
    final base = key == 'CHEST' ? 25 : 10;
    final awarded = current.doubleGemActive ? base * 2 : base;
    final updatedClaims = [...current.claimedRoutineKeysToday, key];
    final next = current.copyWith(
      gems: current.gems + awarded,
      claimedRoutineKeysToday: updatedClaims,
    );
    await _saveLocal(next);
    return awarded;
  }

  Future<String?> buyItem(ShopItem item) async {
    final generation = SessionScope.generation;
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.buyShopItem(item.id);
      if (generation != SessionScope.generation) {
        return 'Phiên đăng nhập đã thay đổi.';
      }
      if (res['wallet'] != null) {
        final wallet = EconomyWallet.fromJson(
            Map<String, dynamic>.from(res['wallet'] as Map));
        await _saveLocal(wallet);
        return null;
      }
      if (res['error'] != null) {
        return res['error'].toString();
      }
      return 'Chưa thể xác nhận mua vật phẩm. Vui lòng kiểm tra kết nối và thử lại.';
    }

    // Local fallback
    if (current.gems < item.priceGems) {
      return 'Bạn chưa đủ Kim cương (${current.gems}/${item.priceGems} 💎)';
    }
    if (item.id == 'FREEZE_SHIELD') {
      if (current.freezeShields >= current.maxFreezeShields) {
        return 'Khiên Đóng Băng đã đạt tối đa (3/3)';
      }
      await _saveLocal(current.copyWith(
        gems: current.gems - item.priceGems,
        freezeShields: current.freezeShields + 1,
      ));
      return null;
    }
    if (item.id == 'DOUBLE_GEM_15M') {
      await _saveLocal(current.copyWith(
        gems: current.gems - item.priceGems,
        doubleGemActive: true,
        doubleGemUntil: DateTime.now().add(const Duration(minutes: 15)),
      ));
      return null;
    }
    if (item.id == 'DOUBLE_XP_30M') {
      await _saveLocal(current.copyWith(
        gems: current.gems - item.priceGems,
        xpBoostActive: true,
        xpBoostUntil: DateTime.now().add(const Duration(minutes: 30)),
      ));
      return null;
    }
    if (item.id == 'RANK_SHIELD') {
      if (current.rankShields >= current.maxRankShields) {
        return 'Khiên Bảo Vệ Rank PvP đã đạt tối đa (5/5)';
      }
      await _saveLocal(current.copyWith(
        gems: current.gems - item.priceGems,
        rankShields: current.rankShields + 1,
      ));
      return null;
    }
    if (item.id == 'ARENA_HINT_PACK') {
      await _saveLocal(current.copyWith(
        gems: current.gems - item.priceGems,
        arenaHints: current.arenaHints + 3,
      ));
      return null;
    }
    if (current.ownedItems.contains(item.id)) {
      return 'Bạn đã sở hữu vật phẩm này';
    }
    final nextOwned = [...current.ownedItems, item.id];
    await _saveLocal(current.copyWith(
      gems: current.gems - item.priceGems,
      ownedItems: nextOwned,
      equippedSkin: item.category == 'SKIN' ? item.id : null,
      equippedTitle: item.category == 'TITLE'
          ? item.name.replaceFirst('Danh hiệu: ', '')
          : null,
    ));
    return null;
  }

  Future<String?> useArenaHint() async {
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.useArenaHint();
      if (res['wallet'] is Map) {
        await _saveLocal(EconomyWallet.fromJson(
            Map<String, dynamic>.from(res['wallet'] as Map)));
        return null;
      }
      return res['error']?.toString() ?? 'Không thể dùng Gợi ý 50/50 lúc này.';
    }
    if (current.arenaHints <= 0) {
      return 'Bạn đã hết Gợi Ý Đấu Trường! Hãy ghé Cửa Hàng để mua thêm.';
    }
    await _saveLocal(current.copyWith(arenaHints: current.arenaHints - 1));
    return null;
  }

  Future<bool> equipItem(String? itemId) async {
    final generation = SessionScope.generation;
    if (AuthService.isAuthenticated) {
      final remote = await ApiClient.equipShopItem(itemId ?? 'NONE');
      if (generation != SessionScope.generation) return false;
      if (remote != null) {
        await _saveLocal(EconomyWallet.fromJson(remote));
        return true;
      }
      return false;
    }
    if (itemId == null || itemId == 'NONE') {
      await _saveLocal(current.copyWith(clearSkin: true));
      return true;
    }
    if (itemId == 'NONE_TITLE') {
      await _saveLocal(current.copyWith(clearTitle: true));
      return true;
    }
    final exclusiveTitle = EconomyWallet.achievementExclusiveTitles[itemId];
    if (exclusiveTitle != null && current.ownedItems.contains(itemId)) {
      await _saveLocal(current.copyWith(equippedTitle: exclusiveTitle));
      return true;
    }
    final item = current.catalog.where((e) => e.id == itemId).firstOrNull;
    if (item == null || !current.ownedItems.contains(itemId)) return false;
    if (item.category == 'SKIN') {
      await _saveLocal(current.copyWith(equippedSkin: item.id));
    } else if (item.category == 'TITLE') {
      await _saveLocal(current.copyWith(
          equippedTitle: item.name.replaceFirst('Danh hiệu: ', '')));
    }
    return item.category == 'SKIN' || item.category == 'TITLE';
  }

  Future<void> recordPvpOutcome({
    required bool isVictory,
    required bool isRankedMatch,
    bool isSurrender = false,
    bool isDraw = false,
    String? roomCode,
    int? myScore,
  }) async {
    if (AuthService.isAuthenticated) {
      final remote = await ApiClient.recordPvpResult(
        isVictory: isVictory,
        isRankedMatch: isRankedMatch,
        isSurrender: isSurrender,
        isDraw: isDraw,
        roomCode: roomCode,
        myScore: myScore,
      );
      if (remote != null) {
        await _saveLocal(EconomyWallet.fromJson(remote));
        return;
      }
      return;
    }
    final effectiveVictory = !isSurrender && isVictory;
    final deltaRp = isRankedMatch ? (effectiveVictory ? 25 : -10) : 0;
    final bonus = isSurrender
        ? 0
        : (isRankedMatch
                ? (effectiveVictory ? 15 : 5)
                : (effectiveVictory ? 5 : 2)) *
            (current.doubleGemActive ? 2 : 1);
    await _saveLocal(current.copyWith(
      gems: current.gems + bonus,
      pvpRankPoints: (current.pvpRankPoints + deltaRp).clamp(0, 999999),
      pvpWins: current.pvpWins + ((isRankedMatch && effectiveVictory) ? 1 : 0),
      pvpLosses:
          current.pvpLosses + ((isRankedMatch && !effectiveVictory) ? 1 : 0),
    ));
  }

  Future<Map<String, dynamic>> claimAchievementReward(
    String milestoneId,
    int rewardGems, {
    String? exclusiveTitleId,
  }) async {
    final key = milestoneId.trim().toUpperCase();
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.claimAchievementReward(key);
      if (res['wallet'] is Map) {
        final wallet = EconomyWallet.fromJson(
            Map<String, dynamic>.from(res['wallet'] as Map));
        await _saveLocal(wallet);
        return res;
      }
      return {
        'error': res['error'] ??
            'Chưa thể xác nhận thưởng. Vui lòng thử lại khi có kết nối.'
      };
    }
    if (current.claimedAchievements.contains(key)) {
      return {'awardedGems': 0, 'alreadyClaimed': true, 'unlockedTitle': ''};
    }
    final nextClaimed = [...current.claimedAchievements, key];
    final nextOwned = [...current.ownedItems];
    String unlockedTitle = '';
    if (exclusiveTitleId != null && !nextOwned.contains(exclusiveTitleId)) {
      nextOwned.add(exclusiveTitleId);
      unlockedTitle =
          EconomyWallet.achievementExclusiveTitles[exclusiveTitleId] ?? '';
    }
    await _saveLocal(current.copyWith(
      gems: current.gems + rewardGems,
      claimedAchievements: nextClaimed,
      ownedItems: nextOwned,
    ));
    return {
      'awardedGems': rewardGems,
      'alreadyClaimed': false,
      'unlockedTitle': unlockedTitle,
    };
  }

  static String currentWeekKey([DateTime? now]) {
    final d = now ?? DateTime.now();
    final monday = DateTime(d.year, d.month, d.day - (d.weekday - 1));
    return 'WEEK_${monday.year}_${monday.month.toString().padLeft(2, '0')}_${monday.day.toString().padLeft(2, '0')}';
  }

  Future<bool> isWeeklyChallengeClaimed([DateTime? now]) async {
    final prefs = await SharedPreferences.getInstance();
    final key = SessionScope.scopedKey('weekly_streak_rewards_v1');
    final claimed = prefs.getStringList(key) ?? const <String>[];
    return claimed.contains(currentWeekKey(now));
  }

  /// Claims the 5-session weekly streak challenge gift (+30 Gems & +1 Freeze Shield,
  /// or +45 Gems if freeze shields are already full).
  Future<Map<String, dynamic>> claimWeeklyChallengeReward() async {
    final weekKey = currentWeekKey();
    final prefs = await SharedPreferences.getInstance();
    final storageKey = SessionScope.scopedKey('weekly_streak_rewards_v1');
    final claimed = List<String>.from(prefs.getStringList(storageKey) ?? const []);
    if (claimed.contains(weekKey)) {
      return {
        'alreadyClaimed': true,
        'awardedGems': 0,
        'awardedShield': false,
      };
    }

    final bool canAddShield = current.freezeShields < current.maxFreezeShields;
    final int awardedGems = canAddShield ? 30 : 45;
    final int nextShields =
        canAddShield ? current.freezeShields + 1 : current.freezeShields;

    claimed.add(weekKey);
    await prefs.setStringList(storageKey, claimed.take(16).toList());
    await _saveLocal(current.copyWith(
      gems: current.gems + awardedGems,
      freezeShields: nextShields,
    ));
    return {
      'alreadyClaimed': false,
      'awardedGems': awardedGems,
      'awardedShield': canAddShield,
    };
  }

  /// Applies rewards unlocked upon crossing a Wizard XP level milestone.
  Future<Map<String, dynamic>> applyLevelUpGift({
    required int gems,
    int arenaHints = 0,
    int freezeShields = 0,
    int rankShields = 0,
    bool activateDoubleXp = false,
    bool activateDoubleGem = false,
    String? exclusiveTitleId,
  }) async {
    int extraGems = 0;
    int nextFreeze = current.freezeShields;
    if (freezeShields > 0) {
      if (current.freezeShields < current.maxFreezeShields) {
        nextFreeze = (current.freezeShields + freezeShields)
            .clamp(0, current.maxFreezeShields);
      } else {
        extraGems += 15;
      }
    }
    int nextRank = current.rankShields;
    if (rankShields > 0) {
      if (current.rankShields < current.maxRankShields) {
        nextRank =
            (current.rankShields + rankShields).clamp(0, current.maxRankShields);
      } else {
        extraGems += 15;
      }
    }

    final nextOwned = [...current.ownedItems];
    String unlockedTitle = '';
    if (exclusiveTitleId != null && !nextOwned.contains(exclusiveTitleId)) {
      nextOwned.add(exclusiveTitleId);
      unlockedTitle =
          EconomyWallet.achievementExclusiveTitles[exclusiveTitleId] ?? '';
    }

    final totalAwardedGems = gems + extraGems;
    await _saveLocal(current.copyWith(
      gems: current.gems + totalAwardedGems,
      arenaHints: current.arenaHints + arenaHints,
      freezeShields: nextFreeze,
      rankShields: nextRank,
      xpBoostActive: activateDoubleXp ? true : null,
      xpBoostUntil: activateDoubleXp
          ? DateTime.now().add(const Duration(minutes: 30))
          : null,
      doubleGemActive: activateDoubleGem ? true : null,
      doubleGemUntil: activateDoubleGem
          ? DateTime.now().add(const Duration(minutes: 15))
          : null,
      ownedItems: nextOwned,
    ));

    return {
      'awardedGems': totalAwardedGems,
      'unlockedTitle': unlockedTitle,
    };
  }

  void resetInMemory() {
    walletNotifier.value = const EconomyWallet();
  }
}
