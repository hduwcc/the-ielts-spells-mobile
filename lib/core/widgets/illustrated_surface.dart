import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class StudyArt {
  static const speaking = 'assets/illustrations/speaking.png';
  static const flashcards = 'assets/illustrations/flashcards.png';
  static const games = 'assets/illustrations/games.png';
  static const pvp = 'assets/illustrations/pvp.png';
  static const shopDuo = 'assets/illustrations/shop-duo.png';
  static const library = 'assets/illustrations/shop-stage.png';
  static const heroBook = 'assets/images/hero-book-design.png';

  // Home daily missions & quick utilities (3D icon pack)
  static const missionSrs = 'assets/illustrations/mission_srs.png';
  static const missionStory = 'assets/illustrations/mission_story.png';
  static const missionSpeak = 'assets/illustrations/mission_speak.png';
  static const missionQuest = 'assets/illustrations/mission_quest.png';
  static const utilShop = 'assets/illustrations/util_shop.png';
  static const utilFriends = 'assets/illustrations/util_friends.png';
  static const utilLeaderboard = 'assets/illustrations/util_leaderboard.png';
  static const utilTarget = 'assets/illustrations/util_target.png';

  // Practice hub secondary activities
  static const practiceStories = 'assets/illustrations/practice_stories.png';
  static const practiceDictionary = 'assets/illustrations/practice_dictionary.png';

  // Dedicated hero / stage illustrations matching reference screens
  static const heroDailyBanner = 'assets/illustrations/hero_daily_spellie.png';
  static const heroMentorBg = 'assets/illustrations/hero_mentor_bg.png';
  static const heroMentorMascot = 'assets/illustrations/hero_mentor_mascot.png';
  static const mountainCastle = 'assets/illustrations/hero_mountain_castle.png';
  static const flashcardBookBase = 'assets/illustrations/flashcard_book_base.png';
  static const streakHeroCard = 'assets/illustrations/streak_hero_card.png';
  static const achievementHeroCard =
      'assets/illustrations/achievement_hero_card.png';
  static const achievementHeroBg =
      'assets/illustrations/achievement_hero_bg.png';
  static const achievementTrophy =
      'assets/illustrations/achievement_trophy.png';
  static const lbGift = 'assets/illustrations/lb_gift.png';
}

/// Full-screen dreamy pastel/twilight sky backdrop with soft glows, misty clouds & sparkles.
class MagicalBackdrop extends StatelessWidget {
  const MagicalBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final isDark = c.isDark;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [
                        Color(0xFF191024),
                        Color(0xFF241533),
                        Color(0xFF1A1125),
                        Color(0xFF140D1C),
                      ]
                    : const [
                        Color(0xFFFFF8FB),
                        Color(0xFFFCEAF4),
                        Color(0xFFF8E1F0),
                        Color(0xFFFFF5F9),
                      ],
                stops: const [0.0, 0.35, 0.72, 1.0],
              ),
            ),
          ),
        ),
        Positioned(
          top: -90,
          right: -60,
          child: Container(
            width: 260,
            height: 260,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  (isDark
                          ? const Color(0xFF9C4278)
                          : const Color(0xFFF7B9D4))
                      .withValues(alpha: isDark ? 0.24 : 0.42),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          top: 220,
          left: -90,
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  (isDark
                          ? const Color(0xFF6B4CA8)
                          : const Color(0xFFE7D3FA))
                      .withValues(alpha: isDark ? 0.22 : 0.45),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 40,
          right: -70,
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  (isDark
                          ? const Color(0xFFAE466E)
                          : const Color(0xFFFFD8E7))
                      .withValues(alpha: isDark ? 0.18 : 0.5),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _MagicalSparklePainter(isDark: isDark),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _MagicalSparklePainter extends CustomPainter {
  const _MagicalSparklePainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final starColor = isDark
        ? const Color(0xFFFFD98E).withValues(alpha: 0.22)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.78);
    final softGold = isDark
        ? const Color(0xFFE8A5C8).withValues(alpha: 0.16)
        : const Color(0xFFFFD480).withValues(alpha: 0.42);
    final cloudColor = isDark
        ? const Color(0xFF3E2656).withValues(alpha: 0.22)
        : const Color(0xFFFFFFFF).withValues(alpha: 0.48);

    // Soft rolling misty clouds at bottom & upper horizon
    final cloudPaint = Paint()..color = cloudColor;
    canvas.drawCircle(Offset(size.width * 0.12, size.height * 0.94), 90, cloudPaint);
    canvas.drawCircle(Offset(size.width * 0.48, size.height * 0.98), 115, cloudPaint);
    canvas.drawCircle(Offset(size.width * 0.88, size.height * 0.92), 95, cloudPaint);

    final starPaint = Paint()..color = starColor;
    final goldPaint = Paint()..color = softGold;

    void drawFourPointStar(Offset center, double r, Paint p) {
      final path = Path()
        ..moveTo(center.dx, center.dy - r)
        ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
        ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
        ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
        ..close();
      canvas.drawPath(path, p);
    }

    drawFourPointStar(Offset(size.width * 0.14, size.height * 0.13), 7, goldPaint);
    drawFourPointStar(Offset(size.width * 0.84, size.height * 0.18), 9, starPaint);
    drawFourPointStar(Offset(size.width * 0.72, size.height * 0.34), 5, goldPaint);
    drawFourPointStar(Offset(size.width * 0.22, size.height * 0.48), 6, starPaint);
    drawFourPointStar(Offset(size.width * 0.88, size.height * 0.62), 8, goldPaint);
    drawFourPointStar(Offset(size.width * 0.12, size.height * 0.76), 7, starPaint);
    drawFourPointStar(Offset(size.width * 0.62, size.height * 0.84), 6, goldPaint);
  }

  @override
  bool shouldRepaint(covariant _MagicalSparklePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Frosted luminous card sitting harmoniously over [MagicalBackdrop].
class MagicalCard extends StatelessWidget {
  const MagicalCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 20,
    this.tint,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? tint;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final baseSurface = c.isDark
        ? c.surface.withValues(alpha: 0.86)
        : Colors.white.withValues(alpha: 0.90);
    final endColor = tint != null
        ? Color.lerp(baseSurface, tint, c.isDark ? 0.35 : 0.55)!
        : (c.isDark
            ? c.surfaceRaised.withValues(alpha: 0.82)
            : const Color(0xFFFFF8FB).withValues(alpha: 0.92));

    final content = padding == EdgeInsets.zero
        ? child
        : Padding(padding: padding, child: child);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [baseSurface, endColor],
        ),
        border: Border.all(
          color: borderColor ??
              (c.isDark
                  ? c.border
                  : const Color(0xFFF3D5E4).withValues(alpha: 0.72)),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: c.isDark
                ? Colors.black.withValues(alpha: 0.32)
                : const Color(0xFFD67AA5).withValues(alpha: 0.10),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: onTap != null
            ? InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: content,
              )
            : content,
      ),
    );
  }
}

class StudyArtIcon extends StatelessWidget {
  const StudyArtIcon(this.asset, {super.key, this.size = 64});
  final String asset;
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
        asset,
        width: size,
        height: size,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(64, 384),
      );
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
