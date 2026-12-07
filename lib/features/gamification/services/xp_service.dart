import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/session_scope.dart';
import 'economy_service.dart';

class XpLevelTier {
  final int level;
  final int minXp;
  final String shortName;
  final String fullName;
  final int rewardGems;
  final String bonusLabel;
  final String? exclusiveTitleId;

  const XpLevelTier({
    required this.level,
    required this.minXp,
    required this.shortName,
    required this.fullName,
    required this.rewardGems,
    required this.bonusLabel,
    this.exclusiveTitleId,
  });
}

class XpState {
  final int totalXp;
  final int todayXp;
  final XpLevelTier currentLevel;
  final XpLevelTier nextLevel;
  final int xpIntoLevel;
  final int xpSpan;
  final int xpNeeded;
  final double progressRatio;
  final Set<int> claimedLevels;

  const XpState({
    required this.totalXp,
    required this.todayXp,
    required this.currentLevel,
    required this.nextLevel,
    required this.xpIntoLevel,
    required this.xpSpan,
    required this.xpNeeded,
    required this.progressRatio,
    required this.claimedLevels,
  });

  List<XpLevelTier> get unclaimedLevelGifts => [
        for (final tier in XpService.levels)
          if (tier.level >= 2 &&
              totalXp >= tier.minXp &&
              !claimedLevels.contains(tier.level))
            tier,
      ];

  int get percent => (progressRatio * 100).round().clamp(0, 100);
}

class XpService {
  XpService._();
  static final XpService instance = XpService._();

  static const int maxLevel = 50;

  static final List<XpLevelTier> levels = _buildLevels();

  static List<XpLevelTier> _buildLevels() {
    const stageTitles = [
      'Khởi đầu mới',
      'Người đồng hành',
      'Tập sự Ngôn từ',
      'Phù thủy Kiên trì',
      'Học giả Nhí',
      'Chiến binh Từ vựng',
      'Phù thủy Ánh sao',
      'Người giữ Lửa',
      'Nhà thám hiểm',
      'Học giả Ưu tú',
      'Tinh anh Sơ cấp',
      'Bậc thầy Đọc hiểu',
      'Người chinh phục',
      'Pháp sư Ngữ âm',
      'Cao thủ Phản xạ',
      'Thủ lĩnh Tri thức',
      'Kỳ tài Ngữ pháp',
      'Nhà Ngôn ngữ',
      'Tinh anh Bạch kim',
      'Đại Học giả',
      'Phù thủy Lão luyện',
      'Đấu sĩ Ngôn từ',
      'Sứ giả Tri thức',
      'Chủ nhân Sách phép',
      'Tông sư Ngôn ngữ',
      'Kỵ sĩ Huyền bí',
      'Pháp sư Ánh trăng',
      'Người dẫn đường',
      'Thiên tài Nhớ sâu',
      'Chiến thần Đấu trường',
      'Hiền triết IELTS',
      'Học giả Kim cương',
      'Bậc thầy Diễn đạt',
      'Pháp sư Học thuật',
      'Chúa tể Từ vựng',
      'Tinh tú Đỉnh cao',
      'Đại Tông sư',
      'Kiến trúc sư Ngôn ngữ',
      'Chí tôn Tri thức',
      'Huyền thoại Bạc',
      'Vệ thần Sách cổ',
      'Kỳ nhân Band 8',
      'Đại Hiền triết',
      'Chúa tể Phép thuật',
      'Huyền thoại Vàng',
      'Bậc thầy Tối thượng',
      'Sứ giả Bầu trời',
      'Huyền thoại Bạch kim',
      'Đế vương Ngôn từ',
      'Huyền thoại IELTS',
    ];

    final list = <XpLevelTier>[];
    var prevXp = 0;
    for (var lv = 1; lv <= maxLevel; lv++) {
      final int minXp;
      if (lv == 1) {
        minXp = 0;
      } else if (lv == 2) {
        minXp = 100;
      } else if (lv == 3) {
        minXp = 300;
      } else if (lv == 4) {
        minXp = 550;
      } else if (lv == 5) {
        minXp = 850;
      } else if (lv == 50) {
        minXp = 50000;
      } else {
        final curve = (((lv - 1) * (lv + 2) * 19.623) / 50).round() * 50;
        minXp = max(prevXp + 250, curve);
      }
      prevXp = minXp;

      final title = stageTitles[lv - 1];
      final int gems;
      final String bonus;
      String? exclusiveTitleId;
      if (lv == 1) {
        gems = 0;
        bonus = 'Mốc xuất phát';
      } else if (lv == 2) {
        gems = 20;
        bonus = '+20 💎 & +1 🔍 Gợi ý 1v1';
      } else if (lv == 3) {
        gems = 30;
        bonus = '+30 💎 & x2 XP (30p)';
      } else if (lv == 4) {
        gems = 40;
        bonus = '+40 💎 & +1 🛡️ Khiên chuỗi';
      } else if (lv == 5) {
        gems = 55;
        bonus = '+55 💎 & x2 Kim cương (15p)';
      } else if (lv == 50) {
        gems = 250;
        bonus = '+250 💎 & Danh hiệu "Huyền Thoại XP"';
        exclusiveTitleId = 'ACH_TITLE_XP_LEGEND';
      } else {
        gems = (20 + (lv * 2)).clamp(24, 150);
        if (lv % 10 == 0) {
          bonus = '+$gems 💎 & +1 🛡️ Khiên bảo vệ';
        } else if (lv % 5 == 0) {
          bonus = '+$gems 💎 & x2 Kim cương (15p)';
        } else if (lv % 6 == 0) {
          bonus = '+$gems 💎 & +1 🛡️ Khiên Rank';
        } else if (lv % 4 == 0) {
          bonus = '+$gems 💎 & +1 🔍 Gợi ý 1v1';
        } else {
          bonus = '+$gems 💎 Quà thăng cấp';
        }
      }

      list.add(XpLevelTier(
        level: lv,
        minXp: minXp,
        shortName: 'LV $lv · $title',
        fullName: 'Cấp $lv · $title',
        rewardGems: gems,
        bonusLabel: bonus,
        exclusiveTitleId: exclusiveTitleId,
      ));
    }
    return List.unmodifiable(list);
  }

  final ValueNotifier<XpState> stateNotifier =
      ValueNotifier<XpState>(computeState(totalXp: 0, todayXp: 0, claimed: const {}));

  XpState get current => stateNotifier.value;

  static XpState computeState({
    required int totalXp,
    required int todayXp,
    required Set<int> claimed,
  }) {
    final safeXp = max(0, totalXp);
    var cur = levels.first;
    var next = levels[1];
    for (var i = 0; i < levels.length; i++) {
      if (safeXp >= levels[i].minXp) {
        cur = levels[i];
        next = (i + 1 < levels.length) ? levels[i + 1] : levels.last;
      }
    }
    if (cur.level == levels.last.level) {
      return XpState(
        totalXp: safeXp,
        todayXp: max(0, todayXp),
        currentLevel: cur,
        nextLevel: cur,
        xpIntoLevel: 0,
        xpSpan: 1,
        xpNeeded: 0,
        progressRatio: 1.0,
        claimedLevels: claimed,
      );
    }
    final span = max(1, next.minXp - cur.minXp);
    final into = (safeXp - cur.minXp).clamp(0, span);
    return XpState(
      totalXp: safeXp,
      todayXp: max(0, todayXp),
      currentLevel: cur,
      nextLevel: next,
      xpIntoLevel: into,
      xpSpan: span,
      xpNeeded: (next.minXp - safeXp).clamp(0, 999999),
      progressRatio: (into / span).clamp(0.0, 1.0),
      claimedLevels: claimed,
    );
  }

  static String get _claimedKey => SessionScope.scopedKey('xp_claimed_levels_v1');

  Future<Set<int>> _readClaimedLevels(SharedPreferences prefs) async {
    final raw = prefs.getString(_claimedKey);
    if (raw == null || raw.isEmpty) return <int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => (e as num).toInt()).toSet();
      }
    } catch (_) {}
    return <int>{};
  }

  Future<XpState> loadFromStorage({
    int? overrideTotalXp,
    int? overrideTodayXp,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final todayStr = DateTime.now().toIso8601String().split('T')[0];
    final savedTodayDate = prefs.getString('activity_today_date') ?? '';
    final storedToday = (savedTodayDate == todayStr)
        ? (prefs.getInt('activity_today_xp') ?? 0)
        : 0;
    final storedTotal = max(
      prefs.getInt('student_total_xp') ?? 0,
      AuthService.currentUser?.totalXp ?? 0,
    );
    final claimed = await _readClaimedLevels(prefs);

    final state = computeState(
      totalXp: max(storedTotal, overrideTotalXp ?? 0),
      todayXp: max(storedToday, overrideTodayXp ?? 0),
      claimed: claimed,
    );
    stateNotifier.value = state;
    return state;
  }

  Future<Map<String, dynamic>> claimLevelGift(int level) async {
    final tier = levels.where((t) => t.level == level).firstOrNull;
    if (tier == null || tier.level < 2) {
      return {'error': 'Cấp độ không hợp lệ.'};
    }

    final prefs = await SharedPreferences.getInstance();
    final state = await loadFromStorage();
    if (state.totalXp < tier.minXp) {
      return {
        'error': 'Cần đạt ${tier.minXp} XP để mở khóa quà Cấp ${tier.level}.'
      };
    }
    if (state.claimedLevels.contains(tier.level)) {
      return {'alreadyClaimed': true, 'awardedGems': 0};
    }

    final nextClaimed = {...state.claimedLevels, tier.level};
    await prefs.setString(
      _claimedKey,
      jsonEncode(nextClaimed.toList()..sort()),
    );

    final giftResult = await EconomyService.instance.applyLevelUpGift(
      gems: tier.rewardGems,
      arenaHints: (tier.level == 2 || (tier.level >= 8 && tier.level % 4 == 0))
          ? 1
          : 0,
      activateDoubleXp: tier.level == 3,
      freezeShields:
          (tier.level == 4 || (tier.level >= 10 && tier.level % 10 == 0))
              ? 1
              : 0,
      activateDoubleGem: (tier.level >= 5 && tier.level % 5 == 0 && tier.level % 10 != 0),
      rankShields: (tier.level >= 6 && tier.level % 6 == 0 && tier.level % 10 != 0)
          ? 1
          : 0,
      exclusiveTitleId: tier.exclusiveTitleId,
    );

    await loadFromStorage();
    return {
      'alreadyClaimed': false,
      'level': tier.level,
      'levelName': tier.fullName,
      'awardedGems': giftResult['awardedGems'] ?? tier.rewardGems,
      'bonusText': tier.bonusLabel,
      'unlockedTitle': giftResult['unlockedTitle'] ?? '',
    };
  }

  void resetInMemory() {
    stateNotifier.value =
        computeState(totalXp: 0, todayXp: 0, claimed: const {});
  }
}
