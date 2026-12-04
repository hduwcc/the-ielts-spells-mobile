import 'package:flutter/material.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../personalization/models/personalization_models.dart';
import '../../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../../personalization/services/learner_profile_service.dart';
import '../../models/ai_mentor_models.dart';
import '../ai_mentor_screen.dart';

class AiMentorFloatingButton extends StatelessWidget {
  final MentorMode initialMode;

  const AiMentorFloatingButton({
    super.key,
    this.initialMode = MentorMode.recommend,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return Tooltip(
          message: 'Hỏi ${mentor.name} (${mentor.accentLabel})',
          child: GestureDetector(
            onTap: () {
              HapticService.medium();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AiMentorScreen(initialMode: initialMode),
                ),
              );
            },
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [mentor.accentColor, mentor.accentColor.withValues(alpha: 0.85)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    border: Border.all(color: c.surface, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: mentor.accentColor.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Center(
                    child: SpellieMascotWidget(
                      kind: mentor.mascotKind,
                      pose: MascotPose.greeting,
                      size: 44,
                      animateFloat: false,
                    ),
                  ),
                ),
                Positioned(
                  right: 1,
                  bottom: 1,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: c.success,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.surface, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
