import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';

class LiveWaveformWidget extends StatefulWidget {
  final bool isRecording;
  final double amplitudeLevel; // Normalized 0.0 (silence) .. 1.0 (loud speech)

  const LiveWaveformWidget({
    super.key,
    required this.isRecording,
    this.amplitudeLevel = 0.0,
  });

  @override
  State<LiveWaveformWidget> createState() => _LiveWaveformWidgetState();
}

class _LiveWaveformWidgetState extends State<LiveWaveformWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.isRecording) {
      _waveController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant LiveWaveformWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isRecording && !_waveController.isAnimating) {
      _waveController.repeat();
    } else if (!widget.isRecording && _waveController.isAnimating) {
      _waveController.stop();
    }
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _waveController,
      builder: (context, child) {
        return CustomPaint(
          size: const Size(double.infinity, 80),
          painter: _WaveformPainter(
            animationValue: _waveController.value,
            isRecording: widget.isRecording,
            amplitudeLevel: widget.amplitudeLevel,
          ),
        );
      },
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final double animationValue;
  final bool isRecording;
  final double amplitudeLevel;

  _WaveformPainter({
    required this.animationValue,
    required this.isRecording,
    required this.amplitudeLevel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isRecording ? AppColors.primary : AppColors.borderLight
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;

    const int barCount = 28;
    final double spacing = size.width / (barCount + 1);
    final double centerY = size.height / 2;

    for (int i = 0; i < barCount; i++) {
      final double x = (i + 1) * spacing;
      double height = 6.0;

      if (isRecording) {
        final double phase = (i / barCount) * 2 * pi + (animationValue * 2 * pi);
        final double wave = (sin(phase) + cos(phase * 1.5)).abs() / 2.0;
        final double scale = 0.18 + (amplitudeLevel.clamp(0.0, 1.0) * 0.82);
        height = (wave * scale * size.height * 0.85).clamp(8.0, size.height * 0.88);
      }

      canvas.drawLine(
        Offset(x, centerY - (height / 2)),
        Offset(x, centerY + (height / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.animationValue != animationValue ||
        oldDelegate.isRecording != isRecording ||
        oldDelegate.amplitudeLevel != amplitudeLevel;
  }
}
