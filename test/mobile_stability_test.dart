import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/core/config/app_config.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/login_screen.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/register_screen.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/presentation/story_library_screen.dart';
import 'package:the_ielts_spells_mobile/features/home/presentation/home_screen.dart';
import 'package:the_ielts_spells_mobile/features/personalization/presentation/mascot_onboarding_screen.dart';
import 'package:the_ielts_spells_mobile/features/quick_speaking/presentation/quick_speaking_screen.dart';

void main() {
  test('API supports build configuration and platform-specific local defaults',
      () {
    const override = String.fromEnvironment('API_BASE_URL');
    if (override.isNotEmpty) {
      expect(AppConfig.apiBaseUrl, override.replaceFirst(RegExp(r'/+$'), ''));
      return;
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(AppConfig.apiBaseUrl, 'http://localhost:8081/api/v1');
    expect(AppConfig.versionCheckPlatform, 'IOS');
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(AppConfig.apiBaseUrl, 'http://10.0.2.2:8081/api/v1');
    expect(AppConfig.versionCheckPlatform, 'ANDROID');
  });

  for (final width in [320.0, 360.0]) {
    for (final screen in <String, Widget>{
      'login': const LoginScreen(),
      'registration': const RegisterScreen(),
      'home': const HomeScreen(),
      'stories': const StoryLibraryScreen(),
      'onboarding': const MascotOnboardingScreen(isMandatory: true),
      'speaking': const QuickSpeakingScreen(),
    }.entries) {
      testWidgets('${screen.key} fits ${width.toInt()}px with large text',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.physicalSize = Size(width, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        if (screen.key == 'stories') {
          await tester
              .runAsync(() => BilingualStoryRepository.instance.loadStories());
        }
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                disableAnimations: true),
            child: child!,
          ),
          home: screen.value,
        ));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.takeException(), isNull);
        if (screen.key == 'home' || screen.key == 'stories') {
          for (var i = 0; i < 5; i++) {
            await tester.drag(
                find.byType(Scrollable).first, const Offset(0, -400));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
        if (screen.key == 'login' || screen.key == 'registration') {
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          addTearDown(tester.view.resetViewInsets);
          await tester.tap(find.byType(TextField).first);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets(
      'speaking cancels on background and tolerates rapid stop then exit',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: QuickSpeakingScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.byIcon(Icons.stop_rounded), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
