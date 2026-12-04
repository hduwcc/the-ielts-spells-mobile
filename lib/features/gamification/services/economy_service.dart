import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';

class ShopItem {
  final String id;
  final String name;
  final String description;
  final String category; // UTILITY | SKIN | TITLE
  final int priceGems;
  final bool consumable;
  final String badgeEmoji;

  const ShopItem({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.priceGems,
    required this.consumable,
    required this.badgeEmoji,
  });

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        category: json['category']?.toString() ?? 'UTILITY',
        priceGems: (json['priceGems'] as num?)?.toInt() ?? 0,
        consumable: json['consumable'] == true,
        badgeEmoji: json['badgeEmoji']?.toString() ?? '💎',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'priceGems': priceGems,
        'consumable': consumable,
        'badgeEmoji': badgeEmoji,
      };
}

class EconomyWallet {
  static const List<ShopItem> defaultCatalog = [
    ShopItem(
      id: 'FREEZE_SHIELD',
      name: 'Khiên Đóng Băng',
      description: 'Tự động bảo vệ chuỗi ngày học nếu bạn lỡ bận 1 ngày (tối đa 3 khiên).',
      category: 'UTILITY',
      priceGems: 50,
      consumable: true,
      badgeEmoji: '🛡️',
    ),
    ShopItem(
      id: 'DOUBLE_GEM_15M',
      name: 'Tinh Thể x2 Kim Cương',
      description: 'Nhân đôi toàn bộ Kim cương kiếm được trong 15 phút tới.',
      category: 'UTILITY',
      priceGems: 40,
      consumable: true,
      badgeEmoji: '⚡',
    ),
    ShopItem(
      id: 'ARENA_HINT_PACK',
      name: 'Gói 3 Gợi Ý Đấu Trường',
      description: 'Loại bỏ 2 đáp án nhiễu trong Đấu trường PvP & Mini-Game.',
      category: 'UTILITY',
      priceGems: 30,
      consumable: true,
      badgeEmoji: '🔍',
    ),
    ShopItem(
      id: 'SCHOLAR_HAT',
      name: 'Mũ Phù Thủy Học Giả',
      description: 'Phụ kiện học thuật gắn trực tiếp lên Ignis/Spellie trong mọi màn hình.',
      category: 'SKIN',
      priceGems: 80,
      consumable: false,
      badgeEmoji: '🎓',
    ),
    ShopItem(
      id: 'FLAME_CAPE',
      name: 'Huy Hiệu Tinh Tú Hoàng Gia',
      description: 'Khung viền & huy hiệu tỏa sáng cho bạn đồng hành ở Home & AI Chat.',
      category: 'SKIN',
      priceGems: 120,
      consumable: false,
      badgeEmoji: '✨',
    ),
    ShopItem(
      id: 'CROWN_85',
      name: 'Vương Miện Band 8.5+',
      description: 'Vương miện danh dự hiển thị trên đầu linh vật và Bảng xếp hạng.',
      category: 'SKIN',
      priceGems: 150,
      consumable: false,
      badgeEmoji: '👑',
    ),
    ShopItem(
      id: 'TITLE_VOCAB_MASTER',
      name: 'Danh hiệu: Thợ Săn Từ Vựng',
      description: 'Danh hiệu hiển thị dưới tên bạn ở Mục Bạn Bè & Đấu Trường 1v1.',
      category: 'TITLE',
      priceGems: 90,
      consumable: false,
      badgeEmoji: '📜',
    ),
    ShopItem(
      id: 'TITLE_ARENA_LEGEND',
      name: 'Danh hiệu: Chiến Thần Phản Xạ',
      description: 'Danh hiệu cao cấp dành cho cao thủ Đấu Trường 1v1.',
      category: 'TITLE',
      priceGems: 140,
      consumable: false,
      badgeEmoji: '⚔️',
    ),
  ];

  final int gems;
  final int freezeShields;
  final int maxFreezeShields;
  final bool doubleGemActive;
  final DateTime? doubleGemUntil;
  final int arenaHints;
  final String? equippedSkin;
  final String? equippedTitle;
  final List<String> ownedItems;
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

  const EconomyWallet({
    this.gems = 30,
    this.freezeShields = 0,
    this.maxFreezeShields = 3,
    this.doubleGemActive = false,
    this.doubleGemUntil,
    this.arenaHints = 0,
    this.equippedSkin,
    this.equippedTitle,
    this.ownedItems = const [],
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
        ? rawCatalog.map((e) => ShopItem.fromJson(Map<String, dynamic>.from(e as Map))).toList()
        : defaultCatalog;
    final parsedDoubleUntil = json['doubleGemUntil'] != null
        ? DateTime.tryParse(json['doubleGemUntil'].toString())
        : null;
    final isDoubleStillActive = json['doubleGemActive'] == true &&
        (parsedDoubleUntil == null || parsedDoubleUntil.isAfter(DateTime.now()));
    return EconomyWallet(
      gems: (json['gems'] as num?)?.toInt() ?? 30,
      freezeShields: (json['freezeShields'] as num?)?.toInt() ?? 0,
      maxFreezeShields: (json['maxFreezeShields'] as num?)?.toInt() ?? 3,
      doubleGemActive: isDoubleStillActive,
      doubleGemUntil: parsedDoubleUntil,
      arenaHints: (json['arenaHints'] as num?)?.toInt() ?? 0,
      equippedSkin: json['equippedSkin']?.toString(),
      equippedTitle: json['equippedTitle']?.toString(),
      ownedItems: (json['ownedItems'] as List? ?? const []).map((e) => e.toString()).toList(),
      pvpRankPoints: (json['pvpRankPoints'] as num?)?.toInt() ?? 120,
      pvpWins: (json['pvpWins'] as num?)?.toInt() ?? 0,
      pvpLosses: (json['pvpLosses'] as num?)?.toInt() ?? 0,
      streakDays: (json['streakDays'] as num?)?.toInt() ?? 0,
      longestStreak: (json['longestStreak'] as num?)?.toInt() ?? 0,
      claimedRoutineKeysToday:
          (json['claimedRoutineKeysToday'] as List? ?? const []).map((e) => e.toString()).toList(),
      catalog: parsedCatalog,
    );
  }

  Map<String, dynamic> toJson() => {
        'gems': gems,
        'freezeShields': freezeShields,
        'maxFreezeShields': maxFreezeShields,
        'doubleGemActive': doubleGemActive,
        if (doubleGemUntil != null) 'doubleGemUntil': doubleGemUntil!.toIso8601String(),
        'arenaHints': arenaHints,
        'equippedSkin': equippedSkin,
        'equippedTitle': equippedTitle,
        'ownedItems': ownedItems,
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
    int? arenaHints,
    String? equippedSkin,
    bool clearSkin = false,
    String? equippedTitle,
    bool clearTitle = false,
    List<String>? ownedItems,
    int? pvpRankPoints,
    int? pvpWins,
    int? pvpLosses,
    int? streakDays,
    int? longestStreak,
    List<String>? claimedRoutineKeysToday,
  }) {
    return EconomyWallet(
      gems: gems ?? this.gems,
      freezeShields: freezeShields ?? this.freezeShields,
      maxFreezeShields: maxFreezeShields,
      doubleGemActive: doubleGemActive ?? this.doubleGemActive,
      doubleGemUntil: doubleGemUntil ?? this.doubleGemUntil,
      arenaHints: arenaHints ?? this.arenaHints,
      equippedSkin: clearSkin ? null : (equippedSkin ?? this.equippedSkin),
      equippedTitle: clearTitle ? null : (equippedTitle ?? this.equippedTitle),
      ownedItems: ownedItems ?? this.ownedItems,
      pvpRankPoints: pvpRankPoints ?? this.pvpRankPoints,
      pvpWins: pvpWins ?? this.pvpWins,
      pvpLosses: pvpLosses ?? this.pvpLosses,
      streakDays: streakDays ?? this.streakDays,
      longestStreak: longestStreak ?? this.longestStreak,
      claimedRoutineKeysToday: claimedRoutineKeysToday ?? this.claimedRoutineKeysToday,
      catalog: catalog,
    );
  }
}

class EconomyService {
  EconomyService._();
  static final EconomyService instance = EconomyService._();

  final ValueNotifier<EconomyWallet> walletNotifier = ValueNotifier<EconomyWallet>(const EconomyWallet());

  EconomyWallet get current => walletNotifier.value;

  String get _scopedKey {
    final uid = AuthService.currentUser?.id.trim();
    return (uid != null && uid.isNotEmpty) ? 'economy_wallet_v1_$uid' : 'economy_wallet_v1_guest';
  }

  Future<EconomyWallet> loadWallet({bool syncRemote = true}) async {
    final prefs = await SharedPreferences.getInstance();
    EconomyWallet resolved = const EconomyWallet();
    final raw = prefs.getString(_scopedKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          resolved = EconomyWallet.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {}
    }

    if (syncRemote && AuthService.isAuthenticated) {
      final remote = await ApiClient.getEconomyWallet();
      if (remote != null) {
        resolved = EconomyWallet.fromJson(remote);
        await prefs.setString(_scopedKey, jsonEncode(resolved.toJson()));
      }
    }

    walletNotifier.value = resolved;
    return resolved;
  }

  Future<void> _saveLocal(EconomyWallet wallet) async {
    walletNotifier.value = wallet;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_scopedKey, jsonEncode(wallet.toJson()));
  }

  Future<int> claimRoutineReward(String stepKey) async {
    final key = stepKey.toUpperCase();
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.claimRoutineGemReward(key);
      if (res != null) {
        final awarded = (res['awardedGems'] as num?)?.toInt() ?? 0;
        if (res['wallet'] is Map) {
          final wallet = EconomyWallet.fromJson(Map<String, dynamic>.from(res['wallet'] as Map));
          await _saveLocal(wallet);
        }
        return awarded;
      }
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
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.buyShopItem(item.id);
      if (res['wallet'] != null) {
        final wallet = EconomyWallet.fromJson(Map<String, dynamic>.from(res['wallet'] as Map));
        await _saveLocal(wallet);
        return null;
      }
      if (res['error'] != null) {
        return res['error'].toString();
      }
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
      equippedTitle: item.category == 'TITLE' ? item.name.replaceFirst('Danh hiệu: ', '') : null,
    ));
    return null;
  }

  Future<String?> useArenaHint() async {
    if (AuthService.isAuthenticated) {
      final res = await ApiClient.useArenaHint();
      if (res['wallet'] is Map) {
        await _saveLocal(EconomyWallet.fromJson(Map<String, dynamic>.from(res['wallet'] as Map)));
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

  Future<void> equipItem(String? itemId) async {
    if (AuthService.isAuthenticated) {
      final remote = await ApiClient.equipShopItem(itemId ?? 'NONE');
      if (remote != null) {
        await _saveLocal(EconomyWallet.fromJson(remote));
        return;
      }
    }
    if (itemId == null || itemId == 'NONE') {
      await _saveLocal(current.copyWith(clearSkin: true));
      return;
    }
    if (itemId == 'NONE_TITLE') {
      await _saveLocal(current.copyWith(clearTitle: true));
      return;
    }
    final item = current.catalog.where((e) => e.id == itemId).firstOrNull;
    if (item == null) return;
    if (item.category == 'SKIN') {
      await _saveLocal(current.copyWith(equippedSkin: item.id));
    } else if (item.category == 'TITLE') {
      await _saveLocal(current.copyWith(equippedTitle: item.name.replaceFirst('Danh hiệu: ', '')));
    }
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
    }
    final effectiveVictory = !isSurrender && isVictory;
    final deltaRp = isRankedMatch ? (effectiveVictory ? 25 : -10) : 0;
    final bonus = isSurrender
        ? 0
        : (isRankedMatch ? (effectiveVictory ? 15 : 5) : (effectiveVictory ? 5 : 2)) *
            (current.doubleGemActive ? 2 : 1);
    await _saveLocal(current.copyWith(
      gems: current.gems + bonus,
      pvpRankPoints: (current.pvpRankPoints + deltaRp).clamp(0, 999999),
      pvpWins: current.pvpWins + ((isRankedMatch && effectiveVictory) ? 1 : 0),
      pvpLosses: current.pvpLosses + ((isRankedMatch && !effectiveVictory) ? 1 : 0),
    ));
  }

  void resetInMemory() {
    walletNotifier.value = const EconomyWallet();
  }
}
