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

  String? _badgeForSkin(String? skinId) {
    switch (skinId) {
      case 'SCHOLAR_HAT':
        return '🎓';
      case 'CROWN_85':
        return '👑';
      case 'FLAME_CAPE':
        return '✨';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final assetPath = MascotAssets.pathFor(widget.kind, widget.pose);
    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        final activeSkin = widget.equippedSkinOverride ?? wallet.equippedSkin;
        final badge = _badgeForSkin(activeSkin);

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

        if (activeSkin == 'FLAME_CAPE' && widget.size >= 48) {
          img = Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: widget.kind.accentColor.withOpacity(0.28),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: img,
          );
        }

        if (badge != null && widget.size >= 44) {
          img = Stack(
            clipBehavior: Clip.none,
            children: [
              img,
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: widget.kind.accentColor.withOpacity(0.4)),
                    boxShadow: const [
                      BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 1)),
                    ],
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(fontSize: (widget.size * 0.2).clamp(10, 18)),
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
