import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_ui_kit.dart';
import '../../personalization/models/mascot_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/daily_routine_service.dart';
import '../../personalization/services/learner_profile_service.dart';

class GameResultDialog extends StatelessWidget {
  final String gameTitle;
  final int score;
  final int maxCombo;
  final int xpEarned;
  final VoidCallback onPlayAgain;
  final VoidCallback onExit;

  const GameResultDialog({
    super.key,
    required this.gameTitle,
    required this.score,
    required this.maxCombo,
    required this.xpEarned,
    required this.onPlayAgain,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    AudioService.playLevelUp();
    HapticService.heavy();
    DailyRoutineService.instance.markStepCompleted('GAME');
    final mascotKind = LearnerProfileService.instance.current.mascotKind;
    final pose = score >= 40 ? MascotPose.celebration : MascotPose.encouraging;

    return PopScope(
      canPop: false,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        backgroundColor: c.surface,
        child: Padding(
          padding: const EdgeInsets.all(26.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpellieMascotWidget(kind: mascotKind, pose: pose, size: 108),
              const SizedBox(height: 18),
              Text(
                'Hoàn thành $gameTitle!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Thói quen học tập của bạn đã được ghi nhận vào Streak!',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: c.textMuted),
              ),
              const SizedBox(height: 20),
              AppStatStrip(
                items: [
                  AppStatItem(
                    label: 'Điểm số',
                    value: '$score',
                    accent: c.accentStrong,
                  ),
                  AppStatItem(
                    label: 'Max Combo',
                    value: '${maxCombo}x',
                    accent: c.warning,
                  ),
                  AppStatItem(
                    label: 'Kinh nghiệm',
                    value: '+$xpEarned XP',
                    accent: c.info,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onPlayAgain,
                  icon: const Icon(Icons.replay_rounded),
                  label: const Text('Chơi lại ván mới'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: onExit,
                  child: const Text('Về trang chủ'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
