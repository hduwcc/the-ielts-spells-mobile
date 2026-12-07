import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/services/audio_service.dart';
import 'package:the_ielts_spells_mobile/core/services/auth_service.dart';
import 'package:the_ielts_spells_mobile/core/theme/app_theme.dart';
import 'package:the_ielts_spells_mobile/features/gamification/presentation/spells_shop_screen.dart';
import 'package:the_ielts_spells_mobile/features/gamification/services/economy_service.dart';
import 'package:the_ielts_spells_mobile/features/personalization/models/mascot_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    AudioService.soundEnabled = false;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthService.handleUnauthorized();
    EconomyService.instance.resetInMemory();
  });

  test('all eight outfits have 18 decodable transparent full-body sprites',
      () async {
    final paths = <String>{};
    for (final id in MascotAssets.outfitIds) {
      for (final kind in MascotKind.values) {
        for (final pose in MascotAssets.wardrobePoses) {
          final path = MascotAssets.pathFor(kind, pose, outfitId: id);
          expect(paths.add(path), isTrue);
          final bytes = await rootBundle.load(path);
          final codec = await ui.instantiateImageCodec(bytes.buffer
              .asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
          final frame = await codec.getNextFrame();
          expect(frame.image.width, 512);
          expect(frame.image.height, 512);
          final pixels = await frame.image.toByteData();
          expect(pixels!.getUint8(3), 0);
          frame.image.dispose();
          codec.dispose();
        }
      }
    }
    expect(paths.length, 144);
  });

  test('cached guest wallet gains the new catalog without losing progress',
      () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'economy_wallet_v1_guest',
        jsonEncode(EconomyWallet(
                gems: 250,
                ownedItems: const ['SCHOLAR_HAT'],
                equippedSkin: 'SCHOLAR_HAT',
                catalog: EconomyWallet.defaultCatalog.take(3).toList())
            .toJson()));
    final wallet = await EconomyService.instance.loadWallet(syncRemote: false);
    expect(wallet.catalog.where((item) => item.category == 'SKIN').length, 8);
    expect(wallet.gems, 250);
    expect(wallet.ownedItems, ['SCHOLAR_HAT']);
    expect(wallet.equippedSkin, 'SCHOLAR_HAT');
  });

  test('purchase owns once, equips, persists, and rejects unowned gear',
      () async {
    final service = EconomyService.instance;
    await service.applyVerifiedWallet(const EconomyWallet(gems: 400).toJson());
    final staff = EconomyWallet.defaultCatalog
        .firstWhere((item) => item.id == 'STAR_STAFF');
    expect(await service.equipItem(staff.id), isFalse);
    expect(await service.buyItem(staff), isNull);
    expect(service.current.gems, 100);
    expect(service.current.equippedSkin, staff.id);
    expect(await service.buyItem(staff), isNotNull);
    expect(service.current.gems, 100);
    expect(await service.equipItem('NONE'), isTrue);
    expect(service.current.equippedSkin, isNull);
    expect(await service.equipItem(staff.id), isTrue);
    service.resetInMemory();
    await service.loadWallet(syncRemote: false);
    expect(service.current.equippedSkin, staff.id);
    expect(service.current.ownedItems, [staff.id]);
  });

  for (final config in [
    (width: 320.0, height: 740.0, scale: 1.0, dark: false),
    (width: 375.0, height: 812.0, scale: 1.0, dark: false),
    (width: 812.0, height: 375.0, scale: 1.0, dark: false),
    (width: 320.0, height: 740.0, scale: 2.0, dark: true),
  ]) {
    testWidgets(
        'shop fits ${config.width}x${config.height}, text ${config.scale}, dark ${config.dark}',
        (tester) async {
      tester.view.physicalSize = Size(config.width, config.height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          'economy_wallet_v1_guest',
          jsonEncode(const EconomyWallet(
              gems: 30,
              equippedSkin: 'ARCHMAGE_ROBE',
              ownedItems: ['ARCHMAGE_ROBE']).toJson()));
      await tester.pumpWidget(MaterialApp(
        theme: config.dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(config.scale),
                disableAnimations: true),
            child: child!),
        home: const SpellsShopScreen(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Thử trang phục cho linh vật'), findsOneWidget);
      await tester.tap(find.text('Thử trang phục cho linh vật'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('Tư thế tiếp theo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Tư thế tiếp theo'));
      await tester.pumpAndSettle();
      expect(find.text('Chào bạn · 2/9'), findsOneWidget);
      expect(EconomyService.instance.current.equippedSkin, 'ARCHMAGE_ROBE');
      await tester.scrollUntilVisible(find.text('Đồ gốc'), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đồ gốc'));
      await tester.pumpAndSettle();
      expect(EconomyService.instance.current.equippedSkin, 'ARCHMAGE_ROBE');
      for (var i = 0; i < 24; i++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -600));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
