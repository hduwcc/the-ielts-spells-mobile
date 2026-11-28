import 'package:flutter/material.dart';
import '../../home/presentation/home_screen.dart';
import '../../personalization/presentation/mascot_onboarding_screen.dart';
import '../../personalization/services/learner_profile_service.dart';

class PostAuthRouter {
  /// Routes newly registered or returning un-onboarded accounts through mandatory mascot onboarding.
  static Future<void> navigateAfterAuth(
    BuildContext context, {
    bool fadeTransition = false,
  }) async {
    final profile = await LearnerProfileService.instance.loadProfile(syncRemote: true);
    if (!context.mounted) return;

    final Widget destination = profile.onboardingCompleted
        ? const HomeScreen()
        : const MascotOnboardingScreen(isMandatory: true);

    final Route<void> route = fadeTransition
        ? PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 450),
            pageBuilder: (_, __, ___) => destination,
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
          )
        : MaterialPageRoute(builder: (_) => destination);

    Navigator.pushAndRemoveUntil(context, route, (r) => false);
  }
}
