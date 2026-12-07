import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class StudyArt {
  static const speaking = 'assets/illustrations/speaking.png';
  static const flashcards = 'assets/illustrations/flashcards.png';
  static const games = 'assets/illustrations/games.png';
  static const pvp = 'assets/illustrations/pvp.png';
  static const shopDuo = 'assets/illustrations/shop-duo.png';
  static const library = 'assets/illustrations/shop-stage.png';
}

class StudyArtIcon extends StatelessWidget {
  const StudyArtIcon(this.asset, {super.key, this.size = 64});
  final String asset;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
          .round()
          .clamp(64, 384));
}

/// Illustrated surfaces keep real controls and text separate from the artwork.
class IllustratedSurface extends StatelessWidget {
  const IllustratedSurface(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(16),
      this.colors,
      this.background,
      this.radius = 24,
      this.sparkles = true,
      this.reverseShade = false});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final List<Color>? colors;
  final String? background;
  final double radius;
  final bool sparkles;
  final bool reverseShade;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: [
            BoxShadow(
                color: c.isDark
                    ? Colors.black26
                    : const Color(0xFFB6607E).withValues(alpha: .13),
                blurRadius: 18,
                offset: const Offset(0, 5))
          ],
          border: Border.all(
              color: c.isDark ? c.border : const Color(0xFFFFFDF9),
              width: 1.5)),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - 1),
          child: Stack(children: [
            Positioned.fill(
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: colors ??
                                (c.isDark
                                    ? [c.surfaceRaised, c.heroEnd]
                                    : const [
                                        Color(0xFFFFE9EF),
                                        Color(0xFFF5BFD3)
                                      ]))))),
            if (background != null)
              Positioned.fill(
                  child: Image.asset(background!,
                      fit: BoxFit.cover,
                      cacheWidth: (MediaQuery.sizeOf(context).width *
                              MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(384, 1200),
                      excludeFromSemantics: true)),
            if (background != null)
              Positioned.fill(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: reverseShade
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              end: reverseShade
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              colors: c.isDark
                                  ? [
                                      c.canvas.withValues(alpha: .85),
                                      c.canvas.withValues(alpha: .2)
                                    ]
                                  : [
                                      const Color(0xFFFFF4F4)
                                          .withValues(alpha: .8),
                                      const Color(0xFFFFF4F4)
                                          .withValues(alpha: .06)
                                    ])))),
            if (sparkles) ...[
              Positioned(
                  top: 12,
                  right: 18,
                  child: Icon(Icons.auto_awesome_rounded,
                      size: 26,
                      color: const Color(0xFFFFDB84).withValues(alpha: .8))),
              Positioned(
                  bottom: 18,
                  left: 12,
                  child: Icon(Icons.auto_awesome_rounded,
                      size: 15,
                      color: (c.isDark ? c.gold : const Color(0xFFFFFCF2))
                          .withValues(alpha: .8))),
            ],
            Padding(padding: padding, child: child),
          ])),
    );
  }
}
