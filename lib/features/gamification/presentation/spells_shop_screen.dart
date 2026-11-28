import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isCurrentlyEquipped ? 'Đã tháo ${item.name}' : 'Đã trang bị ${item.name}! ✨'),
            backgroundColor: AppColors.primary,
          ),
        );
      }
    } else {
      final err = await EconomyService.instance.buyItem(item);
      if (mounted) {
        if (err != null) {
          AudioService.playError();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err), backgroundColor: AppColors.error),
          );
        } else {
          AudioService.playLevelUp();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Đã mua thành công ${item.name}! 🎉'),
              backgroundColor: const Color(0xFF059669),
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

            return Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(
                title: const Text('Cửa Hàng Kim Cương'),
                actions: [
                  Container(
                    margin: const EdgeInsets.only(right: 14, top: 10, bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF3B82F6).withOpacity(0.4)),
                    ),
                    child: Row(
                      children: [
                        const Text('💎', style: TextStyle(fontSize: 14)),
                        const SizedBox(width: 4),
                        Text(
                          '${wallet.gems}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF1D4ED8),
                            fontSize: 14,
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
                      color: profile.mascotKind.subtleBg,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: mentor.accentColor.withOpacity(0.3)),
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
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15.5,
                                  color: mentor.accentColor,
                                ),
                              ),
                              if (wallet.equippedTitle != null && wallet.equippedTitle!.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.shade100,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '🏅 ${wallet.equippedTitle}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _miniBadge('🛡️ Khiên: ${wallet.freezeShields}/${wallet.maxFreezeShields}'),
                                  _miniBadge('🔍 Gợi ý PvP: ${wallet.arenaHints}'),
                                  if (wallet.doubleGemActive) _miniBadge('⚡ x2 Kim cương đang bật'),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  const Text(
                    '⚡ Vật phẩm Hỗ trợ Học & Thi đấu',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  ...utilities.map((item) => _buildItemTile(item, wallet, mentor)),
                  const SizedBox(height: 18),

                  const Text(
                    '✨ Phụ kiện & Danh hiệu Linh vật',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Chạm vào thẻ để xem thử trên linh vật bên trên.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 10),
                  ...cosmetics.map((item) => _buildItemTile(item, wallet, mentor)),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _miniBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _buildItemTile(ShopItem item, EconomyWallet wallet, ActiveCompanion mentor) {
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
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: equipped ? mentor.accentColor : AppColors.borderCard,
            width: equipped ? 1.8 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: mentor.mascotKind.subtleBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(child: Text(item.badgeEmoji, style: const TextStyle(fontSize: 24))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.description,
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: owned
                    ? (equipped ? const Color(0xFF059669) : mentor.accentColor)
                    : (affordable ? const Color(0xFF2563EB) : Colors.grey.shade300),
                foregroundColor: Colors.white,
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
}
