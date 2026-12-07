import 'package:flutter_test/flutter_test.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/login_screen.dart';
import 'package:the_ielts_spells_mobile/features/home/presentation/home_screen.dart';
import 'package:the_ielts_spells_mobile/features/personalization/presentation/mascot_onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Login screen smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const MaterialApp(
        home: LoginScreen(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('The IELTS Spells'), findsOneWidget);
    expect(find.text('Chào mừng trở lại'), findsOneWidget);
    expect(find.text('Google'), findsOneWidget);
    expect(find.text('Facebook'), findsOneWidget);
    expect(find.text('Đăng ký ngay'), findsOneWidget);
  });

  testWidgets('Home screen smoke test', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: const HomeScreen(),
      ),
    );

    // Pump and wait for initial dashboard load
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('The IELTS Spells'), findsOneWidget);
    expect(find.text('Luyện tập'), findsOneWidget);
    expect(find.text('Spellie'), findsOneWidget);
    expect(find.textContaining('Hôm nay cùng'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Học nhanh'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Học nhanh'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cửa hàng'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Cửa hàng'), findsOneWidget);
    expect(find.text('Bạn bè'), findsOneWidget);
    expect(find.text('Xếp hạng'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Truyện song ngữ'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Truyện song ngữ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Từ vựng & SRS'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Từ vựng & SRS'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Quick Speaking'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Quick Speaking'), findsOneWidget);
  });

  testWidgets(
      'Home screen desktop wide layout shows Bilingual Stories without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: const HomeScreen(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Luyện tập'), findsOneWidget);
    expect(find.text('Spellie'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Truyện song ngữ'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Truyện song ngữ'), findsOneWidget);
    expect(find.text('Từ vựng & SRS'), findsOneWidget);
    expect(find.text('Quick Speaking'), findsOneWidget);
  });

  testWidgets(
      'Mandatory MascotOnboardingScreen shows Ignis, Spellie and US/UK without skip',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(() => tester.view.resetPhysicalSize());

    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      const MaterialApp(
        home: MascotOnboardingScreen(isMandatory: true),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Ignis'), findsOneWidget);
    expect(find.text('Spellie'), findsOneWidget);
    expect(find.text('Anh – Mỹ (US)'), findsOneWidget);
    expect(find.text('Anh – Anh (UK)'), findsOneWidget);
    expect(find.text('Bỏ qua'), findsNothing);
  });
}
