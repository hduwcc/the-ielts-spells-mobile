import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../auth/presentation/login_screen.dart';
import '../../auth/presentation/post_auth_router.dart';
import '../models/app_version_info.dart';
import 'force_update_dialog.dart';
import 'maintenance_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;
  bool _startupFailed = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.06).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _performVersionCheckAndProceed();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _performVersionCheckAndProceed() async {
    if (mounted) setState(() => _startupFailed = false);
    try {
      await _checkVersionAndSession();
    } catch (_) {
      if (mounted) setState(() => _startupFailed = true);
    }
  }

  Future<void> _checkVersionAndSession() async {
    // Check app remote config + initialize auth status from local storage
    final results = await Future.wait([
      ApiClient.checkAppVersion(),
      AuthService.init(),
      Future.delayed(const Duration(milliseconds: 1200)),
    ]);

    if (!mounted) return;

    final configJson = results[0] as Map<String, dynamic>;
    final versionInfo = AppVersionInfo.fromJson(configJson);

    if (versionInfo.action == AppVersionAction.maintenance) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (maintenanceContext) => MaintenanceScreen(
            versionInfo: versionInfo,
            onRetry: () => Navigator.of(maintenanceContext).pushReplacement(
              MaterialPageRoute(builder: (_) => const SplashScreen()),
            ),
          ),
        ),
      );
    } else if (versionInfo.action == AppVersionAction.forceUpdate) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => ForceUpdateDialog(
          versionInfo: versionInfo,
          onContinue: () {},
        ),
      );
    } else if (versionInfo.action == AppVersionAction.optionalUpdate) {
      await showDialog(
        context: context,
        builder: (_) => ForceUpdateDialog(
          versionInfo: versionInfo,
          onContinue: () {
            Navigator.pop(context);
          },
        ),
      );
      if (mounted) _navigateToNextScreen();
    } else {
      _navigateToNextScreen();
    }
  }

  void _navigateToNextScreen() {
    if (AuthService.isAuthenticated) {
      PostAuthRouter.navigateAfterAuth(context, fadeTransition: true);
      return;
    }

    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => const LoginScreen(),
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedBuilder(
              animation: _scaleAnimation,
              builder: (context, child) {
                return Transform.scale(
                  scale: _scaleAnimation.value,
                  child: Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.surface,
                      border: Border.all(color: c.border, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color:
                              Colors.black.withOpacity(c.isDark ? 0.35 : 0.08),
                          blurRadius: 24,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/logo.jpg',
                        width: 100,
                        height: 100,
                        cacheWidth: 200,
                        cacheHeight: 200,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Center(
                          child: Text(
                            'S',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: c.primaryAction),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 28),
            Text(
              'The IELTS Spells',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: c.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Mobile Companion • Micro-learning & Habit',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: c.textMuted,
              ),
            ),
            const SizedBox(height: 48),
            if (_startupFailed)
              TextButton.icon(
                onPressed: _performVersionCheckAndProceed,
                icon: const Icon(Icons.refresh),
                label: const Text('Không thể khởi động. Thử lại'),
              )
            else
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  valueColor: AlwaysStoppedAnimation<Color>(c.primaryAction),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
