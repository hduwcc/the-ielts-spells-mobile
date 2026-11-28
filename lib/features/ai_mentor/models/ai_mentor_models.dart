import 'package:flutter/material.dart';

enum MentorMode {
  recommend,
  shadowing,
  roleplay,
  vocab,
  grammar,
  pvpWarmup,
}

extension MentorModeExtension on MentorMode {
  String get wireValue {
    switch (this) {
      case MentorMode.recommend:
        return 'RECOMMEND';
      case MentorMode.shadowing:
        return 'SHADOWING';
      case MentorMode.roleplay:
        return 'ROLEPLAY';
      case MentorMode.vocab:
        return 'VOCAB';
      case MentorMode.grammar:
        return 'GRAMMAR';
      case MentorMode.pvpWarmup:
        return 'PVP_WARMUP';
    }
  }

  String get title {
    switch (this) {
      case MentorMode.recommend:
        return 'Gợi ý hôm nay';
      case MentorMode.shadowing:
        return 'Shadowing';
      case MentorMode.roleplay:
        return 'Nói & Nhập vai';
      case MentorMode.vocab:
        return 'Từ vựng';
      case MentorMode.grammar:
        return 'Ngữ pháp';
      case MentorMode.pvpWarmup:
        return 'Đấu 1v1';
    }
  }

  IconData get icon {
    switch (this) {
      case MentorMode.recommend:
        return Icons.explore_rounded;
      case MentorMode.shadowing:
        return Icons.record_voice_over_rounded;
      case MentorMode.roleplay:
        return Icons.theater_comedy_rounded;
      case MentorMode.vocab:
        return Icons.menu_book_rounded;
      case MentorMode.grammar:
        return Icons.spellcheck_rounded;
      case MentorMode.pvpWarmup:
        return Icons.bolt_rounded;
    }
  }

  List<String> get defaultChips {
    switch (this) {
      case MentorMode.recommend:
        return [
          'Mình có 5 phút, nên học gì?',
          'Gợi ý truyện hợp trình độ của mình',
          'Mình đang yếu kỹ năng nào nhất?',
        ];
      case MentorMode.shadowing:
        return [
          'Cho mình câu Shadowing giao tiếp',
          'Shadowing IELTS Speaking Band 7.5',
          'Tình huống gặp khách hàng',
        ];
      case MentorMode.roleplay:
        return [
          'Nhập vai phỏng vấn xin việc',
          'Nhập vai gọi món tại nhà hàng',
          'Luyện nói IELTS Part 2 về thói quen',
        ];
      case MentorMode.vocab:
        return [
          'mitigate',
          'affect vs effect',
          'take something for granted',
        ];
      case MentorMode.grammar:
        return [
          'Sửa câu: I have went to Japan last year.',
          '"since" và "for" khác nhau thế nào?',
          'Viết tự nhiên hơn: I want to thank you.',
        ];
      case MentorMode.pvpWarmup:
        return [
          'Khởi động 60s với từ hay sai',
          'Mẹo tránh bẫy Collocation 1v1',
        ];
    }
  }
}

class MentorVocabTip {
  final String word;
  final String pos;
  final String meaningVi;
  final String cefr;

  const MentorVocabTip({
    required this.word,
    required this.pos,
    required this.meaningVi,
    required this.cefr,
  });

  factory MentorVocabTip.fromJson(Map<String, dynamic> json) {
    return MentorVocabTip(
      word: (json['word'] ?? '').toString(),
      pos: (json['pos'] ?? '').toString(),
      meaningVi: (json['meaningVi'] ?? '').toString(),
      cefr: (json['cefr'] ?? 'B1').toString(),
    );
  }
}

class MentorMicroQuest {
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanationVi;
  int? pickedIndex;

  MentorMicroQuest({
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanationVi,
    this.pickedIndex,
  });

  factory MentorMicroQuest.fromJson(Map<String, dynamic> json) {
    return MentorMicroQuest(
      question: (json['question'] ?? '').toString(),
      options: List<String>.from((json['options'] as List? ?? const []).map((e) => e.toString())),
      correctIndex: (json['correctIndex'] as num?)?.toInt() ?? 0,
      explanationVi: (json['explanationVi'] ?? '').toString(),
    );
  }
}

class MentorActionCard {
  final String actionType;
  final String title;
  final String subtitle;
  final String targetCefr;
  final String? storyId;

  const MentorActionCard({
    required this.actionType,
    required this.title,
    required this.subtitle,
    required this.targetCefr,
    this.storyId,
  });

  factory MentorActionCard.fromJson(Map<String, dynamic> json) {
    return MentorActionCard(
      actionType: (json['actionType'] ?? 'STORY_LIBRARY').toString().toUpperCase(),
      title: (json['title'] ?? '').toString(),
      subtitle: (json['subtitle'] ?? '').toString(),
      targetCefr: (json['targetCefr'] ?? 'B1').toString().toUpperCase(),
      storyId: json['storyId']?.toString(),
    );
  }
}

class MentorChatMessage {
  final String id;
  final bool isUser;
  final String enText;
  final String viText;
  final List<String> chips;
  final List<MentorVocabTip> vocabTips;
  final MentorMicroQuest? microQuest;
  final MentorActionCard? actionCard;
  final bool isShadowingCard;
  final String? shadowingModelSentence;

  const MentorChatMessage({
    required this.id,
    required this.isUser,
    required this.enText,
    this.viText = '',
    this.chips = const [],
    this.vocabTips = const [],
    this.microQuest,
    this.actionCard,
    this.isShadowingCard = false,
    this.shadowingModelSentence,
  });
}
