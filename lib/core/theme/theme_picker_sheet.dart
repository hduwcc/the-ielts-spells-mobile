import 'package:flutter/material.dart';
import '../services/haptic_service.dart';
import 'app_colors.dart';
import 'theme_service.dart';

/// Shared 3-mode Theme selector (Light / Dark / System) inspired by the Web workspace dropdown.
class ThemePickerSheet {
  static Future<void> show(BuildContext context) async {
    HapticService.selection();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final c = AppColors.of(ctx);
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: ThemeService.instance.themeModeNotifier,
          builder: (context, currentMode, _) {
            return Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: c.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Chủ đề giao diện',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Đồng bộ bảng màu Rose & Charcoal dịu mắt giống bản Web.',
                      style: TextStyle(fontSize: 12.5, color: c.textMuted),
                    ),
                    const SizedBox(height: 14),
                    _optionTile(
                      ctx: ctx,
                      c: c,
                      mode: ThemeMode.light,
                      selected: currentMode == ThemeMode.light,
                      icon: Icons.light_mode_rounded,
                      title: 'Giao diện Sáng',
                      subtitle: 'Nền kem ấm #F8F6F7 • Thẻ trắng tinh gọn ban ngày',
                    ),
                    const SizedBox(height: 8),
                    _optionTile(
                      ctx: ctx,
                      c: c,
                      mode: ThemeMode.dark,
                      selected: currentMode == ThemeMode.dark,
                      icon: Icons.dark_mode_rounded,
                      title: 'Giao diện Tối',
                      subtitle: 'Nền than dịu #171418 • Bảo vệ mắt khi học buổi tối',
                    ),
                    const SizedBox(height: 8),
                    _optionTile(
                      ctx: ctx,
                      c: c,
                      mode: ThemeMode.system,
                      selected: currentMode == ThemeMode.system,
                      icon: Icons.brightness_auto_rounded,
                      title: 'Theo hệ thống',
                      subtitle: 'Tự động đổi Sáng / Tối theo thiết bị của bạn',
                    ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  static Widget _optionTile({
    required BuildContext ctx,
    required AppSemanticColors c,
    required ThemeMode mode,
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Material(
      color: selected ? c.accentSoft : c.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? c.primaryAction : c.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticService.selection();
          ThemeService.instance.setThemeMode(mode);
          Navigator.pop(ctx);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected ? c.primaryAction : c.surfaceSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  icon,
                  color: selected ? Colors.white : c.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                color: selected ? c.primaryAction : c.textSoft,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
