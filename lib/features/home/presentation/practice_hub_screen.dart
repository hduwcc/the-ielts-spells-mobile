import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/illustrated_surface.dart';
import '../../bilingual_stories/presentation/story_library_screen.dart';
import '../../dictionary/presentation/dictionary_screen.dart';
import '../../mini_games/presentation/game_hub_screen.dart';
import '../../mini_games/presentation/pvp_arena_screen.dart';
import '../../quick_speaking/presentation/quick_speaking_screen.dart';
import '../../vocab_srs/presentation/srs_deck_screen.dart';

class PracticeHubScreen extends StatelessWidget {
  const PracticeHubScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MagicalBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 2, 0, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Luyện tập',
                            style: TextStyle(
                              color: c.textPrimary,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Đa dạng hoạt động, học hiệu quả hơn',
                            style: TextStyle(
                              color: c.textMuted,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    const StudyArtIcon(StudyArt.flashcards, size: 80),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const PracticeTiles(asList: true),
            ],
          ),
        ),
      ),
    );
  }
}

/// The same six existing routes, shown as a compact home grid or a practice list.
class PracticeTiles extends StatelessWidget {
  const PracticeTiles({super.key, this.onReturn, this.asList = false});
  final VoidCallback? onReturn;
  final bool asList;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final primary = [
      (
        title: 'Quick Speaking',
        detail: 'Luyện nói với AI, nhận phản hồi và gợi ý cải thiện.',
        art: StudyArt.speaking,
        color: c.isDark ? c.speakingSoft : const Color(0xFFF3EAFF),
        ink: c.speakingAccent,
        deco: Icons.graphic_eq_rounded,
        bgImage: null as String?,
        page: const QuickSpeakingScreen()
      ),
      (
        title: 'Từ vựng & SRS',
        detail:
            'Học từ mới, ôn tập thông minh, nhớ lâu với Spaced Repetition.',
        art: StudyArt.flashcards,
        color: c.isDark ? c.accentSoft : const Color(0xFFFFE7F0),
        ink: c.primaryAction,
        deco: Icons.auto_awesome_rounded,
        bgImage: null as String?,
        page: const SrsDeckScreen()
      ),
      (
        title: 'Mini-games',
        detail: 'Học qua trò chơi, tăng phản xạ tiếng Anh.',
        art: StudyArt.games,
        color: c.isDark ? c.warningSoft : const Color(0xFFFFF1DC),
        ink: c.writingAccent,
        deco: Icons.bolt_rounded,
        bgImage: null as String?,
        page: const GameHubScreen()
      ),
      (
        title: 'Đấu trường 1v1',
        detail: 'Thử sức từ vựng, ngữ pháp cùng bạn bè.',
        art: StudyArt.pvp,
        color: c.isDark ? c.infoSoft : const Color(0xFFEBEFFF),
        ink: c.listeningAccent,
        deco: Icons.castle_rounded,
        bgImage: StudyArt.shopDuo as String?,
        page: const PvpArenaScreen()
      ),
    ];
    final secondary = [
      (
        title: 'Đọc truyện song ngữ',
        detail: 'Truyện hấp dẫn, nâng cao đọc hiểu và từ vựng.',
        art: StudyArt.practiceStories as String?,
        icon: Icons.auto_stories_rounded,
        color: c.isDark ? c.listeningSoft : const Color(0xFFF4ECFF),
        ink: c.speakingAccent,
        deco: Icons.menu_book_rounded,
        bgImage: null as String?,
        page: const StoryLibraryScreen()
      ),
      (
        title: 'Từ điển',
        detail: 'Tra từ, dịch câu, lưu sổ tay của bạn.',
        art: StudyArt.practiceDictionary as String?,
        icon: Icons.translate_rounded,
        color: c.isDark ? c.accentSoft : const Color(0xFFFFEBF1),
        ink: c.primaryAction,
        deco: Icons.translate_rounded,
        bgImage: null as String?,
        page: const DictionaryScreen()
      ),
    ];
    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page))
        .then((_) => onReturn?.call());

    Widget listRow(
      String title,
      String detail,
      Widget leading,
      Color tint,
      Color ink,
      IconData deco,
      String? bgImage,
      Widget page,
    ) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 11),
          child: MagicalCard(
            radius: 22,
            tint: tint,
            onTap: () => open(page),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Stack(
                children: [
                  if (bgImage != null)
                    Positioned(
                      right: -8,
                      top: 0,
                      bottom: 0,
                      width: 150,
                      child: IgnorePointer(
                        child: Opacity(
                          opacity: c.isDark ? 0.22 : 0.45,
                          child: ShaderMask(
                            shaderCallback: (rect) => const LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              colors: [Colors.transparent, Colors.white],
                            ).createShader(rect),
                            blendMode: BlendMode.dstIn,
                            child: Image.asset(
                              bgImage,
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                              excludeFromSemantics: true,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Positioned(
                      right: 18,
                      bottom: -10,
                      child: Icon(
                        deco,
                        size: 74,
                        color: ink.withValues(alpha: c.isDark ? 0.10 : 0.08),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color:
                                tint.withValues(alpha: c.isDark ? 0.45 : 0.55),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Center(child: leading),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                detail,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.chevron_right_rounded,
                            size: 22, color: c.accentStrong),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );

    if (asList) {
      Widget mainRow(int i) => listRow(
            primary[i].title,
            primary[i].detail,
            StudyArtIcon(primary[i].art, size: 52),
            primary[i].color,
            primary[i].ink,
            primary[i].deco,
            primary[i].bgImage,
            primary[i].page,
          );
      Widget extraRow(int i) => listRow(
            secondary[i].title,
            secondary[i].detail,
            secondary[i].art != null
                ? StudyArtIcon(secondary[i].art!, size: 52)
                : Icon(secondary[i].icon, size: 30, color: secondary[i].ink),
            secondary[i].color,
            secondary[i].ink,
            secondary[i].deco,
            secondary[i].bgImage,
            secondary[i].page,
          );
      return Column(children: [
        mainRow(1), // Từ vựng & SRS
        extraRow(0), // Đọc truyện song ngữ
        mainRow(0), // Quick Speaking
        mainRow(2), // Mini-games
        mainRow(3), // Đấu trường 1v1
        extraRow(1), // Từ điển
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 600
            ? 4
            : box.maxWidth < 328 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.3
                ? 1
                : 2;
        final width = (box.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final item in primary)
            SizedBox(
                width: width,
                child: Container(
                  constraints:
                      BoxConstraints(minHeight: columns == 1 ? 96 : 104),
                  decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      gradient: LinearGradient(colors: [
                        Color.lerp(item.color, c.surface, .2)!,
                        item.color
                      ]),
                      border: Border.all(
                          color: c.isDark ? c.border : Colors.white,
                          width: 1.5),
                      boxShadow: [
                        BoxShadow(
                            color: item.ink.withValues(alpha: .12),
                            blurRadius: 10,
                            offset: const Offset(0, 4))
                      ]),
                  child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => open(item.page),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 12),
                              child: Row(children: [
                                StudyArtIcon(item.art,
                                    size: columns == 1 ? 68 : 60),
                                const SizedBox(width: 7),
                                Expanded(
                                    child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(item.title,
                                          style: TextStyle(
                                              color: c.textPrimary,
                                              fontSize: 12.5,
                                              height: 1.2,
                                              fontWeight: FontWeight.w800)),
                                      const SizedBox(height: 4),
                                      Text(item.detail,
                                          style: TextStyle(
                                              color: c.textMuted,
                                              fontSize: 10.5,
                                              height: 1.3)),
                                    ])),
                              ])))),
                )),
        ]);
      }),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) {
        final stack = MediaQuery.textScalerOf(context).scale(1) > 1.3 ||
            box.maxWidth < 328;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final item in secondary)
            SizedBox(
                width: stack ? box.maxWidth : (box.maxWidth - 10) / 2,
                child: Container(
                    decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: c.border),
                        boxShadow: [
                          BoxShadow(
                              color: c.primaryAction.withValues(alpha: .05),
                              blurRadius: 8,
                              offset: const Offset(0, 3))
                        ]),
                    child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => open(item.page),
                            child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(children: [
                                  Icon(item.icon,
                                      color: c.primaryAction, size: 26),
                                  const SizedBox(width: 10),
                                  Expanded(
                                      child: Text(item.title,
                                          style: TextStyle(
                                              color: c.textPrimary,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700))),
                                ])))))),
        ]);
      }),
    ]);
  }
}
