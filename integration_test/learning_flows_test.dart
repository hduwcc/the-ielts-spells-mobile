import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:the_ielts_spells_mobile/core/services/session_scope.dart';
import 'package:the_ielts_spells_mobile/core/theme/app_theme.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/login_screen.dart';
import 'package:the_ielts_spells_mobile/features/auth/presentation/register_screen.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/presentation/story_library_screen.dart';

// Runs real screen/navigation flows without starting production authentication,
// version checks or any remote service. This is not a backend-connected E2E test.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final results = <Map<String, Object?>>[];

  setUpAll(() async {
    SessionScope.setUser('integration-ui-only');
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await binding.convertFlutterSurfaceToImage();
    }
  });

  Future<void> record(
    WidgetTester tester,
    String id,
    Future<void> Function() action,
  ) async {
    final clock = Stopwatch()..start();
    String? error;
    try {
      await action();
      expect(tester.takeException(), isNull);
    } catch (failure) {
      error = failure.toString();
      rethrow;
    } finally {
      clock.stop();
      results.add({
        'id': id,
        'status': error == null ? 'passed' : 'failed',
        'durationMs': clock.elapsedMilliseconds,
        'error': error,
      });
      binding.reportData = {
        ...?binding.reportData,
        'scope': 'screen-navigation-offline',
        'platform': kIsWeb ? 'flutter-web' : defaultTargetPlatform.name,
        'cases': results,
      };
      await binding.takeScreenshot(id);
    }
  }

  Future<void> open(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: screen,
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('IT-MOB-01 login rejects empty email without a service call',
      (tester) async {
    await record(tester, 'IT-MOB-01', () async {
      await open(tester, const LoginScreen());
      final submit = find.text('Đăng nhập vào không gian học');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập địa chỉ email hợp lệ.'), findsOneWidget);
    });
  });

  testWidgets('IT-MOB-02 login password visibility preserves input',
      (tester) async {
    await record(tester, 'IT-MOB-02', () async {
      await open(tester, const LoginScreen());
      final password = find.byType(TextField).at(1);
      await tester.enterText(password, 'qa-password');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byIcon(Icons.visibility_off_outlined));
      await tester.tap(find.byIcon(Icons.visibility_off_outlined));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(password).obscureText, isFalse);
      expect(
          tester.widget<TextField>(password).controller!.text, 'qa-password');
    });
  });

  testWidgets('IT-MOB-03 navigate to registration and return to login',
      (tester) async {
    await record(tester, 'IT-MOB-03', () async {
      await open(tester, const LoginScreen());
      await tester.ensureVisible(find.text('Đăng ký ngay'));
      await tester.tap(find.text('Đăng ký ngay'));
      await tester.pumpAndSettle();
      expect(find.text('Tạo tài khoản học viên'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Đăng nhập vào không gian học'), findsOneWidget);
    });
  });

  testWidgets('IT-MOB-04 registration rejects mismatched passwords locally',
      (tester) async {
    await record(tester, 'IT-MOB-04', () async {
      await open(tester, const RegisterScreen());
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'QA Learner');
      await tester.enterText(fields.at(1), 'qa@example.test');
      await tester.enterText(fields.at(2), 'Qa-password-123');
      await tester.enterText(fields.at(3), 'Different-123');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hoàn tất đăng ký & Bắt đầu'));
      await tester.pumpAndSettle();
      expect(find.text('Mật khẩu xác nhận chưa khớp.'), findsOneWidget);
    });
  });

  testWidgets('IT-MOB-05 registration requires a name before proceeding',
      (tester) async {
    await record(tester, 'IT-MOB-05', () async {
      await open(tester, const RegisterScreen());
      await tester.tap(find.text('Hoàn tất đăng ký & Bắt đầu'));
      await tester.pumpAndSettle();
      expect(find.text('Vui lòng nhập họ và tên của bạn.'), findsOneWidget);
    });
  });

  testWidgets('IT-MOB-06 story library searches local bundled learning content',
      (tester) async {
    await record(tester, 'IT-MOB-06', () async {
      final stories = await BilingualStoryRepository.instance.loadStories();
      expect(stories, isNotEmpty);
      await open(tester, const StoryLibraryScreen());
      expect(find.text('Truyện Song ngữ (Anh - Việt)'), findsOneWidget);
      await tester.tap(find.text('Tất cả'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(stories.first.titleEn), findsOneWidget);
      await tester.enterText(
          find.byType(TextField).first, 'qa-no-story-matches-93847');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(stories.first.titleEn), findsNothing);
      expect(
        find.text('Không tìm thấy truyện phù hợp với bộ lọc.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(stories.first.titleEn), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
