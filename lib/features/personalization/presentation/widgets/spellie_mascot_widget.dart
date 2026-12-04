import 'package:flutter/material.dart';
import '../../../gamification/services/economy_service.dart';
import '../../models/mascot_models.dart';

class SpellieMascotWidget extends StatefulWidget {
  final MascotKind kind;
  final MascotPose pose;
  final double size;
  final bool animateFloat;
  final String? equippedSkinOverride;

  const SpellieMascotWidget({
    super.key,
    required this.kind,
    this.pose = MascotPose.idle,
    this.size = 96,
    this.animateFloat = true,
    this.equippedSkinOverride,
  });

  @override
  State<SpellieMascotWidget> createState() => _SpellieMascotWidgetState();
}

class _SpellieMascotWidgetState extends State<SpellieMascotWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatController;
  late final Animation<double> _floatOffset;

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
    _floatOffset = Tween<double>(begin: -3.0, end: 3.0).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    if (widget.animateFloat) {
      _floatController.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant SpellieMascotWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animateFloat && !_floatController.isAnimating) {
      _floatController.repeat(reverse: true);
    } else if (!widget.animateFloat && _floatController.isAnimating) {
      _floatController.stop();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  String? _badgeAssetForSkin(String? skinId) =>
      ShopItem.defaultImageAssetFor(skinId ?? '');

  Color? _auraColorForSkin(String? skinId) {
    switch (skinId) {
      case 'SCHOLAR_HAT':
        return const Color(0xFF0D9488);
      case 'FLAME_CAPE':
        return const Color(0xFF4F46E5);
      case 'CYBER_VISOR':
        return const Color(0xFF0284C7);
      case 'CROWN_85':
        return const Color(0xFFD97706);
      case 'WING_AURA':
        return const Color(0xFF9333EA);
      case 'ARCHMAGE_ROBE':
        return const Color(0xFFBE185D);
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Future hook: when full dressed-up sprites are added for Spellie/Ignis, swap assetPath here per equipped skin.
    final assetPath = MascotAssets.pathFor(widget.kind, widget.pose);
    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        final activeSkin = widget.equippedSkinOverride ?? wallet.equippedSkin;
        final badgeAsset = _badgeAssetForSkin(activeSkin);
        final auraColor = _auraColorForSkin(activeSkin);

        Widget img = AnimatedSwitcher(
          duration: const Duration(milliseconds: 240),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: Image.asset(
            assetPath,
            key: ValueKey<String>(assetPath),
            width: widget.size,
            height: widget.size,
            cacheWidth: (widget.size * 2).round().clamp(48, 512),
            cacheHeight: (widget.size * 2).round().clamp(48, 512),
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => SizedBox(
              width: widget.size,
              height: widget.size,
              child: Icon(
                widget.kind == MascotKind.dragon
                    ? Icons.local_fire_department_rounded
                    : Icons.auto_stories_rounded,
                size: widget.size * 0.55,
                color: widget.kind.accentColor,
              ),
            ),
          ),
        );

        if (auraColor != null && widget.size >= 40) {
          img = Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  auraColor.withOpacity(0.18),
                  auraColor.withOpacity(0.03),
                  Colors.transparent,
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: auraColor.withOpacity(0.28),
                  blurRadius: widget.size * 0.18,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: img,
          );
        }

        if (badgeAsset != null && widget.size >= 40) {
          final emblemSize = (widget.size * 0.34).clamp(16.0, 38.0);
          img = Stack(
            clipBehavior: Clip.none,
            children: [
              img,
              Positioned(
                top: -3,
                right: -3,
                child: Container(
                  width: emblemSize,
                  height: emblemSize,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: (auraColor ?? widget.kind.accentColor)
                          .withOpacity(0.55),
                      width: 1.4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 5,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Image.asset(
                    badgeAsset,
                    fit: BoxFit.contain,
                    cacheWidth: 96,
                    cacheHeight: 96,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          );
        }

        if (!widget.animateFloat) return img;

        return AnimatedBuilder(
          animation: _floatOffset,
          builder: (_, child) => Transform.translate(
            offset: Offset(0, _floatOffset.value),
            child: child,
          ),
          child: img,
        );
      },
    );
  }
}
