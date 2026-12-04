import 'package:flutter/material.dart';

class StoryThemeMeta {
  final Color cefrBg;
  final Color cefrText;
  final List<Color> gradient;
  final IconData icon;

  const StoryThemeMeta({
    required this.cefrBg,
    required this.cefrText,
    required this.gradient,
    required this.icon,
  });

  static ({Color bg, Color text}) cefrColors(String cefr) {
    switch (cefr.toUpperCase()) {
      case 'A1':
        return (bg: const Color(0xFFDCFCE7), text: const Color(0xFF15803D));
      case 'A2':
        return (bg: const Color(0xFFD1FAE5), text: const Color(0xFF047857));
      case 'B1':
        return (bg: const Color(0xFFDBEAFE), text: const Color(0xFF1D4ED8));
      case 'B2':
        return (bg: const Color(0xFFEDE9FE), text: const Color(0xFF6D28D9));
      case 'C1':
        return (bg: const Color(0xFFFFEDD5), text: const Color(0xFFC2410C));
      case 'C2':
      default:
        return (bg: const Color(0xFFFCE7F3), text: const Color(0xFFBE185D));
    }
  }

  static ({List<Color> gradient, IconData icon}) categoryVisual(String category) {
    final c = category.toLowerCase();
    if (c.contains('ngụ ngôn') || c.contains('triết')) {
      return (
        gradient: const [Color(0xFF1F4E3E), Color(0xFF2F7D63)],
        icon: Icons.auto_stories_rounded,
      );
    }
    if (c.contains('ẩm thực')) {
      return (
        gradient: const [Color(0xFF6B3A1E), Color(0xFFB45309)],
        icon: Icons.restaurant_rounded,
      );
    }
    if (c.contains('du lịch')) {
      return (
        gradient: const [Color(0xFF223659), Color(0xFF335C9E)],
        icon: Icons.explore_rounded,
      );
    }
    if (c.contains('văn hóa') || c.contains('xã hội')) {
      return (
        gradient: const [Color(0xFF432344), Color(0xFF7A3B7C)],
        icon: Icons.public_rounded,
      );
    }
    if (c.contains('học tập') || c.contains('công việc')) {
      return (
        gradient: const [Color(0xFF1E4947), Color(0xFF2B6F6C)],
        icon: Icons.work_outline_rounded,
      );
    }
    return (
      gradient: const [Color(0xFF471C2D), Color(0xFF9E3A59)],
      icon: Icons.wb_sunny_rounded,
    );
  }
}
