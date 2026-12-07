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
    return Scaffold(
        appBar: AppBar(title: const Text('Luyện tập')),
        body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
            children: [
              IllustratedSurface(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Chọn cách học hôm nay',
                              style: TextStyle(
                                  color: c.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 5),
                          Text(
                              'Học từ, đọc truyện, luyện nói và thử sức cùng bạn bè.',
                              style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 11,
                                  height: 1.4)),
                        ])),
                    const StudyArtIcon(StudyArt.flashcards, size: 70),
                  ])),
              const SizedBox(height: 16),
              const PracticeTiles(asList: true),
            ]));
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
        detail: 'Luyện nói và nhận phản hồi AI',
        art: StudyArt.speaking,
        color: c.isDark ? c.speakingSoft : const Color(0xFFE5D5F6),
        ink: c.speakingAccent,
        page: const QuickSpeakingScreen()
      ),
      (
        title: 'Từ vựng & SRS',
        detail: 'Học từ và ôn tập thông minh',
        art: StudyArt.flashcards,
        color: c.isDark ? c.accentSoft : const Color(0xFFF8D9E5),
        ink: c.primaryAction,
        page: const SrsDeckScreen()
      ),
      (
        title: 'Mini-games',
        detail: 'Từ vựng, cụm từ và ngữ pháp',
        art: StudyArt.games,
        color: c.isDark ? c.warningSoft : const Color(0xFFFFEBC7),
        ink: c.writingAccent,
        page: const GameHubScreen()
      ),
      (
        title: 'Đấu trường 1v1',
        detail: 'So tài kiến thức cùng bạn học',
        art: StudyArt.pvp,
        color: c.isDark ? c.infoSoft : const Color(0xFFD9EAF7),
        ink: c.listeningAccent,
        page: const PvpArenaScreen()
      ),
    ];
    final secondary = [
      (
        title: 'Truyện song ngữ',
        detail: 'Đọc, nghe và lưu từ',
        icon: Icons.auto_stories_rounded,
        page: const StoryLibraryScreen()
      ),
      (
        title: 'Từ điển Anh – Việt',
        detail: 'Tra từ và dịch câu',
        icon: Icons.translate_rounded,
        page: const DictionaryScreen()
      ),
    ];
    void open(Widget page) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page))
        .then((_) => onReturn?.call());
    Widget listRow(String title, String detail, Widget leading, Widget page) =>
        Container(
            margin: const EdgeInsets.only(bottom: 9),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(colors: [
                  c.surface,
                  c.isDark ? c.surface : const Color(0xFFFFF0F4)
                ]),
                border: Border.all(
                    color: c.isDark ? c.border : Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                      color: c.primaryAction.withValues(alpha: .08),
                      blurRadius: 10,
                      offset: const Offset(0, 3))
                ]),
            child: Material(
                color: Colors.transparent,
                child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => open(page),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        child: Row(children: [
                          leading,
                          const SizedBox(width: 12),
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                Text(title,
                                    style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800)),
                                const SizedBox(height: 4),
                                Text(detail,
                                    style: TextStyle(
                                        color: c.textMuted,
                                        fontSize: 11,
                                        height: 1.35)),
                              ])),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right_rounded,
                              size: 20, color: c.accentStrong),
                        ])))));
    if (asList) {
      Widget mainRow(int i) => listRow(primary[i].title, primary[i].detail,
          StudyArtIcon(primary[i].art, size: 52), primary[i].page);
      Widget extraRow(int i) => listRow(
          secondary[i].title,
          secondary[i].detail,
          SizedBox(
              width: 52,
              height: 52,
              child: Icon(secondary[i].icon, color: c.primaryAction, size: 34)),
          secondary[i].page);
      return Column(children: [
        mainRow(1),
        extraRow(0),
        mainRow(0),
        mainRow(2),
        mainRow(3),
        extraRow(1)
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
