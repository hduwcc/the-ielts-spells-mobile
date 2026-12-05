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
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SpellieMascotWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final animate =
        widget.animateFloat && !MediaQuery.disableAnimationsOf(context);
    if (animate && !_floatController.isAnimating) {
      _floatController.repeat(reverse: true);
    } else if (!animate && _floatController.isAnimating) {
      _floatController.stop();
    }
  }

  @override
  void dispose() {
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<EconomyWallet>(
      valueListenable: EconomyService.instance.walletNotifier,
      builder: (context, wallet, _) {
        final outfit = widget.equippedSkinOverride ?? wallet.equippedSkin;
        final path =
            MascotAssets.pathFor(widget.kind, widget.pose, outfitId: outfit);
        Widget img = AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          child: Image.asset(path,
              key: ValueKey(path),
              width: widget.size,
              height: widget.size,
              fit: BoxFit.contain,
              cacheWidth: (widget.size * MediaQuery.devicePixelRatioOf(context))
                  .round()
                  .clamp(32, 512),
              excludeFromSemantics: true),
        );
        if (!widget.animateFloat || MediaQuery.disableAnimationsOf(context)) {
          return img;
        }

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
