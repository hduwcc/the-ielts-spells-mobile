import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Pulsing theme-aware skeleton placeholder block.
class AppSkeletonBox extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;

  const AppSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
  });

  @override
  State<AppSkeletonBox> createState() => _AppSkeletonBoxState();
}

class _AppSkeletonBoxState extends State<AppSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final color = Color.lerp(
          c.surfaceSoft,
          c.border.withOpacity(c.isDark ? 0.65 : 0.85),
          _controller.value,
        )!;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: widget.borderRadius,
          ),
        );
      },
    );
  }
}

/// Home dashboard skeleton matching the Web-concept layout (Header + Hero + Shortcuts + Carousel).
class HomeDashboardSkeleton extends StatelessWidget {
  const HomeDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        physics: const NeverScrollableScrollPhysics(),
        children: const [
          Row(
            children: [
              AppSkeletonBox(width: 42, height: 42, borderRadius: BorderRadius.all(Radius.circular(21))),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppSkeletonBox(width: 130, height: 16),
                    SizedBox(height: 6),
                    AppSkeletonBox(width: 100, height: 12),
                  ],
                ),
              ),
              AppSkeletonBox(width: 56, height: 32),
              SizedBox(width: 8),
              AppSkeletonBox(width: 46, height: 32),
            ],
          ),
          SizedBox(height: 14),
          AppSkeletonBox(height: 46, borderRadius: BorderRadius.all(Radius.circular(16))),
          SizedBox(height: 16),
          AppSkeletonBox(height: 210, borderRadius: BorderRadius.all(Radius.circular(22))),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: AppSkeletonBox(height: 48)),
              SizedBox(width: 10),
              Expanded(child: AppSkeletonBox(height: 48)),
              SizedBox(width: 10),
              Expanded(child: AppSkeletonBox(height: 48)),
            ],
          ),
          SizedBox(height: 20),
          AppSkeletonBox(width: 180, height: 18),
          SizedBox(height: 12),
          AppSkeletonBox(height: 136, borderRadius: BorderRadius.all(Radius.circular(18))),
          SizedBox(height: 16),
          AppSkeletonBox(height: 108, borderRadius: BorderRadius.all(Radius.circular(18))),
        ],
      ),
    );
  }
}
