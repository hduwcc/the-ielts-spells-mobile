import 'package:flutter/material.dart';
import '../../mini_games/data/mini_games_dataset.dart';
import 'mascot_models.dart';

export 'mascot_models.dart';

enum LearningGoal {
  ielts,
  communication,
  exam,
}

extension LearningGoalExtension on LearningGoal {
  String get wireValue {
    switch (this) {
      case LearningGoal.ielts:
        return 'IELTS';
      case LearningGoal.communication:
        return 'COMMUNICATION';
      case LearningGoal.exam:
        return 'EXAM';
    }
  }

  String get title {
    switch (this) {
      case LearningGoal.ielts:
        return 'Chinh phục IELTS Band 6.5 – 8.0+';
      case LearningGoal.communication:
        return 'Giao tiếp & Phản xạ tự nhiên';
      case LearningGoal.exam:
        return 'Nâng nền tảng & Thi học kỳ/THPT';
    }
  }

  String get shortLabel {
    switch (this) {
      case LearningGoal.ielts:
        return 'IELTS';
      case LearningGoal.communication:
        return 'Giao tiếp';
      case LearningGoal.exam:
        return 'Nền tảng';
    }
  }

  IconData get icon {
    switch (this) {
      case LearningGoal.ielts:
        return Icons.school_rounded;
      case LearningGoal.communication:
        return Icons.forum_rounded;
      case LearningGoal.exam:
        return Icons.assignment_turned_in_rounded;
    }
  }

  static LearningGoal fromWire(String? raw) {
    switch ((raw ?? '').toUpperCase()) {
      case 'COMMUNICATION':
        return LearningGoal.communication;
      case 'EXAM':
        return LearningGoal.exam;
      case 'IELTS':
      default:
        return LearningGoal.ielts;
    }
  }
}

/// Resolved companion view built from the user's Mascot (Ignis/Spellie) + Accent (US/UK).
class ActiveCompanion {
  final MascotKind mascotKind;
  final MascotAccent accent;

  const ActiveCompanion({
    required this.mascotKind,
    required this.accent,
  });

  String get id => mascotKind.wireValue;
  String get name => mascotKind.displayName;
  String get accentLabel => accent.shortLabel;
  String get ttsLocale => accent.ttsLocale;
  String get genderLabel => mascotKind.genderLabel;
  String get specialty => mascotKind == MascotKind.dragon
      ? 'Luyện phản xạ & Đấu trường'
      : 'Học thuật & Truyện song ngữ';
  String get descriptionVi => mascotKind.tagline;
  Color get accentColor => mascotKind.accentColor;
  IconData get avatarIcon => mascotKind == MascotKind.dragon
      ? Icons.local_fire_department_rounded
      : Icons.auto_stories_rounded;

  String get sampleVoicePreviewEn => mascotKind == MascotKind.dragon
      ? "Hi there! This is my voice for our daily training sessions. Ready to warm up?"
      : "Lovely to meet you! Here is how I sound when we read stories and practice together.";

  String get sampleGreetingEn => mascotKind == MascotKind.dragon
      ? "Welcome aboard! I'm Ignis, and I'm pumped to level up your English with you."
      : "I'm so glad we teamed up! I'm Spellie, your study partner for smarter English.";
}

class LearnerProfile {
  static const List<String> availableStoryCategories = [
    'Đời sống hàng ngày',
    'Ngụ ngôn & Triết lý',
    'Ẩm thực & Văn hóa',
    'Du lịch & Khám phá',
    'Văn hóa & Xã hội',
    'Học tập & Công việc',
  ];

  final MascotKind mascotKind;
  final MascotAccent accent;
  final CefrLevel cefrLevel;
  final LearningGoal goal;
  final List<String> favoriteCategories;
  final int dailyTargetXp;
  final String preferredGame;
  final bool onboardingCompleted;

  const LearnerProfile({
    this.mascotKind = MascotKind.owl,
    this.accent = MascotAccent.us,
    this.cefrLevel = CefrLevel.a2,
    this.goal = LearningGoal.ielts,
    this.favoriteCategories = const ['Đời sống hàng ngày', 'Ngụ ngôn & Triết lý'],
    this.dailyTargetXp = 100,
    this.preferredGame = 'SPEED_VOCAB',
    this.onboardingCompleted = false,
  });

  ActiveCompanion get mentor => ActiveCompanion(
        mascotKind: mascotKind,
        accent: accent,
      );

  String get mentorId => mascotKind.wireValue;

  LearnerProfile copyWith({
    MascotKind? mascotKind,
    MascotAccent? accent,
    CefrLevel? cefrLevel,
    LearningGoal? goal,
    List<String>? favoriteCategories,
    int? dailyTargetXp,
    String? preferredGame,
    bool? onboardingCompleted,
  }) {
    return LearnerProfile(
      mascotKind: mascotKind ?? this.mascotKind,
      accent: accent ?? this.accent,
      cefrLevel: cefrLevel ?? this.cefrLevel,
      goal: goal ?? this.goal,
      favoriteCategories: favoriteCategories ?? this.favoriteCategories,
      dailyTargetXp: dailyTargetXp ?? this.dailyTargetXp,
      preferredGame: preferredGame ?? this.preferredGame,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
        'mascotType': mascotKind.wireValue,
        'accent': accent.wireValue,
        'cefrLevel': cefrLevel.code,
        'learningGoal': goal.wireValue,
        'dailyTargetXp': dailyTargetXp,
        'favoriteCategories': favoriteCategories,
        'preferredGame': preferredGame,
        'onboardingCompleted': onboardingCompleted,
      };

  factory LearnerProfile.fromJson(Map<String, dynamic> json) {
    final cefrStr = (json['cefrLevel'] ?? 'A2').toString().toUpperCase();
    final cefr = CefrLevel.values.firstWhere(
      (c) => c.code == cefrStr,
      orElse: () => CefrLevel.a2,
    );
    final rawCats = List<String>.from(
      (json['favoriteCategories'] as List? ?? const []).map((e) => e.toString()),
    );
    return LearnerProfile(
      mascotKind: MascotKindExtension.fromWire(
        (json['mascotType'] ?? json['mentorId'])?.toString(),
      ),
      accent: MascotAccentExtension.fromWire(json['accent']?.toString()),
      cefrLevel: cefr,
      goal: LearningGoalExtension.fromWire(
        (json['learningGoal'] ?? json['goal'])?.toString(),
      ),
      favoriteCategories: rawCats.isNotEmpty
          ? rawCats
          : const ['Đời sống hàng ngày', 'Ngụ ngôn & Triết lý'],
      dailyTargetXp: (json['dailyTargetXp'] as num?)?.toInt() ?? 100,
      preferredGame: (json['preferredGame'] ?? 'SPEED_VOCAB').toString(),
      onboardingCompleted: json['onboardingCompleted'] == true,
    );
  }
}

class PlacementQuestion {
  final String cefr;
  final String prompt;
  final List<String> options;
  final int correctIndex;

  const PlacementQuestion({
    required this.cefr,
    required this.prompt,
    required this.options,
    required this.correctIndex,
  });
}

class WeakWordEntry {
  final String word;
  final String meaningVi;
  final String source; // SPEED_VOCAB | COLLOCATION | GRAMMAR | STORY | DICTIONARY
  final String cefr;
  final int mistakeCount;
  final int streakCorrect;
  final DateTime updatedAt;

  const WeakWordEntry({
    required this.word,
    required this.meaningVi,
    required this.source,
    this.cefr = 'B1',
    this.mistakeCount = 1,
    this.streakCorrect = 0,
    required this.updatedAt,
  });

  bool get isResolved => streakCorrect >= 3;

  WeakWordEntry copyWith({
    String? meaningVi,
    String? source,
    String? cefr,
    int? mistakeCount,
    int? streakCorrect,
    DateTime? updatedAt,
  }) {
    return WeakWordEntry(
      word: word,
      meaningVi: meaningVi ?? this.meaningVi,
      source: source ?? this.source,
      cefr: cefr ?? this.cefr,
      mistakeCount: mistakeCount ?? this.mistakeCount,
      streakCorrect: streakCorrect ?? this.streakCorrect,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'word': word,
        'meaningVi': meaningVi,
        'source': source,
        'cefr': cefr,
        'mistakeCount': mistakeCount,
        'streakCorrect': streakCorrect,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory WeakWordEntry.fromJson(Map<String, dynamic> json) {
    return WeakWordEntry(
      word: (json['word'] ?? '').toString(),
      meaningVi: (json['meaningVi'] ?? '').toString(),
      source: (json['source'] ?? 'SPEED_VOCAB').toString(),
      cefr: (json['cefr'] ?? 'B1').toString(),
      mistakeCount: (json['mistakeCount'] as num?)?.toInt() ?? 1,
      streakCorrect: (json['streakCorrect'] as num?)?.toInt() ?? 0,
      updatedAt: DateTime.tryParse((json['updatedAt'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

class SkillStats {
  final int vocabCorrect;
  final int vocabTotal;
  final int collocationCorrect;
  final int collocationTotal;
  final int grammarCorrect;
  final int grammarTotal;

  const SkillStats({
    this.vocabCorrect = 0,
    this.vocabTotal = 0,
    this.collocationCorrect = 0,
    this.collocationTotal = 0,
    this.grammarCorrect = 0,
    this.grammarTotal = 0,
  });

  double get vocabAccuracy => vocabTotal > 0 ? vocabCorrect / vocabTotal : 0.0;
  double get collocationAccuracy => collocationTotal > 0 ? collocationCorrect / collocationTotal : 0.0;
  double get grammarAccuracy => grammarTotal > 0 ? grammarCorrect / grammarTotal : 0.0;

  String get weakestSkillCode {
    final entries = <(String code, int total, double acc)>[
      ('VOCAB', vocabTotal, vocabAccuracy),
      ('COLLOCATION', collocationTotal, collocationAccuracy),
      ('GRAMMAR', grammarTotal, grammarAccuracy),
    ];
    final practiced = entries.where((e) => e.$2 > 0).toList();
    if (practiced.isEmpty) return 'VOCAB';
    practiced.sort((a, b) => a.$3.compareTo(b.$3));
    return practiced.first.$1;
  }

  String get weakestSkillLabelVi {
    switch (weakestSkillCode) {
      case 'COLLOCATION':
        return 'Cụm từ (Collocation)';
      case 'GRAMMAR':
        return 'Ngữ pháp (Grammar)';
      case 'VOCAB':
      default:
        return 'Từ vựng (Vocab)';
    }
  }

  Map<String, dynamic> toJson() => {
        'vocabCorrect': vocabCorrect,
        'vocabTotal': vocabTotal,
        'collocationCorrect': collocationCorrect,
        'collocationTotal': collocationTotal,
        'grammarCorrect': grammarCorrect,
        'grammarTotal': grammarTotal,
      };

  factory SkillStats.fromJson(Map<String, dynamic> json) {
    return SkillStats(
      vocabCorrect: (json['vocabCorrect'] as num?)?.toInt() ?? 0,
      vocabTotal: (json['vocabTotal'] as num?)?.toInt() ?? 0,
      collocationCorrect: (json['collocationCorrect'] as num?)?.toInt() ?? 0,
      collocationTotal: (json['collocationTotal'] as num?)?.toInt() ?? 0,
      grammarCorrect: (json['grammarCorrect'] as num?)?.toInt() ?? 0,
      grammarTotal: (json['grammarTotal'] as num?)?.toInt() ?? 0,
    );
  }
}
