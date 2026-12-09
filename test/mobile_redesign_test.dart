import 'dart:convert';
import 'package:the_ielts_spells_mobile/features/personalization/presentation/widgets/spellie_mascot_widget.dart';
import 'package:the_ielts_spells_mobile/features/personalization/models/mascot_models.dart';
import 'package:the_ielts_spells_mobile/features/habit_streak/models/streak_model.dart';
import 'package:the_ielts_spells_mobile/core/theme/theme_service.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/network/api_client.dart';
import 'package:the_ielts_spells_mobile/core/services/audio_service.dart';
import 'package:the_ielts_spells_mobile/core/services/auth_service.dart';
import 'package:the_ielts_spells_mobile/core/theme/app_theme.dart';
import 'package:the_ielts_spells_mobile/features/achievements/presentation/achievements_screen.dart';
import 'package:the_ielts_spells_mobile/features/ai_mentor/presentation/ai_mentor_screen.dart';
import 'package:the_ielts_spells_mobile/features/analytics/presentation/analytics_screen.dart';
import 'package:the_ielts_spells_mobile/features/analytics/presentation/study_stats_screen.dart';
import 'package:the_ielts_spells_mobile/features/habit_streak/presentation/streak_detail_screen.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/presentation/story_library_screen.dart';
import 'package:the_ielts_spells_mobile/features/friends/presentation/friends_screen.dart';
import 'package:the_ielts_spells_mobile/features/gamification/presentation/spells_shop_screen.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/economy_service.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/xp_service.dart';
import 'package:the_ielts_spells_mobile/features/home/presentation/home_screen.dart';
import 'package:the_ielts_spells_mobile/features/home/presentation/practice_hub_screen.dart';
import 'package:the_ielts_spells_mobile/features/leaderboard/presentation/leaderboard_screen.dart';
import 'package:the_ielts_spells_mobile/features/personalization/services/learner_profile_service.dart';
import 'package:the_ielts_spells_mobile/features/profile/presentation/profile_screen.dart';
import 'package:the_ielts_spells_mobile/features/vocab_srs/presentation/srs_deck_screen.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
          Future<void>? cancelFuture) async =>
      ResponseBody.fromString('{}', 503, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType]
      });
  @override
  void close({bool force = false}) {}
}

class _RankAdapter implements HttpClientAdapter {
  final paths = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
      Future<void>? cancelFuture) async {
    paths.add(options.path);
    final Object body = options.path.endsWith('/friends/leaderboard')
        ? [
            {
              'userId': 'a',
              'fullName': 'An',
              'rankPoints': 120,
              'totalXp': 99999
            },
            {
              'userId': 'b',
              'fullName': 'Bình',
              'rankPoints': 900,
              'totalXp': 1
            },
            {
              'userId': 'qa-user',
              'fullName': 'Chi',
              'rankPoints': 600,
              'totalXp': 0
            },
          ]
        : const EconomyWallet(
                gems: 400, pvpRankPoints: 600, pvpWins: 2, pvpLosses: 1)
            .toJson();
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const previews = bool.fromEnvironment('WRITE_UI_PREVIEWS');
  late HttpClientAdapter original;
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    {
      final manifest =
          jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
      for (final family in manifest) {
        expect(family['fonts'], isNotEmpty,
            reason: 'Bundled font family must contain its font files');
        final loader = FontLoader(family['family'] as String);
        for (final font in family['fonts'] as List) {
          loader.addFont(rootBundle.load(font['asset'] as String));
        }
        await loader.load();
      }
    }
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({'mentor_auto_voice_v1': false});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService.handleUnauthorized();
    EconomyService.instance.resetInMemory();
    LearnerProfileService.instance.resetInMemory();
    AudioService.soundEnabled = false;
    original = ApiClient.testingDio.httpClientAdapter;
    ApiClient.testingDio.httpClientAdapter = _OfflineAdapter();
    await EconomyService.instance.applyVerifiedWallet(const EconomyWallet(
            gems: 400,
            ownedItems: ['SCHOLAR_HAT', 'FLAME_CAPE'],
            equippedSkin: 'SCHOLAR_HAT')
        .toJson());
  });
  tearDown(() {
    ApiClient.testingDio.httpClientAdapter = original;
  });

  Future<void> pump(WidgetTester tester, Widget screen,
      {double width = 390,
      double height = 844,
      double scale = 1,
      bool dark = false}) async {
    tester.view.physicalSize = Size(width, height) * (previews ? 2 : 1);
    tester.view.devicePixelRatio = previews ? 2 : 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final theme = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('review'),
        child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: theme,
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true),
                child: child!),
            home: screen)));
    await tester.pumpAndSettle();
    if (previews) {
      await tester.runAsync(() async {
        final images = tester.widgetList<Image>(find.byType(Image));
        final context = tester.element(find.byKey(const ValueKey('review')));
        await Future.wait(
            images.map((image) => precacheImage(image.image, context)));
      });
      await tester.pumpAndSettle();
    }
  }

  Future<void> screenshot(WidgetTester tester, String name) async {
    if (!previews) return;
    await tester.runAsync(() async {
      final context = tester.element(find.byKey(const ValueKey('review')));
      await Future.wait(tester
          .widgetList<Image>(find.byType(Image))
          .map((image) => precacheImage(image.image, context)));
    });
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('review')));
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('D:/KLTN/artifacts/mobile-redesign/$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('home exposes quick practice entries and hero cards',
      (tester) async {
    await pump(tester, const HomeScreen());
    expect(find.text('The IELTS Spells').hitTestable(), findsOneWidget);
    expect(find.text('Chuỗi học tập').hitTestable(), findsOneWidget);
    expect(find.text('Tiến độ IELTS').hitTestable(), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Học nhanh'), 180,
        scrollable: find.byType(Scrollable).first);
    for (final label in [
      'Từ vựng & SRS',
      'Truyện song ngữ',
      'Quick Speaking',
      'Mini-games',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test(
      'study checks cross month boundaries without marking future or unknown dates',
      () {
    final today = DateTime(2026, 12, 1);
    final streak = StreakModel(
        currentStreak: 3,
        longestStreak: 3,
        lastCompletedDate: '2026-12-01',
        freezeShields: 0,
        maxFreezeShields: 3,
        totalXp: 50,
        dailyGoalXp: 100,
        todayXp: 10,
        isCompletedToday: false);
    expect(streak.hasStudiedOn(DateTime(2026, 11, 29), today: today), isTrue);
    expect(streak.hasStudiedOn(today, today: today), isTrue);
    expect(streak.hasStudiedOn(DateTime(2026, 11, 28), today: today), isFalse);
    expect(streak.hasStudiedOn(DateTime(2026, 12, 2), today: today), isFalse);
    final unknown = StreakModel(
        currentStreak: 3,
        longestStreak: 3,
        freezeShields: 0,
        maxFreezeShields: 3,
        totalXp: 50,
        dailyGoalXp: 100,
        todayXp: 0,
        isCompletedToday: false);
    expect(unknown.hasStudiedOn(today, today: today), isFalse);
  });

  testWidgets('home is concise and theme shortcut persists the selected mode',
      (tester) async {
    await ThemeService.instance.setThemeMode(ThemeMode.light);
    await pump(tester, const HomeScreen());
    expect(find.text('The IELTS Spells'), findsOneWidget);
    expect(find.text('Hoàn thành 3 nhiệm vụ duy trì chuỗi học tập!'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('daily-tasks-panel')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-streak-panel')), findsOneWidget);
    expect(find.byType(Switch), findsOneWidget);
    expect(find.text('Chuỗi học tập'), findsOneWidget);
    expect(find.byTooltip('Chuyển sang giao diện tối'), findsOneWidget);
    await tester.tap(find.byTooltip('Chuyển sang giao diện tối'));
    await tester.pumpAndSettle();
    expect(ThemeService.instance.current, ThemeMode.dark);
    expect((await SharedPreferences.getInstance()).getString('app_theme_mode'),
        'dark');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await ThemeService.instance.setThemeMode(ThemeMode.light);
  });

  testWidgets('mascots move gently and respect reduced motion', (tester) async {
    for (final kind in MascotKind.values) {
      Widget scene(bool reduced) => MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: SpellieMascotWidget(kind: kind)));
      await tester.pumpWidget(scene(false));
      await tester.pump(const Duration(milliseconds: 100));
      final first = tester
          .widget<Transform>(find.byType(Transform).first)
          .transform
          .storage[13];
      await tester.pump(const Duration(milliseconds: 1200));
      final second = tester
          .widget<Transform>(find.byType(Transform).first)
          .transform
          .storage[13];
      expect(first, isNot(second));
      expect(second.abs(), lessThanOrEqualTo(3));
      await tester.pumpWidget(scene(true));
      await tester.pump();
      expect(find.byType(Transform), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets(
      'shop selects either mascot for preview and keeps its catalog in two columns',
      (tester) async {
    final originalKind = LearnerProfileService.instance.current.mascotKind;
    final originalWallet = EconomyService.instance.current;
    await pump(tester, const SpellsShopScreen());
    expect(find.text('Spellie'), findsOneWidget);
    expect(find.text('Ignis'), findsOneWidget);
    final hat =
        tester.getRect(find.byKey(const ValueKey('shop-item-SCHOLAR_HAT')));
    final cape =
        tester.getRect(find.byKey(const ValueKey('shop-item-FLAME_CAPE')));
    expect(hat.top, cape.top);
    expect(hat.left, lessThan(cape.left));
    await tester.tap(find.text('Hỗ trợ'));
    await tester.pumpAndSettle();
    final shield =
        tester.getRect(find.byKey(const ValueKey('shop-item-FREEZE_SHIELD')));
    final boost =
        tester.getRect(find.byKey(const ValueKey('shop-item-DOUBLE_GEM_15M')));
    expect(shield.top, boost.top);
    expect(shield.left, lessThan(boost.left));
    await screenshot(tester, 'shop-support');
    await tester.tap(find.text('Trang phục'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-mascot-DRAGON')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<AnimatedScale>(
                find.byKey(const ValueKey('shop-scale-DRAGON')))
            .scale,
        1.06);
    expect(
        tester
            .widget<AnimatedScale>(find.byKey(const ValueKey('shop-scale-OWL')))
            .scale,
        .87);
    expect(LearnerProfileService.instance.current.mascotKind, originalKind);
    expect(EconomyService.instance.current.gems, originalWallet.gems);
    await screenshot(tester, 'shop-ignis-selected');
    await tester.tap(find.text('Thử trang phục cho linh vật'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<SpellieMascotWidget>(find.byType(SpellieMascotWidget))
            .kind,
        MascotKind.dragon);
    expect(find.byType(GridView), findsOneWidget);
    await screenshot(tester, 'fitting-ignis');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  for (final width in [320.0, 360.0, 390.0]) {
    testWidgets('home header stays on one row at ${width.toInt()}px',
        (tester) async {
      await EconomyService.instance.applyVerifiedWallet(
          const EconomyWallet(gems: 960, streakDays: 4).toJson());
      await pump(tester, const HomeScreen(), width: width);
      final row = tester.getRect(find.byKey(const ValueKey('home-header-row')));
      for (final child in [
        find.byKey(const ValueKey('home-header-logo')),
        find.byKey(const ValueKey('home-header-brand')),
        find.text('960'),
        find.byType(Switch),
        find.byTooltip('Thông báo')
      ]) {
        expect(tester.getCenter(child).dy, closeTo(row.center.dy, 1));
      }
      expect(tester.takeException(), isNull);
      await screenshot(tester, 'header-one-row-${width.toInt()}');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  final screens = <String, Widget>{
    'home': const HomeScreen(),
    'practice': const PracticeHubScreen(),
    'shop': const SpellsShopScreen(),
    'progress': const AnalyticsScreen(),
    'stats': const StudyStatsScreen(),
    'streak': const StreakDetailScreen(),
    'achievements': const AchievementsScreen(),
    'profile': const ProfileScreen(),
    'friends': const FriendsScreen(),
    'rank': const LeaderboardScreen(),
    'mentor': const AiMentorScreen(),
    'stories': const StoryLibraryScreen(),
    'srs': const SrsDeckScreen(),
  };
  for (final screen in screens.entries) {
    for (final large in [false, true]) {
      testWidgets(
          '${screen.key} redesign ${large ? '320px dark 200%' : '390px light'}',
          (tester) async {
        if (['stories', 'progress', 'mentor', 'stats'].contains(screen.key)) {
          await tester
              .runAsync(() => BilingualStoryRepository.instance.loadStories());
        }
        await pump(tester, screen.value,
            width: large ? 320 : 390, scale: large ? 2 : 1, dark: large);
        expect(tester.takeException(), isNull);
        await screenshot(
            tester, '${screen.key}-${large ? 'large-dark' : 'light'}');
        final scrollable = find.byType(Scrollable);
        if (scrollable.evaluate().isNotEmpty) {
          // Visit lazy content as well as the first viewport.
          for (var i = 0; i < 5; i++) {
            await tester.drag(scrollable.first, const Offset(0, -550));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
        if (previews && !large && ['home', 'shop'].contains(screen.key)) {
          final state = tester.state<ScrollableState>(scrollable.first);
          final fullHeight =
              (844 + state.position.maxScrollExtent).clamp(844.0, 5000.0);
          state.position.jumpTo(0);
          tester.view.physicalSize = Size(390, fullHeight) * 2;
          await tester.pumpAndSettle();
          await screenshot(tester, '${screen.key}-full');
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets(
      'outfit is charged and equipped only after save price confirmation',
      (tester) async {
    final service = EconomyService.instance;
    await service.applyVerifiedWallet(const EconomyWallet(gems: 400).toJson());
    await pump(tester, const SpellsShopScreen());
    await tester.tap(find.text('Thử trang phục cho linh vật'));
    await tester.pumpAndSettle();
    expect(service.current.ownedItems, isEmpty);
    expect(service.current.gems, 400);
    await screenshot(tester, 'fitting-light');
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cần trả 80 kim cương'), findsOneWidget);
    expect(service.current.gems, 400);
    await tester.tap(find.text('Để sau'));
    await tester.pumpAndSettle();
    expect(service.current.ownedItems, isEmpty);
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mua và trang bị'));
    await tester.pumpAndSettle();
    expect(service.current.gems, 320);
    expect(service.current.equippedSkin, 'SCHOLAR_HAT');
    expect(service.current.ownedItems, ['SCHOLAR_HAT']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ranking uses RP order even when XP order differs',
      (tester) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('student_access_token', 'test-only-redesign');
    await prefs.setString(
        'student_user_data',
        jsonEncode({
          'id': 'qa-user',
          'fullName': 'Chi',
          'email': 'qa@example.test',
        }));
    await AuthService.init();
    final adapter = _RankAdapter();
    ApiClient.testingDio.httpClientAdapter = adapter;
    await pump(tester, const LeaderboardScreen());
    await tester.tap(find.text('Đấu trường 1v1'));
    await tester.pumpAndSettle();
    expect(find.text('#1 · 900 RP'), findsOneWidget);
    expect(find.text('#2 · 600 RP'), findsOneWidget);
    expect(find.text('#3 · 120 RP'), findsOneWidget);
    expect(find.textContaining('Vị trí #2'), findsOneWidget);
    expect(adapter.paths, contains('/student/friends/leaderboard'));
    expect(adapter.paths, isNot(contains('/student/leaderboard')));
    await screenshot(tester, 'rank-populated-light');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'practice tab reaches existing destinations and goals show actual routine',
      (tester) async {
    await pump(tester, const HomeScreen());
    await tester.tap(find.text('Luyện tập'));
    await tester.pumpAndSettle();
    expect(find.byType(PracticeHubScreen), findsOneWidget);
    expect(find.text('Quick Speaking'), findsOneWidget);
    expect(find.text('Luyện đề IELTS'), findsNothing);
    expect(find.text('Lộ trình cá nhân'), findsNothing);
    await tester.tap(find.text('Trang chủ'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Mục tiêu'), 220,
        scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -140));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mục tiêu'));
    await tester.pumpAndSettle();
    expect(find.text('Mục tiêu hôm nay'), findsOneWidget);
    expect(find.textContaining('Đã hoàn thành: 0/3'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('weekly streak challenge claims +30 gems and +1 shield once per week',
      () async {
    SharedPreferences.setMockInitialValues({});
    await EconomyService.instance.loadWallet(syncRemote: false);
    final beforeGems = EconomyService.instance.current.gems;
    final beforeShields = EconomyService.instance.current.freezeShields;

    final first = await EconomyService.instance.claimWeeklyChallengeReward();
    expect(first['alreadyClaimed'], false);
    expect(first['awardedGems'], 30);
    expect(first['awardedShield'], true);
    expect(EconomyService.instance.current.gems, beforeGems + 30);
    expect(EconomyService.instance.current.freezeShields, beforeShields + 1);

    final second = await EconomyService.instance.claimWeeklyChallengeReward();
    expect(second['alreadyClaimed'], true);
    expect(second['awardedGems'], 0);
  });

  test('XpService computes 50 levels and awards level-up gifts once per level',
      () async {
    SharedPreferences.setMockInitialValues({'student_total_xp': 320});
    await EconomyService.instance.loadWallet(syncRemote: false);
    final beforeGems = EconomyService.instance.current.gems;

    final state = await XpService.instance.loadFromStorage();
    expect(XpService.levels.length, 50);
    expect(XpService.levels.last.level, 50);
    expect(state.currentLevel.level, 3);
    expect(state.unclaimedLevelGifts.map((e) => e.level), [2, 3]);

    final lv2 = await XpService.instance.claimLevelGift(2);
    expect(lv2['alreadyClaimed'], false);
    expect(lv2['awardedGems'], 20);
    expect(EconomyService.instance.current.gems, beforeGems + 20);
    expect(EconomyService.instance.current.arenaHints, greaterThanOrEqualTo(1));

    final lv2Again = await XpService.instance.claimLevelGift(2);
    expect(lv2Again['alreadyClaimed'], true);
  });
}
