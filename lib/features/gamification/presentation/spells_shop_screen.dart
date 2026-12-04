import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../services/economy_service.dart';

class SpellsShopScreen extends StatefulWidget {
  const SpellsShopScreen({super.key});

  @override
  State<SpellsShopScreen> createState() => _SpellsShopScreenState();
}

class _SpellsShopScreenState extends State<SpellsShopScreen> {
  String? _previewSkin;
  String? _previewTitle;
  String _selectedTab = 'ALL'; // ALL | UTILITY | SKIN | TITLE
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    EconomyService.instance.loadWallet();
  }

  Future<void> _buyOrEquip(ShopItem item, EconomyWallet wallet) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    HapticService.selection();

    final cleanTitle = item.name.replaceFirst('Danh hiệu: ', '');
    final isOwned = !item.consumable && wallet.ownedItems.contains(item.id);
    if (isOwned) {
      final isCurrentlyEquipped =
          (item.category == 'SKIN' && wallet.equippedSkin == item.id) ||
              (item.category == 'TITLE' && wallet.equippedTitle == cleanTitle);
      final targetEquipId = isCurrentlyEquipped
          ? (item.category == 'TITLE' ? 'NONE_TITLE' : 'NONE')
          : item.id;
      await EconomyService.instance.equipItem(targetEquipId);
      if (mounted) {
        final c = AppColors.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isCurrentlyEquipped
                  ? 'Đã tháo ${item.name}'
                  : 'Đã trang bị ${item.name}',
            ),
            backgroundColor: c.primaryAction,
          ),
        );
      }
    } else {
      final err = await EconomyService.instance.buyItem(item);
      if (mounted) {
        final c = AppColors.of(context);
        if (err != null) {
          AudioService.playError();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: c.error),
          );
        } else {
          AudioService.playLevelUp();
          if (item.category == 'SKIN') {
            setState(() => _previewSkin = item.id);
          } else if (item.category == 'TITLE') {
            setState(() => _previewTitle = cleanTitle);
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã mua thành công ${item.name}'),
              backgroundColor: c.success,
            ),
          );
        }
      }
    }

    if (mounted) setState(() => _isBusy = false);
  }

  Color _rarityColor(AppSemanticColors c, String rarity) {
    switch (rarity.toUpperCase()) {
      case 'LEGENDARY':
        return const Color(0xFFD97706);
      case 'EPIC':
        return const Color(0xFF7C3AED);
      case 'RARE':
        return const Color(0xFF0284C7);
      default:
        return c.textMuted;
    }
  }

  String _rarityLabel(String rarity) {
    switch (rarity.toUpperCase()) {
      case 'LEGENDARY':
        return 'Sử thi';
      case 'EPIC':
        return 'Cực hiếm';
      case 'RARE':
        return 'Hiếm';
      default:
        return 'Cơ bản';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            final utilities =
                wallet.catalog.where((e) => e.category == 'UTILITY').toList();
            final skins =
                wallet.catalog.where((e) => e.category == 'SKIN').toList();
            final titles =
                wallet.catalog.where((e) => e.category == 'TITLE').toList();

            final displayedTitle = _previewTitle ?? wallet.equippedTitle;
            final c = AppColors.of(context);
            return Scaffold(
              backgroundColor: c.canvas,
              appBar: AppBar(
                backgroundColor: c.surface,
                foregroundColor: c.textPrimary,
                title: const Text('Cửa Hàng Kim Cương'),
                actions: [
                  IconButton(
                    tooltip: 'Hướng dẫn cách dùng vật phẩm',
                    icon: const Icon(Icons.help_outline_rounded),
                    onPressed: () => ModeHelpSheet.show(
                      context,
                      title: 'Hướng dẫn Vật phẩm Cửa Hàng',
                      subtitle: 'Cách kích hoạt và sử dụng từng loại vật phẩm',
                      sections: const [
                        ModeHelpSection(
                          emoji: '🛡️',
                          title: 'Khiên Đóng Băng (50 💎)',
                          body:
                              'Tự động kích hoạt khi bạn mở app hoặc học lại sau ngày lỡ nghỉ: cứ 1 ngày nghỉ sẽ tự trừ 1 khiên để bảo toàn chuỗi Streak (dự trữ tối đa 3 khiên).',
                        ),
                        ModeHelpSection(
                          emoji: '⚜️',
                          title: 'Khiên Bảo Vệ Rank PvP (45 💎)',
                          body:
                              'Tự động giữ nguyên điểm RP nếu bạn không may thua 1 trận Đấu trường Xếp hạng 1v1 (không áp dụng khi tự đầu hàng/thoát trận). Dự trữ tối đa 5 khiên.',
                        ),
                        ModeHelpSection(
                          emoji: '⚡',
                          title: 'Tinh Thể x2 XP (35 💎) & x2 Kim Cương (40 💎)',
                          body:
                              'Hiệu lực ngay sau khi mua (x2 Kim cương 15 phút; x2 XP 30 phút, mua thêm sẽ cộng dồn thời gian). Dùng để tăng tốc độ thăng cấp và cày thưởng.',
                        ),
                        ModeHelpSection(
                          emoji: '🔍',
                          title: 'Gói 3 Gợi Ý 50/50 (30 💎)',
                          body:
                              'Bấm nút "🔍 50/50" ngay trong Đấu Trường PvP 1v1, Speed Vocab hoặc Grammar Detective để loại bỏ 2 đáp án sai.',
                        ),
                        ModeHelpSection(
                          emoji: '🎓',
                          title: 'Trang phục & Danh hiệu',
                          body:
                              'Mua 1 lần sở hữu vĩnh viễn. Chạm vào thẻ Trang phục hoặc Danh hiệu để xem thử trực tiếp trên linh vật bên trên, bấm Trang bị để dùng.',
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.infoSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.info.withOpacity(0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.diamond_rounded, size: 15, color: c.info),
                        const SizedBox(width: 4),
                        Text(
                          '${wallet.gems}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: c.isDark
                                ? const Color(0xFF93C5FD)
                                : const Color(0xFF1D4ED8),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Preview Stage for Mascot + Active Inventory
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: c.isDark ? c.surface : profile.mascotKind.subtleBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: mentor.accentColor.withOpacity(0.35),
                        width: 1.3,
                      ),
                    ),
                    child: Row(
                      children: [
                        SpellieMascotWidget(
                          kind: profile.mascotKind,
                          pose: MascotPose.celebration,
                          size: 108,
                          equippedSkinOverride: _previewSkin ?? wallet.equippedSkin,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${mentor.name} • Tủ Đồ & Vật Phẩm',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: mentor.accentColor,
                                ),
                              ),
                              if (displayedTitle != null &&
                                  displayedTitle.trim().isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 9, vertical: 3),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        c.gold.withOpacity(0.18),
                                        mentor.accentColor.withOpacity(0.14),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                        color: c.gold.withOpacity(0.5)),
                                  ),
                                  child: Text(
                                    displayedTitle,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: c.isDark
                                          ? const Color(0xFFFCD34D)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  _miniBadge(c,
                                      '🛡️ Khiên: ${wallet.freezeShields}/${wallet.maxFreezeShields}'),
                                  _miniBadge(c,
                                      '⚜️ Bảo vệ Rank: ${wallet.rankShields}/${wallet.maxRankShields}'),
                                  _miniBadge(
                                      c, '🔍 Gợi ý 50/50: ${wallet.arenaHints}'),
                                  if (wallet.doubleGemActive)
                                    _miniBadge(c,
                                        '💎 x2 Gem (${wallet.doubleGemRemainingMinutes}p)'),
                                  if (wallet.xpBoostActive)
                                    _miniBadge(c,
                                        '⚡ x2 XP (${wallet.xpBoostRemainingMinutes}p)'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Category Filter Tabs
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _tabChip(c, mentor, 'ALL',
                            'Tất cả (${wallet.catalog.length})'),
                        const SizedBox(width: 8),
                        _tabChip(
                            c, mentor, 'UTILITY', 'Hỗ trợ (${utilities.length})'),
                        const SizedBox(width: 8),
                        _tabChip(
                            c, mentor, 'SKIN', 'Trang phục (${skins.length})'),
                        const SizedBox(width: 8),
                        _tabChip(
                            c, mentor, 'TITLE', 'Danh hiệu (${titles.length})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_selectedTab == 'ALL' || _selectedTab == 'UTILITY') ...[
                    Text(
                      'Vật phẩm Hỗ trợ Học & Thi đấu',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    ...utilities.map(
                        (item) => _buildItemTile(c, item, wallet, mentor)),
                    const SizedBox(height: 16),
                  ],

                  if (_selectedTab == 'ALL' || _selectedTab == 'SKIN') ...[
                    Text(
                      'Trang phục & Phụ kiện Linh vật',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Chạm vào thẻ trang phục để xem thử trực tiếp trên linh vật bên trên.',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    const SizedBox(height: 10),
                    ...skins
                        .map((item) => _buildItemTile(c, item, wallet, mentor)),
                    const SizedBox(height: 16),
                  ],

                  if (_selectedTab == 'ALL' || _selectedTab == 'TITLE') ...[
                    Text(
                      'Danh hiệu Vinh danh',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Hiển thị nổi bật dưới tên bạn ở Bạn bè, Đấu trường 1v1 & Bảng xếp hạng.',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    const SizedBox(height: 10),
                    ...titles
                        .map((item) => _buildItemTile(c, item, wallet, mentor)),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _tabChip(AppSemanticColors c, ActiveCompanion mentor, String key,
      String label) {
    final selected = _selectedTab == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : c.textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: mentor.accentColor,
      backgroundColor: c.surface,
      side: BorderSide(color: selected ? mentor.accentColor : c.border),
      showCheckmark: false,
      onSelected: (_) {
        HapticService.selection();
        setState(() => _selectedTab = key);
      },
    );
  }

  Widget _miniBadge(AppSemanticColors c, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: c.textPrimary),
      ),
    );
  }

  Widget _buildItemTile(AppSemanticColors c, ShopItem item,
      EconomyWallet wallet, ActiveCompanion mentor) {
    final owned = !item.consumable && wallet.ownedItems.contains(item.id);
    final cleanTitle = item.name.replaceFirst('Danh hiệu: ', '');
    final equipped = (item.category == 'SKIN' && wallet.equippedSkin == item.id) ||
        (item.category == 'TITLE' && wallet.equippedTitle == cleanTitle);
    final previewing =
        (item.category == 'SKIN' && _previewSkin == item.id && !equipped) ||
            (item.category == 'TITLE' &&
                _previewTitle == cleanTitle &&
                !equipped);
    final affordable = wallet.gems >= item.priceGems;
    final rarityColor = _rarityColor(c, item.rarity);
    final imgAsset = item.resolvedImageAsset;

    return GestureDetector(
      onTap: item.category == 'SKIN'
          ? () {
              HapticService.selection();
              setState(() => _previewSkin = item.id);
            }
          : (item.category == 'TITLE'
              ? () {
                  HapticService.selection();
                  setState(() => _previewTitle = cleanTitle);
                }
              : null),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: equipped
                ? mentor.accentColor
                : (previewing ? rarityColor : c.border),
            width: (equipped || previewing) ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: c.isDark
                    ? c.surfaceSoft
                    : rarityColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: rarityColor.withOpacity(0.22),
                ),
              ),
              child: imgAsset != null
                  ? Image.asset(
                      imgAsset,
                      fit: BoxFit.contain,
                      cacheWidth: 160,
                      cacheHeight: 160,
                      errorBuilder: (_, __, ___) => Center(
                        child: Text(
                          item.badgeEmoji,
                          style: const TextStyle(fontSize: 28),
                        ),
                      ),
                    )
                  : Center(
                      child: Text(
                        item.badgeEmoji,
                        style: const TextStyle(fontSize: 28),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: rarityColor.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _rarityLabel(item.rarity),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: rarityColor,
                          ),
                        ),
                      ),
                      if (item.category == 'TITLE') ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: c.goldSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${item.badgeEmoji} $cleanTitle',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: c.isDark
                                    ? const Color(0xFFFCD34D)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    style:
                        TextStyle(fontSize: 12, color: c.textMuted, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: owned
                    ? (equipped ? c.success : mentor.accentColor)
                    : (affordable ? c.primaryAction : c.surfaceSoft),
                foregroundColor:
                    owned || affordable ? Colors.white : c.textSoft,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isBusy ? null : () => _buyOrEquip(item, wallet),
              child: Text(
                owned
                    ? (equipped ? 'Đang dùng' : 'Trang bị')
                    : '💎 ${item.priceGems}',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
