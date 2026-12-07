import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/network/api_client.dart';
import 'package:the_ielts_spells_mobile/core/network/offline_cache_manager.dart';
import 'package:the_ielts_spells_mobile/core/services/auth_service.dart';
import 'package:the_ielts_spells_mobile/core/services/secure_session_storage.dart';
import 'package:the_ielts_spells_mobile/core/services/session_scope.dart';
import 'package:the_ielts_spells_mobile/features/friends/presentation/friends_screen.dart';
import 'package:the_ielts_spells_mobile/features/friends/services/friend_service.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/economy_service.dart';
import 'package:the_ielts_spells_mobile/features/gamification/presentation/spells_shop_screen.dart';
import 'package:the_ielts_spells_mobile/features/home/presentation/home_screen.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/presentation/pvp_arena_screen.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/services/pvp_rank_service.dart';

class ScriptedAdapter implements HttpClientAdapter {
  ScriptedAdapter(this.handle);
  final Future<ResponseBody> Function(RequestOptions) handle;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? data,
          Future<void>? cancel) =>
      handle(options);
  @override
  void close({bool force = false}) {}
}

ResponseBody response(Object data, [int status = 200]) =>
    ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType]
    });

Map<String, dynamic> activitySummary(int total) => {
      'totalXp': total,
      'todayXp': total,
      'streakDays': 1,
      'longestStreak': 1,
      'activityDate': DateTime.now().toIso8601String().split('T').first,
    };

class FailingSecureStorage extends FlutterSecureStorage {
  const FailingSecureStorage();
  @override
  Future<void> write(
          {required String key,
          required String? value,
          AppleOptions? iOptions,
          AndroidOptions? aOptions,
          LinuxOptions? lOptions,
          WebOptions? webOptions,
          AppleOptions? mOptions,
          WindowsOptions? wOptions}) async =>
      throw StateError('Keychain unavailable');
}

Future<void> authenticate(String id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('student_access_token', 'test-only-$id');
  await prefs.setString('student_user_data',
      jsonEncode({'id': id, 'email': '$id@example.test', 'fullName': 'QA'}));
  await AuthService.init();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HttpClientAdapter original;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionScope.setUser('user-a');
    original = ApiClient.testingDio.httpClientAdapter;
    ApiClient.testingDio.httpClientAdapter =
        ScriptedAdapter((_) async => response({}, 503));
    ApiClient.onUnauthorized = null;
    ApiClient.onRefreshToken = null;
    ApiClient.setAuthToken('test-a');
    EconomyService.instance.resetInMemory();
  });
  tearDown(() async {
    await AuthService.handleUnauthorized();
    ApiClient.testingDio.httpClientAdapter = original;
    ApiClient.onUnauthorized = null;
    ApiClient.onRefreshToken = null;
  });

  testWidgets(
      'shop keeps its scroll position while an equip request is pending',
      (tester) async {
    await authenticate('user-a');
    const wallet = EconomyWallet(
        gems: 30,
        equippedSkin: 'FLAME_CAPE',
        ownedItems: ['SCHOLAR_HAT', 'FLAME_CAPE']);
    final pending = Completer<ResponseBody>();
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      if (options.path.endsWith('/shop/equip')) return pending.future;
      return response(wallet.toJson());
    });
    await EconomyService.instance.applyVerifiedWallet(wallet.toJson());
    await tester.pumpWidget(const MaterialApp(home: SpellsShopScreen()));
    await tester.pumpAndSettle();
    final button = find.text('Thử đồ').first;
    await tester.scrollUntilVisible(button, 250,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final controller =
        tester.widget<ListView>(find.byType(ListView).first).controller!;
    final before = controller.offset;
    expect(before, greaterThan(0));
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Trang bị'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(controller.offset, closeTo(before, 1));
    pending.complete(
        response(wallet.copyWith(equippedSkin: 'SCHOLAR_HAT').toJson()));
    await tester.pumpAndSettle();
    expect((controller.offset - before).abs(), lessThan(80));
    expect(EconomyService.instance.current.equippedSkin, 'SCHOLAR_HAT');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('failed outfit equip preserves the confirmed wallet and reports failure',
      () async {
    await authenticate('user-a');
    await EconomyService.instance.applyVerifiedWallet(const EconomyWallet(
      gems: 100,
      equippedSkin: 'SCHOLAR_HAT',
      ownedItems: ['SCHOLAR_HAT', 'STAR_STAFF'],
    ).toJson());
    expect(await EconomyService.instance.equipItem('STAR_STAFF'), isFalse);
    expect(EconomyService.instance.current.equippedSkin, 'SCHOLAR_HAT');
    expect(EconomyService.instance.current.gems, 100);
  });

  for (final operation in ['buy', 'equip']) {
    test('late shop $operation response cannot enter another account wallet',
        () async {
      await authenticate('user-a');
      final pending = Completer<ResponseBody>();
      final started = Completer<void>();
      ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
        started.complete();
        return pending.future;
      });
      final service = EconomyService.instance;
      final item = EconomyWallet.defaultCatalog
          .firstWhere((item) => item.id == 'STAR_STAFF');
      final request = operation == 'buy'
          ? service.buyItem(item)
          : service.equipItem(item.id);
      await started.future;
      SessionScope.setUser('user-b');
      service.resetInMemory();
      pending.complete(response(const EconomyWallet(
          gems: 700,
          equippedSkin: 'STAR_STAFF',
          ownedItems: ['STAR_STAFF']).toJson()));
      final result = await request;
      expect(result, operation == 'buy' ? isNotNull : isFalse);
      expect(service.current.equippedSkin, isNull);
      expect(service.current.gems, 30);
    });
  }

  test(
      'offline game activity is durable, retries the same ID and credits only the server summary',
      () async {
    final failed = await ApiClient.submitGameResult(
        gameType: 'PVP_BOT_FALLBACK',
        score: 18,
        maxCombo: 1,
        timeSpentSeconds: 45);
    expect(failed['success'], false);
    expect(failed['queued'], true);
    final queue = await OfflineCacheManager.getPendingQueue();
    expect(queue.single['type'], 'ACTIVITY');
    final body = Map<String, dynamic>.from(queue.single['payload'] as Map);
    expect(body.containsKey('xpEarned'), false);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('student_total_xp'), isNull);
    var calls = 0;
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      calls++;
      expect(options.method, 'POST');
      expect(options.path, '/student/portal/activity');
      expect(options.data, body);
      return response({
        'success': true,
        'eventId': body['eventId'],
        'xpEarned': 27,
        'summary': activitySummary(27)
      });
    });
    await ApiClient.syncPendingOfflineProgress();
    await ApiClient.syncPendingOfflineProgress();
    expect(calls, 1);
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
    expect(prefs.getInt('student_total_xp'), 27);
    expect(prefs.getInt('total_xp'), 27);
  });

  test(
      'late activity receipts cannot credit or acknowledge a different account',
      () async {
    final entered = Completer<void>(), release = Completer<ResponseBody>();
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) {
      entered.complete();
      return release.future;
    });
    final pending = ApiClient.submitGameResult(
        gameType: 'SPEED_VOCAB', score: 18, maxCombo: 1, timeSpentSeconds: 45);
    await entered.future;
    final oldQueue = await OfflineCacheManager.getPendingQueue();
    SessionScope.setUser('user-b');
    ApiClient.setAuthToken('test-b');
    release.complete(response({
      'success': true,
      'eventId': oldQueue.single['id'],
      'xpEarned': 27,
      'summary': activitySummary(27)
    }));
    expect((await pending)['success'], false);
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
    expect(await OfflineCacheManager.getPendingQueue(userId: 'user-a'),
        hasLength(1));
    expect((await SharedPreferences.getInstance()).getInt('student_total_xp'),
        isNull);
  });

  test('server XP summaries cannot be rewound by older responses', () async {
    final generation = SessionScope.generation;
    await Future.wait([
      AuthService.applyVerifiedActivitySummary(activitySummary(54),
          generation: generation),
      AuthService.applyVerifiedActivitySummary(activitySummary(27),
          generation: generation),
    ]);
    expect(
        (await SharedPreferences.getInstance()).getInt('student_total_xp'), 54);
    SessionScope.setUser('user-b');
    await AuthService.applyVerifiedActivitySummary(activitySummary(81),
        generation: generation);
    expect(
        (await SharedPreferences.getInstance()).getInt('student_total_xp'), 54);
  });

  test(
      'invite cancellation uses DELETE and does not report failed HTTP as success',
      () async {
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      expect(options.method, 'DELETE');
      expect(options.path, '/student/friends/challenges/qa-invite');
      return response({'status': 'EXPIRED'});
    });
    expect(await ApiClient.cancelPvpChallenge('qa-invite'), true);
    ApiClient.testingDio.httpClientAdapter =
        ScriptedAdapter((_) async => response({}, 409));
    expect(await ApiClient.cancelPvpChallenge('qa-invite'), false);
  });

  test('bot results use acknowledged XP without a second local reward counter',
      () async {
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      final body = options.data as Map;
      return response({
        'success': true,
        'eventId': body['eventId'],
        'xpEarned': 27,
        'summary': activitySummary(27)
      });
    });
    final result = await PvpRankService.processMatchResult(
        isVictory: false,
        isRealPlayer: false,
        isSurrender: false,
        isPracticeBot: false,
        myScore: 18,
        maxCombo: 1);
    expect(result.xpEarned, 27);
    expect(result.newPoints, 120);
    expect((await SharedPreferences.getInstance()).getInt('total_xp'), 27);
  });

  test(
      'SDK session migration deletes plaintext only after secure persistence succeeds',
      () async {
    final prefs = await SharedPreferences.getInstance();
    const fixture =
        '{"access_token":"fake-access","refresh_token":"fake-refresh"}';
    await prefs.setString('legacy-session', fixture);
    const storage = SecureSessionStorage(legacyKey: 'legacy-session');
    await storage.initialize();
    expect(await storage.accessToken(), fixture);
    expect(prefs.getString('legacy-session'), isNull);
    await storage.persistSession('new-fixture');
    expect(await storage.accessToken(), 'new-fixture');
    expect(prefs.getString(SecureSessionStorage.sessionKey), isNull);
    await storage.removePersistedSession();
    expect(await storage.hasAccessToken(), isFalse);

    await prefs.setString('legacy-session', fixture);
    const failing = SecureSessionStorage(
        legacyKey: 'legacy-session', storage: FailingSecureStorage());
    await expectLater(failing.initialize(), throwsStateError);
    expect(prefs.getString('legacy-session'), fixture);
    const pkce = SecurePkceStorage();
    await prefs.setString('qa-verifier', 'legacy-fixture');
    expect(await pkce.getItem(key: 'qa-verifier'), 'legacy-fixture');
    expect(prefs.getString('qa-verifier'), isNull);
    await pkce.setItem(key: 'qa-verifier', value: 'new-fixture');
    expect(await pkce.getItem(key: 'qa-verifier'), 'new-fixture');
    await pkce.removeItem(key: 'qa-verifier');
    expect(await pkce.getItem(key: 'qa-verifier'), isNull);
  });

  test(
      'parallel 401s refresh once and retry failures do not invalidate a fresh session',
      () async {
    var refreshes = 0, unauthorized = 0;
    final refresh = Completer<String?>();
    final refreshStarted = Completer<void>();
    ApiClient.onUnauthorized = () => unauthorized++;
    ApiClient.onRefreshToken = () {
      refreshes++;
      if (!refreshStarted.isCompleted) refreshStarted.complete();
      return refresh.future;
    };
    var originalRequests = 0;
    final bothStarted = Completer<void>();
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      if (options.headers['Authorization'] == 'Bearer test-a') {
        if (++originalRequests == 2) bothStarted.complete();
        return response({}, 401);
      }
      return response({}, 503);
    });
    final requests = [
      ApiClient.testingDio.get('/probe-a'),
      ApiClient.testingDio.get('/probe-b')
    ]
        .map((f) => f.then((_) => 200,
            onError: (Object error) =>
                (error as DioException).response?.statusCode ?? -1))
        .toList();
    await bothStarted.future;
    await refreshStarted.future;
    await Future<void>.delayed(Duration.zero);
    ApiClient.setAuthToken('fresh-fixture');
    refresh.complete('fresh-fixture');
    expect(await Future.wait(requests), [503, 503]);
    expect(refreshes, 1);
    expect(unauthorized, 0);
  });

  test(
      'response from an old account cannot revoke the new account or populate its cache',
      () async {
    final started = Completer<void>(), release = Completer<ResponseBody>();
    var unauthorized = 0;
    ApiClient.onUnauthorized = () => unauthorized++;
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((_) {
      started.complete();
      return release.future;
    });
    final pending = ApiClient.testingDio
        .get('/old')
        .then((_) => false, onError: (_) => true);
    await started.future;
    SessionScope.setUser('user-b');
    ApiClient.setAuthToken('test-b');
    release.complete(response({}, 401));
    expect(await pending, isTrue);
    expect(unauthorized, 0);
    expect(
        ApiClient.testingDio.options.headers['Authorization'], 'Bearer test-b');
  });

  test('failed refresh from an old session cannot sign out the new account',
      () async {
    final started = Completer<void>();
    final refresh = Completer<String?>();
    var unauthorized = 0;
    ApiClient.onUnauthorized = () => unauthorized++;
    ApiClient.onRefreshToken = () {
      started.complete();
      return refresh.future;
    };
    ApiClient.testingDio.httpClientAdapter =
        ScriptedAdapter((_) async => response({}, 401));
    final pending = ApiClient.testingDio
        .get('/old-refresh')
        .then((_) => false, onError: (_) => true);
    await started.future;
    SessionScope.setUser('user-b');
    ApiClient.setAuthToken('test-b');
    refresh.complete(null);
    expect(await pending, isTrue);
    expect(unauthorized, 0);
    expect(
        ApiClient.testingDio.options.headers['Authorization'], 'Bearer test-b');
  });

  test(
      'outbox drains appended work in order, deduplicates sync flights and retains failed work',
      () async {
    await OfflineCacheManager.queueProgressUpdate(
        deckId: 'd', itemId: 'one', masteryStatus: 'LEARNING');
    final entered = Completer<void>(), release = Completer<ResponseBody>();
    final sent = <String>[];
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      sent.add(options.path);
      if (sent.length == 1) {
        entered.complete();
        return release.future;
      }
      return response({}, 503);
    });
    final first = ApiClient.syncPendingOfflineProgress(),
        second = ApiClient.syncPendingOfflineProgress();
    await entered.future;
    await OfflineCacheManager.queueProgressUpdate(
        deckId: 'd', itemId: 'two', masteryStatus: 'MASTERED');
    release.complete(response({}));
    await Future.wait([first, second]);
    expect(sent, hasLength(2));
    final remaining = await OfflineCacheManager.getPendingQueue();
    expect(remaining.single['itemId'], 'two');
    ApiClient.testingDio.httpClientAdapter =
        ScriptedAdapter((_) async => response({}));
    await ApiClient.syncPendingOfflineProgress();
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
  });

  test(
      'account switch during sync preserves both accounts outboxes and does not send as the new user',
      () async {
    await OfflineCacheManager.queueProgressUpdate(
        deckId: 'a', itemId: 'a1', masteryStatus: 'LEARNING');
    final entered = Completer<void>(), release = Completer<ResponseBody>();
    final auth = <Object?>[];
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      auth.add(options.headers['Authorization']);
      entered.complete();
      return release.future;
    });
    final syncing = ApiClient.syncPendingOfflineProgress();
    await entered.future;
    SessionScope.setUser('user-b');
    ApiClient.setAuthToken('test-b');
    await OfflineCacheManager.queueProgressUpdate(
        deckId: 'b', itemId: 'b1', masteryStatus: 'MASTERED');
    release.complete(response({}));
    await syncing;
    expect(auth, ['Bearer test-a']);
    expect(
        (await OfflineCacheManager.getPendingQueue()).single['itemId'], 'b1');
    expect(
        (await OfflineCacheManager.getPendingQueue(userId: 'user-a'))
            .single['itemId'],
        'a1');
  });

  test(
      'parallel writes survive, legacy entries gain IDs and malformed storage is not erased',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('offline_pending_progress_queue_user-a', [
      jsonEncode(
          {'deckId': 'd', 'itemId': 'legacy', 'masteryStatus': 'LEARNING'})
    ]);
    final legacy = await OfflineCacheManager.getPendingQueue();
    expect(legacy.single['id'], isNotNull);
    await Future.wait(List.generate(
        20,
        (i) => OfflineCacheManager.queueProgressUpdate(
            deckId: 'd', itemId: '$i', masteryStatus: 'MASTERED')));
    await OfflineCacheManager.acknowledgeProgress(
        {legacy.single['id'].toString()},
        userId: 'user-a');
    expect(await OfflineCacheManager.getPendingQueue(), hasLength(20));
    await prefs
        .setStringList('offline_pending_progress_queue_user-a', ['corrupt']);
    await expectLater(
        OfflineCacheManager.getPendingQueue(), throwsFormatException);
    expect(prefs.getStringList('offline_pending_progress_queue_user-a'),
        ['corrupt']);
  });

  test('logout retains scoped unsent progress and never transfers XP boost',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_xp_boost_until',
        DateTime.now().add(const Duration(minutes: 20)).toIso8601String());
    await prefs.setString(SessionScope.scopedKey('active_xp_boost_until'),
        DateTime.now().add(const Duration(minutes: 20)).toIso8601String());
    await OfflineCacheManager.queueProgressUpdate(
        deckId: 'a', itemId: 'saved', masteryStatus: 'LEARNING');
    await AuthService.signOut();
    SessionScope.setUser('user-b');
    await AuthService.addEarnedXpAndRecordStreak(10);
    expect(prefs.getInt('student_total_xp'), 10);
    expect(await OfflineCacheManager.getPendingQueue(), isEmpty);
    expect(await OfflineCacheManager.getPendingQueue(userId: 'user-a'),
        hasLength(1));
  });

  test(
      'failed notebook save and rejected achievement do not fabricate success or rewards',
      () async {
    expect(await ApiClient.saveCuratedItemToNotebook('missing'), isFalse);
    await authenticate('user-a');
    final before = EconomyService.instance.current.gems;
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter(
        (_) async => response({'message': 'Not eligible'}, 403));
    final result = await EconomyService.instance
        .claimAchievementReward('not-earned', 9999);
    expect(result['error'], isNotNull);
    expect(EconomyService.instance.current.gems, before);
  });

  test('friend list and requests share one transport request', () async {
    await authenticate('user-a');
    var calls = 0;
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((_) async {
      calls++;
      return response([]);
    });
    final lists = await FriendService.getFriendLists();
    expect(calls, 1);
    expect(lists.friends.single.isAiCompanion, isTrue);
    expect(lists.requests, isEmpty);
  });

  testWidgets('Home renders local content before a delayed network refresh',
      (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final entered = Completer<void>(), release = Completer<ResponseBody>();
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      if (options.path == '/student/portal/mobile-activity-summary') {
        return response(activitySummary(0));
      }
      if (options.path == '/student/portal/overview') {
        if (!entered.isCompleted) entered.complete();
        return release.future;
      }
      return response({});
    });
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: const HomeScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Hôm nay cùng'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);
    await tester.runAsync(() async {
      release.complete(response({}));
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Friends debounces search and pauses refresh while backgrounded',
      (tester) async {
    await authenticate('user-a');
    var friends = 0, searches = 0;
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      if (options.path == '/student/friends') friends++;
      if (options.path == '/student/friends/search') searches++;
      return response([]);
    });
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: FriendsScreen()));
    await tester.pumpAndSettle();
    expect(friends, 1);
    await tester.tap(find.textContaining('Kết nối ('));
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'a');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, 'ab');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, 'abc');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(searches, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 20));
    expect(friends, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(friends, 2);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'PvP screen submits answers and applies only the verified server result',
      (tester) async {
    await authenticate('user-a');
    tester.view.physicalSize = const Size(430, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var answered = false,
        finished = false,
        answerRequests = 0,
        legacyResults = 0;
    Map<String, dynamic> match() => {
          'id': 'qa-server-match',
          'status': finished ? 'FINISHED' : 'PLAYING',
          'opponentId': 'user-b',
          'opponentName': 'QA Opponent',
          'ranked': true,
          'score': answered ? 18 : 0,
          'opponentScore': 0,
          'combo': answered ? 1 : 0,
          'maxCombo': answered ? 1 : 0,
          'correctCount': answered ? 1 : 0,
          'wrongCount': 0,
          'opponentCombo': 0,
          'index': answered ? 1 : 0,
          'lastCorrect': answered,
          'remainingMs': 45000,
          'startsInMs': 3000,
          'lockMs': 0,
          'eliminatedOptions': [],
          if (!finished)
            'question': {
              'id': answered ? 'q2' : 'q1',
              'word': answered ? 'SecondWord' : 'AuditWord',
              'pos': 'n', 'phonetic': '',
              'options': ['Server accepted option', 'B', 'C', 'D'],
              // Deliberately no correctMeaning: the app cannot calculate this score.
            },
          if (finished) ...{
            'victory': true,
            'draw': false,
            'wallet': {'pvpRankPoints': 145, 'gems': 45}
          },
        };
    ApiClient.testingDio.httpClientAdapter = ScriptedAdapter((options) async {
      if (options.path == '/student/economy/pvp-result') legacyResults++;
      if (options.path.endsWith('/answers')) {
        expect(options.data, {'index': 0, 'option': 'Server accepted option'});
        answerRequests++;
        answered = true;
        return response(match());
      }
      if (options.path.startsWith('/student/pvp/matches')) {
        return response(match());
      }
      return response({});
    });
    await tester.pumpWidget(const MaterialApp(home: PvpArenaScreen()));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('AuditWord'), findsOneWidget);
    await tester.tap(find.text('Server accepted option'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(answerRequests, 1);
    expect(find.text('SecondWord'), findsOneWidget);
    finished = true;
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(EconomyService.instance.current.pvpRankPoints, 145);
    expect(find.textContaining('máy chủ xác nhận'), findsOneWidget);
    expect(legacyResults, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
