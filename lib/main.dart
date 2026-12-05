import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/services/app_navigation.dart';
import 'core/services/audio_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_service.dart';
import 'features/app_version/presentation/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeService.instance.init();
  ThemeService.applySystemOverlay(
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  runApp(
    const ProviderScope(
      child: IeltsSpellsMobileApp(),
    ),
  );
  // Audio is optional: show the application before initializing native TTS.
  AudioService.init();
}

class IeltsSpellsMobileApp extends StatelessWidget {
  const IeltsSpellsMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeService.instance.themeModeNotifier,
      builder: (context, themeMode, _) {
        final platformBrightness = MediaQuery.platformBrightnessOf(context);
        final resolvedBrightness = themeMode == ThemeMode.system
            ? platformBrightness
            : (themeMode == ThemeMode.dark
                ? Brightness.dark
                : Brightness.light);
        ThemeService.applySystemOverlay(resolvedBrightness);

        return MaterialApp(
          navigatorKey: AppNavigation.navigatorKey,
          title: 'The IELTS Spells',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: themeMode,
          home: const SplashScreen(),
        );
      },
    );
  }
}
