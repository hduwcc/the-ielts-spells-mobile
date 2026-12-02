import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../gamification/services/economy_service.dart';
import '../models/streak_model.dart';

class FreezeShieldDialog extends StatefulWidget {
  final StreakModel streak;

  const FreezeShieldDialog({
    super.key,
    required this.streak,
  });

  @override
  State<FreezeShieldDialog> createState() => _FreezeShieldDialogState();
}

class _FreezeShieldDialogState extends State<FreezeShieldDialog> {
  bool _buying = false;

  Future<void> _buyShield(EconomyWallet wallet) async {
    if (_buying) return;
    setState(() => _buying = true);
    final shieldItem = wallet.catalog.firstWhere(
      (i) => i.id == 'FREEZE_SHIELD',
      orElse: () => EconomyWallet.defaultCatalog.first,
    );
    final err = await EconomyService.instance.buyItem(shieldItem);
    if (!mounted) return;
    setState(() => _buying = false);
    if (err != null) {
      AudioService.playError();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: AppColors.error),
      );
      return;
    }
    AudioService.playLevelUp();
    HapticService.heavy();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        const int costGems = 50;
        final int shields = wallet.freezeShields;
        final int maxShields = wallet.maxFreezeShields;
        final bool canAfford = wallet.gems >= costGems;
        final bool isMaxShields = shields >= maxShields;

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          backgroundColor: c.surface,
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: c.info.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.shield_rounded,
                    color: c.info,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Khiên Đóng Băng',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Khiên Đóng Băng sẽ TỰ ĐỘNG tiêu 1 khiên cho mỗi ngày bạn lỡ nghỉ học để giữ nguyên ngọn lửa Streak (tối đa 3 khiên). Nếu số ngày nghỉ vượt quá số khiên đang có, chuỗi ngày sẽ quay về 0.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.canvas,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.borderCard),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Số khiên hiện có:',
                              style: TextStyle(color: c.textMuted, fontSize: 13)),
                          Text(
                            '$shields / $maxShields',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: c.info,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Kim cương của bạn:',
                              style: TextStyle(color: c.textMuted, fontSize: 13)),
                          Text(
                            '💎 ${wallet.gems}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: c.info,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (canAfford && !isMaxShields) ? c.info : c.borderSoft,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: (canAfford && !isMaxShields && !_buying) ? () => _buyShield(wallet) : null,
                    icon: const Icon(Icons.shield_rounded, size: 18),
                    label: Text(
                      isMaxShields
                          ? 'Đã đạt tối đa 3/3 khiên'
                          : (canAfford ? 'Đổi 1 Khiên (💎 $costGems)' : 'Thiếu Kim cương (cần 💎 $costGems)'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Đóng'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
