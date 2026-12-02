import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../services/pvp_rank_service.dart';

class RankAvatarFrame extends StatelessWidget {
  final PvpRankTier tier;
  final double size;
  final String? avatarId;
  final String? avatarUrl;
  final String? initialLetter;
  final bool showBadge;
  final VoidCallback? onTap;

  const RankAvatarFrame({
    super.key,
    required this.tier,
    this.size = 56,
    this.avatarId,
    this.avatarUrl,
    this.initialLetter,
    this.showBadge = true,
    this.onTap,
  });

  // Built-in IELTS Spells Mascots
  static const Map<String, Map<String, dynamic>> mascots = {
    'owl': {'name': 'Cú Tri Thức', 'emoji': '🦉', 'color': Color(0xFF6366F1)},
    'phoenix': {'name': 'Phượng Hoàng Lửa', 'emoji': '🦅', 'color': Color(0xFFEA580C)},
    'mage': {'name': 'Pháp Sư Ngữ Pháp', 'emoji': '🧙‍♂️', 'color': Color(0xFF8B5CF6)},
    'dragon': {'name': 'Rồng Ma Thuật', 'emoji': '🐉', 'color': Color(0xFF059669)},
    'wolf': {'name': 'Sói Tốc Độ', 'emoji': '🐺', 'color': Color(0xFF0284C7)},
    'lion': {'name': 'Sư Tử Hoàng Gia', 'emoji': '🦁', 'color': Color(0xFFD97706)},
    'scholar': {'name': 'Học Giả Oxford', 'emoji': '🎓', 'color': Color(0xFF475569)},
    'spark': {'name': 'Tia Chớp Phản Xạ', 'emoji': '⚡', 'color': Color(0xFFF59E0B)},
  };

  @override
  Widget build(BuildContext context) {
    Widget avatarContent;

    if (avatarId != null && mascots.containsKey(avatarId)) {
      final mascot = mascots[avatarId]!;
      avatarContent = Container(
        color: (mascot['color'] as Color).withOpacity(0.2),
        alignment: Alignment.center,
        child: Text(
          mascot['emoji'] as String,
          style: TextStyle(fontSize: size * 0.52),
        ),
      );
    } else if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      avatarContent = Image.asset(
        avatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _buildFallbackInitial(context),
      );
    } else {
      avatarContent = _buildFallbackInitial(context);
    }

    final frameDecor = _getFrameDecoration(tier);
    final c = AppColors.of(context);

    final widgetTree = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // Outer Glowing Aura for high tiers
        if (tier == PvpRankTier.diamond || tier == PvpRankTier.master || tier == PvpRankTier.platinum)
          Container(
            width: size + frameDecor.borderWidth * 2 + 8,
            height: size + frameDecor.borderWidth * 2 + 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: frameDecor.auraColor.withOpacity(0.45),
                  blurRadius: 14,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),

        // Main Metallic Frame Container
        Container(
          width: size + frameDecor.borderWidth * 2,
          height: size + frameDecor.borderWidth * 2,
          padding: EdgeInsets.all(frameDecor.borderWidth),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: frameDecor.gradient,
            boxShadow: [
              BoxShadow(
                color: frameDecor.shadowColor.withOpacity(0.5),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: frameDecor.innerBorderColor,
                width: 1.2,
              ),
            ),
            child: ClipOval(child: avatarContent),
          ),
        ),

        // Tier Badge Pill (bottom right)
        if (showBadge)
          Positioned(
            bottom: -2,
            right: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: c.isDark ? c.surfaceRaised : c.surface,
                shape: BoxShape.circle,
                border: Border.all(color: tier.color, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: tier.color.withOpacity(0.35),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Text(
                tier.badge,
                style: TextStyle(fontSize: (size * 0.22).clamp(10.0, 15.0)),
              ),
            ),
          ),
      ],
    );

    if (onTap != null) {
      return GestureDetector(
        onTap: onTap,
        child: widgetTree,
      );
    }
    return widgetTree;
  }

  Widget _buildFallbackInitial(BuildContext context) {
    final c = AppColors.of(context);
    final letter = (initialLetter?.isNotEmpty == true)
        ? initialLetter![0].toUpperCase()
        : 'S';
    return Container(
      color: c.accentStrong,
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.45,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  _FrameStyle _getFrameDecoration(PvpRankTier tier) {
    switch (tier) {
      case PvpRankTier.bronze:
        return _FrameStyle(
          borderWidth: 2.5,
          gradient: const LinearGradient(
            colors: [Color(0xFFD97706), Color(0xFF92400E), Color(0xFF78350F)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          innerBorderColor: const Color(0xFFFDE68A),
          shadowColor: const Color(0xFF78350F),
          auraColor: Colors.transparent,
        );
      case PvpRankTier.silver:
        return _FrameStyle(
          borderWidth: 3.0,
          gradient: const LinearGradient(
            colors: [Color(0xFFE2E8F0), Color(0xFF94A3B8), Color(0xFF64748B)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          innerBorderColor: Colors.white,
          shadowColor: const Color(0xFF94A3B8),
          auraColor: Colors.transparent,
        );
      case PvpRankTier.gold:
        return _FrameStyle(
          borderWidth: 3.5,
          gradient: const LinearGradient(
            colors: [Color(0xFFFDE047), Color(0xFFF59E0B), Color(0xFFB45309)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          innerBorderColor: const Color(0xFFFEF9C3),
          shadowColor: const Color(0xFFF59E0B),
          auraColor: const Color(0xFFF59E0B),
        );
      case PvpRankTier.platinum:
        return _FrameStyle(
          borderWidth: 3.5,
          gradient: const LinearGradient(
            colors: [Color(0xFFA5F3FC), Color(0xFF06B6D4), Color(0xFF0E7490)],
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
          ),
          innerBorderColor: const Color(0xFFE0F2FE),
          shadowColor: const Color(0xFF06B6D4),
          auraColor: const Color(0xFF06B6D4),
        );
      case PvpRankTier.diamond:
        return _FrameStyle(
          borderWidth: 4.0,
          gradient: const LinearGradient(
            colors: [Color(0xFFF5D0FE), Color(0xFFA855F7), Color(0xFF6B21A8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          innerBorderColor: const Color(0xFFF3E8FF),
          shadowColor: const Color(0xFFA855F7),
          auraColor: const Color(0xFFA855F7),
        );
      case PvpRankTier.master:
        return _FrameStyle(
          borderWidth: 4.5,
          gradient: const LinearGradient(
            colors: [Color(0xFFFDE047), Color(0xFFEC4899), Color(0xFFEF4444), Color(0xFF831843)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          innerBorderColor: const Color(0xFFFFF1F2),
          shadowColor: const Color(0xFFEC4899),
          auraColor: const Color(0xFFEC4899),
        );
    }
  }
}

class _FrameStyle {
  final double borderWidth;
  final Gradient gradient;
  final Color innerBorderColor;
  final Color shadowColor;
  final Color auraColor;

  _FrameStyle({
    required this.borderWidth,
    required this.gradient,
    required this.innerBorderColor,
    required this.shadowColor,
    required this.auraColor,
  });
}
