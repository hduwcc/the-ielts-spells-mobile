import 'package:flutter/material.dart';

class DailyQuest {
  final String id;
  final String title;
  final String description;
  final int target;
  int current;
  final int xpReward;
  final IconData icon;
  bool isClaimed;

  DailyQuest({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    this.current = 0,
    required this.xpReward,
    required this.icon,
    this.isClaimed = false,
  });

  bool get isCompleted => current >= target;
  double get progress => target > 0 ? (current / target).clamp(0.0, 1.0) : 0.0;
}
