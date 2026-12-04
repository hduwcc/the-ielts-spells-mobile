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

    final isOwned = !item.consumable && wallet.ownedItems.contains(item.id);
    if (isOwned) {
      final isCurrentlyEquipped = wallet.equippedSkin == item.id ||
          wallet.equippedTitle == item.name.replaceFirst('Danh hiệu: ', '');
      await EconomyService.instance.equipItem(isCurrentlyEquipped ? 'NONE' : item.id);
      if (mounted) {
        final c = AppColors.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isCurrentlyEquipped ? 'Đã tháo ${item.name}' : 'Đã trang bị ${item.name}'),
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

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            final utilities = wallet.catalog.where((e) => e.category == 'UTILITY').toList();
            final cosmetics = wallet.catalog.where((e) => e.category != 'UTILITY').toList();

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
                              'Tự động kích hoạt khi bạn mở app hoặc học lại sau ngày lỡ nghỉ: cứ 1 ngày nghỉ sẽ tự trừ 1 khiên để bảo toàn chuỗi Streak (dự trữ tối đa 3 khiên). Nếu nghỉ nhiều ngày hơn số khiên hiện có, chuỗi sẽ bị đứt về 0.',
                        ),
                        ModeHelpSection(
                          emoji: '🔍',
                          title: 'Gói 3 Gợi Ý 50/50 (30 💎)',
                          body:
                              'Bấm nút "🔍 50/50" ngay trong Đấu Trường PvP 1v1 (tối đa 2 lượt/trận để đảm bảo công bằng), Speed Vocab hoặc Grammar Detective để loại bỏ 2 đáp án sai trên câu hỏi hiện tại.',
                        ),
                        ModeHelpSection(
                          emoji: '⚡',
                          title: 'Tinh Thể x2 Kim Cương (40 💎)',
                          body:
                              'Hiệu lực ngay 15 phút (mua thêm sẽ cộng dồn thời gian): nhân đôi toàn bộ Kim cương nhận từ Lộ trình ngày, Rương và Đấu trường PvP.',
                        ),
                        ModeHelpSection(
                          emoji: '🎓',
                          title: 'Phụ kiện & Danh hiệu',
                          body:
                              'Mua 1 lần sở hữu vĩnh viễn. Chạm vào thẻ phụ kiện để xem thử trên linh vật, bấm Trang bị / Đang dùng để bật hoặc tháo bất kỳ lúc nào.',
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
                            color: c.isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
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
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: mentor.accentColor.withOpacity(0.35)),
                    ),
                    child: Row(
                      children: [
                        SpellieMascotWidget(
                          kind: profile.mascotKind,
                          pose: MascotPose.celebration,
                          size: 92,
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
                              if (wallet.equippedTitle != null && wallet.equippedTitle!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: c.goldSoft,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${wallet.equippedTitle}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: c.gold,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _miniBadge(c, '🛡️ Khiên: ${wallet.freezeShields}/${wallet.maxFreezeShields}'),
                                  _miniBadge(c, '🔍 Gợi ý 50/50: ${wallet.arenaHints}'),
                                  if (wallet.doubleGemActive)
                                    _miniBadge(c, '⚡ x2 Kim cương (còn ~${wallet.doubleGemRemainingMinutes}p)'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text(
                    'Vật phẩm Hỗ trợ Học & Thi đấu',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  const SizedBox(height: 10),
                  ...utilities.map((item) => _buildItemTile(c, item, wallet, mentor)),
                  const SizedBox(height: 18),

                  Text(
                    'Phụ kiện & Danh hiệu Linh vật',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Chạm vào thẻ để xem thử trên linh vật bên trên.',
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                  const SizedBox(height: 10),
                  ...cosmetics.map((item) => _buildItemTile(c, item, wallet, mentor)),
                ],
              ),
            );
          },
        );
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
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textPrimary),
      ),
    );
  }

  Widget _buildItemTile(AppSemanticColors c, ShopItem item, EconomyWallet wallet, ActiveCompanion mentor) {
    final owned = !item.consumable && wallet.ownedItems.contains(item.id);
    final equipped = wallet.equippedSkin == item.id ||
        wallet.equippedTitle == item.name.replaceFirst('Danh hiệu: ', '');
    final affordable = wallet.gems >= item.priceGems;

    return GestureDetector(
      onTap: item.category == 'SKIN'
          ? () => setState(() => _previewSkin = item.id)
          : null,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: equipped ? mentor.accentColor : c.border,
            width: equipped ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: c.isDark ? c.surfaceSoft : mentor.mascotKind.subtleBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Icon(
                  _iconForShopItem(item),
                  size: 24,
                  color: equipped ? mentor.accentColor : c.accentStrong,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: c.textPrimary),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.3),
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
                foregroundColor: owned || affordable ? Colors.white : c.textSoft,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isBusy ? null : () => _buyOrEquip(item, wallet),
              child: Text(
                owned ? (equipped ? 'Đang dùng' : 'Trang bị') : '💎 ${item.priceGems}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForShopItem(ShopItem item) {
    if (item.id == 'FREEZE_SHIELD') return Icons.shield_rounded;
    if (item.id == 'ARENA_HINT_PACK') return Icons.lightbulb_rounded;
    switch (item.category) {
      case 'SKIN':
        return Icons.checkroom_rounded;
      case 'TITLE':
        return Icons.workspace_premium_rounded;
      case 'CONSUMABLE':
      default:
        return Icons.auto_awesome_rounded;
    }
  }
}
